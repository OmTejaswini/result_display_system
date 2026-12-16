import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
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
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _bgPrimary = Color(0xFFF8F9FC);
  static const Color _bgCard = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF0F0F24);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _border = Color(0xFFDCDCE8);

  // ── State ──────────────────────────────────────────────────────────────────
  late final List<CameraEndpoint> _endpoints;
  final Map<String, bool> _connectionStatus = {};
  final Map<String, int> _reloadVersions = {};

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
      _connectionStatus[ep.key] = widget.cameraService.isConnected(ep.key);
      _reloadVersions[ep.key] = 0;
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
        _connectionStatus[ep.key] = connectedKeys.contains(ep.key);
      }
    });
  }

  void _onCameraReload(String key) {
    if (!mounted) return;
    setState(() {
      _reloadVersions[key] = (_reloadVersions[key] ?? 0) + 1;
    });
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

    try {
      await widget.cameraService.reloadCamera(endpoint.key);
    } catch (e) {
      debugPrint('[CameraView] Reload error for ${endpoint.key}: $e');
    }
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    _reloadSubscription?.cancel();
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

  double _fs(double base, double scale, {double min = 8.0, double max = 96.0}) {
    return (base * scale).clamp(min, max).toDouble();
  }

  Widget _buildTopBar() {
    final connectedCount = _connectionStatus.values.where((v) => v).length;
    final screenSize = MediaQuery.sizeOf(context);
    final scale = math
        .min(screenSize.width / 1440.0, screenSize.height / 900.0)
        .clamp(0.65, 2.5);
    final gap = (14 * scale).clamp(8.0, 24.0);
    final dividerHeight = (36 * scale).clamp(24.0, 64.0);

    Widget verticalDivider() => Container(
      width: 1,
      height: dividerHeight,
      color: _white.withOpacity(0.22),
    );

    return Container(
      color: _primary,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/images/eci_logo.png',
                        height: (46 * scale).clamp(28.0, 84.0),
                        fit: BoxFit.contain,
                      ),
                      SizedBox(width: (10 * scale).clamp(6.0, 18.0)),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Election Commission of India',
                            style: TextStyle(
                              fontSize: _fs(20, scale, min: 13, max: 38),
                              fontWeight: FontWeight.w800,
                              color: _white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Result Display System',
                            style: TextStyle(
                              fontSize: _fs(13, scale, min: 9.5, max: 24),
                              fontWeight: FontWeight.w500,
                              color: _white.withOpacity(0.8),
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(width: gap),
                      verticalDivider(),
                      SizedBox(width: gap),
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
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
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
                    ],
                  ),
                  SizedBox(width: gap),
                  SizedBox(
                    width: (58 * scale).clamp(36.0, 104.0),
                    height: (36 * scale).clamp(24.0, 64.0),
                    child: OverflowBox(
                      maxWidth: (72 * scale).clamp(45.0, 128.0),
                      maxHeight: (72 * scale).clamp(45.0, 128.0),
                      child: Image.asset(
                        'assets/images/bel_logo.png',
                        width: (72 * scale).clamp(45.0, 128.0),
                        height: (72 * scale).clamp(45.0, 128.0),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
    return _CameraCard(
      key: ValueKey(endpoint.key),
      endpoint: endpoint,
      cameraService: widget.cameraService,
      isConnected: _connectionStatus[endpoint.key] ?? false,
      reloadVersion: _reloadVersions[endpoint.key] ?? 0,
      fullscreen: fullscreen,
      onReloadTap: () => _handleCameraReload(endpoint),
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

/// Independent camera tile that decodes and displays frames for one endpoint
/// without rebuilding sibling tiles or retaining old frames in [ImageCache].
class _CameraCard extends StatefulWidget {
  final CameraEndpoint endpoint;
  final CameraService cameraService;
  final bool isConnected;
  final int reloadVersion;
  final bool fullscreen;
  final VoidCallback onReloadTap;

  const _CameraCard({
    super.key,
    required this.endpoint,
    required this.cameraService,
    required this.isConnected,
    required this.reloadVersion,
    required this.fullscreen,
    required this.onReloadTap,
  });

  @override
  State<_CameraCard> createState() => _CameraCardState();
}

class _CameraCardState extends State<_CameraCard> {
  static const Color _primary = Color(0xFF1A1A4E);
  static const Color _primaryLight = Color(0xFF3D3D7A);
  static const Color _primarySoft = Color(0xFFE8E8F0);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _bgCard = Color(0xFFFFFFFF);
  static const Color _textSecondary = Color(0xFF3A3A5C);
  static const Color _textMuted = Color(0xFF6E6E8A);
  static const Color _border = Color(0xFFDCDCE8);
  static const Color _error = Color(0xFFEF4444);

  /// Cap per-camera UI decode rate so multiple live feeds stay smooth without
  /// starving the shared Flutter UI isolate.
  Duration get _minDecodeInterval => widget.fullscreen
      ? const Duration(milliseconds: 66)
      : const Duration(milliseconds: 100);

  /// Serializes heavy image decodes across all camera cards so simultaneous
  /// arrivals from 2-4 cameras don't spike the UI/raster thread at once.
  static Future<void> _sharedDecodeTail = Future<void>.value();

  static Future<T> _scheduleDecode<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _sharedDecodeTail = _sharedDecodeTail.then((_) async {
      try {
        final result = await task();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
      // Yield back to the event loop so UI input and counting events run cleanly.
      await Future<void>.delayed(Duration.zero);
    });
    return completer.future;
  }

  StreamSubscription<Uint8List>? _frameSub;
  final ValueNotifier<ui.Image?> _imageNotifier = ValueNotifier<ui.Image?>(null);
  bool _hasDecodeError = false;
  bool _isReloading = false;

  bool _isDecoding = false;
  Uint8List? _pendingBytes;
  DateTime _lastDecodeStarted = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _paceTimer;
  int _maxTargetWidth = 640;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _subscribe();
    final initial = widget.cameraService.getLatestFrame(widget.endpoint.key);
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) {
          _onFrameBytes(initial);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant _CameraCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endpoint.key != widget.endpoint.key ||
        oldWidget.cameraService != widget.cameraService) {
      _subscribe();
    }
    if (widget.reloadVersion != oldWidget.reloadVersion) {
      setState(() {
        _isReloading = true;
      });
    }
  }

  void _subscribe() {
    _frameSub?.cancel();
    _frameSub = widget.cameraService.getImageStream(widget.endpoint.key).listen(
      _onFrameBytes,
      onError: (error) => debugPrint(
        '[CameraView] Frame stream error [${widget.endpoint.key}]: $error',
      ),
    );
  }

  void _onFrameBytes(Uint8List bytes) {
    if (_disposed || !mounted) return;
    _pendingBytes = bytes;
    if (_isDecoding) return;

    final elapsed = DateTime.now().difference(_lastDecodeStarted);
    if (elapsed < _minDecodeInterval) {
      _paceTimer?.cancel();
      _paceTimer = Timer(_minDecodeInterval - elapsed, _drainPendingFrame);
      return;
    }

    _drainPendingFrame();
  }

  Future<void> _drainPendingFrame() async {
    if (_disposed || !mounted || _isDecoding) return;
    final bytes = _pendingBytes;
    if (bytes == null) return;
    _pendingBytes = null;

    _isDecoding = true;
    _lastDecodeStarted = DateTime.now();

    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? nextImage;

    try {
      nextImage = await _scheduleDecode(() async {
        if (_disposed || !mounted) return null;
        buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        descriptor = await ui.ImageDescriptor.encoded(buffer!);

        // Downscale oversized frames to the tile's pixel width without upscaling.
        final int naturalWidth = descriptor!.width;
        final int? targetWidth =
            (_maxTargetWidth > 0 && naturalWidth > _maxTargetWidth)
                ? _maxTargetWidth
                : null;

        codec = await descriptor!.instantiateCodec(targetWidth: targetWidth);
        final frame = await codec!.getNextFrame();
        return frame.image;
      });
    } catch (e) {
      debugPrint(
        '[CameraView] Image decode failed [${widget.endpoint.key}]: $e',
      );
      if (!_disposed && mounted) {
        setState(() {
          _hasDecodeError = true;
          _isReloading = false;
        });
      }
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
      _isDecoding = false;
    }

    if (nextImage != null) {
      if (_disposed || !mounted) {
        nextImage.dispose();
        return;
      }
      final oldImage = _imageNotifier.value;
      _imageNotifier.value = nextImage;
      if (_hasDecodeError || _isReloading) {
        setState(() {
          _hasDecodeError = false;
          _isReloading = false;
        });
      }
      if (oldImage != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          oldImage.dispose();
        });
      }
    }

    if (!_disposed && mounted && _pendingBytes != null) {
      final elapsed = DateTime.now().difference(_lastDecodeStarted);
      if (elapsed >= _minDecodeInterval) {
        unawaited(_drainPendingFrame());
      } else {
        _paceTimer?.cancel();
        _paceTimer = Timer(_minDecodeInterval - elapsed, _drainPendingFrame);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _paceTimer?.cancel();
    _frameSub?.cancel();
    _imageNotifier.value?.dispose();
    _imageNotifier.value = null;
    _imageNotifier.dispose();
    _pendingBytes = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.isConnected;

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
                    widget.endpoint.label,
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
                  onTap: widget.onReloadTap,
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dpr = MediaQuery.devicePixelRatioOf(context);
                final maxCap = widget.fullscreen ? 1600 : 640;
                if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
                  _maxTargetWidth =
                      (constraints.maxWidth * dpr).round().clamp(240, maxCap);
                }
                return RepaintBoundary(child: _buildFrameBody(isConnected));
              },
            ),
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
              '${widget.endpoint.ip}:${widget.endpoint.port}',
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

  Widget _buildFrameBody(bool isConnected) {
    return ValueListenableBuilder<ui.Image?>(
      valueListenable: _imageNotifier,
      builder: (context, decodedImage, _) {
        if (decodedImage != null) {
          return ClipRRect(
            borderRadius: BorderRadius.zero,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(
                  image: decodedImage,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.low,
                ),
                if (!isConnected || _isReloading)
                  Container(
                    color: Colors.black.withOpacity(0.45),
                    child: Center(child: _buildStatusText(_isReloading)),
                  ),
              ],
            ),
          );
        }

        if (_hasDecodeError) {
          return _buildStatusPlaceholder(
            icon: Icons.broken_image_rounded,
            label: 'Decode Error',
            isConnected: false,
          );
        }

        return _buildStatusPlaceholder(
          icon: isConnected
              ? Icons.videocam_rounded
              : Icons.videocam_off_rounded,
          label: _isReloading
              ? 'Reloading...'
              : isConnected
                  ? 'Waiting for frame...'
                  : 'No signal',
          isConnected: isConnected || _isReloading,
        );
      },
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
}
