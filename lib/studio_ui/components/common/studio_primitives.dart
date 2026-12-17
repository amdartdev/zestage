import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';

import '../../../core/theme/studio_theme.dart';
import 'studio_surfaces.dart';

export 'studio_surfaces.dart';

T studioSizer<T>(T Function() compute, T fallback) {
  try {
    if (Device.width > 0 && Device.height > 0) return compute();
  } on Error {
    // Device.width / Device.height are late fields in package:sizer when an
    // isolated legacy widget test does not wrap its root in Sizer(...).
  }
  return fallback;
}

enum StudioBayTone { bg, panel2, stageGround }

class FloatingBayContainer extends StatelessWidget {
  const FloatingBayContainer({
    super.key,
    this.title,
    this.actions,
    this.tone = StudioBayTone.bg,
    this.showHeaderDivider = true,
    this.padding = const EdgeInsets.all(StudioSpacing.md),
    required this.child,
  });

  final String? title;
  final Widget? actions;
  final StudioBayTone tone;
  final bool showHeaderDivider;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final radius = BorderRadius.circular(StudioRadii.dock);
    final background = switch (tone) {
      StudioBayTone.bg => palette.panel,
      StudioBayTone.panel2 => palette.subPanel,
      StudioBayTone.stageGround => StudioStageColors.ground,
    };
    return Material(
      color: background,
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
                if (showHeaderDivider) Divider(height: 1, color: palette.border),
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
    this.statusBadge,
  });

  final Widget child;
  final Color? tally;
  final bool alpha;
  final Widget? statusBadge;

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
          boxShadow: tally == null
              ? null
              : [
                  BoxShadow(
                    color: tally!.withValues(alpha: 0.22),
                    blurRadius: 12,
                    spreadRadius: 0,
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(StudioRadii.md),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: alpha
                    ? AlphaCheckerboardPainter(
                        palette.checkerA,
                        palette.checkerB,
                      )
                    : null,
                child: child,
              ),
              if (statusBadge != null)
                Positioned(
                  top: StudioSpacing.sm,
                  right: StudioSpacing.sm,
                  child: statusBadge!,
                ),
            ],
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

  double _responsiveLabelSize() =>
      studioSizer(() => 11.sp.clamp(11.0, 12.0).toDouble(), 11.5);

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final labelSize = _responsiveLabelSize();
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: ButtonStyle(
        textStyle: WidgetStateProperty.resolveWith(
          (states) => Theme.of(context).textTheme.bodySmall!.copyWith(
            fontSize: labelSize,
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
    this.footer,
    this.maxWidth = 620,
    this.maxHeight = 520,
  });

  final String title;
  final Widget child;
  final Widget? footer;
  final double maxWidth;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final effectiveMaxWidth = studioSizer(
      () => maxWidth.clamp(280.0, 92.w).toDouble(),
      maxWidth,
    );
    final effectiveMaxHeight = studioSizer(
      () => maxHeight.clamp(180.0, 88.h).toDouble(),
      maxHeight,
    );
    return Dialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StudioRadii.lg),
        side: BorderSide(color: palette.borderActive),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: effectiveMaxWidth,
          maxHeight: effectiveMaxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.all(StudioSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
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
              if (footer != null) ...[
                const SizedBox(height: StudioSpacing.md),
                Divider(height: 1, color: palette.border),
                const SizedBox(height: StudioSpacing.md),
                footer!,
              ],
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
    return StudioDropdown<String>(
      value: const {'dark', 'light', 'system'}.contains(value)
          ? value
          : 'system',
      isExpanded: expanded,
      borderless: !expanded,
      items: const [
        DropdownMenuItem(value: 'dark', child: Text('Dark')),
        DropdownMenuItem(value: 'light', child: Text('Light')),
        DropdownMenuItem(value: 'system', child: Text('System')),
      ],
      onChanged: (mode) {
        if (mode != null) onChanged(mode);
      },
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

/// Custom vector brand mark: rounded monitor frame in `live` red, upper amber
/// highlight bar, lower primary ink bar, muted stand.
class ZestageBrandMark extends StatelessWidget {
  const ZestageBrandMark({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _ZestageBrandMarkPainter(
          frameColor: palette.live,
          highlightColor: palette.accent,
          inkColor: palette.textPrimary,
          standColor: palette.textMuted,
        ),
      ),
    );
  }
}

class _ZestageBrandMarkPainter extends CustomPainter {
  const _ZestageBrandMarkPainter({
    required this.frameColor,
    required this.highlightColor,
    required this.inkColor,
    required this.standColor,
  });

  final Color frameColor;
  final Color highlightColor;
  final Color inkColor;
  final Color standColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final framePaint = Paint()
      ..color = frameColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2 * s, 3 * s, 20 * s, 14 * s),
        Radius.circular(3.5 * s),
      ),
      framePaint,
    );

    final highlightPaint = Paint()..color = highlightColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5.5 * s, 7 * s, 13 * s, 2.6 * s),
        Radius.circular(1.3 * s),
      ),
      highlightPaint,
    );

    final inkPaint = Paint()..color = inkColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5.5 * s, 11.4 * s, 9.5 * s, 2.2 * s),
        Radius.circular(1.1 * s),
      ),
      inkPaint,
    );

    final standPaint = Paint()
      ..color = standColor
      ..strokeWidth = 1.8 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(12 * s, 17.5 * s), Offset(12 * s, 20.5 * s), standPaint);
    canvas.drawLine(Offset(8 * s, 21 * s), Offset(16 * s, 21 * s), standPaint);
  }

  @override
  bool shouldRepaint(_ZestageBrandMarkPainter old) =>
      old.frameColor != frameColor ||
      old.highlightColor != highlightColor ||
      old.inkColor != inkColor ||
      old.standColor != standColor;
}

class _ToastEntry {
  _ToastEntry(this.id, this.message, this.timer);
  final int id;
  final String message;
  final Timer timer;
}

class StudioToastController extends ValueNotifier<List<String>> {
  StudioToastController() : super(const []);
  final List<_ToastEntry> _entries = [];
  int _nextId = 0;

  void show(String message, {Duration duration = const Duration(milliseconds: 2200)}) {
    final id = _nextId++;
    final timer = Timer(duration, () => _remove(id));
    _entries.add(_ToastEntry(id, message, timer));
    if (_entries.length > 4) {
      final oldest = _entries.removeAt(0);
      oldest.timer.cancel();
    }
    value = List.unmodifiable(_entries.map((e) => e.message));
  }

  void _remove(int id) {
    final index = _entries.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _entries.removeAt(index).timer.cancel();
    value = List.unmodifiable(_entries.map((e) => e.message));
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.timer.cancel();
    }
    _entries.clear();
    super.dispose();
  }
}

class _StudioToastScope extends InheritedWidget {
  const _StudioToastScope({required this.controller, required super.child});
  final StudioToastController controller;

  @override
  bool updateShouldNotify(_StudioToastScope oldWidget) =>
      oldWidget.controller != controller;
}

class StudioToastOverlay extends StatelessWidget {
  const StudioToastOverlay({
    super.key,
    required this.controller,
    required this.child,
  });
  final StudioToastController controller;
  final Widget child;

  /// Shows a toast via the nearest [StudioToastOverlay], falling back to
  /// [ScaffoldMessenger] only when rendered inside an isolated widget test
  /// without a [StudioToastOverlay] ancestor.
  static void show(
    BuildContext context,
    String message, {
    Duration duration = const Duration(milliseconds: 2200),
  }) {
    final scope = context.getInheritedWidgetOfExactType<_StudioToastScope>();
    if (scope != null) {
      scope.controller.show(message, duration: duration);
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(content: Text(message), duration: duration),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return _StudioToastScope(
      controller: controller,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned(
            right: 18,
            bottom: 40,
            child: IgnorePointer(
              child: ValueListenableBuilder<List<String>>(
                valueListenable: controller,
                builder: (context, messages, _) {
                  if (messages.isEmpty) return const SizedBox.shrink();
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final message in messages)
                        Padding(
                          padding: const EdgeInsets.only(top: StudioSpacing.xs),
                          child: Semantics(
                            liveRegion: true,
                            child: Material(
                              color: palette.elevated,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(color: palette.accentBorder),
                                borderRadius: BorderRadius.circular(
                                  StudioRadii.sm,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: StudioSpacing.md,
                                  vertical: StudioSpacing.sm,
                                ),
                                child: Text(
                                  message,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: palette.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
