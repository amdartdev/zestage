import 'package:material_ui/material_ui.dart';
import '../../../core/theme/studio_theme.dart';

/// Segmented tab selector switching between Songs, Sermon Decks, and Scripture catalogs.
/// Prevents layout overflow by dynamically adapting tab labels and using flexible layout.
class ContentFilterTabBar extends StatelessWidget {
  final int selectedTabIndex;
  final int songsCount;
  final int sermonDecksCount;
  final int scriptureCount;
  final ValueChanged<int> onTabSelected;

  const ContentFilterTabBar({
    super.key,
    required this.selectedTabIndex,
    required this.songsCount,
    this.sermonDecksCount = 0,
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
              label: 'Sermon Decks',
              count: sermonDecksCount,
              isSelected: selectedTabIndex == 1,
              onTap: () => onTabSelected(1),
            ),
          ),
          Expanded(
            child: _TabItem(
              label: 'Scripture',
              count: scriptureCount,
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
                  fontSize: 11.0,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? colors.textPrimary
                      : colors.textSecondary.withValues(alpha: 0.8),
                ),
              ),
            ),
            if (count != null && count! > 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.lime.withValues(alpha: 0.15)
                      : colors.border.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  count! > 999 ? '999+' : count.toString(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? colors.lime
                        : colors.textSecondary.withValues(alpha: 0.7),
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
