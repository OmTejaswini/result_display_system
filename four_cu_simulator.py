#!/usr/bin/env python3
"""
four_cu_simulator.py
====================
Simulates FOUR independent CU (Control Unit) TCP servers for testing the
Flutter result-display app without real hardware.

HOW TO RUN:
    python four_cu_simulator.py

Each server listens on 127.0.0.1 with ports 65432-65435.
The Flutter app connects, sends "TEXT\n", and receives election data.

FLUTTER APP CONFIGURATION (app_config.dart):
  - Set cuHosts = ['127.0.0.1', '127.0.0.1', '127.0.0.1', '127.0.0.1']
  - AppConfig currently has a single cuPort (65432).  For this simulator you
    need per-CU ports (65432, 65433, 65434, 65435).
    *** REVIEWER NOTE: check whether AppConfig supports a per-CU port list
        (e.g. List<int> cuPorts) and update CuConnectionService accordingly. ***

WINDOWS NOTE:
    Windows only exposes 127.0.0.1 as a loopback address by default.
    Addresses 127.0.0.2-4 are NOT available without adding extra loopback
    adapters.  This simulator therefore uses 127.0.0.1 for all four CUs
    and differentiates them by port (65432-65435).

REAL HARDWARE:
    Replace CU_SERVERS entries with the actual IP addresses and port of your
    physical CUs (they will all typically share the same port).
"""

import socket
import threading
import time

# ── CONFIG ──────────────────────────────────────────────────────────────────
# (host, port, label)
# Windows-compatible: same IP, different ports.
# For Linux/Mac you could use 127.0.0.x with the same port instead.
CU_SERVERS = [
    ('127.0.0.1', 65432, 'CU-01'),
    ('127.0.0.1', 65433, 'CU-02'),
    ('127.0.0.1', 65434, 'CU-03'),
    ('127.0.0.1', 65435, 'CU-04'),
]

# Give each CU distinct vote tallies so the UI shows four different results.
CU_DATA = {
    'CU-01': {
        'serial':      'CU-01-SN12345',
        'poll_start':  '10:00:00',
        'poll_end':    '17:00:00',
        'candidates': [234, 178, 456, 89, 312],
    },
    'CU-02': {
        'serial':      'CU-02-SN67890',
        'poll_start':  '10:00:00',
        'poll_end':    '17:00:00',
        'candidates': [310, 205, 390, 142, 253],
    },
    'CU-03': {
        'serial':      'CU-03-SN24680',
        'poll_start':  '10:00:00',
        'poll_end':    '17:00:00',
        'candidates': [198, 274, 331, 117, 380],
    },
    'CU-04': {
        'serial':      'CU-04-SN13579',
        'poll_start':  '10:00:00',
        'poll_end':    '17:00:00',
        'candidates': [422, 95, 288, 364, 131],
    },
}
# ── END CONFIG ───────────────────────────────────────────────────────────────


def build_response(label: str) -> bytes:
    """Build the election-data response for a given CU label."""
    d = CU_DATA[label]
    votes = d['candidates']
    total = sum(votes)
    lines = [
        f"SLNUM,{d['serial']}",
        "POLLRESULT,RESULT",
        f"PST,{d['poll_start']}",
        f"PET,{d['poll_end']}",
        f"CANDIDATES,{len(votes)}",
    ]
    for i, v in enumerate(votes, start=1):
        lines.append(f"CAND-{i},VOTES-{v}")
    lines.append(f"TOTALPOLLED,VOTES-{total}")
    lines.append("END")
    return ("\n".join(lines) + "\n").encode()


def handle_client(conn: socket.socket, addr, label: str) -> None:
    """Handle one client connection: wait for TEXT trigger, send data, loop."""
    print(f"[{label}] Connected: {addr}")
    try:
        buf = b""
        while True:
            chunk = conn.recv(1024)
            if not chunk:
                print(f"[{label}] Client disconnected: {addr}")
                break
            buf += chunk
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                cmd = line.strip().decode(errors="replace")
                print(f"[{label}] Received: {cmd!r}")
                if cmd == "TEXT":
                    response = build_response(label)
                    conn.sendall(response)
                    print(f"[{label}] Sent election data ({len(response)} bytes)")
                else:
                    print(f"[{label}] Unknown command ignored: {cmd!r}")
    except (ConnectionResetError, BrokenPipeError, OSError) as e:
        print(f"[{label}] Connection error with {addr}: {e}")
    finally:
        conn.close()


def run_server(host: str, port: int, label: str) -> None:
    """Accept connections in a loop for one CU server."""
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as srv:
        srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            srv.bind((host, port))
        except OSError as e:
            print(f"[{label}] BIND FAILED on {host}:{port} — {e}")
            return
        srv.listen(5)
        print(f"[{label}] Listening on {host}:{port}")
        while True:
            try:
                conn, addr = srv.accept()
                t = threading.Thread(
                    target=handle_client, args=(conn, addr, label), daemon=True
                )
                t.start()
            except OSError:
                break


def main() -> None:
    print("=" * 60)
    print("  Four-CU Simulator")
    print("  Press Ctrl+C to stop all servers.")
    print("=" * 60)

    threads = []
    for host, port, label in CU_SERVERS:
        t = threading.Thread(target=run_server, args=(host, port, label), daemon=True)
        t.start()
        threads.append(t)

    # Give servers a moment to bind before printing the summary.
    time.sleep(0.3)
    print("\nAll servers started.  Waiting for Flutter app connections...\n")

    try:
        while True:
            time.sleep(1)
    except KeyboardInterrupt:
        print("\nShutting down simulator.")


if __name__ == "__main__":
    main()
