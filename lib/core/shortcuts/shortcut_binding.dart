import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Immutable representation of a keyboard shortcut binding.
@immutable
class ShortcutBinding {
  final LogicalKeyboardKey trigger;
  final bool control;
  final bool meta;
  final bool shift;
  final bool alt;
  final bool isPrimaryModifier;
  final bool runInBackground;

  const ShortcutBinding({
    required this.trigger,
    this.control = false,
    this.meta = false,
    this.shift = false,
    this.alt = false,
    this.isPrimaryModifier = false,
    this.runInBackground = false,
  });

  /// Factory helper for simple single-key triggers without modifiers.
  const ShortcutBinding.single(this.trigger)
    : control = false,
      meta = false,
      shift = false,
      alt = false,
      isPrimaryModifier = false,
      runInBackground = false;

  /// Factory helper for Primary Modifier + Key (Ctrl on Windows/Linux, Cmd on macOS).
  const ShortcutBinding.primary(
    this.trigger, {
    this.shift = false,
    this.alt = false,
  }) : isPrimaryModifier = true,
       control = false,
       meta = false,
       runInBackground = false;

  ShortcutBinding withBackgroundEnabled(bool enabled) => ShortcutBinding(
    trigger: trigger,
    control: control,
    meta: meta,
    shift: shift,
    alt: alt,
    isPrimaryModifier: isPrimaryModifier,
    runInBackground: enabled,
  );

  /// Captures a shortcut when a trigger key is pressed, with its held modifiers.
  static ShortcutBinding? capture(KeyEvent event) {
    if (event is! KeyDownEvent ||
        LogicalKeyboardKey.collapseSynonyms({event.logicalKey}).any(
          const [
            LogicalKeyboardKey.control,
            LogicalKeyboardKey.alt,
            LogicalKeyboardKey.shift,
            LogicalKeyboardKey.meta,
          ].contains,
        )) {
      return null;
    }
    final keyboard = HardwareKeyboard.instance;
    return ShortcutBinding(
      trigger: event.logicalKey,
      control: keyboard.isControlPressed,
      meta: keyboard.isMetaPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
    );
  }

  /// Matches the Studio's fixed Quick Jump shortcut on either platform.
  static bool opensQuickJump(
    LogicalKeyboardKey trigger, {
    required bool control,
    required bool meta,
    required bool alt,
  }) => trigger == LogicalKeyboardKey.keyK && (control || meta) && !alt;

  bool get isReservedForQuickJump {
    final activator = toSingleActivator();
    return opensQuickJump(
      trigger,
      control: activator.control,
      meta: activator.meta,
      alt: activator.alt,
    );
  }

  /// True when this binding has no Ctrl/Meta/Alt/Primary modifiers.
  bool get isSingleUnmodifiedKey =>
      !control && !meta && !alt && !isPrimaryModifier;

  /// True when the trigger key is a function key (F1..F12).
  bool get isFunctionKey =>
      trigger.keyId >= LogicalKeyboardKey.f1.keyId &&
      trigger.keyId <= LogicalKeyboardKey.f12.keyId;

  /// Compares the keys pressed, resolving the platform's primary modifier.
  bool hasSameKeystroke(ShortcutBinding other) {
    if (trigger != other.trigger || shift != other.shift || alt != other.alt) {
      return false;
    }
    final left = toSingleActivator();
    final right = other.toSingleActivator();
    return left.control == right.control && left.meta == right.meta;
  }

  /// Converts this binding into a Flutter native [SingleActivator].
  SingleActivator toSingleActivator({bool? isMacOS}) {
    final useApple = isMacOS ?? (!kIsWeb && Platform.isMacOS);

    bool effectiveCtrl = control;
    bool effectiveMeta = meta;

    if (isPrimaryModifier) {
      if (useApple) {
        effectiveMeta = true;
      } else {
        effectiveCtrl = true;
      }
    }

    return SingleActivator(
      trigger,
      control: effectiveCtrl,
      meta: effectiveMeta,
      shift: shift,
      alt: alt,
    );
  }

  /// Formats the shortcut as a human-readable display string (e.g. 'Ctrl+S', '⌘K', 'Space').
  String displayLabel({bool? isMacOS}) {
    final useApple = isMacOS ?? (!kIsWeb && Platform.isMacOS);
    final parts = <String>[];

    if (isPrimaryModifier) {
      parts.add(useApple ? '⌘' : 'Ctrl');
    } else {
      if (control) parts.add(useApple ? '⌃' : 'Ctrl');
      if (meta) parts.add(useApple ? '⌘' : 'Win');
    }

    if (alt) parts.add(useApple ? '⌥' : 'Alt');
    if (shift) parts.add(useApple ? '⇧' : 'Shift');

    parts.add(_formatKeyLabel(trigger));

    if (useApple && parts.every((p) => p.length <= 2)) {
      return parts.join('');
    }
    return parts.join('+');
  }

  static String _formatKeyLabel(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.arrowDown) return '↓';
    if (key == LogicalKeyboardKey.arrowUp) return '↑';
    if (key == LogicalKeyboardKey.arrowLeft) return '←';
    if (key == LogicalKeyboardKey.arrowRight) return '→';
    if (key == LogicalKeyboardKey.pageDown) return 'PageDown';
    if (key == LogicalKeyboardKey.pageUp) return 'PageUp';
    if (key == LogicalKeyboardKey.home) return 'Home';
    if (key == LogicalKeyboardKey.end) return 'End';
    if (key == LogicalKeyboardKey.enter) return 'Enter';
    if (key == LogicalKeyboardKey.escape) return 'Esc';
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.delete) return 'Del';
    if (key == LogicalKeyboardKey.backspace) return 'Backspace';
    if (key == LogicalKeyboardKey.slash) return '/';
    if (key == LogicalKeyboardKey.comma) return ',';
    if (key == LogicalKeyboardKey.period) return '.';
    if (key == LogicalKeyboardKey.minus) return '-';
    if (key == LogicalKeyboardKey.equal) return '=';
    if (key == LogicalKeyboardKey.bracketLeft) return '[';
    if (key == LogicalKeyboardKey.bracketRight) return ']';

    // Letters & Digits: use clean upper-case label
    final label = key.keyLabel;
    if (label.isNotEmpty && label.length == 1) {
      return label.toUpperCase();
    }

    // Function keys (F1..F12)
    final debugName = key.debugName ?? '';
    if (debugName.toLowerCase().startsWith('f') &&
        int.tryParse(debugName.substring(1)) != null) {
      return debugName.toUpperCase();
    }

    return debugName.isNotEmpty
        ? debugName
        : (label.isNotEmpty ? label : 'Key');
  }

  Map<String, dynamic> toJson() => {
    'keyId': trigger.keyId,
    'control': control,
    'meta': meta,
    'shift': shift,
    'alt': alt,
    'isPrimaryModifier': isPrimaryModifier,
    if (runInBackground) 'runInBackground': true,
  };

  factory ShortcutBinding.fromJson(Map<String, dynamic> json) {
    final keyId = json['keyId'] as int? ?? LogicalKeyboardKey.space.keyId;
    return ShortcutBinding(
      trigger:
          LogicalKeyboardKey.findKeyByKeyId(keyId) ?? LogicalKeyboardKey(keyId),
      control: json['control'] as bool? ?? false,
      meta: json['meta'] as bool? ?? false,
      shift: json['shift'] as bool? ?? false,
      alt: json['alt'] as bool? ?? false,
      isPrimaryModifier: json['isPrimaryModifier'] as bool? ?? false,
      runInBackground: json['runInBackground'] == true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ShortcutBinding &&
        other.trigger == trigger &&
        other.control == control &&
        other.meta == meta &&
        other.shift == shift &&
        other.alt == alt &&
        other.isPrimaryModifier == isPrimaryModifier &&
        other.runInBackground == runInBackground;
  }

  @override
  int get hashCode => Object.hash(
    trigger,
    control,
    meta,
    shift,
    alt,
    isPrimaryModifier,
    runInBackground,
  );

  @override
  String toString() => displayLabel();
}
