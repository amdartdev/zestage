import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'cue_editor_primitives.dart';
import 'cue_editor_theme.dart';
import 'cue_eye_dropper.dart';

/// Interactive circular HSV color wheel for selecting Hue (angle) and
/// Saturation (radius). Pair with a brightness/value slider for full RGB gamut.
class CueColorWheel extends StatelessWidget {
  const CueColorWheel({
    super.key,
    required this.hsvColor,
    required this.onChanged,
    this.size = 188,
  });

  final HSVColor hsvColor;
  final ValueChanged<HSVColor> onChanged;
  final double size;

  void _handleLocalOffset(Offset localPosition) {
    final radius = size / 2;
    final dx = localPosition.dx - radius;
    final dy = localPosition.dy - radius;
    final distance = math.sqrt(dx * dx + dy * dy);
    final saturation = (distance / radius).clamp(0.0, 1.0);
    var angleDeg = math.atan2(dy, dx) * 180.0 / math.pi;
    if (angleDeg < 0) angleDeg += 360.0;
    onChanged(hsvColor.withHue(angleDeg).withSaturation(saturation));
  }

  @override
  Widget build(BuildContext context) {
    final radius = size / 2;
    final angleRad = hsvColor.hue * math.pi / 180.0;
    final thumbX = radius + math.cos(angleRad) * hsvColor.saturation * radius;
    final thumbY = radius + math.sin(angleRad) * hsvColor.saturation * radius;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanDown: (details) => _handleLocalOffset(details.localPosition),
      onPanUpdate: (details) => _handleLocalOffset(details.localPosition),
      onTapDown: (details) => _handleLocalOffset(details.localPosition),
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _ColorWheelPainter(
            value: hsvColor.value,
            thumbCenter: Offset(thumbX, thumbY),
            selectedColor: hsvColor.toColor(),
          ),
        ),
      ),
    );
  }
}

class _ColorWheelPainter extends CustomPainter {
  const _ColorWheelPainter({
    required this.value,
    required this.thumbCenter,
    required this.selectedColor,
  });

  final double value;
  final Offset thumbCenter;
  final Color selectedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    final center = Offset(radius, radius);
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));

    // Hue sweep
    final hueShader = const SweepGradient(
      colors: [
        Color(0xFFFF0000),
        Color(0xFFFFFF00),
        Color(0xFF00FF00),
        Color(0xFF00FFFF),
        Color(0xFF0000FF),
        Color(0xFFFF00FF),
        Color(0xFFFF0000),
      ],
    ).createShader(rect);
    canvas.drawCircle(center, radius, Paint()..shader = hueShader);

    // White center -> transparent edge (Saturation)
    final satShader = const RadialGradient(
      colors: [Colors.white, Color(0x00FFFFFF)],
    ).createShader(rect);
    canvas.drawCircle(center, radius, Paint()..shader = satShader);

    // Brightness/Value dimming overlay
    if (value < 1.0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = Colors.black.withValues(alpha: (1.0 - value).clamp(0, 1)),
      );
    }
    canvas.restore();

    // Subtle wheel rim
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.22),
    );

    // Selection thumb
    canvas.drawCircle(
      thumbCenter,
      8,
      Paint()..color = selectedColor,
    );
    canvas.drawCircle(
      thumbCenter,
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Colors.white,
    );
    canvas.drawCircle(
      thumbCenter,
      9.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.black.withValues(alpha: 0.45),
    );
  }

  @override
  bool shouldRepaint(_ColorWheelPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.thumbCenter != thumbCenter ||
      oldDelegate.selectedColor != selectedColor;
}

/// Reusable embeddable color picker with an HSV [CueColorWheel], brightness
/// slider, integrated [CueEyeDropperScope] eyedropper, hex `#RRGGBB` input,
/// and customizable preset swatches.
///
/// Exported publicly from `package:cue_editor/cue_editor.dart` so any host app
/// can embed it inline or via [CueColorPickerDialog].
class CueColorPicker extends StatefulWidget {
  const CueColorPicker({
    super.key,
    required this.initialColor,
    required this.onColorChanged,
    this.theme,
    this.presets = defaultPresets,
    this.onPickScreenColor,
    this.wheelSize = 188,
  });

  final Color initialColor;
  final ValueChanged<Color> onColorChanged;
  final CueEditorTheme? theme;
  final List<Color> presets;
  final Future<Color?> Function(BuildContext context)? onPickScreenColor;
  final double wheelSize;

  static const List<Color> defaultPresets = [
    Color(0xFFFACC15), // Gold Marker
    Color(0xFFFDE047), // Gold Text
    Color(0xFF38BDF8), // Cyan
    Color(0xFF34D399), // Emerald
    Color(0xFFA78BFA), // Violet
    Color(0xFFFB7185), // Rose
    Color(0xFFFB923C), // Amber
    Color(0xFFFFFFFF), // White
  ];

  @override
  State<CueColorPicker> createState() => _CueColorPickerState();
}

class _CueColorPickerState extends State<CueColorPicker> {
  late HSVColor _hsv;
  late TextEditingController _hexController;
  bool _pickingEyedropper = false;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexController = TextEditingController(
      text: _formatHex(widget.initialColor),
    );
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _formatHex(Color color) {
    return (color.toARGB32() & 0x00FFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
  }

  void _setHsv(HSVColor next) {
    final color = next.toColor();
    setState(() {
      _hsv = next;
      _hexController.text = _formatHex(color);
    });
    widget.onColorChanged(color);
  }

  void _setColor(Color color) {
    _setHsv(HSVColor.fromColor(color));
  }

  void _onHexChanged(String value) {
    final cleaned = value.replaceAll('#', '').trim();
    if (cleaned.length != 6) return;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return;
    final color = Color(0xFF000000 | parsed);
    setState(() => _hsv = HSVColor.fromColor(color));
    widget.onColorChanged(color);
  }

  Future<void> _handleEyedropper() async {
    if (_pickingEyedropper) return;
    setState(() => _pickingEyedropper = true);
    try {
      final picker = widget.onPickScreenColor ?? CueEyeDropperScope.pickColor;
      final picked = await picker(context);
      if (picked != null && mounted) {
        _setColor(picked);
      }
    } finally {
      if (mounted) {
        setState(() => _pickingEyedropper = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme ?? CueEditorTheme.of(context);
    final currentColor = _hsv.toColor();
    final canEyedrop =
        widget.onPickScreenColor != null ||
        CueEyeDropperScope.isAvailable(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: CueColorWheel(
            hsvColor: _hsv,
            size: widget.wheelSize,
            onChanged: _setHsv,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              'Brightness',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 6,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  activeTrackColor: _hsv.withValue(1.0).toColor(),
                  inactiveTrackColor: theme.border,
                  thumbColor: currentColor,
                ),
                child: Slider(
                  value: _hsv.value,
                  min: 0.05,
                  max: 1.0,
                  onChanged: (v) => _setHsv(_hsv.withValue(v)),
                ),
              ),
            ),
            SizedBox(
              width: 34,
              child: Text(
                '${(_hsv.value * 100).round()}%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: theme.textMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: currentColor,
                borderRadius: BorderRadius.circular(theme.controlRadius),
                border: Border.all(color: theme.borderActive),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _hexController,
                onChanged: _onHexChanged,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: theme.textPrimary,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  prefixText: '#',
                  prefixStyle: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: theme.textMuted,
                  ),
                  filled: true,
                  fillColor: theme.subPanel,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(theme.controlRadius),
                    borderSide: BorderSide(color: theme.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(theme.controlRadius),
                    borderSide: BorderSide(color: theme.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(theme.controlRadius),
                    borderSide: BorderSide(color: theme.accent),
                  ),
                ),
              ),
            ),
            if (canEyedrop) ...[
              const SizedBox(width: 8),
              CueToolbarGroup(
                theme: theme,
                children: [
                  CueToolbarButton(
                    theme: theme,
                    label: 'Eyedropper',
                    icon: Icons.colorize_rounded,
                    tooltip: 'Pick a color from the workspace',
                    active: _pickingEyedropper,
                    onPressed: _pickingEyedropper ? null : _handleEyedropper,
                  ),
                ],
              ),
            ],
          ],
        ),
        if (widget.presets.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in widget.presets)
                GestureDetector(
                  onTap: () => _setColor(preset),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: preset,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: preset.toARGB32() == currentColor.toARGB32()
                              ? theme.accent
                              : theme.borderActive,
                          width: preset.toARGB32() == currentColor.toARGB32()
                              ? 2.2
                              : 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Result returned by [CueColorPickerDialog.show].
@immutable
class CueColorPickerResult {
  const CueColorPickerResult({this.color, this.cleared = false});

  final Color? color;
  final bool cleared;
}

/// Reusable modal dialog wrapping [CueColorPicker] with optional Clear action.
class CueColorPickerDialog extends StatefulWidget {
  const CueColorPickerDialog({
    super.key,
    required this.initialColor,
    this.title = 'Pick Color',
    this.theme,
    this.presets = CueColorPicker.defaultPresets,
    this.allowClear = false,
    this.onPickScreenColor,
  });

  final Color initialColor;
  final String title;
  final CueEditorTheme? theme;
  final List<Color> presets;
  final bool allowClear;
  final Future<Color?> Function(BuildContext context)? onPickScreenColor;

  /// Opens [CueColorPickerDialog] and returns a [CueColorPickerResult], or
  /// `null` if cancelled.
  static Future<CueColorPickerResult?> show(
    BuildContext context, {
    required Color initialColor,
    String title = 'Pick Color',
    CueEditorTheme? theme,
    List<Color> presets = CueColorPicker.defaultPresets,
    bool allowClear = false,
    Future<Color?> Function(BuildContext context)? onPickScreenColor,
  }) {
    // Capture caller's CueEyeDropperScope before entering the dialog route.
    final effectiveEyedropper =
        onPickScreenColor ??
        (CueEyeDropperScope.isAvailable(context)
            ? (_) => CueEyeDropperScope.pickColor(context)
            : null);

    return showDialog<CueColorPickerResult>(
      context: context,
      builder: (_) => CueColorPickerDialog(
        initialColor: initialColor,
        title: title,
        theme: theme,
        presets: presets,
        allowClear: allowClear,
        onPickScreenColor: effectiveEyedropper,
      ),
    );
  }

  @override
  State<CueColorPickerDialog> createState() => _CueColorPickerDialogState();
}

class _CueColorPickerDialogState extends State<CueColorPickerDialog> {
  late Color _selectedColor;
  bool _hidingForEyedropper = false;

  @override
  void initState() {
    super.initState();
    _selectedColor = widget.initialColor;
  }

  Future<Color?> _pickScreenColorWithHiddenDialog(BuildContext ctx) async {
    final picker = widget.onPickScreenColor;
    if (picker == null) return null;
    setState(() => _hidingForEyedropper = true);
    // Let one frame settle so the dialog is visually hidden while sampling.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    try {
      if (!ctx.mounted) return null;
      return await picker(ctx);
    } finally {
      if (mounted) {
        setState(() => _hidingForEyedropper = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme ?? CueEditorTheme.of(context);

    return IgnorePointer(
      ignoring: _hidingForEyedropper,
      child: Opacity(
        opacity: _hidingForEyedropper ? 0.0 : 1.0,
        child: Dialog(
          backgroundColor: theme.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(theme.cardRadius),
            side: BorderSide(color: theme.borderActive),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: theme.textSecondary,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CueColorPicker(
                    initialColor: _selectedColor,
                    theme: theme,
                    presets: widget.presets,
                    onPickScreenColor: widget.onPickScreenColor == null
                        ? null
                        : _pickScreenColorWithHiddenDialog,
                    onColorChanged: (c) => setState(() => _selectedColor = c),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (widget.allowClear) ...[
                        TextButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).pop(const CueColorPickerResult(cleared: true)),
                          child: Text(
                            'Reset',
                            style: TextStyle(color: theme.textSecondary),
                          ),
                        ),
                        const Spacer(),
                      ],
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          'Cancel',
                          style: TextStyle(color: theme.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(CueColorPickerResult(color: _selectedColor)),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.accent,
                          foregroundColor: Colors.black,
                        ),
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
