import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'shortcut_binding.dart';
import 'studio_action.dart';

/// Intent dispatched when a Studio shortcut is triggered.
@immutable
class StudioActionIntent extends Intent {
  final StudioAction action;
  const StudioActionIntent(this.action);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudioActionIntent && other.action == action;

  @override
  int get hashCode => action.hashCode;
}

/// Focus-safe [Action] for [StudioActionIntent].
///
/// Overrides [isEnabled] so that when an [EditableText] (such as a [TextField])
/// has primary focus, unmodified non-function keys (letters, digits, Space,
/// arrows, Home/End) return `false`. This tells Flutter's [ShortcutManager] to
/// ignore the shortcut rather than consuming the key event, ensuring typing is
/// never swallowed. Modified shortcuts (Ctrl/Cmd/Alt) and Function keys (F1-F12)
/// remain active.
class FocusSafeStudioAction extends Action<StudioActionIntent> {
  final void Function(StudioActionIntent intent) onInvokeAction;

  FocusSafeStudioAction({required this.onInvokeAction});

  static bool isTextInputFocused() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null) return false;
    final context = focus.context;
    if (context == null) return false;
    if (context.widget is EditableText) return true;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  bool isEnabled(StudioActionIntent intent) {
    if (isTextInputFocused()) {
      final keys = HardwareKeyboard.instance;
      final hasModifier =
          keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed;
      if (!hasModifier) {
        final isFunctionKey = keys.logicalKeysPressed.any(
          (k) =>
              k.keyId >= LogicalKeyboardKey.f1.keyId &&
              k.keyId <= LogicalKeyboardKey.f12.keyId,
        );
        if (!isFunctionKey) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  Object? invoke(StudioActionIntent intent) {
    onInvokeAction(intent);
    return null;
  }
}

/// Central controller managing customizable studio keybindings, persistence,
/// conflict detection, and Shortcuts mapping.
class ShortcutController extends ChangeNotifier {
  final Map<StudioAction, List<ShortcutBinding>> _bindings = {};

  static final Map<StudioAction, List<ShortcutBinding>> defaultBindings = {
    // Navigation
    StudioAction.nextSlide: const [
      ShortcutBinding.single(LogicalKeyboardKey.space),
      ShortcutBinding.single(LogicalKeyboardKey.pageDown),
      ShortcutBinding.single(LogicalKeyboardKey.arrowRight),
      ShortcutBinding.single(LogicalKeyboardKey.arrowDown),
    ],
    StudioAction.previousSlide: const [
      ShortcutBinding.single(LogicalKeyboardKey.pageUp),
      ShortcutBinding.single(LogicalKeyboardKey.arrowLeft),
      ShortcutBinding.single(LogicalKeyboardKey.arrowUp),
    ],
    StudioAction.nextItem: const [
      ShortcutBinding.primary(LogicalKeyboardKey.arrowDown),
    ],
    StudioAction.previousItem: const [
      ShortcutBinding.primary(LogicalKeyboardKey.arrowUp),
    ],
    StudioAction.firstSlide: const [
      ShortcutBinding.single(LogicalKeyboardKey.home),
    ],
    StudioAction.lastSlide: const [
      ShortcutBinding.single(LogicalKeyboardKey.end),
    ],

    // Panic & Playback Overrides
    StudioAction.blackout: const [
      ShortcutBinding.single(LogicalKeyboardKey.keyB),
    ],
    StudioAction.clearText: const [
      ShortcutBinding.single(LogicalKeyboardKey.keyC),
    ],
    StudioAction.freeze: const [
      ShortcutBinding.single(LogicalKeyboardKey.keyF),
    ],
    StudioAction.logo: const [
      ShortcutBinding.single(LogicalKeyboardKey.keyL),
    ],

    // Live Formatting & Highlighting
    StudioAction.bold: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyB),
    ],
    StudioAction.italic: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyI),
    ],
    StudioAction.underline: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyU),
    ],
    StudioAction.highlightColor1: const [
      ShortcutBinding.single(LogicalKeyboardKey.digit1),
    ],
    StudioAction.highlightColor2: const [
      ShortcutBinding.single(LogicalKeyboardKey.digit2),
    ],
    StudioAction.highlightColor3: const [
      ShortcutBinding.single(LogicalKeyboardKey.digit3),
    ],
    StudioAction.highlightColor4: const [
      ShortcutBinding.single(LogicalKeyboardKey.digit4),
    ],
    StudioAction.pastorSpotlight: const [
      ShortcutBinding.single(LogicalKeyboardKey.keyS),
    ],

    // Broadcast & Outputs
    StudioAction.toggleProjector: const [
      ShortcutBinding.single(LogicalKeyboardKey.f5),
    ],
    StudioAction.toggleNdi: const [
      ShortcutBinding.single(LogicalKeyboardKey.f6),
    ],
    StudioAction.toggleOverlay: const [
      ShortcutBinding.single(LogicalKeyboardKey.f7),
    ],
    StudioAction.presentLive: const [
      ShortcutBinding.single(LogicalKeyboardKey.f8),
      ShortcutBinding.single(LogicalKeyboardKey.enter),
    ],

    // Workspace
    StudioAction.globalSearch: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyK),
    ],
    StudioAction.newPresentation: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyN),
    ],
    StudioAction.saveServicePlan: const [
      ShortcutBinding.primary(LogicalKeyboardKey.keyS),
    ],
    StudioAction.openSettings: const [
      ShortcutBinding.primary(LogicalKeyboardKey.comma),
    ],
  };

  ShortcutController({
    Map<String, dynamic>? initialJson,
    String? initialRawJson,
  }) {
    resetAllToDefaults(notify: false);
    if (initialRawJson != null && initialRawJson.trim().isNotEmpty) {
      loadFromRawJson(initialRawJson, notify: false);
    } else if (initialJson != null && initialJson.isNotEmpty) {
      loadFromJson(initialJson, notify: false);
    }
  }

  /// Returns the current list of keybindings for [action].
  List<ShortcutBinding> getBindings(StudioAction action) {
    return List.unmodifiable(_bindings[action] ?? const []);
  }

  /// Returns the primary (first) shortcut binding for [action], if any.
  ShortcutBinding? getPrimaryBinding(StudioAction action) {
    final list = _bindings[action];
    if (list != null && list.isNotEmpty) {
      return list.first;
    }
    return null;
  }

  /// Returns a clean display hint string for the action (e.g. '⌘K', 'Space', 'B').
  String getShortcutHint(StudioAction action, {bool? isMacOS}) {
    final primary = getPrimaryBinding(action);
    if (primary != null) {
      return primary.displayLabel(isMacOS: isMacOS);
    }
    return '';
  }

  /// Sets the full list of bindings for [action].
  void setBindings(StudioAction action, List<ShortcutBinding> bindings) {
    _bindings[action] = List.from(bindings);
    notifyListeners();
  }

  /// Adds a new binding to [action] if not already present.
  void addBinding(StudioAction action, ShortcutBinding binding) {
    final current = _bindings.putIfAbsent(action, () => []);
    if (!current.contains(binding)) {
      current.add(binding);
      notifyListeners();
    }
  }

  /// Removes a binding from [action].
  void removeBinding(StudioAction action, ShortcutBinding binding) {
    final current = _bindings[action];
    if (current != null && current.remove(binding)) {
      notifyListeners();
    }
  }

  /// Resets a single [action] to its default keybindings.
  void resetToDefault(StudioAction action) {
    final def = defaultBindings[action];
    if (def != null) {
      _bindings[action] = List.from(def);
    } else {
      _bindings.remove(action);
    }
    notifyListeners();
  }

  /// Resets all studio actions to default keybindings.
  void resetAllToDefaults({bool notify = true}) {
    _bindings.clear();
    for (final entry in defaultBindings.entries) {
      _bindings[entry.key] = List.from(entry.value);
    }
    if (notify) notifyListeners();
  }

  /// Returns true if [action] has been modified from its default keybindings.
  bool isCustomized(StudioAction action) {
    final current = _bindings[action] ?? const [];
    final def = defaultBindings[action] ?? const [];
    if (current.length != def.length) return true;
    for (int i = 0; i < current.length; i++) {
      if (current[i] != def[i]) return true;
    }
    return false;
  }

  /// Returns true if any studio action has been modified from its default keybindings.
  bool get isAnyCustomized => StudioAction.values.any(isCustomized);

  /// Checks if [binding] is already bound to another action (excluding [excludingAction]).
  /// Returns the conflicting [StudioAction], or `null` if no conflict exists.
  StudioAction? findConflict(
    ShortcutBinding binding, {
    StudioAction? excludingAction,
  }) {
    for (final entry in _bindings.entries) {
      if (excludingAction != null && entry.key == excludingAction) {
        continue;
      }
      if (entry.value.contains(binding)) {
        return entry.key;
      }
    }
    return null;
  }

  /// Builds the complete map of Flutter [ShortcutActivator] to [Intent]
  /// for injection into the root [Shortcuts] widget.
  Map<ShortcutActivator, Intent> buildShortcutsMap({bool? isMacOS}) {
    final map = <ShortcutActivator, Intent>{};
    for (final entry in _bindings.entries) {
      final action = entry.key;
      for (final binding in entry.value) {
        final activator = binding.toSingleActivator(isMacOS: isMacOS);
        map[activator] = StudioActionIntent(action);
      }
    }
    return map;
  }

  /// Serializes custom keybindings into JSON map for persistence.
  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    for (final entry in _bindings.entries) {
      map[entry.key.id] = entry.value.map((b) => b.toJson()).toList();
    }
    return map;
  }

  /// Loads custom keybindings from JSON map.
  void loadFromJson(Map<String, dynamic> json, {bool notify = true}) {
    for (final action in StudioAction.values) {
      final list = json[action.id] as List<dynamic>?;
      if (list != null) {
        final bindings = <ShortcutBinding>[];
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            try {
              bindings.add(ShortcutBinding.fromJson(item));
            } catch (_) {}
          }
        }
        _bindings[action] = bindings;
      }
    }
    if (notify) notifyListeners();
  }

  String toRawJson() => jsonEncode(toJson());

  void loadFromRawJson(String rawJson, {bool notify = true}) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        loadFromJson(decoded, notify: notify);
      }
    } catch (_) {}
  }
}

