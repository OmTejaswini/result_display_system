import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Log Level
// ─────────────────────────────────────────────────────────────────────────────

enum LogLevel { info, success, warning, error, data }

// ─────────────────────────────────────────────────────────────────────────────
// Log Entry
// ─────────────────────────────────────────────────────────────────────────────

class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String message;
  final String? detail;

  LogEntry({
    required this.level,
    required this.message,
    this.detail,
  }) : timestamp = DateTime.now();

  String get levelTag {
    switch (level) {
      case LogLevel.info:
        return 'INFO';
      case LogLevel.success:
        return 'OK';
      case LogLevel.warning:
        return 'WARN';
      case LogLevel.error:
        return 'ERR';
      case LogLevel.data:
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
// Snapshot Model — mirrors what the master sends
// ─────────────────────────────────────────────────────────────────────────────

class DisplaySnapshot {
  /// cuCounts[cuId][candidateName] = vote count
  final Map<String, Map<String, int>> cuCounts;

  /// totals[candidateName] = total across all CUs
  final Map<String, int> totals;

  /// cuStatus[cuId] = connected?
  final Map<String, bool> cuStatus;

  /// Timestamp (ms epoch) from master
  final int timestamp;

  /// Ordered list of all candidate names
  final List<String> candidateNames;

  const DisplaySnapshot({
    required this.cuCounts,
    required this.totals,
    required this.cuStatus,
    required this.timestamp,
    required this.candidateNames,
  });

  factory DisplaySnapshot.empty() => const DisplaySnapshot(
        cuCounts: {},
        totals: {},
        cuStatus: {},
        timestamp: 0,
        candidateNames: [],
      );

  DateTime get receivedAt =>
      DateTime.fromMillisecondsSinceEpoch(timestamp);

  int get grandTotal => totals.values.fold(0, (a, b) => a + b);
}

// ─────────────────────────────────────────────────────────────────────────────
// Display Server Service
//
// Listens on a TCP port for incoming JSON snapshots pushed by the MASTER.
// Architecture (Display ← MASTER):
//   This display unit listens on displayListenPort waiting for the master.
//   The master connects, sends START_DISPLAY, then pushes JSON snapshots.
//
// Protocol (JSON, newline-delimited):
//   Master → Display (incoming):
//     START_DISPLAY\n                    ← trigger on connect
//     { "type": "SNAPSHOT", "cu_counts": {...}, "totals": {...},
//       "cu_status": {...}, "ts": 1700... }\n
//     { "type": "CU_STATUS", "cu_id": "CU1", "connected": true, "ts": ... }\n
// ─────────────────────────────────────────────────────────────────────────────

class DisplayServerService {
  final int port;
  final String bindAddress;
  final int maxLogEntries;

  ServerSocket? _server;
  Socket? _masterSocket;
  bool _running = false;

  String _lineBuffer = '';

  DisplaySnapshot _snapshot = DisplaySnapshot.empty();
  bool _masterConnected = false;

  final _snapshotController =
      StreamController<DisplaySnapshot>.broadcast();
  Stream<DisplaySnapshot> get snapshots => _snapshotController.stream;

  final _logController = StreamController<LogEntry>.broadcast();
  Stream<LogEntry> get logStream => _logController.stream;

  final List<LogEntry> logHistory = [];

  DisplaySnapshot get currentSnapshot => _snapshot;
  bool get masterConnected => _masterConnected;

  int _snapshotCount = 0;
  int _cuStatusUpdateCount = 0;

  DisplayServerService({
    required this.port,
    this.bindAddress = '0.0.0.0',
    this.maxLogEntries = 500,
  });

  // ── Start ───────────────────────────────────────────────────────────────────

  Future<void> start() async {
    if (_running) return;
    _running = true;

    _log(
      LogLevel.info,
      'Display server starting on $bindAddress:$port',
    );

    try {
      _server = await ServerSocket.bind(
        bindAddress == '0.0.0.0'
            ? InternetAddress.anyIPv4
            : InternetAddress(bindAddress),
        port,
        shared: false,
      );

      _log(
        LogLevel.success,
        'Listening on port $port — waiting for MASTER to connect',
        'Bind: $bindAddress:$port',
      );

      _server!.listen(
        _onClientConnect,
        onError: (e) {
          _log(LogLevel.error, 'Server socket error: $e');
        },
        cancelOnError: false,
      );
    } catch (e) {
      _log(LogLevel.error, 'Failed to bind server on port $port: $e',
          'Make sure port $port is not in use and firewall allows it.');
      rethrow;
    }
  }

  // ── Incoming client (master) connection ─────────────────────────────────────

  void _onClientConnect(Socket client) {
    final remoteAddr =
        '${client.remoteAddress.address}:${client.remotePort}';

    // If we already have a master connected, close the old one.
    if (_masterSocket != null) {
      _log(LogLevel.warning,
          'New master connected — replacing existing connection from $remoteAddr');
      try {
        _masterSocket!.destroy();
      } catch (_) {}
      _masterSocket = null;
    }

    _masterSocket = client;
    _masterConnected = true;
    _lineBuffer = '';

    _log(
      LogLevel.success,
      'MASTER connected from $remoteAddr',
      'Ready to receive data snapshots',
    );

    client.listen(
      (bytes) => _onBytes(bytes, remoteAddr),
      onError: (e) {
        _log(LogLevel.error, 'Master socket error: $e');
        _handleDisconnect(client, remoteAddr);
      },
      onDone: () {
        _log(LogLevel.warning, 'MASTER disconnected from $remoteAddr');
        _handleDisconnect(client, remoteAddr);
      },
      cancelOnError: false,
    );
  }

  // ── Raw bytes → line processing ──────────────────────────────────────────────

  void _onBytes(List<int> bytes, String remoteAddr) {
    _lineBuffer += String.fromCharCodes(bytes);
    final parts = _lineBuffer.split('\n');
    _lineBuffer = parts.removeLast(); // incomplete tail

    for (final raw in parts) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      _processLine(line, remoteAddr);
    }
  }

  // ── Line-level protocol handler ──────────────────────────────────────────────

  void _processLine(String line, String remoteAddr) {
    if (line == 'START_DISPLAY') {
      _log(
        LogLevel.info,
        'Received START_DISPLAY trigger from master',
        'Master at $remoteAddr is initiating display session',
      );
      return;
    }

    // All other lines should be JSON.
    try {
      final json = jsonDecode(line) as Map<String, dynamic>;
      final type = json['type'] as String?;

      switch (type) {
        case 'SNAPSHOT':
          _handleSnapshot(json);
          break;
        case 'CU_STATUS':
          _handleCuStatus(json);
          break;
        default:
          _log(LogLevel.warning,
              'Unknown message type: ${type ?? "null"}');
      }
    } catch (e) {
      _log(LogLevel.error, 'Failed to parse JSON message: $e',
          'Raw: ${line.length > 200 ? "${line.substring(0, 200)}..." : line}');
    }
  }

  // ── Snapshot handler ─────────────────────────────────────────────────────────

  void _handleSnapshot(Map<String, dynamic> json) {
    try {
      // Parse cu_counts: Map<String, Map<String, int>>
      final rawCuCounts =
          json['cu_counts'] as Map<String, dynamic>? ?? {};
      final cuCounts = <String, Map<String, int>>{};
      for (final cuEntry in rawCuCounts.entries) {
        final candMap =
            cuEntry.value as Map<String, dynamic>? ?? {};
        cuCounts[cuEntry.key] = candMap.map(
          (k, v) => MapEntry(k, (v as num).toInt()),
        );
      }

      // Parse totals: Map<String, int>
      final rawTotals =
          json['totals'] as Map<String, dynamic>? ?? {};
      final totals = rawTotals.map(
        (k, v) => MapEntry(k, (v as num).toInt()),
      );

      // Parse cu_status: Map<String, bool>
      final rawStatus =
          json['cu_status'] as Map<String, dynamic>? ?? {};
      final cuStatus = rawStatus.map(
        (k, v) => MapEntry(k, v as bool),
      );

      final ts = (json['ts'] as num?)?.toInt() ?? 0;

      // Build ordered candidate list from master or all known sources.
      final rawNames = json['candidate_names'] as List<dynamic>?;
      List<String> candidateNames;
      if (rawNames != null && rawNames.isNotEmpty) {
        candidateNames = rawNames.map((e) => e.toString()).toList();
      } else {
        final allCandidates = <String>{};
        allCandidates.addAll(totals.keys);
        for (final m in cuCounts.values) {
          allCandidates.addAll(m.keys);
        }
        candidateNames = allCandidates.toList()..sort();
      }

      _snapshot = DisplaySnapshot(
        cuCounts: cuCounts,
        totals: totals,
        cuStatus: cuStatus,
        timestamp: ts,
        candidateNames: candidateNames,
      );

      _snapshotCount++;

      final grandTotal = _snapshot.grandTotal;
      final connectedCUs = cuStatus.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList()
          .join(', ');

      _log(
        LogLevel.data,
        'SNAPSHOT #$_snapshotCount received — '
        '${candidateNames.length} candidates, '
        'Grand Total: $grandTotal votes',
        'Connected CUs: ${connectedCUs.isEmpty ? "none" : connectedCUs} | '
            'Timestamp: ${_snapshot.receivedAt.toLocal()}',
      );

      // Notify UI.
      if (!_snapshotController.isClosed) {
        _snapshotController.add(_snapshot);
      }
    } catch (e, st) {
      _log(LogLevel.error, 'Failed to process SNAPSHOT: $e');
      debugPrint('[DisplayServer] Snapshot parse error: $e\n$st');
    }
  }

  // ── CU status handler ────────────────────────────────────────────────────────

  void _handleCuStatus(Map<String, dynamic> json) {
    try {
      final cuId = json['cu_id'] as String?;
      final connected = json['connected'] as bool?;

      if (cuId == null || connected == null) {
        _log(LogLevel.warning, 'Malformed CU_STATUS message: $json');
        return;
      }

      _cuStatusUpdateCount++;

      // Update the snapshot's cu_status in-place.
      if (_snapshot.cuStatus.isNotEmpty ||
          _snapshot.cuCounts.isNotEmpty) {
        final newStatus = Map<String, bool>.from(_snapshot.cuStatus);
        newStatus[cuId] = connected;
        _snapshot = DisplaySnapshot(
          cuCounts: _snapshot.cuCounts,
          totals: _snapshot.totals,
          cuStatus: newStatus,
          timestamp: _snapshot.timestamp,
          candidateNames: _snapshot.candidateNames,
        );
      }

      _log(
        connected ? LogLevel.success : LogLevel.warning,
        'CU Status Update #$_cuStatusUpdateCount — '
        '$cuId is now ${connected ? "CONNECTED" : "DISCONNECTED"}',
      );

      if (!_snapshotController.isClosed) {
        _snapshotController.add(_snapshot);
      }
    } catch (e) {
      _log(LogLevel.error, 'Failed to process CU_STATUS: $e');
    }
  }

  // ── Disconnect handler ───────────────────────────────────────────────────────

  void _handleDisconnect(Socket client, String remoteAddr) {
    if (_masterSocket == client) {
      _masterSocket = null;
      _masterConnected = false;

      _log(
        LogLevel.warning,
        'Master connection lost from $remoteAddr',
        'Display will retain last known data until master reconnects.',
      );

      if (!_snapshotController.isClosed) {
        _snapshotController.add(_snapshot); // notify UI of status change
      }
    }
    try {
      client.destroy();
    } catch (_) {}
  }

  // ── Logging ──────────────────────────────────────────────────────────────────

  void _log(LogLevel level, String message, [String? detail]) {
    final entry = LogEntry(level: level, message: message, detail: detail);
    logHistory.add(entry);
    if (logHistory.length > maxLogEntries) {
      logHistory.removeAt(0);
    }
    if (!_logController.isClosed) {
      _logController.add(entry);
    }
    debugPrint('[DisplayServer] [${entry.levelTag}] $message');
    if (detail != null) debugPrint('  → $detail');
  }

  // ── Log externally (for UI events) ───────────────────────────────────────────

  void logExternal(LogLevel level, String message, [String? detail]) {
    _log(level, message, detail);
  }

  // ── Stop ─────────────────────────────────────────────────────────────────────

  Future<void> stop() async {
    _running = false;
    _masterConnected = false;

    debugPrint('[DisplayServer] [INFO] Display server stopped');

    try {
      _masterSocket?.destroy();
    } catch (_) {}
    _masterSocket = null;

    try {
      await _server?.close();
    } catch (_) {}
    _server = null;

    if (!_snapshotController.isClosed) {
      await _snapshotController.close();
    }
    if (!_logController.isClosed) {
      await _logController.close();
    }
  }
}
