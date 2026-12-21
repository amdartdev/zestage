import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import 'studio_button.dart';
import 'studio_primitives.dart';
import 'studio_status_badge.dart';

/// Recessed `panel2` container for grouped toolbar controls (plan capsule,
/// output bus, panic strip, deck control clusters).
class StudioCapsule extends StatelessWidget {
  const StudioCapsule({
    super.key,
    required this.child,
    this.pill = false,
    this.padding = const EdgeInsets.all(3),
    this.borderColor,
    this.backgroundColor,
  });

  final Widget child;
  final bool pill;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor ?? palette.subPanel,
        borderRadius: BorderRadius.circular(
          pill ? StudioRadii.pill : StudioRadii.sm,
        ),
        border: Border.all(color: borderColor ?? palette.border),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

enum StudioCardTone { normal, selected, live, accent }

/// Standard interactive surface card replacing ad-hoc bordered containers.
class StudioCard extends StatelessWidget {
  const StudioCard({
    super.key,
    required this.child,
    this.tone = StudioCardTone.normal,
    this.radius = StudioRadii.lg,
    this.padding = const EdgeInsets.all(StudioSpacing.md),
    this.onTap,
  });

  final Widget child;
  final StudioCardTone tone;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final (Color fill, Color border, double borderWidth) = switch (tone) {
      StudioCardTone.normal => (palette.card, palette.border, 1.0),
      StudioCardTone.selected => (
        palette.telemetrySoft,
        palette.telemetry,
        1.5,
      ),
      StudioCardTone.live => (palette.card, palette.live, 2.0),
      StudioCardTone.accent => (palette.accentSoft, palette.accentBorder, 1.5),
    };
    final borderRadius = BorderRadius.circular(radius);
    return Material(
      color: fill,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: border, width: borderWidth),
      ),
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              hoverColor: palette.cardHover,
              borderRadius: borderRadius,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// Standardized bay/section header row with optional subtitle, badge, and actions.
class StudioSectionHeader extends StatelessWidget {
  const StudioSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.badge,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    Widget buildTitleCluster({required bool bounded}) {
      return Row(
        mainAxisSize: bounded ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: StudioSpacing.sm),
            badge!,
          ],
          if (subtitle != null) ...[
            const SizedBox(width: StudioSpacing.sm),
            Flexible(
              child: Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: StudioTypography.telemetry.copyWith(
                  color: palette.textMuted,
                ),
              ),
            ),
          ],
        ],
      );
    }

    if (trailing == null) {
      return buildTitleCluster(bounded: false);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) {
          return Row(
            children: [
              Expanded(child: buildTitleCluster(bounded: false)),
              const SizedBox(width: StudioSpacing.sm),
              trailing!,
            ],
          );
        }
        return SizedBox(
          width: constraints.maxWidth,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.xs,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: buildTitleCluster(bounded: true),
              ),
              trailing!,
            ],
          ),
        );
      },
    );
  }
}

enum StudioAlertTone { warning, error, info }

/// Inline semantic banner for booth alerts, shortcut conflicts, and safety guards.
class StudioAlertBanner extends StatelessWidget {
  const StudioAlertBanner({
    super.key,
    required this.message,
    this.label,
    this.tone = StudioAlertTone.warning,
    this.action,
  });

  final String message;
  final String? label;
  final StudioAlertTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final (Color bg, Color border, Color ink, IconData icon) = switch (tone) {
      StudioAlertTone.warning => (
        palette.accentSoft,
        palette.accentBorder,
        palette.accent,
        Icons.warning_amber_rounded,
      ),
      StudioAlertTone.error => (
        palette.liveSoft,
        palette.liveBorder,
        palette.liveSoftText,
        Icons.error_outline_rounded,
      ),
      StudioAlertTone.info => (
        palette.telemetrySoft,
        palette.telemetryBorder,
        palette.telemetry,
        Icons.info_outline_rounded,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(StudioRadii.sm),
        border: Border.all(color: border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: StudioSpacing.md,
          vertical: StudioSpacing.sm,
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: ink),
            const SizedBox(width: StudioSpacing.sm),
            if (label != null) ...[
              Text(
                label!,
                style: StudioTypography.telemetry.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: StudioSpacing.sm),
            ],
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textPrimary),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: StudioSpacing.sm),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Standardized empty state for bays, search results, and lists.
class StudioEmptyState extends StatelessWidget {
  const StudioEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(StudioSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: palette.textMuted),
            const SizedBox(height: StudioSpacing.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: StudioSpacing.xs),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: StudioSpacing.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Unified styled dropdown replacing hand-rolled DropdownButton wrappers.
class StudioDropdown<T> extends StatelessWidget {
  const StudioDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.isExpanded = false,
    this.dense = true,
    this.borderless = false,
    this.hint,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool isExpanded;
  final bool dense;
  final bool borderless;
  final Widget? hint;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: items,
        onChanged: onChanged,
        hint: hint,
        isDense: dense,
        isExpanded: isExpanded,
        dropdownColor: palette.elevated,
        iconEnabledColor: palette.textSecondary,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(fontSize: dense ? 12.5 : 13.5),
      ),
    );
    if (borderless) return dropdown;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.subPanel,
        borderRadius: BorderRadius.circular(StudioRadii.sm),
        border: Border.all(color: palette.border),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: StudioSpacing.sm,
          vertical: dense ? 3 : 6,
        ),
        child: dropdown,
      ),
    );
  }
}

enum StudioTallyTone { live, telemetry }

/// Toggleable broadcast output bus pill (`Projector`, `NDI`, `OBS :<port>`).
class StudioTallyButton extends StatelessWidget {
  const StudioTallyButton({
    super.key,
    required this.label,
    required this.active,
    required this.onPressed,
    this.tone = StudioTallyTone.telemetry,
    this.tooltip,
  });

  final String label;
  final bool active;
  final VoidCallback? onPressed;
  final StudioTallyTone tone;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final (Color fill, Color border, Color dot, Color ink) = !active
        ? (Colors.transparent, Colors.transparent, palette.textMuted, palette.textSecondary)
        : tone == StudioTallyTone.live
        ? (palette.liveSoft, palette.liveBorder, palette.live, palette.textPrimary)
        : (
            palette.telemetrySoft,
            palette.telemetryBorder,
            palette.telemetry,
            palette.textPrimary,
          );

    Widget button = TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 26)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) && !active) {
            return palette.cardHover;
          }
          return fill;
        }),
        foregroundColor: WidgetStatePropertyAll(ink),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: palette.telemetry, width: 2)
              : BorderSide(color: border),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StudioRadii.sm),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: StudioTypography.telemetry.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ],
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Animated MOTION 1 panic overlay stack for Blackout, Sanctuary Logo, and Clear
/// Text transitions. Respects `MediaQuery.disableAnimationsOf(context)`.
class PanicOverlayLayer extends StatelessWidget {
  const PanicOverlayLayer({
    super.key,
    required this.displayState,
    required this.child,
    this.brandLabel = 'ZESTAGE STUDIO',
  });

  final ScreenDisplayState displayState;
  final Widget child;
  final String brandLabel;

  @override
  Widget build(BuildContext context) {
    final duration = StudioMotion.duration(context, StudioMotion.fade);
    final isBlackout = displayState == ScreenDisplayState.blackScreen;
    final isLogo = displayState == ScreenDisplayState.logoScreen;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        IgnorePointer(
          ignoring: !isBlackout,
          child: AnimatedOpacity(
            duration: duration,
            curve: StudioMotion.curve,
            opacity: isBlackout ? 1.0 : 0.0,
            child: ColoredBox(
              color: StudioProjectionColors.canvas,
              child: Center(
                child: Text(
                  'PROJECTOR BLACKOUT',
                  style: StudioTypography.telemetry.copyWith(
                    color: StudioStageColors.secondary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          ignoring: !isLogo,
          child: AnimatedOpacity(
            duration: duration,
            curve: StudioMotion.curve,
            opacity: isLogo ? 1.0 : 0.0,
            child: ColoredBox(
              color: StudioProjectionColors.logo,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ZestageBrandMark(size: 32),
                    const SizedBox(height: StudioSpacing.sm),
                    Text(
                      brandLabel,
                      style: StudioTypography.telemetry.copyWith(
                        color: StudioProjectionColors.text,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Standardized confirmation dialog built on [StudioDialogFrame].
class StudioConfirmDialog extends StatelessWidget {
  const StudioConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => StudioConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    return StudioDialogFrame(
      title: title,
      maxWidth: 420,
      maxHeight: 220,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StudioButton(
            label: cancelLabel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: StudioSpacing.sm),
          StudioButton(
            label: confirmLabel,
            variant: destructive
                ? StudioButtonVariant.danger
                : StudioButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}

/// Reusable guarded-operation alert dialog built on [StudioDialogFrame] and
/// [StudioAlertBanner].
///
/// Presents a semantic tone icon, a clear summary of the operation the user is
/// about to carry out, and an optional scope/impact callout (e.g. warning that
/// editing a Bible cue modifies only the active cue/service plan).
class StudioOperationAlertDialog extends StatelessWidget {
  const StudioOperationAlertDialog({
    super.key,
    required this.title,
    required this.message,
    this.detailNote,
    this.detailLabel,
    this.tone = StudioAlertTone.warning,
    this.confirmLabel = 'Continue',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String? detailNote;
  final String? detailLabel;
  final StudioAlertTone tone;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String? detailNote,
    String? detailLabel,
    StudioAlertTone tone = StudioAlertTone.warning,
    String confirmLabel = 'Continue',
    String cancelLabel = 'Cancel',
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => StudioOperationAlertDialog(
        title: title,
        message: message,
        detailNote: detailNote,
        detailLabel: detailLabel,
        tone: tone,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final (Color ink, IconData icon) = switch (tone) {
      StudioAlertTone.warning => (palette.accent, Icons.warning_amber_rounded),
      StudioAlertTone.error => (palette.liveSoftText, Icons.error_outline_rounded),
      StudioAlertTone.info => (palette.telemetry, Icons.info_outline_rounded),
    };

    return StudioDialogFrame(
      title: title,
      maxWidth: 480,
      maxHeight: detailNote != null ? 300 : 240,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StudioButton(
            label: cancelLabel,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(width: StudioSpacing.sm),
          StudioButton(
            label: confirmLabel,
            variant: destructive
                ? StudioButtonVariant.danger
                : StudioButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 20, color: ink),
              ),
              const SizedBox(width: StudioSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          if (detailNote != null) ...[
            const SizedBox(height: StudioSpacing.md),
            StudioAlertBanner(
              label: detailLabel,
              message: detailNote!,
              tone: tone,
            ),
          ],
        ],
      ),
    );
  }
}

/// Standardized single-field text prompt dialog built on [StudioDialogFrame].
class StudioTextInputDialog extends StatefulWidget {
  const StudioTextInputDialog({
    super.key,
    required this.title,
    required this.prompt,
    required this.confirmLabel,
    this.initialValue = '',
    this.hintText,
  });

  final String title;
  final String prompt;
  final String confirmLabel;
  final String initialValue;
  final String? hintText;

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String prompt,
    required String confirmLabel,
    String initialValue = '',
    String? hintText,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => StudioTextInputDialog(
        title: title,
        prompt: prompt,
        confirmLabel: confirmLabel,
        initialValue: initialValue,
        hintText: hintText,
      ),
    );
  }

  @override
  State<StudioTextInputDialog> createState() => _StudioTextInputDialogState();
}

class _StudioTextInputDialogState extends State<StudioTextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return StudioDialogFrame(
      title: widget.title,
      maxWidth: 460,
      maxHeight: 240,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StudioButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(null),
          ),
          const SizedBox(width: StudioSpacing.sm),
          StudioButton(
            label: widget.confirmLabel,
            variant: StudioButtonVariant.primary,
            onPressed: _submit,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.prompt, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: StudioSpacing.sm),
          TextField(
            controller: _controller,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(hintText: widget.hintText),
          ),
        ],
      ),
    );
  }
}

/// Reusable Song Chord Controls strip: Chords toggle, `-6..+6` chromatic
/// transpose capsule, and auto-computed Capo Hint badge.
class SongChordControlsBar extends StatelessWidget {
  const SongChordControlsBar({
    super.key,
    required this.chordsEnabled,
    required this.transposeSemitones,
    required this.onToggleChords,
    required this.onTranspose,
    this.capoHint,
  });

  final bool chordsEnabled;
  final int transposeSemitones;
  final VoidCallback onToggleChords;
  final ValueChanged<int> onTranspose;
  final String? capoHint;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final sign = transposeSemitones > 0 ? '+' : '';
    return Wrap(
      spacing: StudioSpacing.xs,
      runSpacing: StudioSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        StudioButton(
          label: 'Chords ${chordsEnabled ? 'On' : 'Off'}',
          icon: Icons.music_note_rounded,
          dense: true,
          variant: chordsEnabled
              ? StudioButtonVariant.selected
              : StudioButtonVariant.secondary,
          onPressed: onToggleChords,
        ),
        StudioCapsule(
          pill: true,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StudioButton(
                label: '−1',
                dense: true,
                pill: true,
                variant: StudioButtonVariant.ghost,
                onPressed: transposeSemitones <= -6
                    ? null
                    : () => onTranspose(-1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '$sign$transposeSemitones st',
                  style: StudioTypography.telemetry.copyWith(
                    color: palette.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StudioButton(
                label: '+1',
                dense: true,
                pill: true,
                variant: StudioButtonVariant.ghost,
                onPressed: transposeSemitones >= 6
                    ? null
                    : () => onTranspose(1),
              ),
            ],
          ),
        ),
        if (capoHint != null)
          StudioStatusBadge(
            label: capoHint!,
            status: StudioBadgeStatus.accent,
          ),
      ],
    );
  }
}

/// Convenience helper for mapping semantic strings into [StudioStatusBadge].
StudioStatusBadge studioKindBadge(String kind, {bool live = false}) {
  return StudioStatusBadge(
    label: kind,
    status: live ? StudioBadgeStatus.live : StudioBadgeStatus.neutral,
  );
}
