// lib/services/cu_connection_service.dart
// Independent TCP connection and protocol parser for ONE Control Unit.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

// ─── Event types ─────────────────────────────────────────────────────────────

enum CuEventType {
  connected,
  disconnected,
  preData,   // metadata lines: POLLRESULT, PST, PET, SLNUM, CANDIDATES, TOTALPOLLED
  candidate, // a CAND-XX result line
  end,       // END marker
}

class CuEvent {
  final String cuId;        // 'CU-01' … 'CU-04'
  final String cuIp;
  final CuEventType type;
  final String raw;         // the raw text line (empty for connected/disconnected)
  final String? candKey;    // e.g. 'CAND-5'  (candidate events only)
  final int? candVotes;     // vote count     (candidate events only)
  final String? slnum;      // serial number  (preData events where line starts SLNUM)
  final int? totalPolled;   // (preData events where line starts TOTALPOLLED)
  final int? candidateCount;// (preData events where line starts CANDIDATES)
  final String? messageId;  // unique id for duplicate detection

  const CuEvent({
    required this.cuId,
    required this.cuIp,
    required this.type,
    this.raw = '',
    this.candKey,
    this.candVotes,
    this.slnum,
    this.totalPolled,
    this.candidateCount,
    this.messageId,
  });
}

// ─── Service ─────────────────────────────────────────────────────────────────

class CuConnectionService {
  final String cuId;   // 'CU-01' … 'CU-04'
  final String cuIp;
  final int cuPort;
  final Duration connectTimeout;
  final Duration reconnectInterval;

  static const int _maxReceiveBufferBytes = 1024 * 1024;

  // A CU that loses power never closes its socket. The Pi sends an empty line
  // every 2s as a heartbeat; once we have seen one, this much silence means
  // the CU is gone. CUs that never send a heartbeat are not affected.
  static const Duration _heartbeatTimeout = Duration(seconds: 8);
  bool _heartbeatSeen = false;
  bool _announced = false; // 'connected' event emitted for the current socket
  DateTime _lastRxAt = DateTime.now();

  Socket? _socket;
  StreamSubscription<Uint8List>? _socketSub;
  Timer? _reconnectTimer;
  List<int> _receiveBytes = <int>[];
  int _scanFrom = 0; // bytes before this index are already known to hold no newline
  bool _disposed = false;
  bool _isRunning = false;
  bool _connected = false;
  bool _isConnecting = false;
  int _connectEpoch = 0;
  int _consecutiveFailures = 0;
  DateTime? _nextRetryAt;

  final StreamController<CuEvent> _controller =
      StreamController<CuEvent>.broadcast();

  Stream<CuEvent> get events => _controller.stream;
  bool get isConnected => _connected;

  CuConnectionService({
    required this.cuId,
    required this.cuIp,
    required this.cuPort,
    this.connectTimeout = const Duration(seconds: 5),
    this.reconnectInterval = const Duration(seconds: 30),
  });

  // ── Public API ──────────────────────────────────────────────────────────────

  void start() {
    if (_disposed || _isRunning) return;
    if (cuIp.trim().isEmpty || cuPort <= 0 || cuPort > 65535) {
      debugPrint('[$cuId] Invalid endpoint "$cuIp:$cuPort" - skipping connect.');
      return;
    }
    _isRunning = true;
    _startReconnectionTimer();
    unawaited(_connect());
  }

  /// Tears down any existing socket and immediately reconnects + sends TEXT\n.
  Future<void> reload() async {
    if (_disposed) return;
    if (cuIp.trim().isEmpty || cuPort <= 0 || cuPort > 65535) {
      debugPrint('[$cuId] Invalid endpoint "$cuIp:$cuPort" - skipping reload.');
      return;
    }
    debugPrint('[$cuId] RELOAD — restarting CU connection');
    _isRunning = true;
    _isConnecting = false;
    _connectEpoch++;
    _consecutiveFailures = 0;
    _nextRetryAt = null;
    _teardownSocket(emitDisconnect: _connected);
    _startReconnectionTimer();
    await _connect();
  }

  /// Sends a TEXT trigger if currently connected.
  Future<bool> sendTextTrigger() async {
    final socket = _socket;
    if (_disposed || !_connected || socket == null) return false;
    try {
      socket.write('TEXT\n');
      await socket.flush();
      debugPrint('[$cuId] TEXT trigger sent.');
      return true;
    } catch (e) {
      debugPrint('[$cuId] TEXT trigger failed: $e');
      _onDisconnect(socket);
      return false;
    }
  }

  Future<void> stop() async {
    _isRunning = false;
    _isConnecting = false;
    _connectEpoch++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _consecutiveFailures = 0;
    _nextRetryAt = null;
    _teardownSocket(emitDisconnect: _connected);
  }

  Future<void> dispose() async {
    _disposed = true;
    _isRunning = false;
    _isConnecting = false;
    _connectEpoch++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _consecutiveFailures = 0;
    _nextRetryAt = null;
    _connected = false;
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _receiveBytes = <int>[];
    await _controller.close();
  }

  // ── Connection ──────────────────────────────────────────────────────────────

  Future<void> _connect() async {
    if (_disposed || !_isRunning || _connected || _isConnecting) return;
    _isConnecting = true;
    final startEpoch = _connectEpoch;
    debugPrint('[$cuId] Connecting to $cuIp:$cuPort …');
    try {
      final socket = await Socket.connect(
        cuIp,
        cuPort,
        timeout: connectTimeout,
      );
      unawaited(socket.done.catchError((Object _) {}));
      if (_disposed || !_isRunning || _connectEpoch != startEpoch) {
        try {
          socket.destroy();
        } catch (_) {}
        return;
      }

      _socket = socket;
      _connected = true;
      _announced = false;
      _lastRxAt = DateTime.now();
      _consecutiveFailures = 0;
      _nextRetryAt = null;
      _receiveBytes.clear();
      _scanFrom = 0;

      try {
        socket.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}

      // Attach listener before writing TEXT so early data or immediate close
      // cannot be missed.
      _socketSub = socket.listen(
        _onData,
        onError: (e) {
          debugPrint('[$cuId] Socket error: $e');
          _onDisconnect(socket);
        },
        onDone: () {
          debugPrint('[$cuId] Socket closed.');
          _onDisconnect(socket);
        },
        cancelOnError: false,
      );

      // A CU known to send heartbeats is shown as connected only once it
      // actually sends something.
      if (!_heartbeatSeen) _announceConnected();

      // Send TEXT trigger so the CU starts sending data.
      try {
        socket.write('TEXT\n');
        unawaited(
          socket.flush().catchError((Object e) {
            debugPrint('[$cuId] TEXT flush error: $e');
            _onDisconnect(socket);
          }),
        );
        debugPrint('[$cuId] TEXT trigger sent.');
      } catch (e) {
        debugPrint('[$cuId] TEXT trigger failed: $e');
        _onDisconnect(socket);
      }
    } catch (e) {
      debugPrint('[$cuId] Connection failed: $e');
      if (_connectEpoch == startEpoch) {
        _scheduleBackoffAfterFailure();
      }
    } finally {
      if (_connectEpoch == startEpoch) {
        _isConnecting = false;
      }
    }
  }

  void _announceConnected() {
    _announced = true;
    _emit(CuEvent(cuId: cuId, cuIp: cuIp, type: CuEventType.connected));
  }

  void _teardownSocket({required bool emitDisconnect}) {
    _announced = false;
    final oldSub = _socketSub;
    _socketSub = null;
    unawaited(oldSub?.cancel());
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _connected = false;
    _receiveBytes.clear();
      _scanFrom = 0;
    if (emitDisconnect && !_disposed) {
      _emit(CuEvent(cuId: cuId, cuIp: cuIp, type: CuEventType.disconnected));
    }
  }

  void _onDisconnect([Socket? sourceSocket]) {
    if (_disposed) return;
    if (sourceSocket != null && _socket != null && !identical(_socket, sourceSocket)) {
      return;
    }
    final hadConnected = _connected;
    final wasAnnounced = _announced;
    _teardownSocket(emitDisconnect: hadConnected);

    if (!_isRunning) return;

    if (hadConnected && wasAnnounced) {
      // Just like CameraService._cleanupCamera, clear retry backoff on
      // disconnect so the periodic timer retries on the next tick.
      _consecutiveFailures = 0;
      _nextRetryAt = null;
      debugPrint('[$cuId] Disconnected — will auto-reconnect.');
    } else {
      _scheduleBackoffAfterFailure();
    }
  }

  void _scheduleBackoffAfterFailure() {
    if (_disposed || !_isRunning) return;
    _consecutiveFailures++;
    final maxSec = reconnectInterval.inSeconds.clamp(2, 10);
    final expSec = (1 << _consecutiveFailures.clamp(1, 5)).clamp(2, maxSec);
    _nextRetryAt = DateTime.now().add(Duration(seconds: expSec));
    debugPrint('[$cuId] Next reconnect attempt in ${expSec}s.');
  }

  void _startReconnectionTimer() {
    _reconnectTimer?.cancel();
    final tickSeconds = reconnectInterval.inSeconds.clamp(1, 2);
    _reconnectTimer = Timer.periodic(Duration(seconds: tickSeconds), (_) {
      if (_connected &&
          _heartbeatSeen &&
          DateTime.now().difference(_lastRxAt) > _heartbeatTimeout) {
        debugPrint('[$cuId] No heartbeat for ${_heartbeatTimeout.inSeconds}s — CU is gone.');
        _onDisconnect(_socket);
        return;
      }
      if (_disposed || !_isRunning || _connected || _isConnecting) return;
      final nextAt = _nextRetryAt;
      if (nextAt != null && DateTime.now().isBefore(nextAt)) return;
      debugPrint('[$cuId] Reconnect timer: retrying connection');
      unawaited(_connect());
    });
  }

  // ── Data handling ───────────────────────────────────────────────────────────

  void _onData(Uint8List bytes) {
    if (bytes.isEmpty) return;
    _lastRxAt = DateTime.now();
    if (!_announced) _announceConnected();
    if (_receiveBytes.length + bytes.length > _maxReceiveBufferBytes) {
      debugPrint('[$cuId] Receive buffer overflow - resetting');
      _receiveBytes = <int>[];
      _scanFrom = 0;
      if (bytes.length > _maxReceiveBufferBytes) return;
    }
    _receiveBytes.addAll(bytes);

    int start = 0;
    for (int i = _scanFrom; i < _receiveBytes.length; i++) {
      if (_receiveBytes[i] == 0x0A) {
        final lineBytes = _receiveBytes.sublist(start, i);
        start = i + 1;
        final line = utf8.decode(lineBytes, allowMalformed: true).trim();
        if (line.isNotEmpty) {
          _parseLine(line);
        } else {
          _heartbeatSeen = true;
        }
      }
    }

    if (start > 0) {
      if (start >= _receiveBytes.length) {
        _receiveBytes = <int>[];
      } else {
        _receiveBytes.removeRange(0, start);
      }
    }
    _scanFrom = _receiveBytes.length;
  }

  void _parseLine(String line) {
    debugPrint('[$cuId] RX: $line');
    final upper = line.toUpperCase();

    // END marker
    if (upper.startsWith('END')) {
      _emit(CuEvent(cuId: cuId, cuIp: cuIp, type: CuEventType.end, raw: line));
      return;
    }

    final parts = line.split(',');
    final type0 = parts.isNotEmpty ? parts[0].trim().toUpperCase() : '';

    // SLNUM
    if (type0 == 'SLNUM') {
      final slnum = parts.length > 1 ? parts[1].trim() : '';
      _emit(CuEvent(
        cuId: cuId, cuIp: cuIp,
        type: CuEventType.preData,
        raw: line, slnum: slnum,
      ));
      return;
    }

    // CANDIDATES count
    if (type0 == 'CANDIDATES') {
      final count = parts.length > 1 ? int.tryParse(parts[1].trim()) : null;
      _emit(CuEvent(
        cuId: cuId, cuIp: cuIp,
        type: CuEventType.preData,
        raw: line, candidateCount: count,
      ));
      return;
    }

    // TOTALPOLLED
    if (type0 == 'TOTALPOLLED') {
      final rawV = parts.length > 1 ? parts[1].trim() : '';
      final v = int.tryParse(
          rawV.replaceFirst(RegExp(r'^VOTES-', caseSensitive: false), ''));
      _emit(CuEvent(
        cuId: cuId, cuIp: cuIp,
        type: CuEventType.preData,
        raw: line, totalPolled: v,
      ));
      return;
    }

    // POLLRESULT, PST, PET
    if (type0.startsWith('POLLRESULT') ||
        type0.startsWith('PST') ||
        type0.startsWith('PET')) {
      _emit(CuEvent(
        cuId: cuId, cuIp: cuIp,
        type: CuEventType.preData,
        raw: line,
      ));
      return;
    }

    // CAND-XX
    if (type0.startsWith('CAND-')) {
      final key = type0; // e.g. 'CAND-5'
      int votes = 0;
      if (parts.length >= 3) {
        votes = int.tryParse(parts[2].trim()) ?? 0;
      } else if (parts.length >= 2) {
        final second = parts[1].trim();
        final vm = RegExp(r'^VOTES-(\d+)$', caseSensitive: false)
            .firstMatch(second);
        votes = vm != null ? int.parse(vm.group(1)!) : (int.tryParse(second) ?? 0);
      }
      // messageId: "cuId|SLNUM|candKey|votes" is built in the screen, not here.
      _emit(CuEvent(
        cuId: cuId, cuIp: cuIp,
        type: CuEventType.candidate,
        raw: line,
        candKey: key,
        candVotes: votes,
      ));
      return;
    }

    // Any other pre-data line
    _emit(CuEvent(
      cuId: cuId, cuIp: cuIp,
      type: CuEventType.preData,
      raw: line,
    ));
  }

  void _emit(CuEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }
}
