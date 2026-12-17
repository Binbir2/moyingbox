#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter_windows.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);

  // 桌面端首屏：按显示器工作区自适应并居中（默认 1440x900 逻辑像素）
  RECT work_area = {0, 0, 0, 0};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &work_area, 0);
  POINT monitor_point = {work_area.left, work_area.top};
  HMONITOR monitor = ::MonitorFromPoint(monitor_point, MONITOR_DEFAULTTONEAREST);
  const double dpi_scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
  const double avail_width = (work_area.right - work_area.left) / dpi_scale;
  const double avail_height = (work_area.bottom - work_area.top) / dpi_scale;
  const int window_width =
      static_cast<int>(std::clamp(avail_width - 48.0, 1024.0, 1440.0));
  const int window_height =
      static_cast<int>(std::clamp(avail_height - 48.0, 680.0, 900.0));
  // Win32Window::Create 内部会按 DPI 缩放，这里传逻辑坐标即可
  const int offset_x = static_cast<int>(
      ((work_area.right - work_area.left) - window_width * dpi_scale) / 2 / dpi_scale);
  const int offset_y = static_cast<int>(
      ((work_area.bottom - work_area.top) - window_height * dpi_scale) / 2 / dpi_scale);
  Win32Window::Point origin(std::max(0, offset_x), std::max(0, offset_y));
  Win32Window::Size size(window_width, window_height);
  if (!window.Create(L"末影box", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
