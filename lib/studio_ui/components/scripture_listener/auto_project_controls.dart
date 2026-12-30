import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/studio_status_badge.dart';

/// Shared, reusable Auto-Project + Base Confidence threshold control used in
/// both Settings → Live Transcription (expanded) and the Live Studio panel
/// (compact).
///
/// Defaults to OFF (never auto-project). When enabled, reveals the confidence
/// slider (`60%–100%`, default `90%`) with a smooth reduced-motion-aware
/// [AnimatedSize] transition.
class AutoProjectControls extends StatelessWidget {
  final bool enabled;
  final double minConfidence; // 0.60 .. 1.00
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<double> onConfidenceChanged;
  final bool autoProjectFollowUps;
  final ValueChanged<bool>? onAutoProjectFollowUpsChanged;
  final bool compact;

  const AutoProjectControls({
    super.key,
    required this.enabled,
    required this.minConfidence,
    required this.onEnabledChanged,
    required this.onConfidenceChanged,
    this.autoProjectFollowUps = false,
    this.onAutoProjectFollowUpsChanged,
    this.compact = false,
  });

  String _thresholdDescription(int percent) {
    if (percent >= 90) {
      return 'Exact spoken references & near-verbatim quotes only.';
    }
    if (percent >= 75) {
      return 'Exact references plus strong paraphrased matches.';
    }
    return 'Aggressive: includes moderate indirect quote matches.';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final clamped = minConfidence.clamp(0.60, 1.00);
    final percent = (clamped * 100).round();

    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.all(compact ? StudioSpacing.sm : StudioSpacing.md),
      decoration: BoxDecoration(
        color: enabled
            ? palette.accentAmber.withValues(alpha: 0.08)
            : palette.subPanel,
        borderRadius: BorderRadius.circular(StudioRadii.md),
        border: Border.all(
          color: enabled
              ? palette.accentAmber.withValues(alpha: 0.55)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Auto-Project',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: compact ? 12.5 : 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: StudioSpacing.xs),
                        StudioStatusBadge(
                          label: enabled ? '≥ $percent%' : 'MANUAL ONLY',
                          status: enabled
                              ? StudioBadgeStatus.accent
                              : StudioBadgeStatus.neutral,
                        ),
                      ],
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 3),
                      Text(
                        enabled
                            ? 'Automatically sends matches to Live when confidence ≥ $percent% (3s anti-flicker cooldown; paused during Blackout/Clear).'
                            : 'Never auto-project. Detected scriptures wait in the tray for 1-click Preview or Go Live.',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Switch(
                key: ValueKey(
                  compact
                      ? 'live-auto-project-switch'
                      : 'settings-auto-project-switch',
                ),
                value: enabled,
                onChanged: onEnabledChanged,
              ),
            ],
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: enabled
                ? Padding(
                    padding: EdgeInsets.only(
                      top: compact ? StudioSpacing.xs : StudioSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Base Confidence Threshold',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: compact ? 11.5 : 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '$percent%',
                              style: TextStyle(
                                color: palette.accentAmber,
                                fontSize: compact ? 12 : 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: compact ? 3 : 4,
                            thumbShape: RoundSliderThumbShape(
                              enabledThumbRadius: compact ? 6 : 7,
                            ),
                            overlayShape: RoundSliderOverlayShape(
                              overlayRadius: compact ? 12 : 14,
                            ),
                          ),
                          child: Slider(
                            key: ValueKey(
                              compact
                                  ? 'live-auto-project-slider'
                                  : 'settings-auto-project-slider',
                            ),
                            value: clamped,
                            min: 0.60,
                            max: 1.00,
                            divisions: 8, // 5% steps: 60, 65, ..., 90, 95, 100
                            label: '$percent%',
                            onChanged: onConfidenceChanged,
                          ),
                        ),
                        Text(
                          _thresholdDescription(percent),
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 11,
                          ),
                        ),
                        SizedBox(
                          height: compact ? StudioSpacing.xs : StudioSpacing.sm,
                        ),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: palette.border.withValues(alpha: 0.6),
                        ),
                        SizedBox(
                          height: compact ? StudioSpacing.xs : StudioSpacing.sm,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Auto-project follow-up verses',
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: compact ? 11.5 : 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (!compact) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Automatically advance when the speaker says \'verse 16\' or \'next verse\' in the current chapter.',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: StudioSpacing.xs),
                            Transform.scale(
                              scale: compact ? 0.85 : 0.92,
                              alignment: Alignment.centerRight,
                              child: Switch(
                                key: ValueKey(
                                  compact
                                      ? 'live-auto-project-followups-switch'
                                      : 'settings-auto-project-followups-switch',
                                ),
                                value: autoProjectFollowUps,
                                onChanged: onAutoProjectFollowUpsChanged,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
