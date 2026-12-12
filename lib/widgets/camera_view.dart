import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/camera_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraView
//
// Displays a 2x2 grid of live camera feeds for 4 Control Units (Cam-01..Cam-04).
// Uses the shared CameraService instance.
// ─────────────────────────────────────────────────────────────────────────────

class CameraView extends StatefulWidget {
  final CameraService cameraService;

  const CameraView({
    super.key,
    required this.cameraService,
  });

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  // ── Theme ──────────────────────────────────────────────────────────────────
  static const Color _primary = Color(0xFF1A1A4E);
  static const Color _primaryLight = Color(0xFF3D3D7A);
  static const Color _primarySoft = Color(0xFFE8E8F0);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _bgPrimary = Color(0xFFF8F9FC);
  static const Color _bgCard = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF0F0F24);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _textMuted = Color(0xFF6E6E8A);
  static const Color _border = Color(0xFFDCDCE8);
  static const Color _error = Color(0xFFEF4444);

  // ── State ──────────────────────────────────────────────────────────────────
  late final List<CameraEndpoint> _endpoints;
  final Map<String, bool> _connectionStatus = {};
  final Map<String, Uint8List?> _cameraImages = {};
  final Map<String, bool> _isReloading = {};
  final Map<String, StreamSubscription<Uint8List>> _frameSubscriptions = {};

  StreamSubscription<List<String>>? _connectionSubscription;
  StreamSubscription<String>? _reloadSubscription;

  int? _fullscreenIndex;

  static const int _columns = 2;
  static const int _rows = 2;

  @override
  void initState() {
    super.initState();
    _endpoints = widget.cameraService.getEndpoints();
    _initializeCameraSession();
  }

  void _initializeCameraSession() {
    for (final ep in _endpoints) {
      final connected = widget.cameraService.isConnected(ep.key);
      _connectionStatus[ep.key] = connected;
      _cameraImages[ep.key] = widget.cameraService.getLatestFrame(ep.key);
      _isReloading[ep.key] = false;
      if (connected) {
        _subscribeToFrameStream(ep.key);
      }
    }

    _connectionSubscription =
        widget.cameraService.connectionStream.listen(_onConnectionChanged);
    _reloadSubscription =
        widget.cameraService.reloadStream.listen(_onCameraReload);

    widget.cameraService.connectToAllCameras();
  }

  void _onConnectionChanged(List<String> connectedKeys) {
    if (!mounted) return;
    setState(() {
      for (final ep in _endpoints) {
        final nowConnected = connectedKeys.contains(ep.key);
        _connectionStatus[ep.key] = nowConnected;
        if (nowConnected && _frameSubscriptions[ep.key] == null) {
          _subscribeToFrameStream(ep.key);
        }
      }
    });
  }

  void _onCameraReload(String key) {
    if (!mounted) return;
    setState(() {
      _isReloading[key] = true;
    });
  }

  void _subscribeToFrameStream(String key) {
    _frameSubscriptions[key]?.cancel();
    _frameSubscriptions[key] = widget.cameraService.getImageStream(key).listen(
      (imageData) {
        if (!mounted) return;
        setState(() {
          _cameraImages[key] = imageData;
          _isReloading[key] = false;
        });
      },
      onError: (error) =>
          debugPrint('[CameraView] Frame stream error [$key]: $error'),
    );
  }

  Future<void> _handleCameraReload(CameraEndpoint endpoint) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Reload Camera',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        content: Text(
          'Reload ${endpoint.label} (${endpoint.ip}:${endpoint.port})? '
          'The current frame will be frozen until the camera reconnects.',
          style: const TextStyle(fontSize: 13, color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reload', style: TextStyle(color: _white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    _frameSubscriptions[endpoint.key]?.cancel();
    _frameSubscriptions.remove(endpoint.key);

    try {
      await widget.cameraService.reloadCamera(endpoint.key);
    } catch (e) {
      debugPrint('[CameraView] Reload error for ${endpoint.key}: $e');
    }
  }

  Future<void> _handleNextRound() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Next Round',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        content: const Text(
          'Start the next round? All 4 camera connections will be reset and '
          'fresh streams will be requested simultaneously.',
          style: TextStyle(fontSize: 13, color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Next Round', style: TextStyle(color: _white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    for (final sub in _frameSubscriptions.values) {
      sub.cancel();
    }
    _frameSubscriptions.clear();

    setState(() {
      for (final ep in _endpoints) {
        _isReloading[ep.key] = true;
        _connectionStatus[ep.key] = false;
      }
    });

    try {
      await widget.cameraService.reloadAllCameras();
    } catch (e) {
      debugPrint('[CameraView] Reload all cameras error: $e');
    }
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    _reloadSubscription?.cancel();
    for (final sub in _frameSubscriptions.values) {
      sub.cancel();
    }
    _frameSubscriptions.clear();
    widget.cameraService.stopConnections();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _bgPrimary,
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(child: _buildCameraGrid()),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final connectedCount = _connectionStatus.values.where((v) => v).length;

    return Container(
      color: _primary,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.videocam_rounded, color: _white, size: 18),
          const SizedBox(width: 8),
          const Text(
            'Live Camera Monitoring (4 CUs)',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _white,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$connectedCount / ${_endpoints.length} connected',
              style: const TextStyle(
                fontSize: 11,
                color: _white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: _handleNextRound,
            icon: const Icon(Icons.skip_next_rounded, size: 16, color: _white),
            label: const Text(
              'Next Round',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryLight,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraGrid() {
    if (_fullscreenIndex != null && _fullscreenIndex! < _endpoints.length) {
      final ep = _endpoints[_fullscreenIndex!];
      return Padding(
        padding: const EdgeInsets.all(10.0),
        child: GestureDetector(
          onTap: () => setState(() => _fullscreenIndex = null),
          child: _buildCameraCard(ep, fullscreen: true),
        ),
      );
    }

    const double padding = 10.0;
    const double gap = 10.0;

    return Padding(
      padding: const EdgeInsets.all(padding),
      child: Column(
        children: List.generate(_rows, (row) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: row < _rows - 1 ? gap : 0),
              child: Row(
                children: List.generate(_columns, (col) {
                  final int idx = row * _columns + col;
                  if (idx >= _endpoints.length) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: col < _columns - 1 ? gap : 0,
                        ),
                        child: _buildEmptySlot(),
                      ),
                    );
                  }
                  final ep = _endpoints[idx];
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: col < _columns - 1 ? gap : 0,
                      ),
                      child: GestureDetector(
                        onTap: () => setState(() => _fullscreenIndex = idx),
                        child: _buildCameraCard(ep),
                      ),
                    ),
                  );
                }),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCameraCard(CameraEndpoint endpoint, {bool fullscreen = false}) {
    final isConnected = _connectionStatus[endpoint.key] ?? false;
    final isReloading = _isReloading[endpoint.key] == true;
    final imageData = _cameraImages[endpoint.key];

    return Container(
      decoration: BoxDecoration(
        color: _bgCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isConnected ? _primary.withOpacity(0.4) : _border,
          width: isConnected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isConnected
                ? _primary.withOpacity(0.07)
                : Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isConnected ? _primary : _primarySoft,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(9),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    endpoint.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isConnected ? _white : _textSecondary,
                      letterSpacing: 0.3,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: () => _handleCameraReload(endpoint),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.refresh_rounded,
                      size: 15,
                      color: isConnected
                          ? _white.withOpacity(0.85)
                          : _textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isConnected ? Colors.greenAccent : _error,
                    shape: BoxShape.circle,
                    boxShadow: isConnected
                        ? [
                            BoxShadow(
                              color: Colors.greenAccent.withOpacity(0.5),
                              blurRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildFrameBody(isConnected, isReloading, imageData),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _bgCard,
              border: Border(top: BorderSide(color: _border, width: 0.5)),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(9),
              ),
            ),
            child: Text(
              '${endpoint.ip}:${endpoint.port}',
              style: TextStyle(
                fontSize: 10,
                color: isConnected ? _primary.withOpacity(0.8) : _textMuted,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
              ),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrameBody(
    bool isConnected,
    bool isReloading,
    Uint8List? imageData,
  ) {
    if (imageData != null) {
      return ClipRRect(
        borderRadius: BorderRadius.zero,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              imageData,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _buildStatusPlaceholder(
                icon: Icons.broken_image_rounded,
                label: 'Decode Error',
                isConnected: false,
              ),
            ),
            if (!isConnected || isReloading)
              Container(
                color: Colors.black.withOpacity(0.45),
                child: Center(child: _buildStatusText(isReloading)),
              ),
          ],
        ),
      );
    }

    return _buildStatusPlaceholder(
      icon: isConnected
          ? Icons.videocam_rounded
          : Icons.videocam_off_rounded,
      label: isReloading
          ? 'Reloading...'
          : isConnected
              ? 'Waiting for frame...'
              : 'No signal',
      isConnected: isConnected || isReloading,
    );
  }

  Widget _buildStatusText(bool isReloading) {
    if (isReloading) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: _white),
          ),
          SizedBox(height: 6),
          Text(
            'Reloading...',
            style: TextStyle(
              color: _white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }
    return const Text(
      'No signal',
      style: TextStyle(
        color: _white,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildStatusPlaceholder({
    required IconData icon,
    required String label,
    required bool isConnected,
  }) {
    return Container(
      color: const Color(0xFF1A1A2E),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 24,
            color: isConnected
                ? _primaryLight.withOpacity(0.7)
                : _textMuted.withOpacity(0.5),
          ),
          const SizedBox(height: 8),
          if (isConnected && label == 'Reloading...')
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _primaryLight,
              ),
            )
          else
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isConnected
                    ? _primaryLight.withOpacity(0.85)
                    : _textMuted.withOpacity(0.6),
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  Widget _buildEmptySlot() {
    return Container(
      decoration: BoxDecoration(
        color: _bgCard.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border, width: 1),
      ),
    );
  }
}
