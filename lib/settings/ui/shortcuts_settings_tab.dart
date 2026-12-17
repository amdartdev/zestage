import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/shortcuts/shortcut_binding.dart';
import '../../core/shortcuts/shortcut_controller.dart';
import '../../core/shortcuts/studio_action.dart';
import '../../core/theme/studio_theme.dart';

/// Keyboard Shortcuts Configuration Tab in SettingsDialog.
class ShortcutsSettingsTab extends StatefulWidget {
  final ShortcutController shortcutController;
  final ValueChanged<String?> onShortcutsSaved;

  const ShortcutsSettingsTab({
    super.key,
    required this.shortcutController,
    required this.onShortcutsSaved,
  });

  @override
  State<ShortcutsSettingsTab> createState() => _ShortcutsSettingsTabState();
}

class _ShortcutsSettingsTabState extends State<ShortcutsSettingsTab> {
  String _searchFilter = '';
  StudioActionCategory? _selectedCategory;

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final controller = widget.shortcutController;

    // Filter actions by category and search filter
    final actions = StudioAction.values.where((action) {
      if (_selectedCategory != null && action.category != _selectedCategory) {
        return false;
      }
      if (_searchFilter.trim().isNotEmpty) {
        final q = _searchFilter.toLowerCase();
        final matchLabel = action.label.toLowerCase().contains(q);
        final matchDesc = action.description.toLowerCase().contains(q);
        final matchCat = action.category.label.toLowerCase().contains(q);
        final matchKeys = controller
            .getBindings(action)
            .any((b) => b.displayLabel().toLowerCase().contains(q));
        if (!matchLabel && !matchDesc && !matchCat && !matchKeys) {
          return false;
        }
      }
      return true;
    }).toList();

    final customizedCount = StudioAction.values.where(controller.isCustomized).length;

    return Column(
      children: [
        // Top Toolbar: Search Field & Reset All
        Row(
          children: [
            Expanded(
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: colors.subPanel,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderLight),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 16, color: colors.textMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        onChanged: (val) => setState(() => _searchFilter = val),
                        style: TextStyle(fontSize: 12, color: colors.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Search actions (e.g. "slide", "blackout", "save")...',
                          hintStyle: TextStyle(fontSize: 12, color: colors.textMuted),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                    if (_searchFilter.isNotEmpty)
                      IconButton(
                        icon: Icon(Icons.close_rounded, size: 14, color: colors.textSecondary),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                        onPressed: () => setState(() => _searchFilter = ''),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            if (customizedCount > 0)
              OutlinedButton.icon(
                onPressed: () => _confirmResetAll(context),
                icon: const Icon(Icons.restore_rounded, size: 14),
                label: Text('Reset All ($customizedCount)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.emergencyRed,
                  side: BorderSide(color: colors.emergencyRed.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),

        const SizedBox(height: 10),

        // Category Filter Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildCategoryPill(
                label: 'All (${StudioAction.values.length})',
                isSelected: _selectedCategory == null,
                onTap: () => setState(() => _selectedCategory = null),
                colors: colors,
              ),
              ...StudioActionCategory.values.map((cat) {
                final count = StudioAction.values.where((a) => a.category == cat).length;
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: _buildCategoryPill(
                    label: '${cat.label} ($count)',
                    isSelected: _selectedCategory == cat,
                    onTap: () => setState(() => _selectedCategory = cat),
                    icon: cat.icon,
                    colors: colors,
                  ),
                );
              }),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // Action Items List
        Expanded(
          child: actions.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.keyboard_outlined, size: 36, color: colors.textMuted),
                      const SizedBox(height: 8),
                      Text(
                        'No actions match "$_searchFilter"',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: actions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final action = actions[idx];
                    return _ActionBindingCard(
                      action: action,
                      controller: controller,
                      onEditBinding: () => _openKeyRecorderDialog(context, action),
                      onResetDefault: () {
                        setState(() {
                          controller.resetToDefault(action);
                          widget.onShortcutsSaved(controller.toRawJson());
                        });
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCategoryPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
    required StudioPalette colors,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? colors.lime.withValues(alpha: 0.15) : colors.subPanel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? colors.lime : colors.borderLight,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: isSelected ? colors.lime : colors.textSecondary,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? colors.lime : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openKeyRecorderDialog(BuildContext context, StudioAction action) async {
    final result = await KeyBindingRecorderDialog.showResult(
      context: context,
      action: action,
      controller: widget.shortcutController,
    );

    if (result != null && mounted) {
      setState(() {
        if (result.cleared) {
          widget.shortcutController.clearBindings(action);
        } else if (result.swapWith != null) {
          widget.shortcutController.swapBindings(action, result.swapWith!);
        } else if (result.binding != null) {
          widget.shortcutController.reassignBinding(action, result.binding!);
        }
        widget.onShortcutsSaved(
          widget.shortcutController.isAnyCustomized
              ? widget.shortcutController.toRawJson()
              : null,
        );
      });
    }
  }

  Future<void> _confirmResetAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Keybindings?'),
        content: const Text(
          'This will revert all customized shortcuts back to factory studio defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.studioColors.emergencyRed,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() {
        widget.shortcutController.resetAllToDefaults();
        widget.onShortcutsSaved(null);
      });
    }
  }
}

class _ActionBindingCard extends StatelessWidget {
  final StudioAction action;
  final ShortcutController controller;
  final VoidCallback onEditBinding;
  final VoidCallback onResetDefault;

  const _ActionBindingCard({
    required this.action,
    required this.controller,
    required this.onEditBinding,
    required this.onResetDefault,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final bindings = controller.getBindings(action);
    final isCustomized = controller.isCustomized(action);

    // Check if any binding conflicts with another action
    StudioAction? conflictingAction;
    for (final b in bindings) {
      final conflict = controller.findConflict(b, excludingAction: action);
      if (conflict != null) {
        conflictingAction = conflict;
        break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: conflictingAction != null
              ? colors.accentAmber.withValues(alpha: 0.6)
              : colors.borderLight,
        ),
      ),
      child: Row(
        children: [
          // Category Icon
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: colors.subPanel,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(action.category.icon, size: 16, color: colors.lime),
          ),
          const SizedBox(width: 10),

          // Action Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      action.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (isCustomized) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: colors.lime.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Custom',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: colors.lime,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  action.description,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (conflictingAction != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 12, color: colors.accentAmber),
                      const SizedBox(width: 4),
                      Text(
                        'Conflicts with: ${conflictingAction.label}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colors.accentAmber,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Shortcut Keycaps
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (bindings.isEmpty)
                Text(
                  'Unassigned',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: colors.textMuted,
                  ),
                )
              else
                Wrap(
                  spacing: 4,
                  children: bindings.map((b) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.subPanel,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.borderLight),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            offset: const Offset(0, 1),
                            blurRadius: 1,
                          ),
                        ],
                      ),
                      child: Text(
                        b.displayLabel(),
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              const SizedBox(width: 8),

              // Rebind Button
              IconButton(
                onPressed: onEditBinding,
                icon: const Icon(Icons.edit_rounded, size: 14),
                tooltip: 'Rebind shortcut...',
                style: IconButton.styleFrom(
                  backgroundColor: colors.subPanel,
                  minimumSize: const Size(26, 26),
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                    side: BorderSide(color: colors.borderLight),
                  ),
                ),
              ),

              // Reset to Default button
              if (isCustomized) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onResetDefault,
                  icon: const Icon(Icons.restore_rounded, size: 14),
                  tooltip: 'Reset to default',
                  style: IconButton.styleFrom(
                    foregroundColor: colors.textSecondary,
                    minimumSize: const Size(26, 26),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Result returned by [KeyBindingRecorderDialog.showResult].
class KeyBindingRecorderResult {
  final ShortcutBinding? binding;
  final bool cleared;
  final StudioAction? swapWith;

  const KeyBindingRecorderResult({
    this.binding,
    this.cleared = false,
    this.swapWith,
  });
}

/// Interactive Key Recording Dialog capturing `HardwareKeyboard` key events.
class KeyBindingRecorderDialog extends StatefulWidget {
  final StudioAction action;
  final ShortcutController controller;

  const KeyBindingRecorderDialog({
    super.key,
    required this.action,
    required this.controller,
  });

  static Future<ShortcutBinding?> show({
    required BuildContext context,
    required StudioAction action,
    required ShortcutController controller,
  }) async {
    final res = await showResult(
      context: context,
      action: action,
      controller: controller,
    );
    return res?.binding;
  }

  static Future<KeyBindingRecorderResult?> showResult({
    required BuildContext context,
    required StudioAction action,
    required ShortcutController controller,
  }) {
    return showDialog<KeyBindingRecorderResult>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => KeyBindingRecorderDialog(
        action: action,
        controller: controller,
      ),
    );
  }

  @override
  State<KeyBindingRecorderDialog> createState() => _KeyBindingRecorderDialogState();
}

class _KeyBindingRecorderDialogState extends State<KeyBindingRecorderDialog> {
  ShortcutBinding? _capturedBinding;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    final primary = widget.controller.getPrimaryBinding(widget.action);
    if (primary != null) {
      _capturedBinding = primary;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop(null);
      return;
    }
    final binding = ShortcutBinding.capture(event);
    if (binding != null) setState(() => _capturedBinding = binding);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final isReserved = _capturedBinding?.isReservedForQuickJump ?? false;
    final conflict = (!isReserved && _capturedBinding != null)
        ? widget.controller.findConflict(
            _capturedBinding!,
            excludingAction: widget.action,
          )
        : null;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        _handleKeyEvent(event);
        return KeyEventResult.handled;
      },
      child: Dialog(
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.borderLight),
        ),
        child: Container(
          width: 440,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Icon(Icons.keyboard_rounded, color: colors.lime, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Rebind: ${widget.action.label}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Press the desired key combination on your keyboard (e.g. Ctrl+Shift+N, Space, or F5). Press Esc to cancel.',
                style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
              ),

              const SizedBox(height: 20),

              // Visual Key Capture Box
              Container(
                height: 70,
                decoration: BoxDecoration(
                  color: colors.subPanel,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (isReserved || conflict != null)
                        ? colors.accentAmber
                        : (_capturedBinding != null ? colors.lime : colors.borderLight),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: _capturedBinding == null
                    ? Text(
                        'Listening for key combination...',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: colors.textMuted,
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: colors.card,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: colors.borderLight),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              offset: const Offset(0, 2),
                              blurRadius: 3,
                            ),
                          ],
                        ),
                        child: Text(
                          _capturedBinding!.displayLabel(),
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
              ),

              if (isReserved) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.accentAmber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.accentAmber.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 16, color: colors.accentAmber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_capturedBinding!.displayLabel()} is reserved for Quick Jump. Choose another key.',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.accentAmber,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (conflict != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.accentAmber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.accentAmber.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 16, color: colors.accentAmber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Warning: This shortcut is currently used by "${conflict.label}". Saving will reassign it to "${widget.action.label}".',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.accentAmber,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Actions Footer
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(
                      const KeyBindingRecorderResult(cleared: true),
                    ),
                    child: Text(
                      'Clear / Unassign',
                      style: TextStyle(color: colors.emergencyRed, fontSize: 12),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    child: Text(
                      'Cancel',
                      style: TextStyle(color: colors.textSecondary),
                    ),
                  ),
                  if (conflict != null) ...[
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(
                        KeyBindingRecorderResult(swapWith: conflict),
                      ),
                      child: const Text('Swap Keys'),
                    ),
                  ],
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: (_capturedBinding != null && !isReserved)
                        ? () => Navigator.of(context).pop(
                            KeyBindingRecorderResult(binding: _capturedBinding),
                          )
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: const Color(0xFF0F172A),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: const Text('Save Keybinding'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
