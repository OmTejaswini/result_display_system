import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:typed_data';
import '../services/camera_service.dart';

class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({super.key});

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> {
  final CameraService _cameraService = CameraService();

  // Ordered list of IPs as cameras connect (preserves slot positions)
  final List<String> _cameraIps = [];

  final Map<String, Uint8List?> _cameraImages = {};
  final Map<String, StreamSubscription<Uint8List>> _streamSubscriptions = {};

  // Listens for connect / disconnect events from CameraService
  StreamSubscription<List<String>>? _connectionSubscription;

  int? _selectedCameraIndex;

  static const int _maxSlots = 16; // 4 × 4 grid
  static const int _columns = 4;
  static const int _rows = 4;

  // ─────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _startServer();
  }

  Future<void> _startServer() async {
    // Listen for camera connect / disconnect events BEFORE starting the server
    // so we never miss the first connection.
    _connectionSubscription =
        _cameraService.connectionStream.listen(_onCameraListChanged);

    await _cameraService.startServer();
  }

  /// Called whenever a camera connects or disconnects.
  void _onCameraListChanged(List<String> connectedIps) {
    if (!mounted) return;

    setState(() {
      // ── Add newly connected cameras ──────────────────
      for (final ip in connectedIps) {
        if (!_cameraIps.contains(ip) && _cameraIps.length < _maxSlots) {
          _cameraIps.add(ip);
          _cameraImages[ip] = null;
          _subscribeToCamera(ip);
        }
      }

      // ── Remove cameras that are no longer in the list ─
      final removed = _cameraIps.where((ip) => !connectedIps.contains(ip)).toList();
      for (final ip in removed) {
        // Keep the slot & last frame; just cancel the subscription so we
        // stop updating – the frame stays frozen until the camera reconnects.
        _streamSubscriptions[ip]?.cancel();
        _streamSubscriptions.remove(ip);
        // Do NOT remove from _cameraIps – keeps the slot stable in the grid.
      }
    });
  }

  void _subscribeToCamera(String ip) {
    _streamSubscriptions[ip]?.cancel(); // defensive
    _streamSubscriptions[ip] = _cameraService.getImageStream(ip).listen(
      (imageData) {
        if (mounted) {
          setState(() => _cameraImages[ip] = imageData);
        }
      },
      onError: (error) => debugPrint('Image stream error [$ip]: $error'),
    );
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    for (final sub in _streamSubscriptions.values) {
      sub.cancel();
    }
    _streamSubscriptions.clear();
    _cameraService.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────
  // UI helpers
  // ─────────────────────────────────────────────

  void _toggleFullscreen(int? index) {
    setState(() {
      _selectedCameraIndex = (_selectedCameraIndex == index) ? null : index;
    });
  }

  // ─────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _buildCameraGrid(),
    );
  }

  Widget _buildCameraGrid() {
    // ── Full-screen single-camera view ───────────
    if (_selectedCameraIndex != null) {
      return GestureDetector(
        onTap: () => _toggleFullscreen(null),
        child: _buildCameraView(_selectedCameraIndex!),
      );
    }

    // ── 4 × 4 grid ───────────────────────────────
    return LayoutBuilder(
      builder: (context, constraints) {
        const double padding = 8.0;
        const double gap = 8.0;

        final double cellWidth =
            (constraints.maxWidth - padding * 2 - gap * (_columns - 1)) /
                _columns;
        final double cellHeight =
            (constraints.maxHeight - padding * 2 - gap * (_rows - 1)) / _rows;

        return Padding(
          padding: const EdgeInsets.all(padding),
          child: Column(
            children: List.generate(_rows, (row) {
              return Expanded(
                child: Row(
                  children: List.generate(_columns, (col) {
                    final int idx = row * _columns + col;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(gap / 2),
                        child: idx < _cameraIps.length
                            ? GestureDetector(
                                onTap: () => _toggleFullscreen(idx),
                                child: _buildCameraView(idx),
                              )
                            : _buildEmptySlot(),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────
  // Individual camera tile
  // ─────────────────────────────────────────────

  Widget _buildCameraView(int index) {
    if (index >= _cameraIps.length) return _buildEmptySlot();

    final String ip = _cameraIps[index];
    final Uint8List? imageData = _cameraImages[ip];
    final bool connected = _cameraService.isConnected(ip);

    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900],
        border: Border.all(
          color: connected ? Colors.green : Colors.red,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── Live frame / placeholder ──────────────
          if (imageData != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(
                imageData,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const _ErrorOverlay(),
              ),
            )
          else
            _ConnectingOverlay(connected: connected),

          // ── Top-left: cam number + status dot ────
          Positioned(
            top: 4,
            left: 4,
            child: _Badge(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: connected ? Colors.green : Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Cam ${index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom-left: IP address ───────────────
          Positioned(
            bottom: 4,
            left: 4,
            child: _Badge(
              child: Text(
                ip,
                style: const TextStyle(color: Colors.white70, fontSize: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySlot() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900]?.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[800]!, width: 1),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// Small private widgets to keep build() readable
// ─────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  const _Badge({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.7),
        borderRadius: BorderRadius.circular(4),
      ),
      child: child,
    );
  }
}

class _ConnectingOverlay extends StatelessWidget {
  const _ConnectingOverlay({required this.connected});
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              color: connected ? Colors.green : Colors.red,
              strokeWidth: 2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            connected ? 'Waiting...' : 'No signal',
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _ErrorOverlay extends StatelessWidget {
  const _ErrorOverlay();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error, color: Colors.red, size: 32),
          const SizedBox(height: 8),
          Text(
            'Image Error',
            style: TextStyle(color: Colors.red[300], fontSize: 10),
          ),
        ],
      ),
    );
  }
}
