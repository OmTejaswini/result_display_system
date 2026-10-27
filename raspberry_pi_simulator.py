"""
raspberry_pi_simulator.py
=========================
Simulates one Raspberry Pi (CU) sending poll results to the centralized
Windows laptop in the REAL hardware format.

Usage (run one instance per CU, in separate terminals):
    python raspberry_pi_simulator.py --cu CU1 --sl-num BCUEI41061 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU2 --sl-num BCUEI41062 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU3 --sl-num BCUEI41063 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU4 --sl-num BCUEI41064 --server 192.168.1.100 --port 65432

Protocol (plain-text, newline-delimited):
  Master → CU:
    TEXT\\n                          ← trigger from master to start counting

  CU → Master (one complete POLLRESULT block per update):
    POLLRESULT,PDT27-07-2S PST11-17-15,
    PET11-17-40
    SLNUM,BCUEI41061
    CANDIDATES,16
    TOTALPOLLED,VOTES-2
    CAND-1,VOTES-0
    CAND-2,VOTES-0
    ...
    END

Notes:
  - The CU does NOT expect any JSON ACK/NACK from the master.
  - Votes are cumulative (monotonically increasing within a session).
  - Each POLLRESULT block is a complete snapshot of all candidates.
"""

import argparse
import random
import socket
import time
import threading


DEFAULT_CANDIDATES = [
    "CAND-1",
    "CAND-2",
    "CAND-3",
    "CAND-4",
    "CAND-5",
    "CAND-6",
    "CAND-7",
    "CAND-8",
    "CAND-9",
    "CAND-10",
    "CAND-11",
    "CAND-12",
    "CAND-13",
    "CAND-14",
    "CAND-15",
    "CAND-16",
]


class RaspberryPiSimulator:
    def __init__(self, cu_id, sl_num, server_host, server_port,
                 candidates, interval=3.0):
        self.cu_id = cu_id
        self.sl_num = sl_num
        self.server_host = server_host
        self.server_port = server_port
        self.candidates = candidates
        self.interval = interval

        self.sock = None
        self.running = False
        self.trigger_received = threading.Event()

        # Cumulative vote counts — monotonically increasing.
        self.counts = {c: 0 for c in candidates}
        self.total_polled = 0

    # ── Connection ────────────────────────────────────────────────────────────

    def connect(self):
        try:
            self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            self.sock.settimeout(10)
            self.sock.connect((self.server_host, self.server_port))
            self.sock.settimeout(None)
            print(f"[{self.cu_id}] Connected to {self.server_host}:{self.server_port}")
            return True
        except Exception as e:
            print(f"[{self.cu_id}] Connection failed: {e}")
            self.sock = None
            return False

    def disconnect(self):
        if self.sock:
            try:
                self.sock.close()
            except Exception:
                pass
            self.sock = None

    # ── Receive loop (waits for TEXT trigger) ─────────────────────────────────

    def _recv_loop(self):
        """Wait for the 'TEXT' trigger from the master before sending data."""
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
                    print(f"[{self.cu_id}] ← Received: '{line}'")
                    if line == "TEXT":
                        print(f"[{self.cu_id}] Trigger received — starting to send poll results")
                        self.trigger_received.set()
            except Exception as e:
                if self.running:
                    print(f"[{self.cu_id}] Recv error: {e}")
                break

    # ── Build and send one POLLRESULT block ───────────────────────────────────

    def _build_poll_result_block(self):
        """Build a complete POLLRESULT block string in the hardware format."""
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
        """Send one complete POLLRESULT block. Returns True on success."""
        block = self._build_poll_result_block()
        try:
            self.sock.sendall(block.encode("utf-8"))
            print(
                f"[{self.cu_id}] → POLLRESULT block sent "
                f"(SLNUM={self.sl_num}, total_polled={self.total_polled}, "
                f"candidates={len(self.candidates)})"
            )
            return True
        except Exception as e:
            print(f"[{self.cu_id}] Send error: {e}")
            return False

    # ── Main run loop ─────────────────────────────────────────────────────────

    def run(self):
        self.running = True
        while self.running:
            if not self.connect():
                time.sleep(5)
                continue

            self.trigger_received.clear()

            # Start receive thread to wait for TEXT trigger.
            recv_thread = threading.Thread(target=self._recv_loop, daemon=True)
            recv_thread.start()

            # Wait for the 'TEXT' trigger from the master (up to 30 seconds).
            print(f"[{self.cu_id}] Waiting for TEXT trigger from master...")
            triggered = self.trigger_received.wait(timeout=30)
            if not triggered:
                print(f"[{self.cu_id}] No trigger received within 30s, reconnecting...")
                self.disconnect()
                time.sleep(3)
                continue

            # Send poll results periodically.
            try:
                while self.running and self.sock:
                    # Simulate new votes arriving (cumulative totals increase).
                    new_votes = random.randint(0, 5)
                    if new_votes > 0:
                        # Distribute new votes randomly among candidates.
                        for _ in range(new_votes):
                            lucky = random.choice(self.candidates)
                            self.counts[lucky] += 1
                        self.total_polled += new_votes

                    ok = self._send_poll_result()
                    if not ok:
                        break

                    time.sleep(self.interval)

            except Exception as e:
                print(f"[{self.cu_id}] Loop error: {e}")
            finally:
                self.disconnect()

            if self.running:
                print(f"[{self.cu_id}] Reconnecting in 3s...")
                time.sleep(3)

    def stop(self):
        self.running = False
        self.disconnect()


# ── Entry point ───────────────────────────────────────────────────────────────

if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="CU Hardware Simulator — sends POLLRESULT blocks in real format"
    )
    parser.add_argument("--cu", required=True,
                        help="CU label, e.g. CU1 / CU2 / CU3 / CU4")
    parser.add_argument("--sl-num", default=None,
                        help="CU serial number (SLNUM), e.g. BCUEI41061. "
                             "Defaults to BCUEI4106<CU-index>.")
    parser.add_argument("--server", default="127.0.0.1",
                        help="Master laptop IP address")
    parser.add_argument("--port", type=int, default=65432,
                        help="Port the master listens on")
    parser.add_argument("--interval", type=float, default=3.0,
                        help="Seconds between POLLRESULT sends")
    parser.add_argument("--fast", action="store_true",
                        help="0.5s interval (stress test)")
    parser.add_argument("--candidates", type=int, default=16,
                        help="Number of candidates (1..N)")
    args = parser.parse_args()

    if args.fast:
        args.interval = 0.5

    # Derive SLNUM from CU label if not specified.
    if args.sl_num is None:
        cu_index = args.cu.replace("CU", "")
        args.sl_num = f"BCUEI4106{cu_index}"

    # Build candidate list CAND-1 through CAND-N.
    candidate_list = [f"CAND-{i}" for i in range(1, args.candidates + 1)]

    sim = RaspberryPiSimulator(
        cu_id=args.cu,
        sl_num=args.sl_num,
        server_host=args.server,
        server_port=args.port,
        candidates=candidate_list,
        interval=args.interval,
    )

    print(f"=== CU Simulator: {args.cu} (SLNUM={args.sl_num}) → {args.server}:{args.port} ===")
    print(f"Candidates: {candidate_list}")
    print(f"Interval: {args.interval}s")
    print("Waiting for TEXT trigger before sending...\n")
    print("Press Ctrl+C to stop.\n")

    try:
        sim.run()
    except KeyboardInterrupt:
        sim.stop()
        print(f"\n[{args.cu}] Stopped.")
