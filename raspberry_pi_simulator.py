"""
raspberry_pi_simulator.py
=========================
Simulates one Raspberry Pi forwarding CU data to the centralized Windows laptop.

Usage (run 4 instances in separate terminals):
    python raspberry_pi_simulator.py --cu CU1 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU2 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU3 --server 192.168.1.100 --port 65432
    python raspberry_pi_simulator.py --cu CU4 --server 192.168.1.100 --port 65432

Test modes:
    --batch        Send all candidates as one BATCH message per round
    --test-dup     Inject one duplicate message ID to verify dedup logic
    --fast         0.5s interval between sends (stress test)

Protocol (JSON, newline-delimited):
  → { "msg_id": "<uuid>", "cu_id": "CU1", "type": "COUNT_UPDATE",
       "candidate": "Alice", "count": 42, "ts": <epoch_ms> }
  ← { "msg_id": "<uuid>", "status": "ACK" | "DUP" | "ERR" }
"""

import argparse
import json
import socket
import time
import uuid
import threading
import random

DEFAULT_CANDIDATES = [
    "Alice Johnson",
    "Bob Smith",
    "Carol Williams",
    "David Brown",
    "Eve Davis",
    "Frank Miller",
    "Grace Wilson",
    "Henry Moore",
]


class RaspberryPiSimulator:
    def __init__(self, cu_id, server_host, server_port, candidates,
                 interval=3.0, batch=False, test_dup=False):
        self.cu_id = cu_id
        self.server_host = server_host
        self.server_port = server_port
        self.candidates = candidates
        self.interval = interval
        self.batch = batch
        self.test_dup = test_dup

        self.sock = None
        self.running = False
        self.recv_buffer = ""
        self.ack_events = {}
        self.counts = {c: 0 for c in candidates}
        self._last_msg_id = None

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

    def _recv_loop(self):
        while self.running and self.sock:
            try:
                data = self.sock.recv(4096)
                if not data:
                    break
                self.recv_buffer += data.decode("utf-8", errors="replace")
                lines = self.recv_buffer.split("\n")
                self.recv_buffer = lines.pop()
                for line in lines:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        resp = json.loads(line)
                        msg_id = resp.get("msg_id", "")
                        status = resp.get("status", "")
                        print(f"[{self.cu_id}] ← {status} (msg_id={msg_id[:8]}...)")
                        ev = self.ack_events.pop(msg_id, None)
                        if ev:
                            ev.set()
                    except Exception:
                        pass
            except Exception as e:
                if self.running:
                    print(f"[{self.cu_id}] Recv error: {e}")
                break

    def _send(self, payload, timeout=10.0):
        msg_id = payload["msg_id"]
        ev = threading.Event()
        self.ack_events[msg_id] = ev
        try:
            self.sock.sendall((json.dumps(payload) + "\n").encode())
            short_id = msg_id[:8]
            print(f"[{self.cu_id}] → {payload.get('type')} (msg_id={short_id}...)")
        except Exception as e:
            self.ack_events.pop(msg_id, None)
            return "SEND_ERR"
        return "ACK" if ev.wait(timeout) else "TIMEOUT"

    def run(self):
        self.running = True
        while self.running:
            if not self.connect():
                time.sleep(5)
                continue

            t = threading.Thread(target=self._recv_loop, daemon=True)
            t.start()

            # Ping first.
            self._send({"msg_id": str(uuid.uuid4()), "cu_id": self.cu_id,
                        "type": "PING", "ts": _now()})
            time.sleep(0.3)

            try:
                while self.running and self.sock:
                    if self.batch:
                        for c in self.candidates:
                            self.counts[c] += random.randint(1, 8)
                        result = self._send({
                            "msg_id": str(uuid.uuid4()),
                            "cu_id": self.cu_id,
                            "type": "BATCH",
                            "candidates": [{"name": n, "count": v}
                                           for n, v in self.counts.items()],
                            "ts": _now(),
                        })
                        print(f"[{self.cu_id}] BATCH → {result}")
                        time.sleep(self.interval)
                    else:
                        for candidate in self.candidates:
                            if not (self.running and self.sock):
                                break
                            self.counts[candidate] += random.randint(0, 5)
                            msg_id = str(uuid.uuid4())

                            # Duplicate injection test.
                            if self.test_dup and self._last_msg_id:
                                print(f"[{self.cu_id}] [TEST-DUP] injecting dup msg_id")
                                r = self._send({
                                    "msg_id": self._last_msg_id,
                                    "cu_id": self.cu_id,
                                    "type": "COUNT_UPDATE",
                                    "candidate": candidate,
                                    "count": self.counts[candidate],
                                    "ts": _now(),
                                })
                                print(f"[{self.cu_id}] DUP result: {r} (expected DUP or ACK)")
                                self.test_dup = False

                            result = self._send({
                                "msg_id": msg_id,
                                "cu_id": self.cu_id,
                                "type": "COUNT_UPDATE",
                                "candidate": candidate,
                                "count": self.counts[candidate],
                                "ts": _now(),
                            })
                            self._last_msg_id = msg_id
                            print(f"[{self.cu_id}] {candidate}: {self.counts[candidate]} → {result}")
                            time.sleep(self.interval / len(self.candidates))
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


def _now():
    return int(time.time() * 1000)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--cu", required=True, help="CU ID: CU1 / CU2 / CU3 / CU4")
    p.add_argument("--server", default="127.0.0.1")
    p.add_argument("--port", type=int, default=65432)
    p.add_argument("--interval", type=float, default=3.0)
    p.add_argument("--batch", action="store_true")
    p.add_argument("--test-dup", action="store_true")
    p.add_argument("--fast", action="store_true", help="0.5s interval")
    p.add_argument("--candidates", nargs="+")
    args = p.parse_args()

    if args.fast:
        args.interval = 0.5

    sim = RaspberryPiSimulator(
        cu_id=args.cu,
        server_host=args.server,
        server_port=args.port,
        candidates=args.candidates or DEFAULT_CANDIDATES,
        interval=args.interval,
        batch=args.batch,
        test_dup=args.test_dup,
    )

    print(f"=== Simulator: {args.cu} → {args.server}:{args.port} ===")
    print(f"Candidates: {sim.candidates}")
    print("Press Ctrl+C to stop.\n")

    try:
        sim.run()
    except KeyboardInterrupt:
        sim.stop()
