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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF151E2A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: StudioColors.borderLight),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.schedule,
                  size: 14,
                  color: StudioColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  '$totalMinutes min',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: StudioColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  '•',
                  style: TextStyle(color: StudioColors.textMuted),
                ),
                const SizedBox(width: 8),
                Text(
                  '$itemCount items',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: StudioColors.textPrimary,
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
