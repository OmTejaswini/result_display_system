import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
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

  /// Per-camera image reassembly buffers.
  final Map<String, BytesBuilder> _imageBuffers = {};

  /// Latest decoded image frame per camera.
  final Map<String, Uint8List?> _latestFrames = {};

  /// Broadcast stream controllers per camera.
  final Map<String, StreamController<Uint8List>> _imageStreamControllers = {};

  /// Guards against duplicate simultaneous connection attempts for the same key.
  final Set<String> _connectingKeys = {};

  /// Auto-reconnection timer.
  Timer? _reconnectTimer;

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

    final old = _connectedSockets.remove(cameraKey);
    old?.destroy();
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

    final oldSockets = Map<String, Socket>.from(_connectedSockets);
    _connectedSockets.clear();
    _imageBuffers.clear();
    _connectingKeys.clear();

    for (final socket in oldSockets.values) {
      socket.destroy();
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

    try {
      debugPrint(
        '[CameraService] Connecting -> ${endpoint.ip}:${endpoint.port} ($cameraKey)',
      );

      final socket = await Socket.connect(
        endpoint.ip,
        endpoint.port,
        timeout: CameraConfig.connectTimeout,
      );

      debugPrint('[CameraService] CONNECTED -> $cameraKey');

      if (!_isRunning) {
        socket.destroy();
        return;
      }

      _connectedSockets[cameraKey] = socket;
      _imageBuffers[cameraKey] = BytesBuilder();

      _imageStreamControllers.putIfAbsent(
        cameraKey,
        () => StreamController<Uint8List>.broadcast(),
      );

      if (!_connectionController.isClosed) {
        _connectionController.add(List.unmodifiable(_connectedSockets.keys));
      }

      socket.write('IMAGE\n');
      debugPrint('[CameraService] IMAGE request sent -> $cameraKey');

      socket.listen(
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
    } catch (e) {
      debugPrint('[CameraService] Connect failed [$cameraKey]: $e');
    } finally {
      _connectingKeys.remove(cameraKey);
    }
  }

  // ── Internal — reconnection timer ─────────────────────────────────────────

  void _startReconnectionTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer.periodic(CameraConfig.reconnectInterval, (_) async {
      if (!_isRunning) return;

      final offline = getEndpoints()
          .where(
            (ep) =>
                !_connectedSockets.containsKey(ep.key) &&
                !_connectingKeys.contains(ep.key),
          )
          .toList();

      if (offline.isEmpty) return;
      debugPrint(
        '[CameraService] Reconnect timer: retrying ${offline.length} offline camera(s)',
      );
      await Future.wait(offline.map(_connectToSingleCamera));
    });
  }

  // ── Lifecycle — stop / dispose ────────────────────────────────────────────

  /// Stops active sockets and reconnect timer while keeping the singleton
  /// stream controllers open so reopened views can re-attach safely.
  Future<void> stopConnections() async {
    _isRunning = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _connectingKeys.clear();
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

  void _handleImageData(String cameraKey, Uint8List data) {
    final buffer = _imageBuffers[cameraKey];
    if (buffer == null) return;

    buffer.add(data);

    if (buffer.length > 20 * 1024 * 1024) {
      debugPrint('[CameraService] Buffer overflow for $cameraKey - resetting');
      _imageBuffers[cameraKey] = BytesBuilder();
      return;
    }

    while (true) {
      final bytes = buffer.toBytes();

      if (bytes.length < 4) break;

      final frameSize =
          (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];

      if (frameSize <= 0 || frameSize > 15 * 1024 * 1024) {
        debugPrint(
          '[CameraService] Bogus frame size ($frameSize) for $cameraKey - resetting buffer',
        );
        _imageBuffers[cameraKey] = BytesBuilder();
        break;
      }

      if (bytes.length < 4 + frameSize) break;

      final payload = Uint8List.sublistView(bytes, 4, 4 + frameSize);

      // Accept raw PNG, raw JPEG, or pickle-wrapped JPEG starting at FF D8.
      Uint8List? imageData;
      if (_isPng(payload)) {
        imageData = payload;
      } else {
        final jpegStart = _findJpegStart(payload);
        if (jpegStart != -1) {
          imageData = Uint8List.sublistView(payload, jpegStart);
        }
      }

      if (imageData != null) {
        _latestFrames[cameraKey] = imageData;
        final ctrl = _imageStreamControllers[cameraKey];
        if (ctrl != null && !ctrl.isClosed) {
          ctrl.add(imageData);
        }
      } else {
        debugPrint(
          '[CameraService] No valid image marker found for $cameraKey - skipping frame',
        );
      }

      _imageBuffers[cameraKey] = BytesBuilder()
        ..add(Uint8List.sublistView(bytes, 4 + frameSize));
    }
  }

  bool _isPng(Uint8List data) {
    return data.length >= 4 &&
        data[0] == 0x89 &&
        data[1] == 0x50 &&
        data[2] == 0x4E &&
        data[3] == 0x47;
  }

  int _findJpegStart(Uint8List data) {
    for (int i = 0; i < data.length - 1; i++) {
      if (data[i] == 0xFF && data[i + 1] == 0xD8) return i;
    }
    return -1;
  }

  // ── Internal — cleanup ────────────────────────────────────────────────────

  void _cleanupCamera(String cameraKey) {
    _connectedSockets.remove(cameraKey);
    _imageBuffers.remove(cameraKey);
    if (!_connectionController.isClosed) {
      _connectionController.add(List.unmodifiable(_connectedSockets.keys));
    }
    debugPrint('[CameraService] Cleaned up $cameraKey');
  }

  void _disconnectAll() {
    for (final socket in _connectedSockets.values) {
      socket.destroy();
    }
    _connectedSockets.clear();
    _imageBuffers.clear();
  }
}
