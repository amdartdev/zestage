import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';

enum StudioBadgeStatus {
  live,
  onAir,
  ready,
  preview,
  selecting,
  idle,
  accent,
  telemetry,
  neutral,
  ok,
}

/// Compact broadcast status pill using MOTION 1 (static crisp indicator dot,
/// zero idle pulsing loops).
class StudioStatusBadge extends StatelessWidget {
  final String label;
  final StudioBadgeStatus status;
  final bool showDot;
  final bool mono;

  const StudioStatusBadge({
    super.key,
    required this.label,
    required this.status,
    bool pulsingDot = false,
    bool? showDot,
    this.mono = true,
  }) : showDot = showDot ?? pulsingDot;

  Color _backgroundColor(StudioPalette colors) {
    switch (status) {
      case StudioBadgeStatus.live:
        return colors.liveSoft;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
      case StudioBadgeStatus.ok:
        return colors.okSoft;
      case StudioBadgeStatus.selecting:
      case StudioBadgeStatus.accent:
        return colors.accentSoft;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.telemetry:
        return colors.telemetrySoft;
      case StudioBadgeStatus.idle:
      case StudioBadgeStatus.neutral:
        return colors.subPanel;
    }
  }

  Color _borderColor(StudioPalette colors) {
    switch (status) {
      case StudioBadgeStatus.live:
        return colors.liveBorder;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
      case StudioBadgeStatus.ok:
        return colors.ok.withValues(alpha: 0.45);
      case StudioBadgeStatus.selecting:
      case StudioBadgeStatus.accent:
        return colors.accentBorder;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.telemetry:
        return colors.telemetryBorder;
      case StudioBadgeStatus.idle:
      case StudioBadgeStatus.neutral:
        return colors.border;
    }
  }

  Color _textColor(StudioPalette colors) {
    switch (status) {
      case StudioBadgeStatus.live:
        return colors.liveSoftText;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
      case StudioBadgeStatus.ok:
        return colors.ok;
      case StudioBadgeStatus.selecting:
      case StudioBadgeStatus.accent:
        return colors.accent;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.telemetry:
        return colors.telemetry;
      case StudioBadgeStatus.idle:
      case StudioBadgeStatus.neutral:
        return colors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioPalette;
    final bgColor = _backgroundColor(colors);
    final borderColor = _borderColor(colors);
    final textColor = _textColor(colors);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(StudioRadii.xs),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: textColor,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label.toUpperCase(),
            style: (mono
                    ? StudioTypography.telemetry
                    : const TextStyle(
                        fontFamily: 'Geist',
                        fontFamilyFallback: ['Segoe UI'],
                      ))
                .copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: textColor,
                ),
          ),
        ],
      ),
    );
  }
}
