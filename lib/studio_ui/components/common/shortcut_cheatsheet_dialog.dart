import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/shortcuts/shortcut_controller.dart';
import '../../../core/shortcuts/studio_action.dart';
import '../../../core/theme/studio_theme.dart';
import 'keyboard_shortcut_tag.dart';
import 'studio_button.dart';
import 'studio_primitives.dart';

/// Live keyboard shortcuts cheat-sheet overlay for operators.
///
/// Reflects customized bindings from [ShortcutController] in real time,
/// supports instant filtering, and offers a direct jump to Settings → Shortcuts.
class ShortcutCheatsheetDialog extends StatefulWidget {
  final ShortcutController controller;
  final VoidCallback? onOpenShortcutSettings;

  const ShortcutCheatsheetDialog({
    super.key,
    required this.controller,
    this.onOpenShortcutSettings,
  });

  static Future<void> show({
    required BuildContext context,
    required ShortcutController controller,
    VoidCallback? onOpenShortcutSettings,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => ShortcutCheatsheetDialog(
        controller: controller,
        onOpenShortcutSettings: onOpenShortcutSettings,
      ),
    );
  }

  @override
  State<ShortcutCheatsheetDialog> createState() =>
      _ShortcutCheatsheetDialogState();
}

class _ShortcutCheatsheetDialogState extends State<ShortcutCheatsheetDialog> {
  String _query = '';

  bool _matches(StudioAction action) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (action.label.toLowerCase().contains(q)) return true;
    if (action.description.toLowerCase().contains(q)) return true;
    if (action.category.label.toLowerCase().contains(q)) return true;
    return widget.controller
        .getBindings(action)
        .any((b) => b.displayLabel().toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
          child: StudioDialogFrame(
            title: 'Keyboard Shortcuts Cheat Sheet',
            child: ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                final categories = StudioActionCategory.values
                    .map(
                      (cat) => (
                        cat,
                        StudioAction.values
                            .where((a) => a.category == cat && _matches(a))
                            .toList(),
                      ),
                    )
                    .where((entry) => entry.$2.isNotEmpty)
                    .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Filter shortcuts by action or key...',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 18,
                              ),
                              isDense: true,
                              filled: true,
                              fillColor: colors.card,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: colors.borderLight,
                                ),
                              ),
                            ),
                            onChanged: (v) => setState(() => _query = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (widget.onOpenShortcutSettings != null)
                          StudioButton(
                            label: 'Customize in Settings',
                            dense: true,
                            icon: Icons.tune_rounded,
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenShortcutSettings!();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Built-in global triggers banner
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.subPanel,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Quick Jump',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const KeyboardShortcutTag('Ctrl+K / ⌘K'),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Shortcuts Cheat Sheet',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const KeyboardShortcutTag('F1 / ?'),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Clear Cue Emphasis',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const KeyboardShortcutTag('Esc'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: categories.isEmpty
                          ? Center(
                              child: Text(
                                'No shortcuts match "$_query"',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: categories.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, idx) {
                                final (category, actions) = categories[idx];
                                return _buildCategoryCard(
                                  colors: colors,
                                  category: category,
                                  actions: actions,
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'Press Esc to close',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                        const Spacer(),
                        StudioButton(
                          label: 'Close',
                          dense: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryCard({
    required StudioThemeColors colors,
    required StudioActionCategory category,
    required List<StudioAction> actions,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(category.icon, size: 15, color: colors.lime),
              const SizedBox(width: 6),
              Text(
                category.label.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) Divider(height: 10, color: colors.borderLight),
            _buildActionRow(colors, actions[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildActionRow(StudioThemeColors colors, StudioAction action) {
    final bindings = widget.controller.getBindings(action);
    final label = action == StudioAction.globalSearch
        ? 'Library Search'
        : action.label;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: colors.textPrimary),
          ),
        ),
        const SizedBox(width: 10),
        if (bindings.isEmpty)
          Text(
            'Unassigned',
            style: TextStyle(
              fontSize: 10.5,
              fontStyle: FontStyle.italic,
              color: colors.textMuted,
            ),
          )
        else
          Wrap(
            spacing: 4,
            children: [
              for (final b in bindings) KeyboardShortcutTag(b.displayLabel()),
            ],
          ),
      ],
    );
  }
}
