import 'dart:async';

import 'package:flutter/material.dart';
import 'package:multiwindow_view/multiwindow_view.dart';
import '../windows/camera_window.dart';
import 'camera_service.dart';

/// Manages secondary OS windows for the multi-window application.
///
/// The camera window is created once and then hidden / shown. Destroying and recreating a native
/// window every time counting starts or stops is what made the app close on its own: the render
/// thread can still be drawing into the window's surface at the moment it is destroyed.
class WindowManagerService {
  WindowManagerService._internal();

  static final WindowManagerService instance = WindowManagerService._internal();

  factory WindowManagerService() => instance;

  int? _cameraWindowId;

  /// Open and close requests run strictly one after another, so rapid taps cannot interleave.
  int _pendingCount = 0;
  Future<void>? _queue;

  Future<T> _serial<T>(Future<T> Function() action) async {
    _pendingCount++;
    final Future<void>? prev = _queue;
    final Completer<void> done = Completer<void>();
    _queue = done.future;
    try {
      if (prev != null) {
        try {
          await prev;
        } catch (_) {}
      }
      return await action();
    } finally {
      _pendingCount--;
      if (_pendingCount == 0 && identical(_queue, done.future)) {
        _queue = null;
      }
      done.complete();
    }
  }

  bool get isCameraWindowOpen =>
      _cameraWindowId != null &&
      MultiWindow.allWindowViewIds.contains(_cameraWindowId);

  /// Shows the live 4-CU camera window, creating it the first time.
  Future<int> openCameraWindow({BuildContext? parentContext}) =>
      _serial(() => _open(parentContext));

  /// Hides the camera window and stops its camera connections. The window itself stays alive.
  Future<void> closeCameraWindow() => _serial(_close);

  Future<int> _open(BuildContext? parentContext) async {
    if (isCameraWindowOpen) {
      try {
        final win = MultiWindow.fromId(_cameraWindowId!);
        if (await win.isMinimized()) {
          await win.restore();
        }
        await win.show();
        await win.focus();
        debugPrint('[Window] camera window shown (id $_cameraWindowId)');
        unawaited(CameraService.instance.connectToAllCameras());
        return _cameraWindowId!;
      } catch (e) {
        debugPrint('[Window] re-showing camera window failed: $e');
        _cameraWindowId = null;
      }
    }

    final resolvedParentContext =
        (parentContext != null && parentContext.mounted) ? parentContext : null;

    final windowId = await openWindow(
      (context, id) => const CameraWindow(),
      parentContext: resolvedParentContext,
      options: const WindowOptions(
        title: 'Live Camera Feed - 4 CUs',
        size: Size(1024, 720),
        minimumSize: Size(640, 480),
        alignment: Alignment.center,
      ),
    );

    _cameraWindowId = windowId;
    debugPrint('[Window] camera window created (id $windowId)');
    return windowId;
  }

  Future<void> _close() async {
    if (!isCameraWindowOpen) {
      _cameraWindowId = null;
      return;
    }
    final id = _cameraWindowId!;
    try {
      // No camera traffic while the window is out of sight.
      await CameraService.instance.stopConnections();
      await MultiWindow.fromId(id).hide();
      debugPrint('[Window] camera window hidden (id $id)');
    } catch (e) {
      debugPrint('[Window] hiding camera window failed ($e) - closing it instead');
      try {
        await MultiWindow.fromId(id).closeWindow();
      } catch (e2) {
        debugPrint('[Window] closing camera window failed: $e2');
      }
      _cameraWindowId = null;
    }
  }
}
