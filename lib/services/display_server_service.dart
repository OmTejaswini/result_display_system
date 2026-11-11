import 'dart:async';
import 'package:flutter/foundation.dart';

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
// DisplayClientService
//
// NOTE (architecture change):
//   The outbound TCP-push-to-display model has been replaced with an
//   HTTP + WebSocket server (WebSocketDisplayServer) that browser-based
//   display clients connect to.
//
//   This class is now retained ONLY for its log stream, which the
//   CountingScreen subscribes to in order to show a live log panel.
//   All socket-based display push methods are no-ops.
// ─────────────────────────────────────────────────────────────────────────────

class DisplayClientService {
  // ── Log system ───────────────────────────────────────────────────────────────
  final List<DisplayLogEntry> logHistory = [];
  static const int _maxLogEntries = 500;

  final _logController = StreamController<DisplayLogEntry>.broadcast();
  Stream<DisplayLogEntry> get logStream => _logController.stream;

  // ── State stream (kept for API compatibility) ─────────────────────────────────
  final _stateController = StreamController<void>.broadcast();
  Stream<void> get stateStream => _stateController.stream;

  // Always 0 — displays are now browser WebSocket clients tracked by
  // WebSocketDisplayServer, not TCP sockets tracked here.
  int get connectedDisplayCount => 0;

  // -- Start (no-op — WebSocketDisplayServer handles the actual server) ----------

  Future<void> start() async {
    _log(
      DisplayLogLevel.info,
      '[DisplayClientService] Legacy TCP display client is inactive. '
      'Displays now connect via HTTP/WebSocket on the WebSocketDisplayServer.',
    );
  }

  // -- Push snapshot (no-op) ----------------------------------------------------

  void pushFullSnapshot({
    required Map<String, Map<String, int>> cuCounts,
    required Map<String, int> totals,
    required Map<String, bool> cuStatus,
    List<String>? candidateNames,
  }) {
    // No-op: snapshots are pushed by WebSocketDisplayServer.
  }

  // -- Update CU status (no-op) -------------------------------------------------

  void updateCuStatus(String cuId, bool connected) {
    // No-op: CU status is pushed by WebSocketDisplayServer.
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
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
    if (!_logController.isClosed) {
      await _logController.close();
    }
  }
}
