import 'package:flutter/material.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../../studio_ui/components/common/studio_button.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../services/settings_controller.dart';

class BroadcastOutputLayoutDialog extends StatelessWidget {
  const BroadcastOutputLayoutDialog({
    super.key,
    required this.hub,
    required this.settingsController,
    this.embedded = false,
  });

  final BroadcastHub hub;
  final SettingsController settingsController;
  final bool embedded;

  static Future<void> show({
    required BuildContext context,
    required BroadcastHub hub,
    required SettingsController settingsController,
  }) => showDialog<void>(
    context: context,
    builder: (_) => BroadcastOutputLayoutDialog(
      hub: hub,
      settingsController: settingsController,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final editor = OutputLayoutEditor(
      hub: hub,
      settings: settingsController,
      applyImmediately: embedded,
    );
    return embedded
        ? editor
        : StudioDialogFrame(
            title: 'Broadcast Output Layout Designer',
            maxWidth: 1020,
            maxHeight: 680,
            child: editor,
          );
  }
}

class OutputLayoutEditor extends StatefulWidget {
  const OutputLayoutEditor({
    super.key,
    required this.hub,
    required this.settings,
    this.overlay = false,
    this.applyImmediately = false,
  });

  static const presets = [
    OutputLayoutConfig.standard,
    OutputLayoutConfig.lyricsCentered,
    OutputLayoutConfig.scriptureClassic,
    OutputLayoutConfig.titleBottom,
    OutputLayoutConfig.defaultOverlay,
  ];
  static const presetLabels = [
    'Standard',
    'Lyrics Centered',
    'Scripture Classic',
    'Title Bottom',
    'Lower-Third',
  ];

  final BroadcastHub hub;
  final SettingsController settings;
  final bool overlay;
  final bool applyImmediately;

  @override
  State<OutputLayoutEditor> createState() => _OutputLayoutEditorState();
}

class _OutputLayoutEditorState extends State<OutputLayoutEditor> {
  static const _sample = ProjectionSlide(
    id: 'sample_preview',
    category: SlideCategory.bible,
    header: 'Psalm 23:1',
    body: 'The LORD is my shepherd; I shall not want.',
    footer: 'KJV',
  );
  static const _regions = {
    SlideElement.title: 'Header',
    SlideElement.body: 'Body',
    SlideElement.footer: 'Footer',
  };

  late OutputLayoutConfig _draft;
  SlideElement _selected = SlideElement.body;

  @override
  void initState() {
    super.initState();
    _draft = _savedLayout;
  }

  OutputLayoutConfig get _savedLayout => widget.overlay
      ? widget.settings.settings.overlayLayout
      : widget.settings.settings.broadcastLayout;

  void _persist() {
    if (widget.overlay) {
      widget.hub.setOverlayLayout(_draft);
      widget.settings.setOverlayLayout(_draft);
    } else {
      widget.hub.setBroadcastLayout(_draft);
      widget.settings.setBroadcastLayout(_draft);
    }
  }

  void _change(OutputLayoutConfig layout) {
    setState(() => _draft = layout);
    if (widget.applyImmediately) _persist();
  }

  OutputLayoutConfig _replace(
    OutputLayoutConfig layout,
    SlideElement region,
    ElementBoxSpec spec,
  ) => switch (region) {
    SlideElement.title => layout.copyWith(titleSpec: spec),
    SlideElement.body => layout.copyWith(bodySpec: spec),
    SlideElement.footer => layout.copyWith(footerSpec: spec),
  };

  void _edit(ElementBoxSpec spec) => _change(
    _replace(
      _draft,
      _selected,
      spec,
    ).copyWith(id: 'custom', name: 'Custom Layout'),
  );

  void _move(List<SlideElement> order, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= order.length) return;
    final next = [...order];
    next[index] = order[target];
    next[target] = order[index];
    var draft = _draft.copyWith(id: 'custom', name: 'Custom Layout');
    for (var position = 0; position < next.length; position++) {
      final region = next[position];
      draft = _replace(
        draft,
        region,
        draft.specFor(region).copyWith(order: position),
      );
    }
    _change(draft);
  }

  @override
  Widget build(BuildContext context) {
    final spec = _draft.specFor(_selected);
    final order = [...SlideElement.values]
      ..sort(
        (first, second) =>
            _draft.specFor(first).order.compareTo(_draft.specFor(second).order),
      );
    final preview = DarkCalibratedMonitorScope(
      child: MonitorFrame16x9(
        alpha: widget.overlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            VirtualSlideCanvas(
              slide: _sample,
              layout: _draft,
              backgroundOverride: widget.hub.activeBackground,
              typography: widget.hub.typography,
              style: widget.overlay
                  ? SlideStyle.lowerThirdDefault
                  : SlideStyle.fullScreenDefault,
            ),
            Column(
              children: [
                for (final region in order)
                  Expanded(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => setState(() => _selected = region),
                        child: Builder(
                          builder: (context) => Container(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: _selected == region
                                    ? context.studioPalette.telemetry
                                    : context.studioPalette.border,
                              ),
                            ),
                            alignment: Alignment.topLeft,
                            child: Padding(
                              padding: const EdgeInsets.all(StudioSpacing.xs),
                              child: Text(
                                _regions[region]!,
                                style: StudioTypography.telemetry,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Regions & Stack Order'),
        for (var index = 0; index < order.length; index++)
          ListTile(
            dense: true,
            title: Text(_regions[order[index]]!),
            selected: _selected == order[index],
            onTap: () => setState(() => _selected = order[index]),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Move up',
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: index == 0 ? null : () => _move(order, index, -1),
                ),
                IconButton(
                  tooltip: 'Move down',
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: index == order.length - 1
                      ? null
                      : () => _move(order, index, 1),
                ),
              ],
            ),
          ),
        SwitchListTile(
          title: const Text('Show region'),
          value: spec.visible,
          onChanged: (value) => _edit(spec.copyWith(visible: value)),
        ),
        const Text('Horizontal Alignment'),
        StudioSegmentedControl<TextAlign>(
          labels: const {
            TextAlign.left: 'Left',
            TextAlign.center: 'Center',
            TextAlign.right: 'Right',
          },
          value:
              const {
                TextAlign.left,
                TextAlign.center,
                TextAlign.right,
              }.contains(spec.alignment)
              ? spec.alignment
              : TextAlign.center,
          onChanged: (value) => _edit(spec.copyWith(alignment: value)),
        ),
        StudioSliderField(
          label: 'Font Scale (%)',
          value: spec.fontSizeScale,
          min: 0.2,
          max: 2.5,
          readout: '${(spec.fontSizeScale * 100).round()}%',
          onChanged: (value) => _edit(spec.copyWith(fontSizeScale: value)),
        ),
        StudioSliderField(
          label: 'Spacing after',
          value: spec.spacingAfter,
          min: 0,
          max: 48,
          onChanged: (value) => _edit(spec.copyWith(spacingAfter: value)),
        ),
        StudioSliderField(
          label: 'Content width',
          value: _draft.contentWidthPercent,
          min: 0.5,
          max: 1,
          readout: '${(_draft.contentWidthPercent * 100).round()}%',
          onChanged: (value) =>
              _change(_draft.copyWith(contentWidthPercent: value)),
        ),
        StudioSliderField(
          label: 'Horizontal padding',
          value: _draft.paddingHorizontal,
          min: 0,
          max: 120,
          onChanged: (value) =>
              _change(_draft.copyWith(paddingHorizontal: value)),
        ),
        StudioSliderField(
          label: 'Vertical padding',
          value: _draft.paddingVertical,
          min: 0,
          max: 120,
          onChanged: (value) =>
              _change(_draft.copyWith(paddingVertical: value)),
        ),
        SwitchListTile(
          title: const Text('Bold'),
          value: spec.isBold,
          onChanged: (value) => _edit(spec.copyWith(isBold: value)),
        ),
        SwitchListTile(
          title: const Text('Accent bar'),
          value: spec.showAccentBar,
          onChanged: (value) => _edit(spec.copyWith(showAccentBar: value)),
        ),
        StudioSegmentedControl<MainAxisAlignment>(
          labels: const {
            MainAxisAlignment.start: 'Top',
            MainAxisAlignment.center: 'Middle',
            MainAxisAlignment.end: 'Bottom',
          },
          value:
              const {
                MainAxisAlignment.start,
                MainAxisAlignment.center,
                MainAxisAlignment.end,
              }.contains(_draft.verticalAlignment)
              ? _draft.verticalAlignment
              : MainAxisAlignment.center,
          onChanged: (value) =>
              _change(_draft.copyWith(verticalAlignment: value)),
        ),
        if (widget.overlay) ...[
          StudioSliderField(
            label: 'Plate opacity',
            value: _draft.cardBackgroundOpacity,
            min: 0,
            max: 1,
            onChanged: (value) =>
                _change(_draft.copyWith(cardBackgroundOpacity: value)),
          ),
          SwitchListTile(
            title: const Text('Plate border'),
            value: _draft.showCardBorder,
            onChanged: (value) =>
                _change(_draft.copyWith(showCardBorder: value)),
          ),
          SwitchListTile(
            title: const Text('Semantic Highlight Adaptation'),
            value: _draft.semanticHighlight,
            onChanged: (value) =>
                _change(_draft.copyWith(semanticHighlight: value)),
          ),
        ],
        if (!widget.applyImmediately)
          StudioButton(
            label: 'Apply Layout',
            variant: StudioButtonVariant.primary,
            onPressed: () {
              _persist();
              Navigator.of(context).pop();
            },
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final previewBay = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            preview,
            const SizedBox(height: StudioSpacing.md),
            Wrap(
              spacing: StudioSpacing.xs,
              runSpacing: StudioSpacing.xs,
              children: [
                for (
                  var index = 0;
                  index < OutputLayoutEditor.presets.length;
                  index++
                )
                  StudioButton(
                    label: OutputLayoutEditor.presetLabels[index],
                    dense: true,
                    variant: _draft.id == OutputLayoutEditor.presets[index].id
                        ? StudioButtonVariant.primary
                        : StudioButtonVariant.secondary,
                    onPressed: () => _change(OutputLayoutEditor.presets[index]),
                  ),
              ],
            ),
          ],
        );
        if (constraints.maxWidth < 760) {
          return ListView(children: [previewBay, editor]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: ListView(children: [previewBay])),
            const SizedBox(width: StudioSpacing.bayGap),
            SizedBox(width: 330, child: ListView(children: [editor])),
          ],
        );
      },
    );
  }
}
