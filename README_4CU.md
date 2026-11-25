# Result Display System — 4-CU Architecture

## Overview

The result-display Flutter app connects to **four independent Control Units (CUs)** simultaneously via TCP.  Each CU is an election machine that holds the ballot data for one polling booth.  The app collects results from all four, aggregates the candidate totals, and displays a live consolidated tally.

```
Flutter App
 ├── CuConnectionService (CU-01) ──TCP──▶ CU-01 (host:port)
 ├── CuConnectionService (CU-02) ──TCP──▶ CU-02 (host:port)
 ├── CuConnectionService (CU-03) ──TCP──▶ CU-03 (host:port)
 └── CuConnectionService (CU-04) ──TCP──▶ CU-04 (host:port)
```

Each connection is independent: a CU that is offline or slow does not block the others.

---

## Quick Start — Running the Simulator

The simulator (`four_cu_simulator.py`) starts four lightweight TCP servers on your PC so you can develop and test the Flutter app without real hardware.

### Requirements
- Python 3.8 or later (no third-party packages needed)

### Run

```powershell
cd C:\Users\PDIC1\Documents\result_display_system\result_display_system
python four_cu_simulator.py
```

You should see:

```
============================================================
  Four-CU Simulator
  Press Ctrl+C to stop all servers.
============================================================
[CU-01] Listening on 127.0.0.1:65432
[CU-02] Listening on 127.0.0.1:65433
[CU-03] Listening on 127.0.0.1:65434
[CU-04] Listening on 127.0.0.1:65435

All servers started.  Waiting for Flutter app connections...
```

Each server accepts a `TEXT\n` command and responds with a full election-data block ending in `END\n`.

### Simulator port mapping (Windows)

> [!NOTE]
> Windows exposes only `127.0.0.1` as a loopback address.  Addresses `127.0.0.2–4` are **not** available without manual adapter configuration.  The simulator therefore uses **the same IP (`127.0.0.1`) with four different ports** (65432–65435).

| CU label | Host      | Port  |
|----------|-----------|-------|
| CU-01    | 127.0.0.1 | 65432 |
| CU-02    | 127.0.0.1 | 65433 |
| CU-03    | 127.0.0.1 | 65434 |
| CU-04    | 127.0.0.1 | 65435 |

---

## Configuration — Pointing at Real Hardware

All network parameters live in one file:

```
lib/app_config.dart
```

### For the simulator (Windows dev machine)

```dart
static const List<String> cuHosts = [
  '127.0.0.1',   // CU-01
  '127.0.0.1',   // CU-02
  '127.0.0.1',   // CU-03
  '127.0.0.1',   // CU-04
];
```

> [!IMPORTANT]
> The simulator uses **per-CU ports** (65432–65435).  `AppConfig` currently has a single `cuPort`.  To test all four CUs you need to extend `AppConfig` with a `List<int> cuPorts` field and update `CuConnectionService` to use `AppConfig.cuPorts[cuIndex]` instead of a single port.

### For real hardware (four physical CUs on a LAN)

```dart
static const List<String> cuHosts = [
  '192.168.1.101',  // CU-01 — replace with actual IP
  '192.168.1.102',  // CU-02
  '192.168.1.103',  // CU-03
  '192.168.1.104',  // CU-04
];

static const int cuPort = 65432;  // all physical CUs share the same port
```

Other tuneable constants:

| Constant | Default | Description |
|---|---|---|
| `cuConnectTimeoutSeconds` | `5` | Abort TCP connect after N seconds |
| `cuReconnectIntervalSeconds` | `30` | Retry interval when a CU drops |

---

## Constituency.dat — Format and Symbol Images

### File location

Place `Constituency.dat` in the same directory as the app executable, **or** set an absolute path in `app_config.dart`:

```dart
static const String constituencyDatPath = r'C:\path\to\Constituency.dat';
```

### File format (CSV, one candidate per line)

```
<CandidateIndex>,<Name>,<Party>,<SymbolImageFilename>
```

Example:

```
1,Alice Johnson,DemoParty,alice.png
2,Bob Smith,PeopleFirst,bob.png
3,Carol Lee,GreenAlliance,carol.png
4,David Wu,IndependentFront,david.png
5,Eva Patel,NationalUnion,eva.png
```

- Lines starting with `#` are treated as comments and ignored.
- `<CandidateIndex>` matches the `CAND-N` number received from the CU.

### Symbol images

Place all symbol images in the `symbol_images/` subfolder next to `Constituency.dat`, **or** configure a custom path:

```dart
static const String symbolImagesDir = r'C:\path\to\symbol_images';
```

Supported formats: PNG, JPEG, BMP.  Recommended size: 128 × 128 px.

---

## Database Notes

The app stores received results in an **SQLite** database managed by the `drift` package.

| Detail | Value |
|---|---|
| Database file | `result_display.db` (in the app's documents directory) |
| Schema version | **5** |
| Persistence | Results survive app restarts; the last received set per CU is shown on launch |

### Duplicate-message guard

Each inbound message carries a `messageId`.  If the same `messageId` arrives again (e.g. a re-transmission), the database insert is skipped — the operation is **idempotent**.

### Hard reset (clear all stored results)

To wipe the database and start fresh, delete the file:

```powershell
# Windows PowerShell
Remove-Item "$env:USERPROFILE\Documents\result_display.db" -Force
```

Then restart the app; it will recreate the schema automatically.

> [!CAUTION]
> Deleting the database is irreversible.  Export or screenshot any results you need before doing this.
