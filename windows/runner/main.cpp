#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Some Windows keyboard macros send virtual keys with no scan code. Flutter
// uses scan codes to track which keys are held, so zero makes distinct keys
// in a shortcut look like the same physical key (flutter/flutter#99198).
void RestoreMissingScanCode(MSG& message) {
  switch (message.message) {
    case WM_KEYDOWN:
    case WM_KEYUP:
    case WM_SYSKEYDOWN:
    case WM_SYSKEYUP:
      break;
    default:
      return;
  }

  constexpr LPARAM kScanCodeMask = 0xffL << 16;
  constexpr LPARAM kExtendedKey = 1L << 24;
  if ((message.lParam & kScanCodeMask) != 0 ||
      message.wParam == VK_PACKET || message.wParam == VK_PROCESSKEY) {
    return;
  }

  UINT virtual_key = static_cast<UINT>(message.wParam);
  if ((message.lParam & kExtendedKey) != 0) {
    if (virtual_key == VK_CONTROL) virtual_key = VK_RCONTROL;
    if (virtual_key == VK_MENU) virtual_key = VK_RMENU;
  }
  const UINT scan_code =
      ::MapVirtualKeyExW(virtual_key, MAPVK_VK_TO_VSC_EX, ::GetKeyboardLayout(0));
  if (scan_code == 0) {
    return;
  }

  // Windows key messages use 0x45 for Pause, although MapVirtualKeyEx
  // returns the first byte of its two-byte scan sequence instead.
  const UINT message_scan_code = virtual_key == VK_PAUSE ? 0x45 : scan_code;
  message.lParam |= static_cast<LPARAM>(message_scan_code & 0xff) << 16;

  // The navigation cluster shares scan codes with the numpad. Windows can
  // return these codes without the extended prefix even with the EX mapping.
  const bool is_navigation_key =
      (virtual_key >= VK_PRIOR && virtual_key <= VK_DOWN) ||
      virtual_key == VK_INSERT || virtual_key == VK_DELETE;
  if ((scan_code >> 8) == 0xe0 || is_navigation_key || virtual_key == VK_NUMLOCK) {
    message.lParam |= kExtendedKey;
  }
}

}  // namespace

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
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Zestage", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    // Normalize before translation so generated character messages match.
    RestoreMissingScanCode(msg);
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
