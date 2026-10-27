import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../app_config.dart';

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

  final _stateController = StreamController<void>.broadcast();
  Stream<void> get stateStream => _stateController.stream;

  int get connectedDisplayCount => _sockets.length;

  // -- Start: connect to all displays -------------------------------------------

  Future<void> start() async {
    if (_running) return;
    _running = true;

    if (AppConfig.displayIps.isEmpty) {
      // No display IPs configured — display service is inactive.
      // CU data processing continues unaffected.
      debugPrint('[DisplayClient] No display IPs configured — display service inactive');
      return;
    }

    for (int i = 0; i < AppConfig.displayIps.length; i++) {
      _connectToDisplay(i, AppConfig.displayIps[i]);
    }
  }

  // -- Outbound connection loop for one display ---------------------------------

  void _connectToDisplay(int idx, String ip) {
    if (!_running) return;

    debugPrint(
      '[DisplayClient] Connecting to display${idx + 1} @ $ip:${AppConfig.displayListenPort}...',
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
          debugPrint(
            '[DisplayClient] Connected to display${idx + 1} @ $ip:${AppConfig.displayListenPort}',
          );
          _sockets[idx] = socket;
          _stateController.add(null);

          // Send trigger + current snapshot immediately on connect.
          _sendTrigger(socket, idx);
          _sendSnapshot(socket);

          // Displays are receive-only; just handle disconnects.
          socket.listen(
            (_) {},
            onError: (e) {
              debugPrint('[DisplayClient] Display${idx + 1} error: $e');
              _handleDisconnect(idx, socket, ip);
            },
            onDone: () {
              debugPrint('[DisplayClient] Display${idx + 1} disconnected');
              _handleDisconnect(idx, socket, ip);
            },
            cancelOnError: false,
          );
        })
        .catchError((e) {
          debugPrint(
            '[DisplayClient] Failed to connect to display${idx + 1} @ $ip: $e',
          );
          _scheduleReconnect(idx, ip);
        });
  }

  // -- Send trigger message to a display ----------------------------------------

  void _sendTrigger(Socket socket, int idx) {
    try {
      socket.write('${AppConfig.displayTriggerMessage}\n');
      debugPrint(
        '[DisplayClient] Sent trigger "${AppConfig.displayTriggerMessage}" to display${idx + 1}',
      );
    } catch (e) {
      debugPrint(
        '[DisplayClient] Failed to send trigger to display${idx + 1}: $e',
      );
    }
  }

  // -- Disconnect handler -------------------------------------------------------

  void _handleDisconnect(int idx, Socket socket, String ip) {
    if (_sockets[idx] == socket) {
      _sockets.remove(idx);
      _stateController.add(null);
    }
    try {
      socket.destroy();
    } catch (_) {}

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

  void _sendSnapshot(Socket socket) {
    try {
      final payload = jsonEncode({
        'type': 'SNAPSHOT',
        'cu_counts': _cuCounts,
        'totals': _totals,
        'cu_status': _cuStatus,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
      socket.write(payload + '\n');
    } catch (e) {
      debugPrint('[DisplayClient] Failed to send snapshot: $e');
    }
  }

  // -- Full snapshot push (called after DB load, data update, or reset) ---------

  void pushFullSnapshot({
    required Map<String, Map<String, int>> cuCounts,
    required Map<String, int> totals,
    required Map<String, bool> cuStatus,
  }) {
    // Always update the cached snapshot, regardless of display connectivity.
    // This ensures new connections always get the latest data.
    _cuCounts = Map.from(cuCounts);
    _totals = Map.from(totals);
    _cuStatus = Map.from(cuStatus);

    if (_sockets.isEmpty) return; // No displays connected — skip send, data is safe in cache.

    final deadSockets = <int>[];
    for (final entry in _sockets.entries) {
      try {
        _sendSnapshot(entry.value);
      } catch (e) {
        debugPrint('[DisplayClient] Failed to push snapshot to display${entry.key + 1}: $e');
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
    await _stateController.close();
  }
}
