#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <exception>
#include <string>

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

  int exit_code = EXIT_SUCCESS;
  try {
    flutter::DartProject project(L"data");

    std::vector<std::string> command_line_arguments =
        GetCommandLineArguments();

    project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    Win32Window::Size size(1280, 720);
    if (!window.Create(L"pharmacy_pos", origin, size)) {
      ::MessageBoxW(
          nullptr,
          L"فشل في إنشاء نافذة البرنامج.\nيرجى التأكد من تثبيت تعريف كرت الشاشة (DirectX 11 / OpenGL) وتثبيت حزم التشغيل المطلوبة.",
          L"صيدليتي - خطأ في بدء التشغيل",
          MB_ICONERROR | MB_OK);
      exit_code = EXIT_FAILURE;
    } else {
      window.SetQuitOnClose(true);

      ::MSG msg;
      while (::GetMessage(&msg, nullptr, 0, 0)) {
        ::TranslateMessage(&msg);
        ::DispatchMessage(&msg);
      }
    }
  } catch (const std::exception& e) {
    std::wstring err(e.what(), e.what() + strlen(e.what()));
    ::MessageBoxW(
        nullptr,
        (L"حدث خطأ أثناء تشغيل البرنامج:\n" + err).c_str(),
        L"صيدليتي - خطأ",
        MB_ICONERROR | MB_OK);
    exit_code = EXIT_FAILURE;
  } catch (...) {
    ::MessageBoxW(
        nullptr,
        L"حدث خطأ غير معروف أثناء تشغيل البرنامج.",
        L"صيدليتي - خطأ",
        MB_ICONERROR | MB_OK);
    exit_code = EXIT_FAILURE;
  }

  ::CoUninitialize();
  return exit_code;
}
