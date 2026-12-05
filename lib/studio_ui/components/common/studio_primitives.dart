import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';

class FloatingBayContainer extends StatelessWidget {
  const FloatingBayContainer({
    super.key,
    this.title,
    this.actions,
    this.padding = const EdgeInsets.all(StudioSpacing.md),
    required this.child,
  });

  final String? title;
  final Widget? actions;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final radius = BorderRadius.circular(StudioRadii.dock);
    return Material(
      color: palette.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: palette.border),
      ),
      child: title == null
          ? Padding(padding: padding, child: child)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(StudioSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title!,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      ?actions,
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                Expanded(
                  child: Padding(padding: padding, child: child),
                ),
              ],
            ),
    );
  }
}

class DarkCalibratedMonitorScope extends StatelessWidget {
  const DarkCalibratedMonitorScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.dark.copyWith(
      background: StudioStageColors.ground,
      panel: StudioStageColors.bar,
      card: StudioStageColors.card,
      border: StudioStageColors.border,
      textPrimary: StudioStageColors.primary,
      textSecondary: StudioStageColors.secondary,
      textMuted: StudioStageColors.muted,
    );
    return Theme(
      data: StudioTheme.darkTheme.copyWith(extensions: [palette]),
      child: child,
    );
  }
}

class MonitorFrame16x9 extends StatelessWidget {
  const MonitorFrame16x9({
    super.key,
    required this.child,
    this.tally,
    this.alpha = false,
  });

  final Widget child;
  final Color? tally;
  final bool alpha;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(
            color: tally ?? palette.border,
            width: tally == null ? 1 : 2,
          ),
          borderRadius: BorderRadius.circular(StudioRadii.md),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(StudioRadii.md),
          child: CustomPaint(
            painter: alpha
                ? AlphaCheckerboardPainter(palette.checkerA, palette.checkerB)
                : null,
            child: child,
          ),
        ),
      ),
    );
  }
}

class AlphaCheckerboardPainter extends CustomPainter {
  const AlphaCheckerboardPainter(this.first, this.second);

  final Color first;
  final Color second;

  @override
  void paint(Canvas canvas, Size size) {
    const tile = StudioSpacing.lg;
    canvas.drawRect(Offset.zero & size, Paint()..color = first);
    final paint = Paint()..color = second;
    for (var row = 0; row * tile < size.height; row++) {
      for (var col = row % 2; col * tile < size.width; col += 2) {
        canvas.drawRect(
          Rect.fromLTWH(col * tile, row * tile, tile, tile),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(AlphaCheckerboardPainter oldDelegate) =>
      oldDelegate.first != first || oldDelegate.second != second;
}

class StudioSegmentedControl<T> extends StatelessWidget {
  const StudioSegmentedControl({
    super.key,
    required this.labels,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> labels;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final viewport = MediaQuery.sizeOf(context);
    final aspectRatio = viewport.height == 0 ? 1.0 : viewport.aspectRatio;
    // Keep the previous responsive type scale local to this widget's viewport.
    const baseLabelSize = 11.0;
    final labelSize =
        ((viewport.width + viewport.height) * baseLabelSize / 100 +
            MediaQuery.devicePixelRatioOf(context) * aspectRatio) *
        baseLabelSize /
        208;
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: ButtonStyle(
        textStyle: WidgetStateProperty.resolveWith(
          (states) => Theme.of(context).textTheme.bodySmall!.copyWith(
            fontSize: labelSize.clamp(11, 12),
            overflow: TextOverflow.fade,
          ),
        ),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accentSoft
              : palette.subPanel,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accent
              : palette.textPrimary,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? palette.telemetry
                : palette.borderActive,
            width: states.contains(WidgetState.focused) ? 2 : 1,
          ),
        ),
      ),
      segments: [
        for (final entry in labels.entries)
          ButtonSegment(value: entry.key, label: Text(entry.value)),
      ],
      selected: {value},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) onChanged(selection.first);
      },
    );
  }
}

class StudioDialogFrame extends StatelessWidget {
  const StudioDialogFrame({
    super.key,
    required this.title,
    required this.child,
    this.maxWidth = 620,
    this.maxHeight = 520,
  });

  final String title;
  final Widget child;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Dialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StudioRadii.lg),
        side: BorderSide(color: palette.borderActive),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(StudioSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioThemeSelector extends StatelessWidget {
  const StudioThemeSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.expanded = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: const {'dark', 'light', 'system'}.contains(value)
            ? value
            : 'system',
        isDense: true,
        isExpanded: expanded,
        items: const [
          DropdownMenuItem(value: 'dark', child: Text('Dark')),
          DropdownMenuItem(value: 'light', child: Text('Light')),
          DropdownMenuItem(value: 'system', child: Text('System')),
        ],
        onChanged: (mode) {
          if (mode != null) onChanged(mode);
        },
      ),
    );
  }
}

class StudioSliderField extends StatelessWidget {
  const StudioSliderField({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.readout,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String? readout;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              readout ?? value.toStringAsFixed(1),
              style: StudioTypography.telemetry,
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
          semanticFormatterCallback: (value) =>
              '$label ${value.toStringAsFixed(1)}',
        ),
      ],
    );
  }
}

class ZestageBrandMark extends StatelessWidget {
  const ZestageBrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return SizedBox.square(
      dimension: 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.monitor_outlined, size: 24, color: palette.live),
          Positioned(
            top: 8,
            child: Container(width: 11, height: 2, color: palette.accent),
          ),
        ],
      ),
    );
  }
}

class StudioToastController extends ValueNotifier<String?> {
  StudioToastController() : super(null);
  Timer? _timer;

  void show(String message) {
    _timer?.cancel();
    value = message;
    _timer = Timer(const Duration(milliseconds: 2200), () => value = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class StudioToastOverlay extends StatelessWidget {
  const StudioToastOverlay({
    super.key,
    required this.controller,
    required this.child,
  });
  final StudioToastController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          right: 18,
          bottom: 40,
          child: IgnorePointer(
            child: ValueListenableBuilder<String?>(
              valueListenable: controller,
              builder: (context, message, _) {
                if (message == null) return const SizedBox.shrink();
                return Semantics(
                  liveRegion: true,
                  child: Material(
                    color: palette.elevated,
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: palette.accentBorder),
                      borderRadius: BorderRadius.circular(StudioRadii.sm),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(StudioSpacing.md),
                      child: Text(message),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
