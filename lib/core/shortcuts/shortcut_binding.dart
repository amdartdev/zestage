import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

  const ShortcutBinding({
    required this.trigger,
    this.control = false,
    this.meta = false,
    this.shift = false,
    this.alt = false,
    this.isPrimaryModifier = false,
  });

  /// Factory helper for simple single-key triggers without modifiers.
  const ShortcutBinding.single(this.trigger)
      : control = false,
        meta = false,
        shift = false,
        alt = false,
        isPrimaryModifier = false;

  /// Factory helper for Primary Modifier + Key (Ctrl on Windows/Linux, Cmd on macOS).
  const ShortcutBinding.primary(
    this.trigger, {
    this.shift = false,
    this.alt = false,
  })  : isPrimaryModifier = true,
        control = false,
        meta = false;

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

    // Letters & Digits: use clean upper-case label
    final label = key.keyLabel;
    if (label.isNotEmpty && label.length == 1) {
      return label.toUpperCase();
    }

    // Function keys (F1..F12)
    final debugName = key.debugName ?? '';
    if (debugName.toLowerCase().startsWith('f') && int.tryParse(debugName.substring(1)) != null) {
      return debugName.toUpperCase();
    }

    return debugName.isNotEmpty ? debugName : (label.isNotEmpty ? label : 'Key');
  }

  Map<String, dynamic> toJson() => {
        'keyId': trigger.keyId,
        'control': control,
        'meta': meta,
        'shift': shift,
        'alt': alt,
        'isPrimaryModifier': isPrimaryModifier,
      };

  factory ShortcutBinding.fromJson(Map<String, dynamic> json) {
    final keyId = json['keyId'] as int? ?? LogicalKeyboardKey.space.keyId;
    return ShortcutBinding(
      trigger: LogicalKeyboardKey.findKeyByKeyId(keyId) ?? LogicalKeyboardKey(keyId),
      control: json['control'] as bool? ?? false,
      meta: json['meta'] as bool? ?? false,
      shift: json['shift'] as bool? ?? false,
      alt: json['alt'] as bool? ?? false,
      isPrimaryModifier: json['isPrimaryModifier'] as bool? ?? false,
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
        other.isPrimaryModifier == isPrimaryModifier;
  }

  @override
  int get hashCode => Object.hash(
        trigger,
        control,
        meta,
        shift,
        alt,
        isPrimaryModifier,
      );

  @override
  String toString() => displayLabel();
}

