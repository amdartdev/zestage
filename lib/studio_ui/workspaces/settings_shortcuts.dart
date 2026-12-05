import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/shortcuts/shortcut_binding.dart';
import '../../core/shortcuts/shortcut_controller.dart';
import '../../core/shortcuts/studio_action.dart';
import '../../core/theme/studio_theme.dart';
import '../components/common/keyboard_shortcut_tag.dart';
import '../components/common/studio_button.dart';

class SettingsShortcuts extends StatefulWidget {
  const SettingsShortcuts({
    super.key,
    required this.heading,
    required this.controller,
    required this.onSaved,
    required this.onRecordingChanged,
  });

  final Widget heading;
  final ShortcutController controller;
  final ValueChanged<String?> onSaved;
  final ValueChanged<bool> onRecordingChanged;

  @override
  State<SettingsShortcuts> createState() => _SettingsShortcutsState();
}

class _SettingsShortcutsState extends State<SettingsShortcuts> {
  static const _groups = {
    StudioActionCategory.playback: 'Live safety',
    StudioActionCategory.navigation: 'Cue navigation',
    StudioActionCategory.formatting: 'Scripture emphasis',
    StudioActionCategory.broadcast: 'Broadcast & Outputs',
    StudioActionCategory.workspace: 'Workspace & System',
  };

  StudioAction? _recording;
  String? _conflict;

  @override
  void dispose() {
    if (_recording != null) widget.onRecordingChanged(false);
    super.dispose();
  }

  void _listenFor(StudioAction? action) {
    setState(() {
      _recording = action;
      _conflict = null;
    });
    widget.onRecordingChanged(action != null);
  }

  KeyEventResult _capture(StudioAction action, KeyEvent event) {
    if (_recording != action) return KeyEventResult.ignored;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _listenFor(null);
      return KeyEventResult.handled;
    }
    final binding = ShortcutBinding.capture(event);
    if (binding == null) return KeyEventResult.handled;
    final controller = widget.controller;
    final conflict = controller.findConflict(binding, excludingAction: action);
    if (binding.isReservedForQuickJump || conflict != null) {
      final owner = binding.isReservedForQuickJump
          ? 'Quick Jump'
          : conflict!.label;
      setState(
        () =>
            _conflict = '${binding.displayLabel()} is already used by $owner.',
      );
      return KeyEventResult.handled;
    }
    controller.setBindings(action, [
      binding,
      ...controller
          .getBindings(action)
          .skip(1)
          .where((other) => !binding.hasSameKeystroke(other)),
    ]);
    _listenFor(null);
    widget.onSaved(controller.isAnyCustomized ? controller.toRawJson() : null);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final palette = context.studioPalette;
      final reset = StudioButton(
        label: 'Reset defaults',
        icon: Icons.restore,
        onPressed: () {
          _listenFor(null);
          widget.controller.resetAllToDefaults();
          widget.onSaved(null);
        },
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.lg,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 510
                ? Row(
                    spacing: StudioSpacing.md,
                    children: [
                      Expanded(child: widget.heading),
                      reset,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: StudioSpacing.sm,
                    children: [widget.heading, reset],
                  ),
          ),
          if (_conflict case final conflict?)
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.accentAmber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(StudioRadii.sm),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(StudioSpacing.md),
                  child: Text(
                    conflict,
                    style: TextStyle(color: palette.accentAmber),
                  ),
                ),
              ),
            ),
          _ShortcutGroup(
            inset: true,
            rows: const [
              _ShortcutRow(
                label: 'Quick Jump',
                trailing: KeyboardShortcutTag('Ctrl+K / ⌘K'),
              ),
            ],
          ),
          for (final group in _groups.entries)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: StudioSpacing.sm,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    group.value,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                _ShortcutGroup(
                  rows: [
                    for (final action in StudioAction.values)
                      if (action.category == group.key) _buildBinding(action),
                  ],
                ),
              ],
            ),
        ],
      );
    },
  );

  Widget _buildBinding(StudioAction action) {
    final listening = _recording == action;
    final label = action == StudioAction.globalSearch
        ? 'Library Search'
        : action.label;
    final binding = widget.controller.getShortcutHint(action);
    final palette = context.studioPalette;
    return _ShortcutRow(
      label: label,
      trailing: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _capture(action, event),
        onFocusChange: (focused) {
          if (!focused && mounted && _recording == action) _listenFor(null);
        },
        child: _RebindButton(
          label: label,
          binding: binding,
          color: listening ? palette.accentAmber : palette.textPrimary,
          listening: listening,
          onPressed: () => _listenFor(listening ? null : action),
        ),
      ),
    );
  }
}

class _RebindButton extends StatefulWidget {
  const _RebindButton({
    required this.label,
    required this.binding,
    required this.color,
    required this.listening,
    required this.onPressed,
  });

  final String label;
  final String binding;
  final Color color;
  final bool listening;
  final VoidCallback onPressed;

  @override
  State<_RebindButton> createState() => _RebindButtonState();
}

class _RebindButtonState extends State<_RebindButton> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final binding = widget.binding.isEmpty ? 'Unassigned' : widget.binding;
    return Tooltip(
      message: widget.listening
          ? 'Cancel rebinding ${widget.label}'
          : 'Change ${widget.label}, currently $binding',
      child: OutlinedButton(
        focusNode: _focus,
        onPressed: () {
          _focus.requestFocus();
          widget.onPressed();
        },
        style:
            OutlinedButton.styleFrom(
              minimumSize: const Size(88, 36),
              foregroundColor: widget.color,
              backgroundColor: widget.listening
                  ? widget.color.withValues(alpha: 0.12)
                  : null,
              textStyle: StudioTypography.telemetry,
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: palette.borderFocused, width: 2);
                }
                return BorderSide(
                  color: widget.listening ? widget.color : palette.border,
                );
              }),
            ),
        child: Text(widget.listening ? 'Press a key…' : binding),
      ),
    );
  }
}

class _ShortcutGroup extends StatelessWidget {
  const _ShortcutGroup({required this.rows, this.inset = false});

  final List<Widget> rows;
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: inset ? palette.subPanel : null,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(StudioRadii.sm),
      ),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index != 0) Divider(height: 1, color: palette.border),
            rows[index],
          ],
        ],
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: StudioSpacing.md,
      vertical: StudioSpacing.xs,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 240) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(label), trailing],
          );
        }
        return Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: StudioSpacing.sm),
            trailing,
          ],
        );
      },
    ),
  );
}
