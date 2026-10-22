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

  Color get _backgroundColor {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return StudioColors.emergencyRed.withValues(alpha: 0.16);
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return StudioColors.deepGreen;
      case StudioBadgeStatus.selecting:
        return StudioColors.accentAmber.withValues(alpha: 0.18);
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return StudioColors.card;
    }
  }

  Color get _borderColor {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return StudioColors.emergencyRed;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return StudioColors.deepGreenBorder;
      case StudioBadgeStatus.selecting:
        return StudioColors.accentAmber;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return StudioColors.border;
    }
  }

  Color get _textColor {
    switch (widget.status) {
      case StudioBadgeStatus.live:
        return StudioColors.emergencyRed;
      case StudioBadgeStatus.onAir:
      case StudioBadgeStatus.ready:
        return StudioColors.lime;
      case StudioBadgeStatus.selecting:
        return StudioColors.accentAmber;
      case StudioBadgeStatus.preview:
      case StudioBadgeStatus.idle:
        return StudioColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: BoxDecoration(
        color: _backgroundColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _borderColor, width: 1),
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
                  color: _textColor,
                  boxShadow: [
                    BoxShadow(
                      color: _textColor.withValues(alpha: 0.6),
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
              color: _textColor,
            ),
          ),
        ],
      ),
    );
  }
}
