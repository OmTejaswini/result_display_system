"""
raspberry_pi_simulator.py
=========================
Simulates Raspberry Pi Control Units (CUs) sending poll results to the
centralized Windows Master in the official hardware format.

Usage:
    # Option 1: Simulate all 4 CUs at once (recommended for laptop testing):
    python raspberry_pi_simulator.py --all

    # Option 2: Run an individual CU:
    python raspberry_pi_simulator.py --cu CU1
    python raspberry_pi_simulator.py --cu CU2 --ip 127.0.0.2
    python raspberry_pi_simulator.py --cu CU3 --ip 127.0.0.3
    python raspberry_pi_simulator.py --cu CU4 --ip 127.0.0.4

Protocol (plain-text, newline-delimited):
  Master → CU:
    TEXT\n                          ← trigger from master to start counting

  CU → Master (one complete POLLRESULT block per update):
    POLLRESULT,PDT27-07-2S PST11-17-15,
    PET11-17-40
    SLNUM,BCUEI41061
    CANDIDATES,16
    TOTALPOLLED,VOTES-2
    CAND-1,VOTES-0
    CAND-2,VOTES-0
    ...
    CAND-16,VOTES-1
    END
"""

import argparse
import random
import socket
import time
import threading
from datetime import datetime

DEFAULT_CANDIDATES = [f"CAND-{i}" for i in range(1, 17)]

CU_DEFAULTS = {
    "CU1": ("127.0.0.1", 65432, "BCUEI41061"),
    "CU2": ("127.0.0.2", 65432, "BCUEI41062"),
    "CU3": ("127.0.0.3", 65432, "BCUEI41063"),
    "CU4": ("127.0.0.4", 65432, "BCUEI41064"),
}


class RaspberryPiSimulator:
    def __init__(self, cu_id, sl_num, host, port, candidates, interval=3.0, is_server=True):
        self.cu_id = cu_id
        self.sl_num = sl_num
        self.host = host
        self.port = port
        self.candidates = candidates
        self.interval = interval
        self.is_server = is_server

        self.server_sock = None
        self.sock = None
        self.running = False
        self.trigger_received = threading.Event()

        # Cumulative vote counts — monotonically increasing.
        self.counts = {c: 0 for c in candidates}
        self.total_polled = 0
        self.send_count = 0

    def _now(self):
        return datetime.now().strftime("%H:%M:%S")

    # ── Server Mode (Master connects to CU) ───────────────────────────────────

    def _listen_and_serve(self):
        try:
            self.server_sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            self.server_sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.server_sock.bind((self.host, self.port))
            self.server_sock.listen(2)
            self.server_sock.settimeout(1.0)
            print(f"[{self.cu_id}] [STAGE 2: CU-LISTEN] Active on {self.host}:{self.port} (waiting for Master)...")
        except OSError as e:
            print(f"[{self.cu_id}] [STAGE 2: ERROR] Failed to bind {self.host}:{self.port}: {e}")
            return

        while self.running:
            try:
                client_sock, client_addr = self.server_sock.accept()
                self.sock = client_sock
                print(f"[{self.cu_id}] [STAGE 2: CU-CONNECT] ✓ Master connected from {client_addr[0]}:{client_addr[1]}")
                self._handle_master_session()
            except socket.timeout:
                continue
            except OSError:
                break

    def _handle_master_session(self):
        self.trigger_received.clear()

        # Start thread waiting for Master's 'TEXT' trigger
        recv_thread = threading.Thread(target=self._recv_trigger, daemon=True)
        recv_thread.start()

        print(f"[{self.cu_id}] [STAGE 2: CU-TRIGGER] Waiting for 'TEXT' trigger from Master...")
        triggered = self.trigger_received.wait(timeout=30)
        if not triggered:
            print(f"[{self.cu_id}] [STAGE 2: CU-TRIGGER] ⚠ No trigger received in 30s. Closing session.")
            self._close_client_socket()
            return

        print(f"[{self.cu_id}] [STAGE 3: CU-POLL] Trigger confirmed. Streaming POLLRESULT blocks every {self.interval}s...")

        # Periodic send loop
        try:
            while self.running and self.sock:
                # Generate new random votes
                new_votes = random.randint(1, 4)
                for _ in range(new_votes):
                    lucky = random.choice(self.candidates)
                    self.counts[lucky] += 1
                self.total_polled += new_votes
                self.send_count += 1

                ok = self._send_poll_result()
                if not ok:
                    break

                time.sleep(self.interval)
        except Exception as e:
            print(f"[{self.cu_id}] [STAGE 3: CU-SEND-ERROR] Session error: {e}")
        finally:
            self._close_client_socket()

    def _recv_trigger(self):
        buf = ""
        while self.running and self.sock:
            try:
                data = self.sock.recv(4096)
                if not data:
                    break
                buf += data.decode("utf-8", errors="replace")
                lines = buf.split("\n")
                buf = lines.pop()
                for line in lines:
                    line = line.strip()
                    if not line:
                        continue
                    print(f"[{self.cu_id}] [STAGE 2: TRIGGER-RECV] ← Received from Master: '{line}'")
                    if line == "TEXT":
                        print(f"[{self.cu_id}] [STAGE 2: TRIGGER-OK] ✓ 'TEXT' trigger received — beginning poll transmission")
                        self.trigger_received.set()
                        return
            except Exception as e:
                break

    # ── Build and Send POLLRESULT ─────────────────────────────────────────────

    def _build_poll_result_block(self):
        now = time.localtime()
        date_str = time.strftime("%d-%m-%yS", now)
        pst_str = time.strftime("%H-%M-%S", now)
        pet_str = time.strftime("%H-%M-%S", now)

        lines = [
            f"POLLRESULT,PDT{date_str} PST{pst_str},",
            f"PET{pet_str}",
            f"SLNUM,{self.sl_num}",
            f"CANDIDATES,{len(self.candidates)}",
            f"TOTALPOLLED,VOTES-{self.total_polled}",
        ]
        for i, cand in enumerate(self.candidates, 1):
            lines.append(f"CAND-{i},VOTES-{self.counts[cand]}")
        lines.append("END")

        return "\n".join(lines) + "\n"

    def _send_poll_result(self):
        block = self._build_poll_result_block()
        try:
            self.sock.sendall(block.encode("utf-8"))
            print(
                f"[{self.cu_id}] [STAGE 3: CU-SEND] → POLLRESULT #{self.send_count} sent at {self._now()} "
                f"(SLNUM={self.sl_num}, total_polled={self.total_polled:,} votes, {len(self.candidates)} candidates)"
            )
            return True
        except Exception as e:
            print(f"[{self.cu_id}] [STAGE 3: CU-SEND-FAIL] ✗ Send failed: {e}")
            return False

    def _close_client_socket(self):
        if self.sock:
            try:
                self.sock.close()
            except OSError:
                pass
            self.sock = None

    # ── Lifecycle ─────────────────────────────────────────────────────────────

    def start(self):
        self.running = True
        if self.is_server:
            self._listen_and_serve()
        else:
            self._client_loop()

    def _client_loop(self):
        # Reverse client mode: connects OUT to master
        while self.running:
            try:
                self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
                self.sock.connect((self.host, self.port))
                print(f"[{self.cu_id}] [STAGE 2: CU-CONNECT] Connected to Master @ {self.host}:{self.port}")
                self._handle_master_session()
            except Exception as e:
                print(f"[{self.cu_id}] [STAGE 2: RETRY] Connection failed: {e}. Retrying in 4s...")
                time.sleep(4)

    def stop(self):
        self.running = False
        self._close_client_socket()
        if self.server_sock:
            try:
                self.server_sock.close()
            except OSError:
                pass
            self.server_sock = None


def run_all_cus(candidates, interval=3.0):
    """Run all 4 CUs concurrently in separate threads."""
    simulators = []
    threads = []

    print("\n" + "=" * 70)
    print("  STARTING ALL 4 CONTROL UNITS (CU1, CU2, CU3, CU4) CONCURRENTLY")
    print("=" * 70)

    for cu_id, (host, port, sl_num) in CU_DEFAULTS.items():
        sim = RaspberryPiSimulator(
            cu_id=cu_id,
            sl_num=sl_num,
            host=host,
            port=port,
            candidates=candidates,
            interval=interval,
            is_server=True,
        )
        simulators.append(sim)
        t = threading.Thread(target=sim.start, daemon=True)
        threads.append(t)
        t.start()

    print(f"All 4 CUs are now LISTENING on port 65432.")
    print("Launch your Flutter Master app ('Counting Screen').")
    print("The master will connect to all 4 CUs and send 'TEXT'.")
    print("Press Ctrl+C to stop all CUs.\n")

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        print("\nStopping all CUs...")
        for sim in simulators:
            sim.stop()
        print("All CUs stopped.")


def main():
    parser = argparse.ArgumentParser(
        description="CU Hardware Simulator — Simulates Raspberry Pi CUs transmitting poll results"
    )
    parser.add_argument("--all", action="store_true",
                        help="Run all 4 CUs (CU1..CU4) concurrently on 127.0.0.1..4:65432")
    parser.add_argument("--cu", default="CU1",
                        help="CU label (CU1 / CU2 / CU3 / CU4)")
    parser.add_argument("--ip", default=None,
                        help="IP address to bind or connect (defaults to CU config)")
    parser.add_argument("--port", type=int, default=65432,
                        help="Port (default: 65432)")
    parser.add_argument("--sl-num", default=None,
                        help="CU serial number (e.g. BCUEI41061)")
    parser.add_argument("--interval", type=float, default=3.0,
                        help="Interval in seconds between poll updates")
    parser.add_argument("--candidates", type=int, default=16,
                        help="Number of candidates (1..N)")
    parser.add_argument("--client", action="store_true",
                        help="Run in client mode (connect out to master instead of listening)")
    args = parser.parse_args()

    candidates = [f"CAND-{i}" for i in range(1, args.candidates + 1)]

    if args.all:
        run_all_cus(candidates, interval=args.interval)
        return

    # Single CU
    default_ip, default_port, default_sl = CU_DEFAULTS.get(args.cu, ("127.0.0.1", 65432, f"BCUEI41061"))
    host = args.ip if args.ip is not None else default_ip
    sl_num = args.sl_num if args.sl_num is not None else default_sl

    sim = RaspberryPiSimulator(
        cu_id=args.cu,
        sl_num=sl_num,
        host=host,
        port=args.port,
        candidates=candidates,
        interval=args.interval,
        is_server=not args.client,
    )

    print(f"=== CU Simulator: {args.cu} (SLNUM={sl_num}) on {host}:{args.port} ===")
    print(f"Mode: {'SERVER (listening for Master)' if not args.client else 'CLIENT (connecting out)'}")
    print(f"Candidates: {len(candidates)} | Interval: {args.interval}s")
    print("Press Ctrl+C to stop.\n")

    try:
        sim.start()
    except KeyboardInterrupt:
        sim.stop()
        print(f"\n[{args.cu}] Stopped.")


if __name__ == "__main__":
    main()
