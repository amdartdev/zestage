import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Segmented tab selector switching between Songs, Scripture, and Media catalogs.
/// Prevents layout overflow by dynamically adapting tab labels and using flexible layout.
class ContentFilterTabBar extends StatelessWidget {
  final int selectedTabIndex;
  final int songsCount;
  final int scriptureCount;
  final ValueChanged<int> onTabSelected;

  const ContentFilterTabBar({
    super.key,
    required this.selectedTabIndex,
    required this.songsCount,
    required this.scriptureCount,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: _TabItem(
              label: 'Songs',
              count: songsCount,
              isSelected: selectedTabIndex == 0,
              onTap: () => onTabSelected(0),
            ),
          ),
          Expanded(
            child: _TabItem(
              label: 'Scripture',
              count: scriptureCount,
              isSelected: selectedTabIndex == 1,
              onTap: () => onTabSelected(1),
            ),
          ),
          Expanded(
            child: _TabItem(
              label: 'Media',
              count: null,
              isSelected: selectedTabIndex == 2,
              onTap: () => onTabSelected(2),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  final String label;
  final int? count;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabItem({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? colors.lime : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? colors.textPrimary
                      : colors.textSecondary,
                ),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.deepGreen
                      : (colors.isDark ? colors.card : colors.subPanel),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count! > 99 ? '99+' : '$count',
                  style: TextStyle(
                    fontSize: 9.0,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? (colors.isDark ? colors.lime : const Color(0xFF15803D))
                        : colors.textMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
