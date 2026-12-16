#ifndef RUNNER_GLOBAL_HOTKEYS_H_
#define RUNNER_GLOBAL_HOTKEYS_H_

#include <windows.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <vector>

class GlobalHotkeys {
 public:
  GlobalHotkeys(HWND window, flutter::BinaryMessenger* messenger);
  ~GlobalHotkeys();

  void OnActivationChanged(bool active, DWORD active_thread);
  bool OnHotkey(WPARAM wparam, LPARAM lparam);

 private:
  struct Hotkey {
    int id;
    UINT modifiers;
    UINT key;
    bool character;
    bool registered = false;
    UINT registered_modifiers = 0;
    UINT registered_key = 0;
  };

  bool IsForeground() const;
  flutter::EncodableList RegisterHotkeys(bool retain, HKL layout);
  void UnregisterHotkeys();

  HWND window_;
  int revision_ = 0;
  int next_id_ = 1;
  std::vector<Hotkey> hotkeys_;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
};

#endif  // RUNNER_GLOBAL_HOTKEYS_H_
