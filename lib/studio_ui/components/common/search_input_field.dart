import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import 'keyboard_shortcut_tag.dart';

/// Uniform dark search input with magnifying glass prefix, clear button,
/// and keyboard accelerator keycap.
class SearchInputField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final String? shortcutHint;
  final FocusNode? focusNode;

  const SearchInputField({
    super.key,
    required this.controller,
    this.hintText = 'Search...',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.shortcutHint = '⌘K',
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: colors.subPanel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Icon(
            Icons.search,
            size: 16,
            color: colors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: colors.textMuted,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isNotEmpty) {
                return IconButton(
                  icon: Icon(
                    Icons.close,
                    size: 14,
                    color: colors.textSecondary,
                  ),
                  splashRadius: 14,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 20,
                    minHeight: 20,
                  ),
                  onPressed: () {
                    controller.clear();
                    onClear?.call();
                    onChanged?.call('');
                  },
                );
              }
              if (shortcutHint != null) {
                return KeyboardShortcutTag(shortcutHint!);
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}
