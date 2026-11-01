import 'package:flutter/material.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../services/settings_controller.dart';

/// Modal dialog for customizing the 3-element (Title, Body, Footer) layout
/// synchronized across Live View, Display Output, and NDI Output.
class BroadcastOutputLayoutDialog extends StatefulWidget {
  final BroadcastHub hub;
  final SettingsController settingsController;

  const BroadcastOutputLayoutDialog({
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
      builder: (context) => BroadcastOutputLayoutDialog(
        hub: hub,
        settingsController: settingsController,
      ),
    );
  }

  @override
  State<BroadcastOutputLayoutDialog> createState() =>
      _BroadcastOutputLayoutDialogState();
}

class _BroadcastOutputLayoutDialogState
    extends State<BroadcastOutputLayoutDialog> {
  late OutputLayoutConfig _draft;
  late String _selectedPresetId;

  static const List<OutputLayoutConfig> _presets = [
    OutputLayoutConfig.standard,
    OutputLayoutConfig.lyricsCentered,
    OutputLayoutConfig.scriptureClassic,
    OutputLayoutConfig.titleBottom,
  ];

  static const ProjectionSlide _sampleSlide = ProjectionSlide(
    id: 'sample_preview',
    category: SlideCategory.bible,
    header: 'Psalm 23:1-2',
    body: 'The LORD is my shepherd; I shall not want.\n'
        'He maketh me to lie down in green pastures:\n'
        'he leadeth me beside the still waters.',
    footer: 'King James Version • Verse 1-2',
  );

  @override
  void initState() {
    super.initState();
    _draft = widget.settingsController.settings.broadcastLayout;
    _selectedPresetId = _presets.any((p) => p.id == _draft.id)
        ? _draft.id
        : 'custom';
  }

  void _applyPreset(OutputLayoutConfig preset) {
    setState(() {
      _selectedPresetId = preset.id;
      _draft = preset.copyWith(
        id: preset.id,
        name: preset.name,
      );
    });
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
      _selectedPresetId = 'custom';
      _draft = _draft.copyWith(
        titleSpec: newTitle,
        bodySpec: newBody,
        footerSpec: newFooter,
      );
    });
  }

  Future<void> _saveAndApply() async {
    widget.hub.setBroadcastLayout(_draft);
    await widget.settingsController.setBroadcastLayout(_draft);
    if (mounted) {
      Navigator.of(context).pop();
      final colors = context.studioColors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Broadcast layout applied across Live View, Display Output & NDI.',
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
                        Icons.dashboard_customize_rounded,
                        color: colors.lime,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BROADCAST OUTPUT LAYOUT DESIGNER',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Configure 3-element arrangement (Title, Body, Footer) once for Live View, Display Output, and NDI Output',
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

            // Main Content: 16:9 Interactive Preview on Left + Controls on Right
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: 16:9 Real-time Preview Canvas (560px)
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'LIVE SIMULATED PREVIEW',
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
                                'AFFECTS: LIVE VIEW • DISPLAY • NDI',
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
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black45,
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: VirtualSlideCanvas(
                              slide: _sampleSlide,
                              backgroundOverride: widget.hub.activeBackground,
                              typography: widget.hub.typography,
                              layoutConfig: _draft,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Presets Row
                        Row(
                          children: [
                            Text(
                              'Presets:',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _presets.map((preset) {
                                    final isSelected =
                                        _selectedPresetId == preset.id;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(preset.name),
                                        labelStyle: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: isSelected
                                              ? colors.limeDark
                                              : colors.textPrimary,
                                        ),
                                        selected: isSelected,
                                        selectedColor: colors.lime,
                                        backgroundColor: colors.card,
                                        side: BorderSide(
                                          color: isSelected
                                              ? colors.lime
                                              : colors.borderLight,
                                        ),
                                        onSelected: (_) => _applyPreset(preset),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          ],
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
                              'ELEMENT ORDER & POSITIONING',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Dynamic Sorted Element Boxes
                            ..._draft.sortedElements.map((element) {
                              return _buildElementRow(element, colors);
                            }),

                            const Divider(height: 24),

                            Text(
                              'VERTICAL ALIGNMENT & WIDTH',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _buildVAlignButton(
                                  label: 'Top',
                                  icon: Icons.vertical_align_top_rounded,
                                  vAlign: MainAxisAlignment.start,
                                  colors: colors,
                                ),
                                const SizedBox(width: 6),
                                _buildVAlignButton(
                                  label: 'Center',
                                  icon: Icons.vertical_align_center_rounded,
                                  vAlign: MainAxisAlignment.center,
                                  colors: colors,
                                ),
                                const SizedBox(width: 6),
                                _buildVAlignButton(
                                  label: 'Bottom',
                                  icon: Icons.vertical_align_bottom_rounded,
                                  vAlign: MainAxisAlignment.end,
                                  colors: colors,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Content Max Width Slider
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Max Width Constraint',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${(_draft.contentWidthPercent * 100).toInt()}%',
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
                                value: _draft.contentWidthPercent,
                                min: 0.60,
                                max: 1.0,
                                divisions: 8,
                                onChanged: (v) {
                                  setState(() {
                                    _selectedPresetId = 'custom';
                                    _draft =
                                        _draft.copyWith(contentWidthPercent: v);
                                  });
                                },
                              ),
                            ),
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
                  label: const Text('Apply to All Outputs'),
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
              // Move Up / Down Buttons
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
              // Visibility Toggle
              Switch.adaptive(
                value: spec.visible,
                activeTrackColor: colors.lime,
                onChanged: (val) {
                  _updateElementSpec(
                    element,
                    spec.copyWith(visible: val),
                  );
                },
              ),
            ],
          ),
          if (spec.visible) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                // Alignment Selector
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
                const SizedBox(width: 3),
                _buildAlignButton(
                  icon: Icons.format_align_right_rounded,
                  isActive: spec.alignment == TextAlign.right,
                  onTap: () => _updateElementSpec(
                    element,
                    spec.copyWith(alignment: TextAlign.right),
                  ),
                  colors: colors,
                ),
                const Spacer(),
                // Relative Font Scale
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
      _selectedPresetId = 'custom';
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

  Widget _buildVAlignButton({
    required String label,
    required IconData icon,
    required MainAxisAlignment vAlign,
    required StudioPalette colors,
  }) {
    final isSelected = _draft.verticalAlignment == vAlign;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedPresetId = 'custom';
            _draft = _draft.copyWith(verticalAlignment: vAlign);
          });
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? colors.elevated : colors.panel,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isSelected ? colors.lime : colors.borderLight,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? colors.lime : colors.textSecondary,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

