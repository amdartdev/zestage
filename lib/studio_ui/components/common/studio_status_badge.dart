import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

enum StudioBadgeStatus {
  live,
  onAir,
  ready,
  preview,
  selecting,
  idle,
}

/// Compact broadcast status pill with optional pulsing indicator.
class StudioStatusBadge extends StatefulWidget {
  final String label;
  final StudioBadgeStatus status;
  final bool pulsingDot;

  const StudioStatusBadge({
    super.key,
    required this.label,
    required this.status,
    this.pulsingDot = false,
  });

  @override
  State<StudioStatusBadge> createState() => _StudioStatusBadgeState();
}

class _StudioStatusBadgeState extends State<StudioStatusBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _pulseAnimation = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.pulsingDot) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(StudioStatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulsingDot != oldWidget.pulsingDot) {
      if (widget.pulsingDot) {
        _pulseController.repeat(reverse: true);
      } else {
        _pulseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _backgroundColor(StudioPalette colors) {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return colors.emergencyRed.withValues(alpha: 0.16);
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return colors.deepGreen;
      case StudioBadgeStatus.selecting:
        return colors.accentAmber.withValues(alpha: 0.18);
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return colors.card;
    }
  }

  Color _borderColor(StudioPalette colors) {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return colors.emergencyRed;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return colors.deepGreenBorder;
      case StudioBadgeStatus.selecting:
        return colors.accentAmber;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return colors.border;
    }
  }

  Color _textColor(StudioPalette colors) {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return colors.emergencyRed;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return colors.isDark ? colors.lime : const Color(0xFF15803D);
      case StudioBadgeStatus.selecting:
        return colors.accentAmber;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return colors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final bgColor = _backgroundColor(colors);
    final borderColor = _borderColor(colors);
    final textColor = _textColor(colors);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.pulsingDot) ...[
            FadeTransition(
              opacity: _pulseAnimation,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: textColor,
                  boxShadow: [
                    BoxShadow(
                      color: textColor.withValues(alpha: 0.6),
                      blurRadius: 4,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            widget.label.toUpperCase(),
            style: TextStyle(
              fontSize: 9.5,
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
