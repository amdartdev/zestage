import 'package:flutter/material.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../services/settings_controller.dart';

/// Dedicated setup modal for customizing the OBS Browser Source lower-third overlay (/overlay).
class OverlayLayoutDialog extends StatefulWidget {
  final BroadcastHub hub;
  final SettingsController settingsController;

  const OverlayLayoutDialog({
    super.key,
    required this.hub,
    required this.settingsController,
  });

  static Future<void> show({
    required BuildContext context,
    required BroadcastHub hub,
    required SettingsController settingsController,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => OverlayLayoutDialog(
        hub: hub,
        settingsController: settingsController,
      ),
    );
  }

  @override
  State<OverlayLayoutDialog> createState() => _OverlayLayoutDialogState();
}

class _OverlayLayoutDialogState extends State<OverlayLayoutDialog> {
  late OutputLayoutConfig _draft;

  static const ProjectionSlide _sampleSlide = ProjectionSlide(
    id: 'sample_overlay',
    category: SlideCategory.bible,
    header: 'John 3:16',
    body: 'For God so loved the world, that he gave his only begotten Son, '
        'that whosoever believeth in him should not perish, but have everlasting life.',
    footer: 'KJV • Scripture Reading',
  );

  @override
  void initState() {
    super.initState();
    _draft = widget.settingsController.settings.overlayLayout;
  }

  void _moveElement(SlideElement element, int delta) {
    final elements = [
      (SlideElement.title, _draft.titleSpec.order),
      (SlideElement.body, _draft.bodySpec.order),
      (SlideElement.footer, _draft.footerSpec.order),
    ];
    elements.sort((a, b) => a.$2.compareTo(b.$2));

    final currentIndex = elements.indexWhere((e) => e.$1 == element);
    if (currentIndex == -1) return;

    final targetIndex = (currentIndex + delta).clamp(0, elements.length - 1);
    if (targetIndex == currentIndex) return;

    final swapped = List.of(elements);
    final item = swapped.removeAt(currentIndex);
    swapped.insert(targetIndex, item);

    ElementBoxSpec updateSpec(ElementBoxSpec spec, int newOrder) =>
        spec.copyWith(order: newOrder);

    ElementBoxSpec newTitle = _draft.titleSpec;
    ElementBoxSpec newBody = _draft.bodySpec;
    ElementBoxSpec newFooter = _draft.footerSpec;

    for (var i = 0; i < swapped.length; i++) {
      switch (swapped[i].$1) {
        case SlideElement.title:
          newTitle = updateSpec(newTitle, i);
          break;
        case SlideElement.body:
          newBody = updateSpec(newBody, i);
          break;
        case SlideElement.footer:
          newFooter = updateSpec(newFooter, i);
          break;
      }
    }

    setState(() {
      _draft = _draft.copyWith(
        titleSpec: newTitle,
        bodySpec: newBody,
        footerSpec: newFooter,
      );
    });
  }

  Future<void> _saveAndApply() async {
    widget.hub.setOverlayLayout(_draft);
    await widget.settingsController.setOverlayLayout(_draft);
    if (mounted) {
      Navigator.of(context).pop();
      final colors = context.studioColors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Overlay layout updated and synced live to OBS Browser Sources.',
          ),
          backgroundColor: colors.isDark ? colors.elevated : colors.panel,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Dialog(
      backgroundColor: colors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Container(
        width: 1020,
        height: 680,
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: Icon(
                        Icons.layers_rounded,
                        color: colors.lime,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OBS LOWER-THIRD OVERLAY SETUP',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Configure transparent overlay layout for OBS Studio Browser Sources (http://localhost:${widget.hub.serverPort}/overlay)',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: colors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Main Content: Transparency Checkerboard Preview + Controls
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: Checkerboard Transparency Preview (560px)
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TRANSPARENCY CHECKERBOARD PREVIEW',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: colors.textSecondary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.card,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: colors.borderLight),
                              ),
                              child: Text(
                                'OBS BROWSER SOURCE',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                  color: colors.lime,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // Checkerboard Background
                                const CustomPaint(
                                  painter: _CheckerboardPainter(),
                                ),
                                // Virtual Slide Canvas with transparent overlay style
                                VirtualSlideCanvas(
                                  slide: _sampleSlide,
                                  typography: widget.hub.typography,
                                  layoutConfig: _draft,
                                  style: SlideStyle.lowerThirdDefault,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),

                  // Right: Controls Deck (420px)
                  Expanded(
                    flex: 5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.borderLight),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'OVERLAY ANCHOR & BACKGROUND',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Card Background Opacity Slider
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Card Background Opacity',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${(_draft.cardBackgroundOpacity * 100).toInt()}%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: colors.lime,
                                  ),
                                ),
                              ],
                            ),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: colors.lime,
                                thumbColor: colors.lime,
                                trackHeight: 3,
                              ),
                              child: Slider(
                                value: _draft.cardBackgroundOpacity,
                                min: 0.0,
                                max: 1.0,
                                divisions: 20,
                                onChanged: (v) {
                                  setState(() {
                                    _draft = _draft.copyWith(
                                      cardBackgroundOpacity: v,
                                    );
                                  });
                                },
                              ),
                            ),

                            // Border toggle
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Frosted Glass Card Border',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Switch.adaptive(
                                  value: _draft.showCardBorder,
                                  activeTrackColor: colors.lime,
                                  onChanged: (val) {
                                    setState(() {
                                      _draft = _draft.copyWith(
                                        showCardBorder: val,
                                      );
                                    });
                                  },
                                ),
                              ],
                            ),

                            const Divider(height: 20),

                            Text(
                              'ELEMENT ORDER & VISIBILITY',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),

                            ..._draft.sortedElements.map((element) {
                              return _buildElementRow(element, colors);
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Footer Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textSecondary,
                    side: BorderSide(color: colors.borderLight),
                  ),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _saveAndApply,
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Apply to OBS Overlay'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.lime,
                    foregroundColor: colors.limeDark,
                    textStyle: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildElementRow(SlideElement element, StudioPalette colors) {
    final spec = _draft.specFor(element);
    final String label;
    final IconData icon;

    switch (element) {
      case SlideElement.title:
        label = 'Title / Header';
        icon = Icons.title_rounded;
        break;
      case SlideElement.body:
        label = 'Body Text';
        icon = Icons.notes_rounded;
        break;
      case SlideElement.footer:
        label = 'Footer / Citation';
        icon = Icons.call_to_action_rounded;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: spec.visible ? colors.borderLight : colors.border.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: spec.visible ? colors.lime : colors.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: spec.visible ? colors.textPrimary : colors.textMuted,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                tooltip: 'Move Up',
                onPressed: () => _moveElement(element, -1),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                tooltip: 'Move Down',
                onPressed: () => _moveElement(element, 1),
                icon: const Icon(Icons.arrow_downward_rounded),
              ),
              const SizedBox(width: 4),
              Switch.adaptive(
                value: spec.visible,
                activeTrackColor: colors.lime,
                onChanged: (val) {
                  _updateElementSpec(element, spec.copyWith(visible: val));
                },
              ),
            ],
          ),
          if (spec.visible) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Align:',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary),
                ),
                const SizedBox(width: 6),
                _buildAlignButton(
                  icon: Icons.format_align_left_rounded,
                  isActive: spec.alignment == TextAlign.left,
                  onTap: () => _updateElementSpec(
                    element,
                    spec.copyWith(alignment: TextAlign.left),
                  ),
                  colors: colors,
                ),
                const SizedBox(width: 3),
                _buildAlignButton(
                  icon: Icons.format_align_center_rounded,
                  isActive: spec.alignment == TextAlign.center,
                  onTap: () => _updateElementSpec(
                    element,
                    spec.copyWith(alignment: TextAlign.center),
                  ),
                  colors: colors,
                ),
                const Spacer(),
                Text(
                  'Scale: ${(spec.fontSizeScale * 100).toInt()}%',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary),
                ),
                SizedBox(
                  width: 90,
                  height: 24,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: colors.lime,
                      thumbColor: colors.lime,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                      trackHeight: 2,
                    ),
                    child: Slider(
                      value: spec.fontSizeScale,
                      min: 0.25,
                      max: 2.0,
                      divisions: 14,
                      onChanged: (v) {
                        _updateElementSpec(
                          element,
                          spec.copyWith(fontSizeScale: v),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _updateElementSpec(SlideElement element, ElementBoxSpec newSpec) {
    setState(() {
      switch (element) {
        case SlideElement.title:
          _draft = _draft.copyWith(titleSpec: newSpec);
          break;
        case SlideElement.body:
          _draft = _draft.copyWith(bodySpec: newSpec);
          break;
        case SlideElement.footer:
          _draft = _draft.copyWith(footerSpec: newSpec);
          break;
      }
    });
  }

  Widget _buildAlignButton({
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
    required StudioPalette colors,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isActive ? colors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isActive ? colors.lime : colors.borderLight,
          ),
        ),
        child: Icon(
          icon,
          size: 13,
          color: isActive ? colors.lime : colors.textSecondary,
        ),
      ),
    );
  }
}

/// Custom painter for the transparency checkerboard.
class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const squareSize = 16.0;
    final paint1 = Paint()..color = const Color(0xFF0F172A);
    final paint2 = Paint()..color = const Color(0xFF1E293B);

    for (var x = 0.0; x < size.width; x += squareSize) {
      for (var y = 0.0; y < size.height; y += squareSize) {
        final isEven = ((x / squareSize).floor() + (y / squareSize).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, squareSize, squareSize),
          isEven ? paint1 : paint2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

