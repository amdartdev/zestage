import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import 'keyboard_shortcut_tag.dart';

/// Uniform dark search input with magnifying glass prefix, clear button,
/// and keyboard accelerator keycap.
class SearchInputField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final String? shortcutHint;

  const SearchInputField({
    super.key,
    required this.controller,
    this.hintText = 'Search...',
    this.onChanged,
    this.onClear,
    this.shortcutHint = '⌘K',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: StudioColors.subPanel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: StudioColors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          const Icon(
            Icons.search,
            size: 16,
            color: StudioColors.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(
                fontSize: 12.5,
                color: StudioColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  color: StudioColors.textMuted,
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
                  icon: const Icon(
                    Icons.close,
                    size: 14,
                    color: StudioColors.textSecondary,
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
