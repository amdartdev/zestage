import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/shortcuts/shortcut_binding.dart';
import '../../core/shortcuts/shortcut_controller.dart';
import '../../core/shortcuts/studio_action.dart';
import '../../core/shortcuts/windows_global_hotkeys.dart';
import '../../core/theme/studio_theme.dart';
import '../components/common/keyboard_shortcut_tag.dart';
import '../components/common/studio_button.dart';
import '../components/common/studio_primitives.dart';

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
  bool _recordingSecondary = false;
  bool _pendingAlternate = false;
  final _alternateFocusNodes = <StudioAction, FocusNode>{};
  String? _conflict;
  StudioAction? _pendingConflictAction;
  StudioAction? _pendingTargetAction;
  ShortcutBinding? _pendingConflictBinding;

  String _searchQuery = '';
  StudioActionCategory? _selectedCategory;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    if (_recording != null) widget.onRecordingChanged(false);
    _searchController.dispose();
    for (final node in _alternateFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _listenFor(StudioAction? action, {bool secondary = false}) {
    setState(() {
      _recording = action;
      _recordingSecondary = secondary;
      _conflict = null;
      _pendingConflictAction = null;
      _pendingTargetAction = null;
      _pendingConflictBinding = null;
      _pendingAlternate = false;
    });
    widget.onRecordingChanged(action != null);
  }

  void _persist() {
    final controller = widget.controller;
    widget.onSaved(controller.isAnyCustomized ? controller.toRawJson() : null);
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
    final owners = controller.findAllConflicts(
      binding,
      excludingAction: action,
    );
    final reserved = binding.isReservedForQuickJump;
    final duplicate =
        _recordingSecondary &&
        controller.getBindings(action).any(binding.hasSameKeystroke);
    if (reserved || owners.isNotEmpty || duplicate) {
      final label = binding.displayLabel();
      final canReassign = !reserved && owners.isNotEmpty;
      final primary = controller.getPrimaryBinding(action);
      setState(() {
        _conflict = reserved
            ? '$label is already used by Quick Jump.'
            : canReassign
            ? '$label is already used by ${owners.map((owner) => owner.label).join(', ')}.'
            : '$label is already assigned to this action.';
        _pendingTargetAction = canReassign ? action : null;
        _pendingConflictBinding = canReassign ? binding : null;
        _pendingAlternate = _recordingSecondary;
        _pendingConflictAction =
            canReassign &&
                !_recordingSecondary &&
                owners.length == 1 &&
                primary != null &&
                !primary.hasSameKeystroke(binding) &&
                controller
                    .findAllConflicts(primary, excludingAction: action)
                    .every((owner) => owner == owners.single)
            ? owners.single
            : null;
      });
      return KeyEventResult.handled;
    }

    if (_recordingSecondary) {
      controller.addBinding(action, binding);
    } else {
      controller.setBindings(action, [
        binding,
        ...controller
            .getBindings(action)
            .skip(1)
            .where((other) => !binding.hasSameKeystroke(other)),
      ]);
    }
    _listenFor(null);
    _persist();
    return KeyEventResult.handled;
  }

  void _resolveConflictByReassign() {
    final target = _pendingTargetAction;
    final binding = _pendingConflictBinding;
    if (target == null || binding == null) return;
    widget.controller.reassignBinding(
      target,
      binding,
      replaceExisting: !_pendingAlternate,
    );
    _listenFor(null);
    _persist();
  }

  void _resolveConflictBySwap() {
    final target = _pendingTargetAction;
    final conflict = _pendingConflictAction;
    final binding = _pendingConflictBinding;
    if (target == null || conflict == null || binding == null) return;
    widget.controller.swapBindings(
      target,
      conflict,
      conflictingBinding: binding,
    );
    _listenFor(null);
    _persist();
  }

  Future<void> _handleExportKeymap() async {
    try {
      final saveLocation = await getSaveLocation(
        suggestedName: 'zestage_shortcuts.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON Keymap', extensions: ['json']),
        ],
      );
      if (saveLocation == null || !mounted) return;
      await File(saveLocation.path)
          .writeAsString(widget.controller.toRawJson());
      if (mounted) {
        StudioToastOverlay.show(
          context,
          'Exported shortcuts to ${saveLocation.path}',
        );
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Export failed: $e');
      }
    }
  }

  Future<void> _handleImportKeymap() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON Keymap', extensions: ['json']),
        ],
      );
      if (file == null || !mounted) return;
      final raw = await File(file.path).readAsString();
      widget.controller.loadFromRawJson(raw);
      _persist();
      if (mounted) {
        StudioToastOverlay.show(
          context,
          'Imported shortcuts from ${file.name}',
        );
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Import failed: $e');
      }
    }
  }

  bool _matchesFilter(StudioAction action) {
    if (_selectedCategory != null && action.category != _selectedCategory) {
      return false;
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final displayLabel = action == StudioAction.globalSearch
        ? 'Library Search'
        : action.label;
    if (displayLabel.toLowerCase().contains(q)) return true;
    if (action.label.toLowerCase().contains(q)) return true;
    if (action.description.toLowerCase().contains(q)) return true;
    if (action.category.label.toLowerCase().contains(q)) return true;
    return widget.controller
        .getBindings(action)
        .any((b) => b.displayLabel().toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      widget.controller.windowsHotkeyErrors,
    ]),
    builder: (context, _) {
      final palette = context.studioPalette;
      final customizedCount = StudioAction.values
          .where(widget.controller.isCustomized)
          .length;

      final reset = StudioButton(
        label: 'Reset defaults',
        icon: Icons.restore,
        onPressed: () {
          _listenFor(null);
          widget.controller.resetAllToDefaults();
          widget.onSaved(null);
        },
      );

      final visibleGroups = _groups.entries
          .map(
            (entry) => (
              entry.key,
              entry.value,
              StudioAction.values
                  .where((a) => a.category == entry.key && _matchesFilter(a))
                  .toList(),
            ),
          )
          .where((g) => g.$3.isNotEmpty)
          .toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.md,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 510
                ? Row(
                    spacing: StudioSpacing.md,
                    children: [
                      Expanded(child: widget.heading),
                      if (customizedCount > 0)
                        Text(
                          '$customizedCount custom',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.lime,
                          ),
                        ),
                      reset,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: StudioSpacing.sm,
                    children: [widget.heading, reset],
                  ),
          ),
          // Search, Preset & Keymap Import/Export toolbar
          Wrap(
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(fontSize: 12, color: palette.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search shortcuts or keys...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 16),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 14),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: palette.subPanel,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(StudioRadii.sm),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              SizedBox(
                width: 175,
                child: StudioDropdown<ShortcutPreset>(
                  value: null,
                  isExpanded: true,
                  hint: const Text('Apply Preset...'),
                  items: [
                    for (final preset in ShortcutPreset.values)
                      DropdownMenuItem(
                        value: preset,
                        child: Text(
                          preset.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (preset) {
                    if (preset == null) return;
                    _listenFor(null);
                    widget.controller.applyPreset(preset);
                    _persist();
                  },
                ),
              ),
              StudioButton(
                label: 'Import JSON',
                dense: true,
                icon: Icons.file_open_outlined,
                onPressed: _handleImportKeymap,
              ),
              StudioButton(
                label: 'Export JSON',
                dense: true,
                icon: Icons.download_outlined,
                onPressed: _handleExportKeymap,
              ),
            ],
          ),
          if (WindowsGlobalHotkeys.isSupported)
            const Text(
              'Use the globe menu to choose which shortcuts work while another '
              'app has focus. Windows can reserve these keys across apps, so a '
              'single letter enabled here can interrupt typing elsewhere.',
            ),
          // Category filter pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: Text(
                    'All (${StudioAction.values.length})',
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected: _selectedCategory == null,
                  onSelected: (_) => setState(() => _selectedCategory = null),
                ),
                for (final entry in _groups.entries)
                  ChoiceChip(
                    label: Text(
                      entry.value,
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: _selectedCategory == entry.key,
                    onSelected: (_) => setState(
                      () => _selectedCategory = _selectedCategory == entry.key
                          ? null
                          : entry.key,
                    ),
                  ),
              ],
            ),
          ),
          if (_conflict case final conflict?)
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.accentAmber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(StudioRadii.sm),
                  border: Border.all(
                    color: palette.accentAmber.withValues(alpha: 0.4),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(StudioSpacing.md),
                  child: Wrap(
                    spacing: StudioSpacing.sm,
                    runSpacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: palette.accentAmber,
                      ),
                      Text(
                        conflict,
                        style: TextStyle(color: palette.accentAmber),
                      ),
                      if (_pendingTargetAction != null)
                        StudioButton(
                          label: 'Reassign',
                          dense: true,
                          variant: StudioButtonVariant.primary,
                          onPressed: _resolveConflictByReassign,
                        ),
                      if (_pendingConflictAction != null)
                        StudioButton(
                          label: 'Swap Keys',
                          dense: true,
                          onPressed: _resolveConflictBySwap,
                        ),
                      StudioButton(
                        label: 'Cancel',
                        dense: true,
                        onPressed: () => _listenFor(null),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_searchQuery.trim().isEmpty && _selectedCategory == null)
            _ShortcutGroup(
              inset: true,
              rows: const [
                _ShortcutRow(
                  label: 'Quick Jump',
                  subtitle: 'Open universal command palette anywhere',
                  trailing: KeyboardShortcutTag('Ctrl+K / ⌘K'),
                ),
                _ShortcutRow(
                  label: 'Shortcuts Cheat Sheet',
                  subtitle: 'Show live keyboard reference overlay',
                  trailing: KeyboardShortcutTag('F1 / ?'),
                ),
              ],
            ),
          if (visibleGroups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No shortcuts match "$_searchQuery"',
                  style: TextStyle(color: palette.textMuted),
                ),
              ),
            )
          else
            for (final group in visibleGroups)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: StudioSpacing.sm,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      group.$2,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  _ShortcutGroup(
                    rows: [
                      for (final action in group.$3) _buildBinding(action),
                    ],
                  ),
                ],
              ),
        ],
      );
    },
  );

  Widget _buildBinding(StudioAction action) {
    final listeningPrimary = _recording == action && !_recordingSecondary;
    final listeningSecondary = _recording == action && _recordingSecondary;
    final label = action == StudioAction.globalSearch
        ? 'Library Search'
        : action.label;
    final bindings = widget.controller.getBindings(action);
    final primaryBinding = widget.controller.getShortcutHint(action);
    final extraBindings = bindings.length > 1
        ? bindings.sublist(1)
        : const <ShortcutBinding>[];
    final isCustomized = widget.controller.isCustomized(action);
    final background = WindowsGlobalHotkeys.isSupported
        ? bindings
        : const <ShortcutBinding>[];
    final alternateFocus = _alternateFocusNodes.putIfAbsent(
      action,
      FocusNode.new,
    );
    final backgroundError = widget.controller.windowsHotkeyErrors.value[action];
    final palette = context.studioPalette;

    return _ShortcutRow(
      label: label,
      subtitle: [action.description, ?backgroundError].join('\n'),
      badge: isCustomized ? 'Custom' : null,
      trailing: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) => _capture(action, event),
        onFocusChange: (focused) {
          if (focused || !mounted || _recording != action) return;
          if (_pendingTargetAction != null) {
            setState(() => _recording = null);
            widget.onRecordingChanged(false);
          } else {
            _listenFor(null);
          }
        },
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _RebindButton(
              label: label,
              binding: primaryBinding,
              color: listeningPrimary
                  ? palette.accentAmber
                  : palette.textPrimary,
              listening: listeningPrimary,
              onPressed: () => _listenFor(
                listeningPrimary ? null : action,
                secondary: false,
              ),
            ),
            for (final extra in extraBindings)
              InputChip(
                label: Text(
                  extra.displayLabel(),
                  style: StudioTypography.telemetry.copyWith(fontSize: 10.5),
                ),
                visualDensity: VisualDensity.compact,
                deleteIcon: const Icon(Icons.close_rounded, size: 13),
                onDeleted: () {
                  widget.controller.removeBinding(action, extra);
                  _persist();
                },
              ),
            IconButton(
              tooltip: listeningSecondary
                  ? 'Cancel adding alternate key'
                  : 'Add alternate key for $label',
              icon: Icon(
                listeningSecondary ? Icons.keyboard_rounded : Icons.add_rounded,
                size: 16,
                color: listeningSecondary
                    ? palette.accentAmber
                    : palette.textMuted,
              ),
              visualDensity: VisualDensity.compact,
              focusNode: alternateFocus,
              onPressed: () {
                _listenFor(listeningSecondary ? null : action, secondary: true);
                if (!listeningSecondary) alternateFocus.requestFocus();
              },
            ),
            if (background.isNotEmpty)
              PopupMenuButton<ShortcutBinding>(
                tooltip: 'Background shortcuts for $label',
                icon: Icon(
                  Icons.public_rounded,
                  size: 16,
                  color: background.any((binding) => binding.runInBackground)
                      ? palette.accentAmber
                      : palette.textMuted,
                ),
                itemBuilder: (_) => [
                  for (final binding in background)
                    CheckedPopupMenuItem(
                      value: binding,
                      checked: binding.runInBackground,
                      child: Text(binding.displayLabel()),
                    ),
                ],
                onSelected: (selected) {
                  widget.controller.setBindings(action, [
                    for (final binding in widget.controller.getBindings(action))
                      binding == selected
                          ? binding.withBackgroundEnabled(
                              !binding.runInBackground,
                            )
                          : binding,
                  ]);
                  _persist();
                },
              ),
            if (bindings.isNotEmpty)
              IconButton(
                tooltip: 'Clear $label shortcut',
                icon: Icon(
                  Icons.backspace_outlined,
                  size: 14,
                  color: palette.textMuted,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  _listenFor(null);
                  widget.controller.clearBindings(action);
                  _persist();
                },
              ),
            if (isCustomized)
              IconButton(
                tooltip: 'Reset $label to default',
                icon: Icon(
                  Icons.restore_rounded,
                  size: 15,
                  color: palette.textSecondary,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  _listenFor(null);
                  widget.controller.resetToDefault(action);
                  _persist();
                },
              ),
          ],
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
  const _ShortcutRow({
    required this.label,
    required this.trailing,
    this.subtitle,
    this.badge,
  });

  final String label;
  final String? subtitle;
  final String? badge;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final titleWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(label)),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: palette.lime.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: palette.lime,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: palette.textMuted),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StudioSpacing.md,
        vertical: StudioSpacing.xs,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 340) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [titleWidget, trailing],
            );
          }
          return Row(
            children: [
              Expanded(child: titleWidget),
              const SizedBox(width: StudioSpacing.sm),
              trailing,
            ],
          );
        },
      ),
    );
  }
}
