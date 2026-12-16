#include <flutter/dart_project.h>
#include <multiwindow_view/multi_window_plugin.h>
#include <windows.h>

#include <cstdio>
#include <cstring>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring GetExecutableDirectory() {
  wchar_t path[MAX_PATH] = {};
  const DWORD len = ::GetModuleFileNameW(nullptr, path, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return L"";
  }
  for (DWORD i = len; i > 0; --i) {
    if (path[i - 1] == L'\\' || path[i - 1] == L'/') {
      path[i - 1] = L'\0';
      return std::wstring(path);
    }
  }
  return L"";
}

void EnsureWorkingDirectoryHasData() {
  if (::GetFileAttributesW(L"data\\flutter_assets") !=
      INVALID_FILE_ATTRIBUTES) {
    return;
  }
  const std::wstring exe_dir = GetExecutableDirectory();
  if (!exe_dir.empty()) {
    ::SetCurrentDirectoryW(exe_dir.c_str());
  }
}

LONG WINAPI StabilityUnhandledExceptionFilter(EXCEPTION_POINTERS* info) {
  const std::wstring exe_dir = GetExecutableDirectory();
  const std::wstring log_path =
      exe_dir.empty() ? L"crash_log.txt" : (exe_dir + L"\\crash_log.txt");

  HANDLE file = ::CreateFileW(log_path.c_str(), FILE_APPEND_DATA,
                              FILE_SHARE_READ, nullptr, OPEN_ALWAYS,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file != INVALID_HANDLE_VALUE) {
    SYSTEMTIME st{};
    ::GetLocalTime(&st);
    const DWORD code = (info && info->ExceptionRecord)
                           ? info->ExceptionRecord->ExceptionCode
                           : 0;
    const void* addr = (info && info->ExceptionRecord)
                           ? info->ExceptionRecord->ExceptionAddress
                           : nullptr;
    char buffer[256] = {};
    const int written = std::snprintf(
        buffer, sizeof(buffer),
        "[%04u-%02u-%02u %02u:%02u:%02u] Unhandled native exception: "
        "code=0x%08lX addr=%p\r\n",
        st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
        static_cast<unsigned long>(code), addr);
    if (written > 0) {
      DWORD bytes_written = 0;
      ::WriteFile(file, buffer, static_cast<DWORD>(written), &bytes_written,
                  nullptr);
    }
    ::CloseHandle(file);
  }
  return EXCEPTION_CONTINUE_SEARCH;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  ::SetUnhandledExceptionFilter(StabilityUnhandledExceptionFilter);
  EnsureWorkingDirectoryHasData();

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  MultiWindowInitializeShellIntegration();

  // A jump list click while the app is running starts a second process; hand
  // the activation to the running instance and exit.
  if (MultiWindowTryForwardTaskbarMenuActivation()) {
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  // Keep the display and system active during unattended monitoring so
  // sleep/display-off transitions do not reset GPU/D3D11 contexts.
  ::SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED |
                            ES_DISPLAY_REQUIRED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"result_display_system", origin, size)) {
    ::SetThreadExecutionState(ES_CONTINUOUS);
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  // Shutdown is controlled by multiwindow_view's CloseMode.
  window.SetQuitOnClose(false);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::SetThreadExecutionState(ES_CONTINUOUS);
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
