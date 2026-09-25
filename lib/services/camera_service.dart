import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

class CameraService {
  static const int _serverPort = 2000;
  static const String _bindAddress = '0.0.0.0';

  ServerSocket? _serverSocket;

  // Keyed by remote IP of the accepted camera connection
  final Map<String, Socket> _connectedSockets = {};
  final Map<String, StreamController<Uint8List>> _imageStreamControllers = {};
  final Map<String, Uint8List?> _latestFrames = {};
  final Map<String, BytesBuilder> _imageBuffers = {};

  bool _isRunning = false;

  // Broadcasts the connected-camera list whenever a camera
  // connects or disconnects.
  final StreamController<List<String>> _connectionController =
      StreamController<List<String>>.broadcast();

  Stream<List<String>> get connectionStream => _connectionController.stream;

  // ─────────────────────────────────────────────
  // Public API
  // ─────────────────────────────────────────────

  /// Start the TCP server and begin accepting camera connections.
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
        print('[CameraService] Server listening on $_bindAddress:$_serverPort');
      }

      // Accept connections indefinitely – each accepted socket is one camera
      _serverSocket!.listen(
        _onCameraConnected,
        onError: (error) {
          if (kDebugMode) print('[CameraService] ServerSocket error: $error');
        },
        onDone: () {
          if (kDebugMode) print('[CameraService] ServerSocket closed');
          _isRunning = false;
        },
        cancelOnError: false,
      );
    } catch (e) {
      if (kDebugMode) {
        print('[CameraService] Failed to bind on port $_serverPort: $e');
      }
      rethrow;
    }
  }

  /// Stop the server and close every camera connection.
  Future<void> stopServer() async {
    _isRunning = false;
    await _serverSocket?.close();
    _serverSocket = null;
    disconnectAll();
    _connectionController.close();
  }

  /// Returns a broadcast stream of JPEG/PNG frames for [cameraIp].
  Stream<Uint8List> getImageStream(String cameraIp) {
    _imageStreamControllers.putIfAbsent(
      cameraIp,
      () => StreamController<Uint8List>.broadcast(),
    );
    return _imageStreamControllers[cameraIp]!.stream;
  }

  /// Latest decoded frame for [cameraIp], or null if none yet received.
  Uint8List? getLatestFrame(String cameraIp) => _latestFrames[cameraIp];

  /// Whether a camera with [cameraIp] is currently connected.
  bool isConnected(String cameraIp) => _connectedSockets.containsKey(cameraIp);

  /// All currently connected camera IPs.
  List<String> getConnectedCameras() => List.unmodifiable(_connectedSockets.keys);

  /// Forcibly disconnect a single camera.
  void disconnectCamera(String cameraIp) {
    _connectedSockets[cameraIp]?.destroy();
    _connectedSockets.remove(cameraIp);
    _imageStreamControllers[cameraIp]?.close();
    _imageStreamControllers.remove(cameraIp);
    _latestFrames.remove(cameraIp);
    _imageBuffers.remove(cameraIp);

    if (kDebugMode) print('[CameraService] Disconnected camera $cameraIp');
  }

  /// Disconnect all cameras (does NOT stop the server).
  void disconnectAll() {
    for (final socket in _connectedSockets.values) {
      socket.destroy();
    }
    _connectedSockets.clear();

    for (final ctrl in _imageStreamControllers.values) {
      ctrl.close();
    }
    _imageStreamControllers.clear();

    _latestFrames.clear();
    _imageBuffers.clear();
  }

  void dispose() {
    stopServer();
  }

  // ─────────────────────────────────────────────
  // Internal – connection handling
  // ─────────────────────────────────────────────

  /// Called by [ServerSocket] each time a new camera connects.
  void _onCameraConnected(Socket socket) {
    // Use the remote address as the unique camera identifier
    final cameraIp = socket.remoteAddress.address;

    if (kDebugMode) {
      print('[CameraService] Camera connected from $cameraIp'
          ':${socket.remotePort}');
    }

    // Close any stale socket that may have previously held this IP
    if (_connectedSockets.containsKey(cameraIp)) {
      _connectedSockets[cameraIp]!.destroy();
    }

    _connectedSockets[cameraIp] = socket;
    _imageBuffers[cameraIp] = BytesBuilder();

    // Notify listeners that the camera list changed
    _connectionController.add(getConnectedCameras().toList());

    // Create / reuse stream controller for this camera
    _imageStreamControllers.putIfAbsent(
      cameraIp,
      () => StreamController<Uint8List>.broadcast(),
    );

    socket.listen(
      (data) => _handleImageData(cameraIp, data),
      onError: (error) {
        if (kDebugMode) {
          print('[CameraService] Socket error for $cameraIp: $error');
        }
        _cleanupCamera(cameraIp);
      },
      onDone: () {
        if (kDebugMode) {
          print('[CameraService] Camera $cameraIp disconnected');
        }
        _cleanupCamera(cameraIp);
      },
      cancelOnError: false,
    );
  }

  // ─────────────────────────────────────────────
  // Internal – frame parsing  (4-byte big-endian size prefix)
  // ─────────────────────────────────────────────

  void _handleImageData(String cameraIp, Uint8List data) {
    final buffer = _imageBuffers[cameraIp]!;
    buffer.add(data);

    // Guard: buffer overflow (10 MB)
    if (buffer.length > 10 * 1024 * 1024) {
      if (kDebugMode) {
        print('[CameraService] Buffer overflow for $cameraIp – resetting');
      }
      _imageBuffers[cameraIp] = BytesBuilder();
      return;
    }

    // Process as many complete frames as the buffer holds
    while (true) {
      final bytes = buffer.toBytes();

      // Need at least the 4-byte header
      if (bytes.length < 4) break;

      // Big-endian 32-bit payload length
      final imageSize =
          (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];

      // Sanity check – reject unreasonably large declared sizes
      if (imageSize <= 0 || imageSize > 8 * 1024 * 1024) {
        if (kDebugMode) {
          print('[CameraService] Bogus frame size ($imageSize) for $cameraIp'
              ' – resetting buffer');
        }
        _imageBuffers[cameraIp] = BytesBuilder();
        break;
      }

      // Wait until the full payload has arrived
      if (bytes.length < 4 + imageSize) break;

      final imageData = Uint8List.sublistView(bytes, 4, 4 + imageSize);

      if (_isValidImageHeader(imageData)) {
        _latestFrames[cameraIp] = imageData;

        final ctrl = _imageStreamControllers[cameraIp];
        if (ctrl != null && !ctrl.isClosed) {
          ctrl.add(imageData);
        }
      } else {
        if (kDebugMode) {
          print('[CameraService] Invalid image header for $cameraIp – skipping frame');
        }
      }

      // Advance buffer past the consumed frame
      _imageBuffers[cameraIp] = BytesBuilder()
        ..add(Uint8List.sublistView(bytes, 4 + imageSize));
    }
  }

  bool _isValidImageHeader(Uint8List data) {
    if (data.length < 4) return false;

    // PNG: 89 50 4E 47
    if (data[0] == 0x89 && data[1] == 0x50 &&
        data[2] == 0x4E && data[3] == 0x47) return true;

    // JPEG: FF D8
    if (data[0] == 0xFF && data[1] == 0xD8) return true;

    return false;
  }

  // ─────────────────────────────────────────────
  // Internal – cleanup without closing the stream
  // controller (listeners can reuse it when the
  // camera reconnects).
  // ─────────────────────────────────────────────

  void _cleanupCamera(String cameraIp) {
    _connectedSockets[cameraIp]?.destroy();
    _connectedSockets.remove(cameraIp);
    _imageBuffers[cameraIp] = BytesBuilder();
    // Notify listeners that the camera list changed
    _connectionController.add(getConnectedCameras().toList());
    // Leave _imageStreamControllers & _latestFrames intact so UI stays alive
  }
}
