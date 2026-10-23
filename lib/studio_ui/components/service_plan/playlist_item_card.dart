import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';

/// Draggable card representing an individual service agenda item (Song, Scripture, Media).
class PlaylistItemCard extends StatelessWidget {
  final PlaylistItem item;
  final int index;
  final bool isSelected;
  final bool isLiveOnAir;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const PlaylistItemCard({
    super.key,
    required this.item,
    required this.index,
    required this.isSelected,
    this.isLiveOnAir = false,
    required this.onTap,
    this.onDelete,
  });

  IconData get _categoryIcon {
    switch (item.category) {
      case SlideCategory.song:
        return Icons.music_note_rounded;
      case SlideCategory.bible:
        return Icons.menu_book_rounded;
      case SlideCategory.announcement:
        return Icons.campaign_rounded;
      case SlideCategory.custom:
        return Icons.slideshow_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.deepGreen
              : (colors.isDark ? const Color(0xFF141D28) : colors.card),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? colors.lime : colors.borderLight,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: colors.lime.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // Drag handle grip dots
            Icon(
              Icons.drag_indicator,
              size: 16,
              color: colors.textMuted,
            ),
            const SizedBox(width: 6),

            // Category Icon box
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isSelected
                    ? (colors.isDark ? const Color(0xFF183925) : colors.bannerGreen)
                    : (colors.isDark ? const Color(0xFF1C2837) : colors.subPanel),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? colors.lime.withValues(alpha: 0.3)
                      : Colors.transparent,
                ),
              ),
              child: Icon(
                _categoryIcon,
                size: 16,
                color: isSelected
                    ? (colors.isDark ? colors.lime : const Color(0xFF15803D))
                    : colors.textSecondary,
              ),
            ),
            const SizedBox(width: 10),

            // Title & Subtitle Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected
                          ? (colors.isDark ? Colors.white : colors.textPrimary)
                          : colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.subtitle} • ${item.slides.length} slides',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isSelected
                          ? (colors.isDark ? const Color(0xFF86EFAC) : const Color(0xFF166534))
                          : colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            // Live On-Air indicator or delete button
            if (isLiveOnAir)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.lime,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: colors.limeDark,
                  ),
                ),
              )
            else if (onDelete != null)
              IconButton(
                icon: Icon(
                  Icons.close,
                  size: 14,
                  color: colors.textMuted,
                ),
                splashRadius: 14,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                onPressed: onDelete,
              ),
          ],
        ),
      ),
    );
  }
}
