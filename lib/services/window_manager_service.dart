import 'package:flutter/material.dart';
import 'package:multiwindow_view/multiwindow_view.dart';
import '../windows/camera_window.dart';

/// Manages secondary OS windows for the multi-window application.
class WindowManagerService {
  WindowManagerService._internal();

  static final WindowManagerService instance = WindowManagerService._internal();

  factory WindowManagerService() => instance;

  int? _cameraWindowId;

  bool get isCameraWindowOpen =>
      _cameraWindowId != null &&
      MultiWindow.allWindowViewIds.contains(_cameraWindowId);

  /// Opens the live 4-CU camera window, or focuses it if already open.
  Future<int> openCameraWindow({BuildContext? parentContext}) async {
    if (isCameraWindowOpen) {
      try {
        final win = MultiWindow.fromId(_cameraWindowId!);
        if (await win.isMinimized()) {
          await win.restore();
        }
        await win.show();
        await win.focus();
        return _cameraWindowId!;
      } catch (e) {
        debugPrint('[WindowManagerService] Re-focus camera window failed: $e');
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
    return windowId;
  }

  /// Closes the camera window if it is currently open.
  Future<void> closeCameraWindow() async {
    if (isCameraWindowOpen) {
      try {
        await MultiWindow.fromId(_cameraWindowId!).closeWindow();
      } catch (e) {
        debugPrint('[WindowManagerService] Close camera window failed: $e');
      }
    }
    _cameraWindowId = null;
  }
}
