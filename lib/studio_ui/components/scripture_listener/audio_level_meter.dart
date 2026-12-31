import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';

/// `RepaintBoundary`-isolated live RMS audio level bar with zone coloring
/// (muted silent, green good, red hot/clip-guard) and zero-drop telemetry.
class AudioLevelMeter extends StatelessWidget {
  final double rms;
  final int droppedSamples;
  final bool listening;

  const AudioLevelMeter({
    super.key,
    required this.rms,
    required this.droppedSamples,
    required this.listening,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    // Map typical speech RMS (0.0 .. 0.35) smoothly onto 0.0 .. 1.0
    final level = listening ? (rms / 0.35).clamp(0.0, 1.0) : 0.0;

    final Color barColor;
    if (!listening || rms < 0.01) {
      barColor = palette.textMuted;
    } else if (rms >= 0.55) {
      barColor = palette.live;
    } else {
      barColor = palette.ok;
    }

    return RepaintBoundary(
      child: Row(
        children: [
          Icon(
            listening ? Icons.mic_rounded : Icons.mic_off_rounded,
            size: 14,
            color: listening ? barColor : palette.textMuted,
          ),
          const SizedBox(width: StudioSpacing.xs),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(StudioRadii.pill),
              child: Container(
                height: 6,
                color: palette.border.withValues(alpha: 0.45),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 110),
                  curve: Curves.easeOut,
                  widthFactor: level,
                  child: Container(
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: BorderRadius.circular(StudioRadii.pill),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: StudioSpacing.sm),
          Text(
            droppedSamples == 0 ? '0 drops' : '$droppedSamples drops',
            style: TextStyle(
              color: droppedSamples == 0 ? palette.textMuted : palette.error,
              fontSize: 10.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
