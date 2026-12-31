import 'package:material_ui/material_ui.dart';
import 'package:scripture_listener/scripture_listener.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/studio_button.dart';
import '../common/studio_status_badge.dart';

/// Immutable UI model for a detected scripture suggestion card.
class LiveScriptureCandidate {
  final String id;
  final String reference;
  final ScriptureMatchKind kind;
  final ScriptureConfidenceBand band;
  final double confidence;
  final String? previewText;
  final DateTime detectedAt;
  final bool wasAutoProjected;

  const LiveScriptureCandidate({
    required this.id,
    required this.reference,
    required this.kind,
    required this.band,
    required this.confidence,
    this.previewText,
    required this.detectedAt,
    this.wasAutoProjected = false,
  });

  LiveScriptureCandidate copyWith({bool? wasAutoProjected}) =>
      LiveScriptureCandidate(
        id: id,
        reference: reference,
        kind: kind,
        band: band,
        confidence: confidence,
        previewText: previewText,
        detectedAt: detectedAt,
        wasAutoProjected: wasAutoProjected ?? this.wasAutoProjected,
      );
}

/// Focused suggestion card with a subtle reduced-motion-aware entry transition,
/// hover highlight, confidence badge, and 1-click Preview / Go Live / + Plan actions.
class ScriptureSuggestionCard extends StatefulWidget {
  final LiveScriptureCandidate candidate;
  final VoidCallback onPreview;
  final VoidCallback onGoLive;
  final VoidCallback? onAddToPlan;

  const ScriptureSuggestionCard({
    super.key,
    required this.candidate,
    required this.onPreview,
    required this.onGoLive,
    this.onAddToPlan,
  });

  @override
  State<ScriptureSuggestionCard> createState() =>
      _ScriptureSuggestionCardState();
}

class _ScriptureSuggestionCardState extends State<ScriptureSuggestionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final c = widget.candidate;
    final pct = (c.confidence * 100).round();

    final (badgeLabel, badgeStatus) = switch (c.kind) {
      ScriptureMatchKind.exactReference => (
        '$pct% EXACT',
        StudioBadgeStatus.ok,
      ),
      ScriptureMatchKind.contextualFollowUp => (
        '$pct% FOLLOW-UP',
        StudioBadgeStatus.telemetry,
      ),
      ScriptureMatchKind.chapterReference => (
        '$pct% CHAPTER',
        StudioBadgeStatus.accent,
      ),
      ScriptureMatchKind.indirectQuote =>
        c.band == ScriptureConfidenceBand.confident
            ? ('$pct% MATCH', StudioBadgeStatus.accent)
            : ('$pct% MAYBE', StudioBadgeStatus.neutral),
    };

    final card = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(StudioSpacing.sm),
        decoration: BoxDecoration(
          color: _hovered ? palette.card : palette.subPanel,
          borderRadius: BorderRadius.circular(StudioRadii.md),
          border: Border.all(
            color: c.wasAutoProjected
                ? palette.liveBorder
                : _hovered
                    ? palette.accentAmber.withValues(alpha: 0.65)
                    : palette.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    c.reference,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: StudioSpacing.xs),
                if (c.wasAutoProjected) ...[
                  const StudioStatusBadge(
                    label: 'AUTO-LIVE',
                    status: StudioBadgeStatus.live,
                  ),
                  const SizedBox(width: 4),
                ],
                StudioStatusBadge(label: badgeLabel, status: badgeStatus),
              ],
            ),
            if (c.previewText != null && c.previewText!.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                c.previewText!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: StudioSpacing.sm),
            Row(
              children: [
                StudioButton(
                  label: 'Preview',
                  icon: Icons.visibility_outlined,
                  dense: true,
                  variant: StudioButtonVariant.secondary,
                  onPressed: widget.onPreview,
                ),
                const SizedBox(width: StudioSpacing.xs),
                StudioButton(
                  label: 'Go Live',
                  icon: Icons.sensors_rounded,
                  dense: true,
                  variant: StudioButtonVariant.danger,
                  onPressed: widget.onGoLive,
                ),
                if (widget.onAddToPlan != null) ...[
                  const Spacer(),
                  StudioButton(
                    icon: Icons.playlist_add_rounded,
                    tooltip: 'Add to Service Plan',
                    dense: true,
                    variant: StudioButtonVariant.ghost,
                    onPressed: widget.onAddToPlan,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );

    if (reducedMotion) return card;

    // Subtle 180ms fade + 6px vertical settle when a new suggestion arrives
    return TweenAnimationBuilder<double>(
      key: ValueKey('anim-${c.id}'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1.0 - t) * 6.0),
          child: child,
        ),
      ),
      child: card,
    );
  }
}
