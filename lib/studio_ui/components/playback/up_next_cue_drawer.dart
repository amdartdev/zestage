import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/service_playlist.dart';

/// Compact cue preview strip showing upcoming slide or service agenda item.
class UpNextCueDrawer extends StatelessWidget {
  final PlaylistItem? currentItem;
  final int activeSlideIndex;
  final VoidCallback onAdvanceNext;

  const UpNextCueDrawer({
    super.key,
    required this.currentItem,
    required this.activeSlideIndex,
    required this.onAdvanceNext,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final hasCurrentItem =
        currentItem != null && currentItem!.slides.isNotEmpty;
    final nextSlideIndex = activeSlideIndex + 1;
    final hasNextSlide =
        hasCurrentItem && nextSlideIndex < currentItem!.slides.length;

    String upNextThumbText;
    String upNextTitle;
    String upNextSubtitle;

    if (!hasCurrentItem) {
      upNextThumbText = '--';
      upNextTitle = 'No upcoming slide';
      upNextSubtitle = 'Select or add an item to begin';
    } else if (hasNextSlide) {
      final nextSlide = currentItem!.slides[nextSlideIndex];
      upNextThumbText = nextSlide.body.split('\n').take(2).join('\n');
      upNextTitle = currentItem!.title;
      upNextSubtitle =
          'Slide ${nextSlideIndex + 1} of ${currentItem!.slides.length}';
    } else {
      upNextThumbText = 'End of item';
      upNextTitle = currentItem!.title;
      upNextSubtitle =
          'Final slide (${currentItem!.slides.length} of ${currentItem!.slides.length})';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderLight),
        boxShadow: [
          BoxShadow(
            color: colors.isDark
                ? Colors.black.withValues(alpha: 0.25)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Mini Thumbnail Preview
          Container(
            width: 58,
            height: 38,
            decoration: BoxDecoration(
              color: colors.isDark
                  ? const Color(0xFF0A2014)
                  : const Color(0xFF253F2C),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: colors.isDark
                    ? const Color(0xFF1E4830)
                    : const Color(0xFF3B5B43),
              ),
            ),
            padding: const EdgeInsets.all(4),
            child: Center(
              child: Text(
                upNextThumbText,
                style: const TextStyle(
                  fontSize: 7,
                  color: Colors.white70,
                  height: 1.1,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Label, Title & Subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'UP NEXT',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.textSecondary,
                  ),
                ),
                Text(
                  upNextTitle,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  upNextSubtitle,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Next Cue Advance Button (with ⌘→ shortcut badge)
          OutlinedButton(
            onPressed: hasCurrentItem ? onAdvanceNext : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: colors.subPanel,
              side: BorderSide(color: colors.borderLight),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              minimumSize: const Size(60, 32),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Next',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '⌘→',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
