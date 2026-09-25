import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Event types emitted by CountingService
// ─────────────────────────────────────────────────────────────────────────────

enum CountDataType {
  /// SLNUM line received   →  key = serial number string, value = 0
  serialNumber,

  /// Candidate vote line   →  key = candidate name, value = vote count
  vote,

  /// END line received     →  key = '', value = 0
  end,
}

class CountDataEvent {
  final String ip;
  final CountDataType type;
  final String key;
  final int value;

  const CountDataEvent({
    required this.ip,
    required this.type,
    required this.key,
    this.value = 0,
  });

  @override
  String toString() => 'CountDataEvent($ip, $type, key=$key, value=$value)';
}

// ─────────────────────────────────────────────────────────────────────────────
// CountingService — TCP server, port 2001
// ─────────────────────────────────────────────────────────────────────────────

class CountingService {
  static const int _serverPort = 2001;
  static const String _bindAddress = '0.0.0.0';

  ServerSocket? _serverSocket;
  bool _isRunning = false;

  // Active sockets keyed by remote IP
  final Map<String, Socket> _connectedSockets = {};
  // Per-IP line buffers (text protocol, newline-delimited)
  final Map<String, StringBuffer> _lineBuffers = {};

  // Latest aggregated results: ip → { candidateName → votes }
  final Map<String, Map<String, int>> _latestResults = {};

  // ── Stream controllers ────────────────────────────────────────────────────

  /// Fires whenever a unit connects or disconnects.
  /// Emits the current full list of connected IPs.
  final StreamController<List<String>> _connectionController =
      StreamController<List<String>>.broadcast();
  Stream<List<String>> get connectionStream => _connectionController.stream;

  /// Fine-grained data events (SLNUM / vote / END) from any control unit.
  final StreamController<CountDataEvent> _dataController =
      StreamController<CountDataEvent>.broadcast();
  Stream<CountDataEvent> get dataStream => _dataController.stream;

  /// Convenience: full results snapshot, emitted after each vote update.
  final StreamController<Map<String, Map<String, int>>> _resultsController =
      StreamController<Map<String, Map<String, int>>>.broadcast();
  Stream<Map<String, Map<String, int>>> get controlUnitResultsStream =>
      _resultsController.stream;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Bind port [_serverPort] and begin accepting control-unit connections.
  Future<void> startServer() async {
    if (_isRunning) return;
    try {
      _serverSocket = await ServerSocket.bind(
        InternetAddress(_bindAddress),
        _serverPort,
        shared: false,
      );
      _isRunning = true;

      if (kDebugMode) {
        print('[CountingService] Listening on $_bindAddress:$_serverPort');
      }

      _serverSocket!.listen(
        _onUnitConnected,
        onError: (e) {
          if (kDebugMode) print('[CountingService] ServerSocket error: $e');
        },
        onDone: () {
          if (kDebugMode) print('[CountingService] ServerSocket closed');
          _isRunning = false;
        },
        cancelOnError: false,
      );
    } catch (e) {
      if (kDebugMode) {
        print('[CountingService] Failed to bind on port $_serverPort: $e');
      }
      rethrow;
    }
  }

  Future<void> stopServer() async {
    _isRunning = false;
    await _serverSocket?.close();
    _serverSocket = null;
    _disconnectAll();
    _connectionController.close();
    _dataController.close();
    _resultsController.close();
  }

  void dispose() => stopServer();

  /// Reset in-memory state (latest results and line buffers) without stopping
  /// the server or closing streams. Called after a Hard Reset so the server
  /// keeps listening for the next CU connection.
  void resetInMemoryState() {
    _latestResults.clear();
    for (final socket in _connectedSockets.values) {
      socket.destroy();
    }
    _connectedSockets.clear();
    _lineBuffers.clear();
    // Notify listeners that no units are connected.
    _connectionController.add([]);
  }

  // ── Public query API ──────────────────────────────────────────────────────

  bool isConnected(String ip) => _connectedSockets.containsKey(ip);

  List<String> getConnectedUnits() =>
      List.unmodifiable(_connectedSockets.keys);

  Map<String, Map<String, int>> getCurrentResults() =>
      Map.unmodifiable(_latestResults);

  Map<String, int>? getControlUnitResult(String ip) => _latestResults[ip];

  // ── Internal — connection handling ────────────────────────────────────────

  void _onUnitConnected(Socket socket) {
    final ip = socket.remoteAddress.address;

    if (kDebugMode) {
      print('[CountingService] Control unit connected: $ip:${socket.remotePort}');
    }

    // Replace stale socket for same IP
    _connectedSockets[ip]?.destroy();
    _connectedSockets[ip] = socket;
    _lineBuffers[ip] = StringBuffer();

    _connectionController.add(getConnectedUnits().toList());

    socket.listen(
      (data) => _handleRawData(ip, data),
      onError: (e) {
        if (kDebugMode) print('[CountingService] Socket error [$ip]: $e');
        _cleanupUnit(ip);
      },
      onDone: () {
        if (kDebugMode) print('[CountingService] Unit disconnected: $ip');
        _cleanupUnit(ip);
      },
      cancelOnError: false,
    );
  }

  // ── Internal — line-based protocol parser ─────────────────────────────────

  void _handleRawData(String ip, List<int> data) {
    _lineBuffers[ip]?.write(utf8.decode(data));

    final buffer = _lineBuffers[ip]!.toString();
    final lines = buffer.split('\n');

    // Keep the last (possibly incomplete) fragment in the buffer
    _lineBuffers[ip] = StringBuffer(lines.last);

    for (int i = 0; i < lines.length - 1; i++) {
      final line = lines[i].trim();
      if (line.isNotEmpty) _parseLine(ip, line);
    }
  }

  void _parseLine(String ip, String line) {
    if (kDebugMode) print('[CountingService] [$ip] $line');

    // ── SLNUM   CU100001 ─────────────────────────────────────────────────
    if (line.startsWith('SLNUM')) {
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        _dataController.add(CountDataEvent(
          ip: ip,
          type: CountDataType.serialNumber,
          key: parts[1],
        ));
      }
      return;
    }

    // ── END ──────────────────────────────────────────────────────────────
    if (line == 'END') {
      _dataController.add(CountDataEvent(ip: ip, type: CountDataType.end, key: ''));

      // The control unit closes the connection after END; clean up proactively
      // but leave the server running for the next connection.
      _connectedSockets[ip]?.destroy();
      _cleanupUnit(ip);
      return;
    }

    // ── CAND1   126 ──────────────────────────────────────────────────────
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final candidateName = parts[0];
      final votes = int.tryParse(parts[1]);
      if (votes != null) {
        // Update aggregated results
        _latestResults[ip] ??= {};
        _latestResults[ip]![candidateName] = votes;

        _dataController.add(CountDataEvent(
          ip: ip,
          type: CountDataType.vote,
          key: candidateName,
          value: votes,
        ));

        _resultsController.add(Map.from(_latestResults));
      }
    }
  }

  // ── Internal — cleanup ────────────────────────────────────────────────────

  void _cleanupUnit(String ip) {
    _connectedSockets.remove(ip);
    _lineBuffers.remove(ip);
    _connectionController.add(getConnectedUnits().toList());
  }

  void _disconnectAll() {
    for (final socket in _connectedSockets.values) {
      socket.destroy();
    }
    _connectedSockets.clear();
    _lineBuffers.clear();
    _latestResults.clear();
  }
}
