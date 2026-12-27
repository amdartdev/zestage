import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../broadcast/broadcast_hub.dart';
import '../../core/shortcuts/contextual_save_scope.dart';
import '../../core/theme/studio_theme.dart';
import '../../core/utils/file_name_sanitizer.dart';
import '../../data/services/media_storage_service.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../domain/models/verse_annotation.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../../rendering/shaders/procedural_shader_manager.dart';
import '../../studio_ui/components/common/studio_button.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../../studio_ui/components/common/studio_status_badge.dart';
import '../../studio_ui/components/shaders/shader_color_picker_dialog.dart';
import '../models/app_settings.dart';
import '../services/settings_controller.dart';
import 'layout_template_controls.dart';

class BroadcastOutputLayoutDialog extends StatelessWidget {
  const BroadcastOutputLayoutDialog({
    super.key,
    required this.hub,
    required this.settingsController,
    this.mediaService,
    this.embedded = false,
  });

  final BroadcastHub hub;
  final SettingsController settingsController;
  final MediaStorageService? mediaService;
  final bool embedded;

  static Future<void> show({
    required BuildContext context,
    required BroadcastHub hub,
    required SettingsController settingsController,
    MediaStorageService? mediaService,
  }) => showDialog<void>(
    context: context,
    builder: (_) => BroadcastOutputLayoutDialog(
      hub: hub,
      settingsController: settingsController,
      mediaService: mediaService,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final editor = OutputLayoutEditor(
      hub: hub,
      settings: settingsController,
      mediaService: mediaService,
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
    this.mediaService,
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
  final MediaStorageService? mediaService;
  final bool overlay;
  final bool applyImmediately;

  @override
  State<OutputLayoutEditor> createState() => _OutputLayoutEditorState();
}

class _OutputLayoutEditorState extends State<OutputLayoutEditor> {
  static final _bibleSample = ProjectionSlide(
    id: 'sample_preview',
    category: SlideCategory.bible,
    header: 'John 3:16 (KJV)',
    body:
        'For God so loved the world, that he gave his only begotten Son, '
        'that whosoever believeth in him should not perish, but have everlasting life.',
    verseNumber: 16,
    annotations: [
      VerseAnnotation(
        id: 'preview-emphasis',
        startOffset: 0,
        endOffset: 'For God so loved the world'.length,
        types: const {EmphasisType.markerHighlight},
        createdAt: DateTime.utc(2026),
      ),
    ],
    footer: 'KJV',
  );
  static const _regions = {
    SlideElement.title: 'Header',
    SlideElement.body: 'Body',
    SlideElement.footer: 'Footer',
  };

  late OutputLayoutConfig _draft;
  SlideElement _selected = SlideElement.body;
  SlideCategory _previewCategory = SlideCategory.bible;
  bool _templatesOpen = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.settings.settings
        .resolveLayoutForCategory(_previewCategory, overlay: widget.overlay)
        .withRegionBounds();
  }

  void _switchPreviewCategory(SlideCategory category) {
    final resolved = widget.settings.settings.resolveLayoutForCategory(
      category,
      overlay: widget.overlay,
    );
    setState(() {
      _previewCategory = category;
      _draft = resolved.withRegionBounds();
    });
  }

  Future<void> _assignContentLayout(
    SlideCategory category,
    String? templateId,
  ) async {
    await widget.settings.assignContentLayout(
      category: category,
      templateId: templateId,
      overlay: widget.overlay,
    );
    if (!mounted || category != _previewCategory) return;
    final resolved = widget.settings.settings.resolveLayoutForCategory(
      _previewCategory,
      overlay: widget.overlay,
    );
    setState(() => _draft = resolved.withRegionBounds());
  }

  bool _isCustomSavedTemplate(AppSettings settings) =>
      settings.customTemplatesFor(overlay: widget.overlay).any(
        (template) => template.id == _draft.id,
      );

  OutputLayoutConfig _markDraftEdited(OutputLayoutConfig updated) {
    if (_isCustomSavedTemplate(widget.settings.settings)) {
      return updated;
    }
    return updated.copyWith(id: 'custom', name: 'Custom Layout');
  }

  ProjectionSlide _previewSlide(AppSettings settings) {
    if (_previewCategory == SlideCategory.song) {
      return ProjectionSlide(
        id: 'sample_song_preview',
        category: SlideCategory.song,
        header: 'Chorus',
        body:
            'Amazing grace, how sweet the sound\n'
            'That saved a wretch like me\n'
            'I once was lost, but now am found\n'
            'Was blind, but now I see',
        footer: AppSettings.formatSongFooter(
          'Amazing Grace',
          'John Newton',
          settings.songFooterFormat,
        ),
        stanzaTag: 'Chorus',
      );
    }
    return _bibleSample;
  }

  void _persist() {
    if (widget.overlay) {
      widget.hub.setOverlayLayout(_draft);
      widget.settings.setOverlayLayout(_draft);
    } else {
      widget.hub.setBroadcastLayout(_draft);
      widget.settings.setBroadcastLayout(_draft);
    }
  }

  void _handleContextualSave() {
    _persist();
    if (!widget.applyImmediately) {
      Navigator.of(context).pop();
      return;
    }
    StudioToastOverlay.show(
      context,
      'Saved ${widget.overlay ? 'OBS Lower-Third' : 'Broadcast'} layout',
    );
  }

  void _change(OutputLayoutConfig layout) {
    setState(() => _draft = layout.withRegionBounds());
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

  void _edit(ElementBoxSpec spec) =>
      _change(_markDraftEdited(_replace(_draft, _selected, spec)));

  void _move(List<SlideElement> order, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= order.length) return;
    final next = [...order];
    next[index] = order[target];
    next[target] = order[index];
    var draft = _markDraftEdited(_draft);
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

  Future<void> _handleSaveAsNewTemplate(String name) async {
    final slug = FileNameSanitizer.sanitize(name, fallback: 'template');
    final template = _draft
        .withRegionBounds()
        .copyWith(
          id: 'tpl_${slug}_${DateTime.now().microsecondsSinceEpoch}',
          name: name,
          isLowerThird: widget.overlay,
        );
    await widget.settings.saveLayoutTemplate(template);
    if (!mounted) return;
    _change(template);
    StudioToastOverlay.show(context, 'Saved template "$name"');
  }

  Future<void> _handleUpdateActiveTemplate() async {
    final updated = _draft.withRegionBounds().copyWith(
      isLowerThird: widget.overlay,
    );
    await widget.settings.saveLayoutTemplate(updated);
    if (!mounted) return;
    _change(updated);
    StudioToastOverlay.show(context, 'Updated template "${updated.name}"');
  }

  Future<void> _handleDeleteTemplate(OutputLayoutConfig template) async {
    await widget.settings.deleteLayoutTemplate(template.id);
    if (!mounted) return;
    if (_draft.id == template.id) {
      _change(_draft.copyWith(id: 'custom', name: 'Custom Layout'));
    }
    StudioToastOverlay.show(context, 'Deleted template "${template.name}"');
  }

  Widget _regionOutline(BuildContext context, SlideElement region, Size size) {
    final bounds = _draft.regionBounds(region);
    final palette = context.studioPalette;
    final selected = region == _selected;
    return Positioned(
      left: bounds.left * size.width,
      top: bounds.top * size.height,
      width: bounds.width * size.width,
      height: bounds.height * size.height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _selected = region),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: selected ? palette.telemetry : palette.textMuted,
                width: selected ? 2 : 1,
              ),
            ),
            alignment: Alignment.topLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ColoredBox(
                color: palette.page,
                child: Text(
                  '${_regions[region]!.toUpperCase()} '
                  '(${_units(bounds.left)}, ${_units(bounds.top)})',
                  style: StudioTypography.telemetry.copyWith(
                    color: palette.telemetry,
                    fontSize: 9,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int _units(double fraction) => (fraction * 10000).round();

  Widget _geometryField(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) => StudioSliderField(
    label: label,
    value: value,
    min: min,
    max: max,
    readout: _units(value).toString(),
    onChanged: onChanged,
  );

  Future<void> _handlePickPlateImage() async {
    const typeGroup = XTypeGroup(
      label: 'Plate Background Image',
      extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'],
    );
    final picked = await openFile(acceptedTypeGroups: const [typeGroup]);
    if (picked == null || !mounted) return;
    final source = File(picked.path);
    final ext = p.extension(source.path).toLowerCase();
    if (!source.existsSync() ||
        !MediaStorageService.supportedImageExtensions.contains(ext)) {
      StudioToastOverlay.show(context, 'Unsupported or missing image file.');
      return;
    }
    try {
      final String managedPath;
      if (widget.mediaService != null) {
        final item = await widget.mediaService!.importMediaFile(
          source,
          originalName: picked.name,
        );
        managedPath = item.filePath;
      } else {
        managedPath = await MediaStorageService.copyIntoManagedStorage(
          source,
          originalName: picked.name,
        );
      }
      if (!mounted) return;
      _change(
        _markDraftEdited(
          _draft.copyWith(
            plateBackgroundType: PlateBackgroundType.image,
            plateImagePath: managedPath,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Could not import image: $e');
      }
    }
  }

  String _hexColor(Color color) =>
      '#${(color.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  Widget _plateColorRow({
    required String label,
    required Color color,
    required ValueChanged<Color> onChanged,
  }) {
    final context = this.context;
    final palette = context.studioPalette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: StudioSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            _hexColor(color),
            style: StudioTypography.telemetry.copyWith(
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(width: StudioSpacing.sm),
          InkWell(
            key: ValueKey('plate_color_$label'),
            onTap: () async {
              final picked = await ShaderColorPickerDialog.show(
                context: context,
                initialColor: color,
                title: label,
              );
              if (picked != null && mounted) onChanged(picked);
            },
            borderRadius: BorderRadius.circular(StudioRadii.sm),
            child: Container(
              width: 42,
              height: 24,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(StudioRadii.sm),
                border: Border.all(color: palette.borderActive),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ContextualSaveScope(
      onSave: _handleContextualSave,
      bindLocalShortcut: !widget.applyImmediately,
      child: ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) {
        final appSettings = widget.settings.settings;
        final spec = _draft.specFor(_selected);
        final bounds = _draft.regionBounds(_selected);
        void resize(double x, double y, double width, double height) =>
            _edit(spec.copyWith(bounds: Rect.fromLTWH(x, y, width, height)));
        final order = [...SlideElement.values]
          ..sort(
            (first, second) => _draft
                .specFor(first)
                .order
                .compareTo(_draft.specFor(second).order),
          );
        final shaderItems = <({String id, String label})>[];
        final seenShaderIds = <String>{};
        for (final preset in ShaderPreset.values) {
          if (seenShaderIds.add(preset.id)) {
            shaderItems.add((id: preset.id, label: preset.displayName));
          }
        }
        for (final shader in widget.hub.customShaders) {
          if (seenShaderIds.add(shader.id)) {
            shaderItems.add((id: shader.id, label: shader.name));
          }
        }
        final selectedShaderId =
            _draft.plateShaderId != null &&
                shaderItems.any((item) => item.id == _draft.plateShaderId)
            ? _draft.plateShaderId
            : null;

        final preview = DarkCalibratedMonitorScope(
          child: MonitorFrame16x9(
            alpha: widget.overlay,
            child: Stack(
              fit: StackFit.expand,
              children: [
                VirtualSlideCanvas(
                  slide: _previewSlide(appSettings),
                  layout: _draft,
                  backgroundOverride: widget.hub.activeBackground,
                  typography: widget.hub.typography,
                  customShaders: widget.hub.customShaders,
                  style: widget.overlay
                      ? SlideStyle.lowerThirdDefault
                      : SlideStyle.fullScreenDefault,
                ),
                LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      for (final region in order)
                        if (_draft.specFor(region).visible)
                          _regionOutline(context, region, constraints.biggest),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        final editor = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Region Inspector · ${_regions[_selected]}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: StudioSpacing.md),
            const Text('Regions & Stack Order'),
            for (var index = 0; index < order.length; index++)
              ListTile(
                dense: true,
                title: Text(_regions[order[index]]!),
                subtitle: Text(
                  '${_units(_draft.regionBounds(order[index]).width)}×'
                  '${_units(_draft.regionBounds(order[index]).height)}',
                  style: StudioTypography.telemetry,
                ),
                selected: _selected == order[index],
                onTap: () => setState(() => _selected = order[index]),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StudioButton(
                      label: _draft.specFor(order[index]).visible
                          ? 'Hide'
                          : 'Show',
                      dense: true,
                      onPressed: () {
                        final region = order[index];
                        final current = _draft.specFor(region);
                        _change(
                          _markDraftEdited(
                            _replace(
                              _draft,
                              region,
                              current.copyWith(visible: !current.visible),
                            ),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Move up',
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: index == 0
                          ? null
                          : () => _move(order, index, -1),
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
            _geometryField(
              'Horizontal X',
              bounds.left,
              0,
              1 - bounds.width,
              (x) => resize(x, bounds.top, bounds.width, bounds.height),
            ),
            _geometryField(
              'Vertical Y',
              bounds.top,
              0,
              1 - bounds.height,
              (y) => resize(bounds.left, y, bounds.width, bounds.height),
            ),
            _geometryField(
              'Region Width',
              bounds.width,
              .01,
              1 - bounds.left,
              (width) => resize(bounds.left, bounds.top, width, bounds.height),
            ),
            _geometryField(
              'Region Height',
              bounds.height,
              .01,
              1 - bounds.top,
              (height) => resize(bounds.left, bounds.top, bounds.width, height),
            ),
            StudioSliderField(
              label: 'Font Scale (%)',
              value: spec.fontSizeScale,
              min: 0.2,
              max: 2.5,
              readout: '${(spec.fontSizeScale * 100).round()}%',
              onChanged: (value) => _edit(spec.copyWith(fontSizeScale: value)),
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
            if (widget.overlay) ...[
              StudioSliderField(
                label: 'Plate opacity',
                value: _draft.cardBackgroundOpacity,
                min: 0,
                max: 1,
                onChanged: (value) => _change(
                  _markDraftEdited(
                    _draft.copyWith(cardBackgroundOpacity: value),
                  ),
                ),
              ),
              SwitchListTile(
                title: const Text('Plate border'),
                value: _draft.showCardBorder,
                onChanged: (value) => _change(
                  _markDraftEdited(_draft.copyWith(showCardBorder: value)),
                ),
              ),
              const SizedBox(height: StudioSpacing.xs),
              const Text('Plate Background'),
              const SizedBox(height: StudioSpacing.xs),
              StudioSegmentedControl<PlateBackgroundType>(
                labels: const {
                  PlateBackgroundType.solid: 'Solid',
                  PlateBackgroundType.image: 'Image',
                  PlateBackgroundType.shader: 'Shader',
                },
                value: _draft.plateBackgroundType,
                onChanged: (value) => _change(
                  _markDraftEdited(
                    _draft.copyWith(plateBackgroundType: value),
                  ),
                ),
              ),
              _plateColorRow(
                label: 'Plate color',
                color: _draft.plateBackgroundColor,
                onChanged: (color) => _change(
                  _markDraftEdited(
                    _draft.copyWith(plateBackgroundColor: color),
                  ),
                ),
              ),
              _plateColorRow(
                label: 'Border color',
                color: _draft.plateBorderColor,
                onChanged: (color) => _change(
                  _markDraftEdited(_draft.copyWith(plateBorderColor: color)),
                ),
              ),
              if (_draft.plateBackgroundType == PlateBackgroundType.image) ...[
                const SizedBox(height: StudioSpacing.xs),
                Text(
                  _draft.plateImagePath == null
                      ? 'No image selected — using solid color.'
                      : 'Image: ${p.basename(_draft.plateImagePath!)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.studioPalette.textSecondary,
                  ),
                ),
                const SizedBox(height: StudioSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: StudioButton(
                        label: _draft.plateImagePath == null
                            ? 'Import Image'
                            : 'Replace Image',
                        icon: Icons.image_outlined,
                        dense: true,
                        onPressed: _handlePickPlateImage,
                      ),
                    ),
                    if (_draft.plateImagePath != null) ...[
                      const SizedBox(width: StudioSpacing.xs),
                      StudioButton(
                        label: 'Clear',
                        icon: Icons.close,
                        dense: true,
                        onPressed: () => _change(
                          _markDraftEdited(
                            _draft.copyWith(clearPlateImagePath: true),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (_draft.plateBackgroundType == PlateBackgroundType.shader) ...[
                const SizedBox(height: StudioSpacing.xs),
                StudioDropdown<String>(
                  isExpanded: true,
                  value: selectedShaderId,
                  hint: const Text('Choose shader'),
                  items: [
                    for (final item in shaderItems)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          item.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) {
                      _change(
                        _markDraftEdited(_draft.copyWith(plateShaderId: id)),
                      );
                    }
                  },
                ),
                if (_draft.plateShaderId != null && selectedShaderId == null)
                  Padding(
                    padding: const EdgeInsets.only(top: StudioSpacing.xs),
                    child: Text(
                      'Shader not found — using solid color.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.studioPalette.accentAmber,
                      ),
                    ),
                  ),
              ],
              SwitchListTile(
                title: const Text('Semantic Highlight Adaptation'),
                value: _draft.semanticHighlight,
                onChanged: (value) => _change(
                  _markDraftEdited(_draft.copyWith(semanticHighlight: value)),
                ),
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
            final isTwoColumn = constraints.maxWidth >= 760;
            final songAssigned = appSettings.findLayoutTemplateById(
              widget.overlay
                  ? appSettings.songOverlayLayoutId
                  : appSettings.songBroadcastLayoutId,
              overlay: widget.overlay,
            );
            final bibleAssigned = appSettings.findLayoutTemplateById(
              widget.overlay
                  ? appSettings.bibleOverlayLayoutId
                  : appSettings.bibleBroadcastLayoutId,
              overlay: widget.overlay,
            );

            final templateShelf = LayoutTemplateShelf(
              activeLayout: _draft,
              settings: appSettings,
              overlay: widget.overlay,
              onSelectTemplate: _change,
              onSaveAsNewTemplate: _handleSaveAsNewTemplate,
              onUpdateActiveTemplate: _handleUpdateActiveTemplate,
              onDeleteTemplate: _handleDeleteTemplate,
            );
            final assignmentPanel = ContentLayoutAssignmentPanel(
              settings: appSettings,
              overlay: widget.overlay,
              onAssignSongsLayout: (templateId) =>
                  _assignContentLayout(SlideCategory.song, templateId),
              onAssignBibleLayout: (templateId) =>
                  _assignContentLayout(SlideCategory.bible, templateId),
              onChangeSongFooterFormat: widget.settings.setSongFooterFormat,
            );

            final previewBay = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runAlignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: StudioSpacing.sm,
                  runSpacing: StudioSpacing.xs,
                  children: [
                    Wrap(
                      spacing: StudioSpacing.xs,
                      runSpacing: StudioSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StudioButton(
                          label: _templatesOpen
                              ? 'Hide Templates'
                              : 'Templates & Defaults',
                          icon: _templatesOpen
                              ? Icons.close
                              : Icons.bookmarks_outlined,
                          dense: true,
                          variant: _templatesOpen
                              ? StudioButtonVariant.secondary
                              : StudioButtonVariant.primary,
                          tooltip:
                              'Open floating layout templates and Songs/Bible defaults',
                          onPressed: () => setState(
                            () => _templatesOpen = !_templatesOpen,
                          ),
                        ),
                        if (songAssigned != null)
                          StudioStatusBadge(
                            label: 'SONGS: ${songAssigned.name}',
                            status: StudioBadgeStatus.ok,
                            mono: false,
                          ),
                        if (bibleAssigned != null)
                          StudioStatusBadge(
                            label: 'BIBLE: ${bibleAssigned.name}',
                            status: StudioBadgeStatus.telemetry,
                            mono: false,
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: StudioSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Preview Content',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: context.studioPalette.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        StudioSegmentedControl<SlideCategory>(
                          labels: const {
                            SlideCategory.bible: 'Bible',
                            SlideCategory.song: 'Song',
                          },
                          value: _previewCategory,
                          onChanged: _switchPreviewCategory,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: StudioSpacing.sm),
                preview,
              ],
            );

            final workspaceBody = !isTwoColumn
                ? ListView(
                    children: [
                      previewBay,
                      const SizedBox(height: StudioSpacing.md),
                      editor,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: ListView(children: [previewBay])),
                      const SizedBox(width: StudioSpacing.bayGap),
                      SizedBox(width: 330, child: ListView(children: [editor])),
                    ],
                  );

            return Stack(
              children: [
                workspaceBody,
                FloatingLayoutTemplatesDrawer(
                  isOpen: _templatesOpen,
                  onClose: () => setState(() => _templatesOpen = false),
                  templateShelf: templateShelf,
                  assignmentPanel: assignmentPanel,
                ),
              ],
            );
          },
        );
      },
    ),
    );
  }
}
