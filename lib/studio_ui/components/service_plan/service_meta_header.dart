import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/studio_status_badge.dart';

/// Header bar for the Run of Show panel displaying item/slide tally and readiness state.
class ServiceMetaHeader extends StatelessWidget {
  final int itemCount;
  final int totalSlideCount;
  final String? statusText;

  const ServiceMetaHeader({
    super.key,
    required this.itemCount,
    this.totalSlideCount = 0,
    this.statusText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final hasItems = itemCount > 0;
    final resolvedStatus = statusText ?? (hasItems ? 'Ready' : 'Empty');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: colors.isDark ? const Color(0xFF151E2A) : colors.panel,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.borderLight),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.format_list_numbered_rounded,
                    size: 13,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '$itemCount ${itemCount == 1 ? 'item' : 'items'} • $totalSlideCount ${totalSlideCount == 1 ? 'slide' : 'slides'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            StudioStatusBadge(
              label: resolvedStatus,
              status: hasItems
                  ? StudioBadgeStatus.ready
                  : StudioBadgeStatus.idle,
              pulsingDot: false,
            ),
          ],
        ),
      ),
    );
  }
}
