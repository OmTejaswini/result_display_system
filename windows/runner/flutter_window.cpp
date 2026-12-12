#include "flutter_window.h"

#include <optional>

#include <multiwindow_view/multi_window_plugin.h>

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();
  const int width = frame.right - frame.left;
  const int height = frame.bottom - frame.top;

  // The engine and main view are owned by the multiwindow_view plugin.
  MultiWindowPrepareEngine(project_, GetHandle());
  MultiWindowCreateMainView(GetHandle(), width, height);
  const HWND flutter_hwnd =
      MultiWindowGetFlutterHwnd(MultiWindowGetMainViewId());
  if (flutter_hwnd != nullptr) {
    SetChildContent(flutter_hwnd);
  }
  CenterOnScreen();

  return true;
}

void FlutterWindow::OnDestroy() {
  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  LRESULT result = 0;

  if (message == WM_FONTCHANGE) {
    FlutterDesktopEngineReloadSystemFonts(MultiWindowGetEngineRef());
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (MultiWindowHandleWindowProc(hwnd, message, wparam, lparam, &result)) {
    return result;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
