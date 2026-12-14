import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'shortcut_binding.dart';
import 'shortcut_controller.dart';
import 'studio_action.dart';

typedef WindowsHotkey = ({int key, int modifiers, bool character});

/// Uses Flutter's Win32 mapping for virtual keys and lets Windows resolve
/// printable characters that depend on the current keyboard layout.
WindowsHotkey windowsHotkeyFor(ShortcutBinding binding) {
  final chord = binding.toSingleActivator(isMacOS: false);
  if (binding.isReservedForQuickJump) {
    return (key: 0, modifiers: 0, character: false);
  }
  final key = _virtualKeys[chord.trigger];
  final scalar = chord.trigger.keyId;
  final character =
      scalar >= 0x20 &&
      scalar <= 0xffff &&
      (key == null || (key >= 0xba && key <= 0xe2));
  return (
    key: character ? scalar : key ?? 0,
    modifiers:
        (chord.alt ? 1 : 0) |
        (chord.control ? 2 : 0) |
        (chord.shift ? 4 : 0) |
        (chord.meta ? 8 : 0),
    character: character,
  );
}

final _virtualKeys = {
  for (final entry in kWindowsToLogicalKey.entries.toList().reversed)
    entry.value: entry.key,
  // Win32 hotkeys use the same virtual key for both Enter keys.
  LogicalKeyboardKey.numpadEnter: 0x0d,
};

class WindowsGlobalHotkeys {
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static const _channel = MethodChannel('zestage/windows_global_hotkeys');

  final ShortcutController _controller;
  final ValueChanged<StudioAction> _onAction;
  List<({StudioAction action, WindowsHotkey chord, String label})> _bindings =
      const [];
  int _revision = 0;
  bool _disposed = false;

  WindowsGlobalHotkeys(this._controller, this._onAction) {
    _channel.setMethodCallHandler(_onMessage);
    _controller.addListener(_sync);
    _sync();
  }

  void _sync() {
    final next = [
      for (final action in StudioAction.values)
        for (final binding in _controller.getBindings(action))
          if (binding.runInBackground)
            (
              action: action,
              chord: windowsHotkeyFor(binding),
              label: binding.displayLabel(isMacOS: false),
            ),
    ];
    if (listEquals(_bindings, next)) return;
    _bindings = next;
    unawaited(_configure(++_revision));
  }

  Future<void> _configure(int revision) async {
    try {
      final failures = await _channel.invokeListMethod<int>('configure', {
        'revision': revision,
        'keys': [
          for (final binding in _bindings)
            [
              binding.chord.modifiers,
              binding.chord.key,
              binding.chord.character,
            ],
        ],
      });
      if (failures != null) _updateErrors(revision, failures);
    } on MissingPluginException {
      _registrationUnavailable(revision);
    } on PlatformException {
      _registrationUnavailable(revision);
    }
  }

  void _registrationUnavailable(int revision) {
    if (_disposed || revision != _revision) return;
    _controller.windowsHotkeyErrors.value = {
      for (final binding in _bindings)
        binding.action: 'Windows background shortcuts are unavailable.',
    };
  }

  void _updateErrors(int revision, List<int> failures) {
    if (_disposed || revision != _revision) return;
    _controller.windowsHotkeyErrors.value = {
      for (final index in failures)
        if (index >= 0 && index < _bindings.length)
          _bindings[index].action:
              'Windows could not register ${_bindings[index].label}. Choose a different shortcut.',
    };
  }

  Future<void> _onMessage(MethodCall call) async {
    final args = call.arguments;
    if (_disposed || args is! Map || args['revision'] != _revision) return;
    if (call.method == 'pressed') {
      final index = args['index'];
      if (index is int && index >= 0 && index < _bindings.length) {
        _onAction(_bindings[index].action);
      }
    } else if (call.method == 'registrationChanged') {
      final failed = args['failed'];
      if (failed is List) {
        _updateErrors(_revision, failed.whereType<int>().toList());
      }
    }
  }

  void dispose() {
    _disposed = true;
    _controller.removeListener(_sync);
    _channel.setMethodCallHandler(null);
    if (_bindings.isEmpty) return;
    _bindings = const [];
    unawaited(_configure(++_revision));
  }
}
