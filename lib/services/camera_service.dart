import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../config/camera_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraService (Singleton)
//
// Connects to up to 4 Camera Units simultaneously as a TCP CLIENT.
// Each camera connects on its configured IP and port (CameraConfig).
//
// Wire protocol (master -> camera):
//   IMAGE\n  — request a live image stream
//
// Wire protocol (camera -> master):
//   4-byte big-endian frame-size header + raw JPEG/PNG frame bytes (repeated)
// ─────────────────────────────────────────────────────────────────────────────

class CameraEndpoint {
  final int index;
  final String key;
  final String ip;
  final int port;

  const CameraEndpoint({
    required this.index,
    required this.key,
    required this.ip,
    required this.port,
  });

  String get label => 'Cam-${(index + 1).toString().padLeft(2, '0')}';
}

class CameraService {
  CameraService._internal();

  static final CameraService instance = CameraService._internal();

  factory CameraService() => instance;

  // ── Internal state ────────────────────────────────────────────────────────

  /// Active sockets keyed by camera key (IP, or IP:port if IPs repeat).
  final Map<String, Socket> _connectedSockets = {};
  final Map<String, StreamSubscription<Uint8List>> _socketSubs = {};

  /// Per-camera image reassembly buffers.
  final Map<String, _FrameBuffer> _imageBuffers = {};

  /// Latest decoded image frame per camera.
  final Map<String, Uint8List?> _latestFrames = {};

  /// Broadcast stream controllers per camera.
  final Map<String, StreamController<Uint8List>> _imageStreamControllers = {};

  /// Guards against duplicate simultaneous connection attempts for the same key.
  final Set<String> _connectingKeys = {};
  final Map<String, int> _cameraGenerations = {};
  int _sessionGeneration = 0;

  /// Auto-reconnection timer.
  Timer? _reconnectTimer;
  bool _isReconnectTickRunning = false;
  final Map<String, int> _reconnectAttempts = {};
  final Map<String, DateTime> _nextRetryAt = {};

  /// When bytes last arrived per camera. A connected camera that stays silent is dropped and
  /// retried, the way a Pi that lost power or its cable would otherwise look connected forever.
  final Map<String, DateTime> _lastRxAt = {};
  static const Duration _stallTimeout = Duration(seconds: 15);

  bool _isRunning = false;

  // ── Stream controllers ────────────────────────────────────────────────────

  /// Fires the list of connected camera keys whenever connections change.
  final StreamController<List<String>> _connectionController =
      StreamController<List<String>>.broadcast();
  Stream<List<String>> get connectionStream => _connectionController.stream;

  /// Fires the camera key whenever a reload starts for that camera.
  final StreamController<String> _reloadController =
      StreamController<String>.broadcast();
  Stream<String> get reloadStream => _reloadController.stream;

  // ── Endpoint resolution (4 CUs) ───────────────────────────────────────────

  List<CameraEndpoint> getEndpoints() {
    final ips = CameraConfig.cameraIps;
    final ports = CameraConfig.cameraPorts;
    final ipCounts = <String, int>{};
    for (final ip in ips) {
      ipCounts[ip] = (ipCounts[ip] ?? 0) + 1;
    }

    return List.generate(ips.length, (i) {
      final ip = ips[i];
      final port = ports[i];
      final key = (ipCounts[ip] ?? 0) > 1 ? '$ip:$port' : ip;
      return CameraEndpoint(index: i, key: key, ip: ip, port: port);
    });
  }

  CameraEndpoint? _endpointForKey(String cameraKey) {
    for (final endpoint in getEndpoints()) {
      if (endpoint.key == cameraKey) return endpoint;
    }
    return null;
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Connect to all 4 Camera Units simultaneously.
  Future<void> connectToAllCameras() async {
    if (_isRunning) return;
    _isRunning = true;

    final endpoints = getEndpoints();
    debugPrint(
      '[CameraService] Connecting to ${endpoints.length} cameras...',
    );

    await Future.wait(endpoints.map(_connectToSingleCamera));

    debugPrint(
      '[CameraService] Initial connect done: '
      '${_connectedSockets.length}/${endpoints.length} up.',
    );

    _startReconnectionTimer();
  }

  // ── Reload a single camera ────────────────────────────────────────────────

  Future<void> reloadCamera(String cameraKey) async {
    final endpoint = _endpointForKey(cameraKey);
    if (endpoint == null) return;
    debugPrint('[CameraService] RELOAD single: $cameraKey');

    _cameraGenerations[cameraKey] = (_cameraGenerations[cameraKey] ?? 0) + 1;
    unawaited(_socketSubs.remove(cameraKey)?.cancel());
    final old = _connectedSockets.remove(cameraKey);
    try {
      old?.destroy();
    } catch (_) {}
    _imageBuffers.remove(cameraKey);
    _connectingKeys.remove(cameraKey);

    if (!_connectionController.isClosed) {
      _connectionController.add(List.unmodifiable(_connectedSockets.keys));
    }
    if (!_reloadController.isClosed) {
      _reloadController.add(cameraKey);
    }

    await _connectToSingleCamera(endpoint);
  }

  // ── Reload ALL cameras simultaneously (new round / refresh) ───────────────

  Future<void> reloadAllCameras() async {
    debugPrint('[CameraService] RELOAD ALL — restarting all camera connections');

    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sessionGeneration++;

    final oldSubs = Map<String, StreamSubscription<Uint8List>>.from(_socketSubs);
    _socketSubs.clear();
    for (final sub in oldSubs.values) {
      unawaited(sub.cancel());
    }

    final oldSockets = Map<String, Socket>.from(_connectedSockets);
    _connectedSockets.clear();
    _imageBuffers.clear();
    _connectingKeys.clear();

    for (final socket in oldSockets.values) {
      try {
        socket.destroy();
      } catch (_) {}
    }

    if (!_connectionController.isClosed) {
      _connectionController.add([]);
    }

    final endpoints = getEndpoints();
    for (final ep in endpoints) {
      if (!_reloadController.isClosed) {
        _reloadController.add(ep.key);
      }
    }

    await Future.wait(endpoints.map(_connectToSingleCamera));

    debugPrint(
      '[CameraService] RELOAD ALL complete — '
      '${_connectedSockets.length}/${endpoints.length} up.',
    );

    _startReconnectionTimer();
  }

  // ── Internal — connect to a single camera ─────────────────────────────────

  Future<void> _connectToSingleCamera(CameraEndpoint endpoint) async {
    final cameraKey = endpoint.key;
    if (_connectedSockets.containsKey(cameraKey)) return;
    if (_connectingKeys.contains(cameraKey)) return;
    _connectingKeys.add(cameraKey);

    final startSession = _sessionGeneration;
    final startCamGen = _cameraGenerations[cameraKey] ?? 0;

    try {
      debugPrint(
        '[CameraService] Connecting -> ${endpoint.ip}:${endpoint.port} ($cameraKey)',
      );

      final socket = await Socket.connect(
        endpoint.ip,
        endpoint.port,
        timeout: CameraConfig.connectTimeout,
      );

      // Guard IOSink.done immediately so abrupt peer resets never emit
      // unhandled asynchronous SocketExceptions into the root zone.
      unawaited(socket.done.catchError((Object _) {}));

      debugPrint('[CameraService] CONNECTED -> $cameraKey');

      if (!_isRunning ||
          _sessionGeneration != startSession ||
          (_cameraGenerations[cameraKey] ?? 0) != startCamGen) {
        try {
          socket.destroy();
        } catch (_) {}
        return;
      }

      _connectedSockets[cameraKey] = socket;
      _lastRxAt[cameraKey] = DateTime.now();
      _imageBuffers[cameraKey] = _FrameBuffer();
      _reconnectAttempts.remove(cameraKey);
      _nextRetryAt.remove(cameraKey);

      _imageStreamControllers.putIfAbsent(
        cameraKey,
        () => StreamController<Uint8List>.broadcast(),
      );

      if (!_connectionController.isClosed) {
        _connectionController.add(List.unmodifiable(_connectedSockets.keys));
      }

      try {
        socket.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}

      final sub = socket.listen(
        (data) => _handleImageData(cameraKey, data),
        onError: (error) {
          if (identical(_connectedSockets[cameraKey], socket)) {
            debugPrint('[CameraService] Socket error [$cameraKey]: $error');
            _cleanupCamera(cameraKey);
          }
        },
        onDone: () {
          if (identical(_connectedSockets[cameraKey], socket)) {
            debugPrint('[CameraService] Disconnected: $cameraKey');
            _cleanupCamera(cameraKey);
          }
        },
        cancelOnError: false,
      );
      _socketSubs[cameraKey] = sub;

      try {
        socket.write('IMAGE\n');
        unawaited(
          socket.flush().catchError((Object e) {
            if (identical(_connectedSockets[cameraKey], socket)) {
              debugPrint('[CameraService] IMAGE flush error [$cameraKey]: $e');
              _cleanupCamera(cameraKey);
            }
          }),
        );
        debugPrint('[CameraService] IMAGE request sent -> $cameraKey');
      } catch (e) {
        debugPrint('[CameraService] IMAGE write error [$cameraKey]: $e');
        if (identical(_connectedSockets[cameraKey], socket)) {
          _cleanupCamera(cameraKey);
        }
      }
    } catch (e) {
      debugPrint('[CameraService] Connect failed [$cameraKey]: $e');
      final attempts = (_reconnectAttempts[cameraKey] ?? 0) + 1;
      _reconnectAttempts[cameraKey] = attempts;
      final maxSec = CameraConfig.reconnectInterval.inSeconds.clamp(2, 3600);
      final expSec = (1 << attempts.clamp(1, 5)).clamp(2, maxSec);
      _nextRetryAt[cameraKey] = DateTime.now().add(Duration(seconds: expSec));
    } finally {
      if (_sessionGeneration == startSession &&
          (_cameraGenerations[cameraKey] ?? 0) == startCamGen) {
        _connectingKeys.remove(cameraKey);
      }
    }
  }

  // ── Internal — reconnection timer ─────────────────────────────────────────

  void _startReconnectionTimer() {
    _reconnectTimer?.cancel();
    final tickSeconds = CameraConfig.reconnectInterval.inSeconds.clamp(1, 3);
    _reconnectTimer = Timer.periodic(Duration(seconds: tickSeconds), (_) async {
      if (!_isRunning || _isReconnectTickRunning) return;
      _isReconnectTickRunning = true;

      try {
        final now = DateTime.now();
        for (final key in _connectedSockets.keys.toList()) {
          final last = _lastRxAt[key];
          if (last != null && now.difference(last) > _stallTimeout) {
            debugPrint(
              '[CameraService] No data from $key for ${_stallTimeout.inSeconds}s - dropping it to reconnect.',
            );
            _cleanupCamera(key);
          }
        }
        final offline = getEndpoints()
            .where((ep) {
              if (_connectedSockets.containsKey(ep.key) ||
                  _connectingKeys.contains(ep.key)) {
                return false;
              }
              final nextAt = _nextRetryAt[ep.key];
              return nextAt == null || !now.isBefore(nextAt);
            })
            .toList();

        if (offline.isEmpty) return;
        debugPrint(
          '[CameraService] Reconnect timer: retrying ${offline.length} offline camera(s)',
        );
        await Future.wait(offline.map(_connectToSingleCamera));
      } catch (e) {
        debugPrint('[CameraService] Reconnect timer error: $e');
      } finally {
        _isReconnectTickRunning = false;
      }
    });
  }

  // ── Lifecycle — stop / dispose ────────────────────────────────────────────

  /// Stops active sockets and reconnect timer while keeping the singleton
  /// stream controllers open so reopened views can re-attach safely.
  Future<void> stopConnections() async {
    _isRunning = false;
    _sessionGeneration++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _isReconnectTickRunning = false;
    _connectingKeys.clear();
    _reconnectAttempts.clear();
    _nextRetryAt.clear();
    _disconnectAll();
    if (!_connectionController.isClosed) {
      _connectionController.add([]);
    }
  }

  Future<void> stopServer() => stopConnections();

  void dispose() {
    stopConnections();
  }

  // ── Public query API ──────────────────────────────────────────────────────

  bool isConnected(String cameraKey) => _connectedSockets.containsKey(cameraKey);

  List<String> getConnectedCameras() =>
      List.unmodifiable(_connectedSockets.keys);

  List<String> getAllCameraIps() =>
      List.unmodifiable(getEndpoints().map((e) => e.key));

  /// Latest decoded frame for [cameraKey], or null if none yet received.
  Uint8List? getLatestFrame(String cameraKey) => _latestFrames[cameraKey];

  /// Broadcast stream of image frames for [cameraKey].
  Stream<Uint8List> getImageStream(String cameraKey) {
    _imageStreamControllers.putIfAbsent(
      cameraKey,
      () => StreamController<Uint8List>.broadcast(),
    );
    return _imageStreamControllers[cameraKey]!.stream;
  }

  // ── Internal — 4-byte big-endian framed image parsing ─────────────────────

  static const int _maxFrameBytes = 10 * 1024 * 1024;
  static const int _maxFramesPerChunk = 120;

  @visibleForTesting
  void processIncomingBytesForTest(String cameraKey, Uint8List data) {
    _imageBuffers.putIfAbsent(cameraKey, () => _FrameBuffer());
    _imageStreamControllers.putIfAbsent(
      cameraKey,
      () => StreamController<Uint8List>.broadcast(),
    );
    _handleImageData(cameraKey, data);
  }

  void _handleImageData(String cameraKey, Uint8List data) {
    final buffer = _imageBuffers[cameraKey];
    if (buffer == null) return;
    _lastRxAt[cameraKey] = DateTime.now();

    if (!buffer.append(data)) {
      debugPrint('[CameraService] Buffer overflow for $cameraKey - resetting');
      return;
    }

    Uint8List? latestPayloadSlice;
    int latestStart = 0;
    int latestEnd = 0;
    int framesParsed = 0;

    while (framesParsed < _maxFramesPerChunk) {
      final available = buffer.length;
      if (available < 4) break;

      final b0 = buffer[0];
      final b1 = buffer[1];
      final b2 = buffer[2];
      final b3 = buffer[3];

      int headerBytes = 4;
      int frameSize = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3;

      if (frameSize <= 0 || frameSize > _maxFrameBytes) {
        // Wait for at least 8 bytes before checking 8-byte / 4-byte LE fallback.
        if (available < 8) break;

        final leLow = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24);
        final highWord =
            buffer[4] | (buffer[5] << 8) | (buffer[6] << 16) | (buffer[7] << 24);

        bool recovered = false;
        if (highWord == 0 &&
            leLow > 0 &&
            leLow <= _maxFrameBytes &&
            (available == 8 ||
                _looksLikeFramePayload(buffer.view(8, available)))) {
          headerBytes = 8;
          frameSize = leLow;
          recovered = true;
        } else if (leLow > 0 &&
            leLow <= _maxFrameBytes &&
            _looksLikeFramePayload(buffer.view(4, available))) {
          headerBytes = 4;
          frameSize = leLow;
          recovered = true;
        }

        if (!recovered) {
          debugPrint(
            '[CameraService] Bogus frame size ($frameSize) for $cameraKey - resetting buffer',
          );
          buffer.clear();
          break;
        }
      }

      if (available < headerBytes + frameSize) break;

      final payloadView = buffer.view(headerBytes, headerBytes + frameSize);
      final range = _findImageRange(payloadView);

      if (range != null) {
        latestPayloadSlice = payloadView;
        latestStart = range.$1;
        latestEnd = range.$2;
      } else {
        debugPrint(
          '[CameraService] No valid image marker found for $cameraKey - skipping frame',
        );
      }

      buffer.consume(headerBytes + frameSize);
      framesParsed++;
    }

    if (framesParsed >= _maxFramesPerChunk &&
        buffer.length > 4 * 1024 * 1024) {
      buffer.clear();
    }

    if (latestPayloadSlice != null) {
      final latestValidFrame = Uint8List.fromList(
        Uint8List.sublistView(latestPayloadSlice, latestStart, latestEnd),
      );
      _latestFrames[cameraKey] = latestValidFrame;
      final ctrl = _imageStreamControllers[cameraKey];
      if (ctrl != null && !ctrl.isClosed) {
        ctrl.add(latestValidFrame);
      }
    }
  }

  bool _looksLikeFramePayload(Uint8List data) {
    if (data.length < 2) return false;
    // JPEG (FF D8), PNG (89 50 4E 47), or Python pickle protocol 2..5 (80 02..05)
    if (data[0] == 0xFF && data[1] == 0xD8) return true;
    if (_isPngAt(data, 0)) return true;
    if (data[0] == 0x80 && data[1] >= 0x02 && data[1] <= 0x05) return true;
    return false;
  }

  (int, int)? _findImageRange(Uint8List payload) {
    if (payload.length < 4) return null;

    if (_isPngAt(payload, 0)) {
      return (0, payload.length);
    }

    if (payload[0] == 0xFF && payload[1] == 0xD8) {
      return (0, payload.length);
    }

    int jpegStart = _findJpegStart(payload, requireThirdFf: true);
    if (jpegStart == -1) {
      jpegStart = _findJpegStart(payload, requireThirdFf: false);
    }
    if (jpegStart != -1) {
      int jpegEnd = payload.length;
      final scanStart =
          (payload.length - 128).clamp(jpegStart + 2, payload.length);
      for (int i = payload.length - 2; i >= scanStart; i--) {
        if (payload[i] == 0xFF && payload[i + 1] == 0xD9) {
          jpegEnd = i + 2;
          break;
        }
      }
      return (jpegStart, jpegEnd);
    }

    final pngStart = _findPngStart(payload);
    if (pngStart != -1) {
      return (pngStart, payload.length);
    }

    return null;
  }

  bool _isPngAt(Uint8List data, int offset) {
    return offset + 4 <= data.length &&
        data[offset] == 0x89 &&
        data[offset + 1] == 0x50 &&
        data[offset + 2] == 0x4E &&
        data[offset + 3] == 0x47;
  }

  int _findPngStart(Uint8List data) {
    for (int i = 0; i <= data.length - 4; i++) {
      if (_isPngAt(data, i)) return i;
    }
    return -1;
  }

  int _findJpegStart(Uint8List data, {required bool requireThirdFf}) {
    final limit = requireThirdFf ? data.length - 2 : data.length - 1;
    for (int i = 0; i < limit; i++) {
      if (data[i] == 0xFF && data[i + 1] == 0xD8) {
        if (!requireThirdFf || data[i + 2] == 0xFF) {
          return i;
        }
      }
    }
    return -1;
  }

  // ── Internal — cleanup ────────────────────────────────────────────────────

  void _cleanupCamera(String cameraKey) {
    unawaited(_socketSubs.remove(cameraKey)?.cancel());
    final socket = _connectedSockets.remove(cameraKey);
    try {
      socket?.destroy();
    } catch (_) {}
    _imageBuffers.remove(cameraKey);
    if (!_connectionController.isClosed) {
      _connectionController.add(List.unmodifiable(_connectedSockets.keys));
    }
    debugPrint('[CameraService] Cleaned up $cameraKey');
  }

  void _disconnectAll() {
    final subs = List<StreamSubscription<Uint8List>>.from(_socketSubs.values);
    _socketSubs.clear();
    for (final sub in subs) {
      unawaited(sub.cancel());
    }
    final sockets = List<Socket>.from(_connectedSockets.values);
    _connectedSockets.clear();
    _imageBuffers.clear();
    for (final socket in sockets) {
      try {
        socket.destroy();
      } catch (_) {}
    }
  }
}

/// Reusable, compactable byte buffer for TCP frame reassembly without O(N^2)
/// copies across incoming socket chunks.
class _FrameBuffer {
  static const int _initialCapacity = 64 * 1024;
  static const int _maxCapacity = 12 * 1024 * 1024;
  static const int _shrinkThreshold = 512 * 1024;

  Uint8List _buf = Uint8List(_initialCapacity);
  int _read = 0;
  int _write = 0;

  int get length => _write - _read;

  int operator [](int index) => _buf[_read + index];

  bool append(Uint8List chunk) {
    if (chunk.isEmpty) return true;
    final needed = chunk.length;
    if (length + needed > _maxCapacity) {
      clear();
      return false;
    }

    if (_buf.length - _write < needed) {
      if (_read > 0) {
        final unread = length;
        if (unread > 0) {
          _buf.setRange(0, unread, _buf, _read);
        }
        _read = 0;
        _write = unread;
      }

      if (_buf.length - _write < needed) {
        int newCap = _buf.length;
        final required = _write + needed;
        while (newCap < required) {
          newCap *= 2;
        }
        if (newCap > _maxCapacity) newCap = _maxCapacity;
        final next = Uint8List(newCap);
        if (_write > 0) {
          next.setRange(0, _write, _buf, 0);
        }
        _buf = next;
      }
    }

    _buf.setRange(_write, _write + needed, chunk);
    _write += needed;
    return true;
  }

  Uint8List view(int start, int end) {
    return Uint8List.sublistView(_buf, _read + start, _read + end);
  }

  void consume(int count) {
    _read += count;
    if (_read >= _write) {
      _read = 0;
      _write = 0;
      if (_buf.length > _shrinkThreshold) {
        _buf = Uint8List(_initialCapacity);
      }
    }
  }

  void clear() {
    _read = 0;
    _write = 0;
    if (_buf.length > _shrinkThreshold) {
      _buf = Uint8List(_initialCapacity);
    }
  }
}
