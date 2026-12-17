import 'dart:convert';

import 'package:material_ui/material_ui.dart';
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
/// Built-in keyboard shortcut preset profiles.
enum ShortcutPreset {
  zestageDefault,
  proPresenterStyle,
  worshipMinimal;

  String get label => switch (this) {
    ShortcutPreset.zestageDefault => 'Zestage Default',
    ShortcutPreset.proPresenterStyle => 'ProPresenter Style',
    ShortcutPreset.worshipMinimal => 'Worship Minimal',
  };

  String get description => switch (this) {
    ShortcutPreset.zestageDefault =>
      'Balanced defaults for live slide navigation, panic controls, and scripture emphasis.',
    ShortcutPreset.proPresenterStyle =>
      'Familiar function-key clear shortcuts (F1 Blackout, F2 Clear Text) and arrow navigation.',
    ShortcutPreset.worshipMinimal =>
      'Essential navigation and panic keys only — minimizes accidental single-key presses.',
  };
}

class FocusSafeStudioAction extends Action<StudioActionIntent> {
  final void Function(StudioActionIntent intent) onInvokeAction;
  final bool Function()? isSuppressed;

  FocusSafeStudioAction({required this.onInvokeAction, this.isSuppressed});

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
    if (isSuppressed?.call() == true) return false;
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
  final windowsHotkeyErrors = ValueNotifier<Map<StudioAction, String>>(
    const {},
  );

  @override
  void dispose() {
    windowsHotkeyErrors.dispose();
    super.dispose();
  }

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
    StudioAction.logo: const [ShortcutBinding.single(LogicalKeyboardKey.keyL)],

    // Live Formatting & Highlighting
    StudioAction.bold: const [ShortcutBinding.primary(LogicalKeyboardKey.keyB)],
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
      ShortcutBinding.primary(LogicalKeyboardKey.keyF),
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
    final current = _bindings[action] ?? const [];
    final key = binding.withBackgroundEnabled(false);
    if (!current.any((existing) => existing.withBackgroundEnabled(false) == key)) {
      setBindings(action, [...current, binding]);
    }
  }

  /// Removes a binding from [action].
  void removeBinding(StudioAction action, ShortcutBinding binding) {
    final current = _bindings[action];
    if (current == null || !current.contains(binding)) return;
    setBindings(action, current.where((item) => item != binding).toList());
  }

  /// Explicitly unassigns all bindings from [action].
  void clearBindings(StudioAction action) {
    final current = _bindings[action];
    if (current != null && current.isNotEmpty) {
      _bindings[action] = [];
      notifyListeners();
    }
  }

  /// Atomically removes any colliding keystrokes from other actions and assigns
  /// [binding] to [target]. When [replaceExisting] is true, [binding] becomes
  /// the sole binding. Otherwise it is appended after the existing shortcuts.
  void reassignBinding(
    StudioAction target,
    ShortcutBinding binding, {
    bool replaceExisting = true,
  }) {
    for (final owner in findAllConflicts(binding, excludingAction: target)) {
      _bindings[owner] = _bindings[owner]!
          .where((other) => !binding.hasSameKeystroke(other))
          .toList();
    }
    final localBinding = binding.withBackgroundEnabled(false);
    if (replaceExisting) {
      _bindings[target] = [localBinding];
    } else {
      final existing = _bindings[target] ?? const <ShortcutBinding>[];
      if (!existing.any(binding.hasSameKeystroke)) {
        _bindings[target] = [...existing, localBinding];
      }
    }
    notifyListeners();
  }

  /// Swaps [a]'s primary with [b]'s primary or the binding that conflicted.
  void swapBindings(
    StudioAction a,
    StudioAction b, {
    ShortcutBinding? conflictingBinding,
  }) {
    if (a == b) return;
    final listA = List<ShortcutBinding>.from(_bindings[a] ?? const []);
    final listB = List<ShortcutBinding>.from(_bindings[b] ?? const []);
    final indexB = conflictingBinding == null
        ? (listB.isEmpty ? -1 : 0)
        : listB.indexWhere(conflictingBinding.hasSameKeystroke);
    if (conflictingBinding != null && indexB < 0) return;
    final primaryA = listA.isNotEmpty ? listA.removeAt(0) : null;
    final primaryB = indexB >= 0 ? listB.removeAt(indexB) : null;

    if (primaryB != null) {
      listA.removeWhere(primaryB.hasSameKeystroke);
      listA.insert(0, primaryB.withBackgroundEnabled(false));
    }
    if (primaryA != null) {
      final precedingKeys = listB.take(indexB < 0 ? 0 : indexB);
      final insertionIndex = precedingKeys
          .where((item) => !primaryA.hasSameKeystroke(item))
          .length;
      listB.removeWhere(primaryA.hasSameKeystroke);
      listB.insert(insertionIndex, primaryA.withBackgroundEnabled(false));
    }

    _bindings[a] = listA;
    _bindings[b] = listB;
    notifyListeners();
  }

  /// Applies a built-in [ShortcutPreset] profile.
  void applyPreset(ShortcutPreset preset) {
    resetAllToDefaults(notify: false);
    switch (preset) {
      case ShortcutPreset.zestageDefault:
        break;
      case ShortcutPreset.proPresenterStyle:
        _bindings[StudioAction.blackout] = const [
          ShortcutBinding.single(LogicalKeyboardKey.f1),
        ];
        _bindings[StudioAction.clearText] = const [
          ShortcutBinding.single(LogicalKeyboardKey.f2),
        ];
        _bindings[StudioAction.logo] = const [
          ShortcutBinding.single(LogicalKeyboardKey.f3),
        ];
        _bindings[StudioAction.freeze] = const [
          ShortcutBinding.single(LogicalKeyboardKey.f4),
        ];
        _bindings[StudioAction.nextSlide] = const [
          ShortcutBinding.single(LogicalKeyboardKey.space),
          ShortcutBinding.single(LogicalKeyboardKey.arrowRight),
        ];
        _bindings[StudioAction.previousSlide] = const [
          ShortcutBinding.single(LogicalKeyboardKey.arrowLeft),
        ];
        break;
      case ShortcutPreset.worshipMinimal:
        for (final action in const [
          StudioAction.firstSlide,
          StudioAction.lastSlide,
          StudioAction.highlightColor1,
          StudioAction.highlightColor2,
          StudioAction.highlightColor3,
          StudioAction.highlightColor4,
          StudioAction.pastorSpotlight,
          StudioAction.bold,
          StudioAction.italic,
          StudioAction.underline,
        ]) {
          _bindings[action] = [];
        }
        break;
    }
    notifyListeners();
  }

  /// Returns all actions currently bound to [binding] (excluding [excludingAction]).
  List<StudioAction> findAllConflicts(
    ShortcutBinding binding, {
    StudioAction? excludingAction,
  }) {
    final conflicts = <StudioAction>[];
    for (final entry in _bindings.entries) {
      if (excludingAction != null && entry.key == excludingAction) continue;
      if (entry.value.any(binding.hasSameKeystroke)) {
        conflicts.add(entry.key);
      }
    }
    return conflicts;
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
      if (entry.value.any(binding.hasSameKeystroke)) {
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

  /// Matches a raw [KeyEvent] against all active bindings, returning the
  /// corresponding [StudioAction] or `null` if none match.
  StudioAction? matchKeyEvent(KeyEvent event, {bool? isMacOS}) {
    final captured = ShortcutBinding.capture(event);
    if (captured == null) return null;
    for (final entry in _bindings.entries) {
      for (final binding in entry.value) {
        final left = binding.toSingleActivator(isMacOS: isMacOS);
        final right = captured.toSingleActivator(isMacOS: isMacOS);
        if (left.trigger == right.trigger &&
            left.control == right.control &&
            left.meta == right.meta &&
            left.shift == right.shift &&
            left.alt == right.alt) {
          return entry.key;
        }
      }
    }
    return null;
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
