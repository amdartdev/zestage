import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// LIFO registry of active save handlers so `Ctrl+S` / `Cmd+S` (and any custom
/// binding for `StudioAction.saveServicePlan`) saves whichever module or modal
/// editor is currently active instead of always saving the service plan.
class ContextualSaveRegistry {
  ContextualSaveRegistry._();

  static final ContextualSaveRegistry instance = ContextualSaveRegistry._();

  final List<({Object token, VoidCallback onSave})> _stack = [];

  bool get hasActiveHandler => _stack.isNotEmpty;

  void register(Object token, VoidCallback onSave) {
    _stack.removeWhere((entry) => identical(entry.token, token));
    _stack.add((token: token, onSave: onSave));
  }

  void update(Object token, VoidCallback onSave) {
    final index = _stack.indexWhere((entry) => identical(entry.token, token));
    if (index >= 0) {
      _stack[index] = (token: token, onSave: onSave);
    } else {
      _stack.add((token: token, onSave: onSave));
    }
  }

  void unregister(Object token) {
    _stack.removeWhere((entry) => identical(entry.token, token));
  }

  /// Invokes the top-most active save handler and returns `true`, or returns
  /// `false` if no contextual editor is mounted (allowing callers to fall back
  /// to saving the current service plan).
  bool triggerActiveSave() {
    if (_stack.isEmpty) return false;
    _stack.last.onSave();
    return true;
  }

  @visibleForTesting
  void resetForTesting() => _stack.clear();
}

/// Registers [onSave] as the active context-aware save target while mounted.
///
/// When [bindLocalShortcut] is `true` (e.g. inside modal dialogs rendered on a
/// separate `Navigator` route outside `StudioShell`'s `Shortcuts`), also binds
/// `Ctrl+S` and `Cmd+S` locally so the shortcut works immediately inside the
/// dialog.
class ContextualSaveScope extends StatefulWidget {
  final VoidCallback onSave;
  final bool enabled;
  final bool bindLocalShortcut;
  final Widget child;

  const ContextualSaveScope({
    super.key,
    required this.onSave,
    this.enabled = true,
    this.bindLocalShortcut = false,
    required this.child,
  });

  @override
  State<ContextualSaveScope> createState() => _ContextualSaveScopeState();
}

class _ContextualSaveScopeState extends State<ContextualSaveScope> {
  final Object _token = Object();

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      ContextualSaveRegistry.instance.register(_token, widget.onSave);
    }
  }

  @override
  void didUpdateWidget(covariant ContextualSaveScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled) {
      ContextualSaveRegistry.instance.update(_token, widget.onSave);
    } else {
      ContextualSaveRegistry.instance.unregister(_token);
    }
  }

  @override
  void dispose() {
    ContextualSaveRegistry.instance.unregister(_token);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.bindLocalShortcut || !widget.enabled) {
      return widget.child;
    }
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            widget.onSave,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
            widget.onSave,
      },
      child: widget.child,
    );
  }
}
