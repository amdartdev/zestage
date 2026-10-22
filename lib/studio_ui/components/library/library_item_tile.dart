import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Reusable row tile displaying an index badge, primary title, subtitle,
/// and a quick-add trigger button.
class LibraryItemTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? badgeText;
  final IconData? leadingIcon;
  final VoidCallback onTap;
  final VoidCallback onAddPressed;

  const LibraryItemTile({
    super.key,
    required this.title,
    required this.subtitle,
    this.badgeText,
    this.leadingIcon,
    required this.onTap,
    required this.onAddPressed,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      hoverColor: StudioColors.cardHover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            // Leading Badge or Icon
            if (badgeText != null)
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: StudioColors.card,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: StudioColors.borderLight),
                ),
                child: Center(
                  child: Text(
                    badgeText!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ),
              )
            else if (leadingIcon != null)
              Icon(
                leadingIcon,
                size: 18,
                color: StudioColors.textMuted,
              ),
            const SizedBox(width: 10),

            // Text Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // Trailing Add Action
            IconButton(
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                size: 18,
                color: StudioColors.lime,
              ),
              splashRadius: 16,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              tooltip: 'Add to Run of Show',
              onPressed: onAddPressed,
            ),
          ],
        ),
      ),
    );
  }
}
