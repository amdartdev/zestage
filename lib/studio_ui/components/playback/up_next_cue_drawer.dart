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
    final nextSlideIndex = activeSlideIndex + 1;
    String upNextThumbText = 'End of section';
    String upNextTitle = currentItem?.title ?? 'End of Service';
    String upNextSubtitle = 'Ready for benediction';

    if (currentItem != null && nextSlideIndex < currentItem!.slides.length) {
      final nextSlide = currentItem!.slides[nextSlideIndex];
      upNextThumbText = nextSlide.body.split('\n').take(2).join('\n');
      upNextTitle = currentItem!.title;
      upNextSubtitle =
          'Slide ${nextSlideIndex + 1} of ${currentItem!.slides.length}';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderLight),
      ),
      child: Row(
        children: [
          // Thumbnail Preview
          Container(
            width: 70,
            height: 40,
            decoration: BoxDecoration(
              color: colors.subPanel,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: colors.borderLight),
            ),
            padding: const EdgeInsets.all(4),
            child: Center(
              child: Text(
                upNextThumbText,
                style: TextStyle(
                  fontSize: 7.5,
                  color: colors.textMuted,
                  height: 1.1,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Label & Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'UP NEXT',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colors.lime,
                  ),
                ),
                Text(
                  upNextTitle,
                  style: TextStyle(
                    fontSize: 12.5,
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

          // Fast Forward Action Button
          IconButton(
            onPressed: onAdvanceNext,
            icon: Icon(
              Icons.fast_forward_rounded,
              color: colors.lime,
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: colors.deepGreen,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: colors.deepGreenBorder),
              ),
            ),
            tooltip: 'Advance to Next Cue',
          ),
        ],
      ),
    );
  }
}
