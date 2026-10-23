import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../common/studio_status_badge.dart';

/// Header bar for the Run of Show panel displaying cumulative runtime and readiness tally.
class ServiceMetaHeader extends StatelessWidget {
  final int totalMinutes;
  final int itemCount;
  final String statusText;

  const ServiceMetaHeader({
    super.key,
    this.totalMinutes = 46,
    required this.itemCount,
    this.statusText = 'Ready',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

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
            Row(
              children: [
                Icon(
                  Icons.schedule,
                  size: 14,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  '$totalMinutes min',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '•',
                  style: TextStyle(color: colors.textMuted),
                ),
                const SizedBox(width: 8),
                Text(
                  '$itemCount items',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
            StudioStatusBadge(
              label: statusText,
              status: StudioBadgeStatus.ready,
              pulsingDot: true,
            ),
          ],
        ),
      ),
    );
  }
}
