// lib/services/cu_connection_service.dart
// Independent TCP connection and protocol parser for ONE Control Unit.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

  Socket? _socket;
  StreamSubscription<Uint8List>? _socketSub;
  Timer? _reconnectTimer;
  final List<int> _receiveBytes = <int>[];
  bool _disposed = false;
  bool _connected = false;
  bool _isConnecting = false;
  bool _receivedDataInSession = false;
  int _consecutiveFailures = 0;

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
    if (_disposed) return;
    if (cuIp.trim().isEmpty || cuPort <= 0 || cuPort > 65535) {
      debugPrint('[$cuId] Invalid endpoint "$cuIp:$cuPort" - skipping connect.');
      return;
    }
    _connect();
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

  Future<void> dispose() async {
    _disposed = true;
    _connected = false;
    _isConnecting = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _receiveBytes.clear();
    await _controller.close();
  }

  // ── Connection ──────────────────────────────────────────────────────────────

  Future<void> _connect() async {
    if (_disposed || _connected || _isConnecting) return;
    _isConnecting = true;
    debugPrint('[$cuId] Connecting to $cuIp:$cuPort …');
    try {
      final socket = await Socket.connect(
        cuIp,
        cuPort,
        timeout: connectTimeout,
      );
      if (_disposed) {
        socket.destroy();
        return;
      }

      _socket = socket;
      _connected = true;
      _receivedDataInSession = false;
      _consecutiveFailures = 0;
      _receiveBytes.clear();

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

      _emit(CuEvent(cuId: cuId, cuIp: cuIp, type: CuEventType.connected));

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
      _consecutiveFailures++;
      _scheduleReconnect(useBackoff: true);
    } finally {
      _isConnecting = false;
    }
  }

  void _onDisconnect([Socket? sourceSocket]) {
    if (_disposed) return;
    if (sourceSocket != null && _socket != null && !identical(_socket, sourceSocket)) {
      return;
    }
    final hadConnected = _connected;
    final hadData = _receivedDataInSession;
    _connected = false;
    _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _receiveBytes.clear();

    if (hadConnected) {
      _emit(CuEvent(cuId: cuId, cuIp: cuIp, type: CuEventType.disconnected));
    }

    if (!hadData) {
      _consecutiveFailures++;
    } else {
      _consecutiveFailures = 0;
    }
    _scheduleReconnect(useBackoff: !hadData);
  }

  void _scheduleReconnect({bool useBackoff = false}) {
    if (_disposed) return;
    _reconnectTimer?.cancel();

    Duration delay = reconnectInterval;
    if (useBackoff && reconnectInterval.inSeconds > 2) {
      final expSeconds = math.min(
        reconnectInterval.inSeconds,
        1 << math.min(_consecutiveFailures, 5), // 2, 4, 8, 16, 32s capped
      );
      delay = Duration(seconds: math.max(2, expSeconds));
    }

    _reconnectTimer = Timer(delay, () {
      if (!_disposed && !_connected && !_isConnecting) {
        _connect();
      }
    });
    debugPrint('[$cuId] Reconnect in ${delay.inSeconds}s.');
  }

  // ── Data handling ───────────────────────────────────────────────────────────

  void _onData(Uint8List bytes) {
    if (bytes.isEmpty) return;
    _receivedDataInSession = true;
    _receiveBytes.addAll(bytes);

    int start = 0;
    for (int i = 0; i < _receiveBytes.length; i++) {
      if (_receiveBytes[i] == 0x0A) {
        final lineBytes = _receiveBytes.sublist(start, i);
        start = i + 1;
        final line = utf8.decode(lineBytes, allowMalformed: true).trim();
        if (line.isNotEmpty) {
          _parseLine(line);
        }
      }
    }

    if (start > 0) {
      _receiveBytes.removeRange(0, start);
    }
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
