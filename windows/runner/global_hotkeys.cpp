#include "global_hotkeys.h"

#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <memory>
#include <utility>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
constexpr UINT kSupportedModifiers = MOD_CONTROL | MOD_ALT | MOD_SHIFT | MOD_WIN;

HKL ForegroundKeyboardLayout() {
  return ::GetKeyboardLayout(
      ::GetWindowThreadProcessId(::GetForegroundWindow(), nullptr));
}

}  // namespace

GlobalHotkeys::GlobalHotkeys(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      channel_(messenger, "zestage/windows_global_hotkeys",
               &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "configure") {
      result->NotImplemented();
      return;
    }

    const auto* args = std::get_if<EncodableMap>(call.arguments());
    if (!args || !args->count(EncodableValue("revision")) ||
        !args->count(EncodableValue("keys"))) {
      result->Error("invalid_hotkeys", "Expected a revision and a key list.");
      return;
    }
    const auto* revision =
        std::get_if<int32_t>(&args->at(EncodableValue("revision")));
    const auto* keys = std::get_if<EncodableList>(&args->at(EncodableValue("keys")));
    if (!revision || !keys || keys->size() > 0xBFFF) {
      result->Error("invalid_hotkeys", "Invalid revision or key list.");
      return;
    }

    std::vector<Hotkey> proposed;
    proposed.reserve(keys->size());
    for (const auto& key : *keys) {
      const auto* entry = std::get_if<EncodableList>(&key);
      const bool valid_entry = entry && entry->size() == 3;
      const auto* modifiers =
          valid_entry ? std::get_if<int32_t>(&entry->at(0)) : nullptr;
      const auto* trigger =
          valid_entry ? std::get_if<int32_t>(&entry->at(1)) : nullptr;
      const auto* character =
          valid_entry ? std::get_if<bool>(&entry->at(2)) : nullptr;
      if (!modifiers || !trigger || !character ||
          (static_cast<UINT>(*modifiers) & ~kSupportedModifiers) != 0 ||
          *trigger < 0 || *trigger > (*character ? 0xffff : 0xff)) {
        result->Error("invalid_hotkeys", "Unsupported Windows hotkey.");
        return;
      }
      proposed.push_back(
          {next_id_, static_cast<UINT>(*modifiers), static_cast<UINT>(*trigger),
           *character});
      next_id_ = next_id_ == 0xBFFF ? 1 : next_id_ + 1;
    }

    UnregisterHotkeys();
    revision_ = *revision;
    hotkeys_ = std::move(proposed);
    // Probe for conflicts while Studio is in focus, then leave local key input
    // to Flutter. Only retain system-wide registrations in the background.
    result->Success(EncodableValue(
        RegisterHotkeys(!IsForeground(), ForegroundKeyboardLayout())));
  });
}

GlobalHotkeys::~GlobalHotkeys() {
  UnregisterHotkeys();
  channel_.SetMethodCallHandler(nullptr);
}

bool GlobalHotkeys::IsForeground() const {
  DWORD foreground_process = 0;
  ::GetWindowThreadProcessId(::GetForegroundWindow(), &foreground_process);
  return foreground_process == ::GetCurrentProcessId();
}

EncodableList GlobalHotkeys::RegisterHotkeys(bool retain, HKL layout) {
  EncodableList failed;
  for (size_t i = 0; i < hotkeys_.size(); ++i) {
    auto& hotkey = hotkeys_[i];
    if (!hotkey.registered) {
      UINT key = hotkey.key;
      UINT modifiers = hotkey.modifiers;
      if (hotkey.character) {
        const SHORT mapped = ::VkKeyScanExW(static_cast<WCHAR>(key), layout);
        const BYTE shift_state = HIBYTE(mapped);
        if (mapped == -1 || (shift_state & ~7) != 0) {
          failed.emplace_back(static_cast<int32_t>(i));
          continue;
        }
        key = LOBYTE(mapped);
        if (shift_state & 1) modifiers |= MOD_SHIFT;
        if (shift_state & 2) modifiers |= MOD_CONTROL;
        if (shift_state & 4) modifiers |= MOD_ALT;
      }
      hotkey.registered_key = key;
      hotkey.registered_modifiers = modifiers;
      // Windows reserves F12 for the debugger.
      hotkey.registered =
          key != 0 && key != VK_F12 &&
          ::RegisterHotKey(window_, hotkey.id, modifiers | MOD_NOREPEAT, key);
    }
    if (!hotkey.registered) {
      failed.emplace_back(static_cast<int32_t>(i));
    }
  }
  if (!retain) UnregisterHotkeys();
  return failed;
}

void GlobalHotkeys::UnregisterHotkeys() {
  for (auto& hotkey : hotkeys_) {
    if (hotkey.registered) {
      ::UnregisterHotKey(window_, hotkey.id);
      hotkey.registered = false;
    }
  }
}

void GlobalHotkeys::OnActivationChanged(bool active, DWORD active_thread) {
  if (hotkeys_.empty()) return;
  if (active) {
    UnregisterHotkeys();
    return;
  }

  channel_.InvokeMethod("registrationChanged", std::make_unique<EncodableValue>(
      EncodableMap{{EncodableValue("revision"), EncodableValue(revision_)},
                   {EncodableValue("failed"),
                    EncodableValue(RegisterHotkeys(
                        true, ::GetKeyboardLayout(active_thread)))}}));
}

bool GlobalHotkeys::OnHotkey(WPARAM wparam, LPARAM lparam) {
  for (size_t i = 0; i < hotkeys_.size(); ++i) {
    const auto& hotkey = hotkeys_[i];
    if (wparam != static_cast<WPARAM>(hotkey.id)) continue;
    if (hotkey.registered && !IsForeground() &&
        (LOWORD(lparam) & kSupportedModifiers) == hotkey.registered_modifiers &&
        HIWORD(lparam) == hotkey.registered_key) {
      channel_.InvokeMethod("pressed", std::make_unique<EncodableValue>(
          EncodableMap{{EncodableValue("revision"), EncodableValue(revision_)},
                       {EncodableValue("index"), EncodableValue(static_cast<int32_t>(i))}}));
    }
    return true;
  }
  return false;
}
