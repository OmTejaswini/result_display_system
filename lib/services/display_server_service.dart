import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Log Level & Entry
// ─────────────────────────────────────────────────────────────────────────────

enum DisplayLogLevel { info, success, warning, error, data }

class DisplayLogEntry {
  final DateTime timestamp;
  final DisplayLogLevel level;
  final String message;
  final String? detail;

  DisplayLogEntry({required this.level, required this.message, this.detail})
    : timestamp = DateTime.now();

  String get levelTag {
    switch (level) {
      case DisplayLogLevel.info:
        return 'INFO';
      case DisplayLogLevel.success:
        return 'OK';
      case DisplayLogLevel.warning:
        return 'WARN';
      case DisplayLogLevel.error:
        return 'ERR';
      case DisplayLogLevel.data:
        return 'DATA';
    }
  }

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Display Client Service
//
// Architecture (MASTER → Display):
//   The MASTER is the initiator. Each display unit listens forever on
//   AppConfig.displayListenPort. On start(), the master connects to every
//   display IP defined in AppConfig.displayIps, retrying indefinitely.
//
//   On connect, the master immediately sends AppConfig.displayTriggerMessage
//   ('START_DISPLAY') and then the current data snapshot so the display
//   can start showing data right away.
//
//   Whenever data changes, the master pushes a full snapshot to all connected
//   displays.
//
// IMPORTANT — Display isolation guarantee:
//   - All CU data processing and DB persistence happens completely independently
//     of this service. If AppConfig.displayIps is empty, or if all displays
//     disconnect, this service does nothing and CU data is never lost.
//   - Displays always receive a full snapshot on (re-)connect, so they catch
//     up to the latest state automatically after any outage.
//
// Protocol (JSON, newline-delimited):
//   Master → Display (outgoing):
//   START_DISPLAY\n                          ← trigger on connect
//   { "type": "SNAPSHOT", "cu_counts": {...}, "totals": {...},
//     "cu_status": {...}, "ts": 1700... }
//   { "type": "CU_STATUS", "cu_id": "CU1", "connected": true, "ts": ... }
// ─────────────────────────────────────────────────────────────────────────────

class DisplayClientService {
  bool _running = false;

  // Active outbound sockets keyed by display index (0 = display1, 1 = display2).
  final Map<int, Socket> _sockets = {};

  // Reconnect timers keyed by display index.
  final Map<int, Timer> _reconnectTimers = {};

  // Current data snapshot (cached so new connections receive it immediately).
  Map<String, Map<String, int>> _cuCounts = {};
  Map<String, int> _totals = {};
  Map<String, bool> _cuStatus = {};
  List<String> _candidateNames = [];

  // Push counters per display.
  final Map<int, int> _pushCount = {};

  // ── Log system ───────────────────────────────────────────────────────────────
  final List<DisplayLogEntry> logHistory = [];
  static const int _maxLogEntries = 500;

  final _logController = StreamController<DisplayLogEntry>.broadcast();
  Stream<DisplayLogEntry> get logStream => _logController.stream;

  // ── State stream ─────────────────────────────────────────────────────────────
  final _stateController = StreamController<void>.broadcast();
  Stream<void> get stateStream => _stateController.stream;

  int get connectedDisplayCount => _sockets.length;

  // -- Start: connect to all displays -------------------------------------------

  Future<void> start() async {
    if (_running) return;
    _running = true;

    if (AppConfig.displayIps.isEmpty) {
      _log(
        DisplayLogLevel.warning,
        '[Master→Displays] No display IPs configured — display service inactive',
      );
      return;
    }

    _log(
      DisplayLogLevel.info,
      '[Master→Displays] Starting outbound connections to ${AppConfig.displayIps.length} display(s)',
      'IPs: ${AppConfig.displayIps.join(", ")} | Port: ${AppConfig.displayListenPort}',
    );

    for (int i = 0; i < AppConfig.displayIps.length; i++) {
      _pushCount[i] = 0;
      _connectToDisplay(i, AppConfig.displayIps[i]);
    }
  }

  // -- Outbound connection loop for one display ---------------------------------

  void _connectToDisplay(int idx, String ip) {
    if (!_running) return;

    final displayNum = idx + 1;
    final assignedCus = idx == 0
        ? AppConfig.display1CUs
        : AppConfig.display2CUs;

    _log(
      DisplayLogLevel.info,
      '[STAGE 6: DISPLAY-CONNECT] Connecting outbound to Display $displayNum @ $ip:${AppConfig.displayListenPort}...',
      'Assigned CUs for this screen: ${assignedCus.join(" & ")}',
    );

    Socket.connect(
          ip,
          AppConfig.displayListenPort,
          timeout: const Duration(seconds: 5),
        )
        .then((socket) {
          if (!_running) {
            socket.destroy();
            return;
          }
          _log(
            DisplayLogLevel.success,
            '[STAGE 6: DISPLAY-CONNECT] ✓ Connected to Display $displayNum @ $ip:${AppConfig.displayListenPort}',
            'Display session initiated. Sending START_DISPLAY trigger + current snapshot.',
          );
          _sockets[idx] = socket;
          _stateController.add(null);

          // Send trigger + current snapshot immediately on connect.
          _sendTrigger(socket, idx);
          _sendSnapshot(socket, idx);

          // Displays are receive-only; just handle disconnects.
          socket.listen(
            (_) {},
            onError: (e) {
              _log(
                DisplayLogLevel.error,
                '[STAGE 6: DISPLAY-SOCKET] Display $displayNum socket error ($ip): $e',
              );
              _handleDisconnect(idx, socket, ip);
            },
            onDone: () {
              _log(
                DisplayLogLevel.warning,
                '[STAGE 6: DISPLAY-SOCKET] Display $displayNum disconnected from $ip',
              );
              _handleDisconnect(idx, socket, ip);
            },
            cancelOnError: false,
          );
        })
        .catchError((e) {
          _log(
            DisplayLogLevel.warning,
            '[STAGE 6: DISPLAY-CONNECT] ⚠ Cannot connect to Display $displayNum @ $ip:${AppConfig.displayListenPort}',
            'Waiting for Display $displayNum to become available. Will retry in ${AppConfig.reconnectDelayMs}ms...',
          );
          _scheduleReconnect(idx, ip);
        });
  }

  // -- Send trigger message to a display ----------------------------------------

  void _sendTrigger(Socket socket, int idx) {
    final displayNum = idx + 1;
    try {
      socket.write('${AppConfig.displayTriggerMessage}\n');
      _log(
        DisplayLogLevel.info,
        '[STAGE 6: DISPLAY-TRIGGER] → Sent trigger "${AppConfig.displayTriggerMessage}" to Display $displayNum',
      );
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 6: DISPLAY-TRIGGER] ✗ Failed to send trigger to Display $displayNum: $e',
      );
    }
  }

  // -- Disconnect handler -------------------------------------------------------

  void _handleDisconnect(int idx, Socket socket, String ip) {
    final displayNum = idx + 1;
    if (_sockets[idx] == socket) {
      _sockets.remove(idx);
      _stateController.add(null);
    }
    try {
      socket.destroy();
    } catch (_) {}

    _log(
      DisplayLogLevel.warning,
      '[STAGE 6: DISPLAY-DISCONNECT] Display $displayNum disconnected ($ip). Retrying in ${AppConfig.reconnectDelayMs}ms...',
    );

    // Schedule reconnect — CU data continues flowing regardless.
    _scheduleReconnect(idx, ip);
  }

  // -- Reconnect scheduling -----------------------------------------------------

  void _scheduleReconnect(int idx, String ip) {
    if (!_running) return;
    _reconnectTimers[idx]?.cancel();
    _reconnectTimers[idx] = Timer(
      Duration(milliseconds: AppConfig.reconnectDelayMs),
      () {
        _reconnectTimers.remove(idx);
        _connectToDisplay(idx, ip);
      },
    );
  }

  // -- Push snapshot to one display ---------------------------------------------

  void _sendSnapshot(Socket socket, int idx) {
    final displayNum = idx + 1;
    final displayIp = AppConfig.displayIps.length > idx
        ? AppConfig.displayIps[idx]
        : 'unknown';
    try {
      final payload = jsonEncode({
        'type': 'SNAPSHOT',
        'cu_counts': _cuCounts,
        'totals': _totals,
        'cu_status': _cuStatus,
        'candidate_names': _candidateNames,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
      final bytes = utf8.encode(payload + '\n');
      socket.add(bytes);
      socket.flush();

      _pushCount[idx] = (_pushCount[idx] ?? 0) + 1;

      final grandTotal = _totals.values.fold<int>(0, (a, b) => a + b);
      final candidateCount = _candidateNames.length;
      final assignedCus = idx == 0
          ? AppConfig.display1CUs
          : AppConfig.display2CUs;

      _log(
        DisplayLogLevel.data,
        '[STAGE 6: DISPLAY-PUSH] → Display $displayNum ($displayIp) SNAPSHOT #${_pushCount[idx]} sent successfully '
            '($candidateCount cands, Grand Total: $grandTotal, Assigned: ${assignedCus.join("+")})',
        'Payload size: ${bytes.length} bytes | Network socket flushed to Display $displayNum',
      );
    } catch (e) {
      _log(
        DisplayLogLevel.error,
        '[STAGE 6: DISPLAY-PUSH] ✗ Failed to send snapshot to Display $displayNum ($displayIp): $e',
      );
    }
  }

  // -- Full snapshot push (called after DB load, data update, or reset) ---------

  void pushFullSnapshot({
    required Map<String, Map<String, int>> cuCounts,
    required Map<String, int> totals,
    required Map<String, bool> cuStatus,
    List<String>? candidateNames,
  }) {
    // Always update the cached snapshot, regardless of display connectivity.
    // This ensures new connections always get the latest data.
    _cuCounts = Map.from(cuCounts);
    _totals = Map.from(totals);
    _cuStatus = Map.from(cuStatus);
    if (candidateNames != null && candidateNames.isNotEmpty) {
      _candidateNames = List.from(candidateNames);
    } else if (_candidateNames.isEmpty) {
      final all = <String>{...totals.keys};
      for (final m in cuCounts.values) {
        all.addAll(m.keys);
      }
      _candidateNames = all.toList();
    }

    if (_sockets.isEmpty) {
      _log(
        DisplayLogLevel.warning,
        '[STAGE 6: DISPLAY-DISPATCH] Master updated with ${_candidateNames.length} candidates, '
            'but 0 external displays are connected.',
        'Snapshot cached in memory. Will immediately push upon display connection.',
      );
      return;
    }

    _log(
      DisplayLogLevel.info,
      '[STAGE 6: DISPLAY-DISPATCH] Dispatching snapshot update to ${_sockets.length}/2 connected display(s)...',
    );

    final deadSockets = <int>[];
    for (final entry in _sockets.entries) {
      try {
        _sendSnapshot(entry.value, entry.key);
      } catch (e) {
        _log(
          DisplayLogLevel.error,
          '[STAGE 6: DISPLAY-PUSH] Push to Display ${entry.key + 1} failed — marking for reconnect: $e',
        );
        deadSockets.add(entry.key);
      }
    }
    // Clean up any sockets that errored during the push.
    for (final k in deadSockets) {
      _sockets.remove(k);
    }
  }

  // -- Update CU status to all displays -----------------------------------------

  void updateCuStatus(String cuId, bool connected) {
    _cuStatus[cuId] = connected;

    if (_sockets.isEmpty) return;

    final payload = jsonEncode({
      'type': 'CU_STATUS',
      'cu_id': cuId,
      'connected': connected,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });

    _log(
      connected ? DisplayLogLevel.success : DisplayLogLevel.warning,
      '[STAGE 6: CU-STATUS] → Broadcasted CU_STATUS: $cuId is now ${connected ? "CONNECTED" : "OFFLINE"} to all displays',
    );

    final deadSockets = <int>[];
    for (final entry in _sockets.entries) {
      try {
        entry.value.write(payload + '\n');
      } catch (e) {
        deadSockets.add(entry.key);
      }
    }
    for (final k in deadSockets) {
      _sockets.remove(k);
    }
  }

  void log(DisplayLogLevel level, String message, [String? detail]) {
    _log(level, message, detail);
  }

  // ── Logging ──────────────────────────────────────────────────────────────────

  void _log(DisplayLogLevel level, String message, [String? detail]) {
    final entry = DisplayLogEntry(
      level: level,
      message: message,
      detail: detail,
    );
    logHistory.add(entry);
    if (logHistory.length > _maxLogEntries) {
      logHistory.removeAt(0);
    }
    if (!_logController.isClosed) {
      _logController.add(entry);
    }
    debugPrint('[DisplayClient] [${entry.levelTag}] $message');
    if (detail != null) debugPrint('  → $detail');
  }

  // -- Shutdown -----------------------------------------------------------------

  Future<void> stop() async {
    _running = false;
    for (final t in _reconnectTimers.values) {
      t.cancel();
    }
    _reconnectTimers.clear();
    for (final s in _sockets.values) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _sockets.clear();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
    if (!_logController.isClosed) {
      await _logController.close();
    }
  }
}
