import 'package:flutter/material.dart';

import '../../core/theme/studio_theme.dart';
import '../../domain/models/output_layout_config.dart';
import '../../studio_ui/components/common/studio_button.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../../studio_ui/components/common/studio_status_badge.dart';
import '../models/app_settings.dart';

/// Shared template shelf for both Broadcast Output and OBS Lower-Third Overlay
/// layout editors. Displays built-in presets, user-saved custom templates,
/// assignment badges (`SONGS` / `BIBLE`), and Save / Update / Delete controls.
class LayoutTemplateShelf extends StatelessWidget {
  const LayoutTemplateShelf({
    super.key,
    required this.activeLayout,
    required this.settings,
    required this.overlay,
    required this.onSelectTemplate,
    required this.onSaveAsNewTemplate,
    required this.onUpdateActiveTemplate,
    required this.onDeleteTemplate,
  });

  static const Map<String, String> _presetShortLabels = {
    'standard': 'Standard',
    'lyrics_centered': 'Lyrics Centered',
    'scripture_classic': 'Scripture Classic',
    'title_bottom': 'Title Bottom',
    'default_overlay': 'Lower-Third',
  };

  final OutputLayoutConfig activeLayout;
  final AppSettings settings;
  final bool overlay;
  final ValueChanged<OutputLayoutConfig> onSelectTemplate;
  final Future<void> Function(String name) onSaveAsNewTemplate;
  final Future<void> Function() onUpdateActiveTemplate;
  final Future<void> Function(OutputLayoutConfig template) onDeleteTemplate;

  String _labelForPreset(OutputLayoutConfig preset) =>
      _presetShortLabels[preset.id] ?? preset.name;

  Future<void> _promptSaveAsTemplate(BuildContext context) async {
    final suggested = activeLayout.id == 'custom' ? '' : activeLayout.name;
    final name = await _SaveLayoutTemplateDialog.show(
      context,
      initialName: suggested,
    );
    if (name == null || name.isEmpty) return;
    await onSaveAsNewTemplate(name);
  }

  Future<void> _confirmDelete(
    BuildContext context,
    OutputLayoutConfig template,
  ) async {
    final confirmed = await StudioConfirmDialog.show(
      context,
      title: 'Delete Layout Template?',
      message:
          'Delete "${template.name}"? Any Songs or Bible assignment using this template will revert to the active layout.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;
    await onDeleteTemplate(template);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final customTemplates = settings.customTemplatesFor(overlay: overlay);
    final songAssignedId = overlay
        ? settings.songOverlayLayoutId
        : settings.songBroadcastLayoutId;
    final bibleAssignedId = overlay
        ? settings.bibleOverlayLayoutId
        : settings.bibleBroadcastLayoutId;
    final isEditingSavedCustom = customTemplates.any(
      (t) => t.id == activeLayout.id,
    );

    return StudioCard(
      radius: StudioRadii.sm,
      padding: const EdgeInsets.all(StudioSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioSectionHeader(
            title: 'Layout Templates',
            trailing: Wrap(
              spacing: StudioSpacing.xs,
              runSpacing: StudioSpacing.xs,
              children: [
                if (isEditingSavedCustom)
                  StudioButton(
                    label: 'Update Template',
                    icon: Icons.save_outlined,
                    dense: true,
                    variant: StudioButtonVariant.secondary,
                    tooltip: 'Overwrite "${activeLayout.name}" with current geometry',
                    onPressed: onUpdateActiveTemplate,
                  ),
                StudioButton(
                  label: 'Save as Template',
                  icon: Icons.bookmark_add_outlined,
                  dense: true,
                  variant: StudioButtonVariant.primary,
                  tooltip: 'Save the current layout as a reusable named template',
                  onPressed: () => _promptSaveAsTemplate(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: StudioSpacing.sm),
          Text(
            'Built-in Presets',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: StudioSpacing.xs),
          Wrap(
            spacing: StudioSpacing.xs,
            runSpacing: StudioSpacing.xs,
            children: [
              for (final preset in AppSettings.builtInLayoutPresets)
                _TemplateChipTile(
                  label: _labelForPreset(preset),
                  isSelected: activeLayout.id == preset.id,
                  assignedSongs: songAssignedId == preset.id,
                  assignedBible: bibleAssignedId == preset.id,
                  onSelect: () => onSelectTemplate(
                    preset.copyWith(isLowerThird: overlay),
                  ),
                ),
            ],
          ),
          const SizedBox(height: StudioSpacing.md),
          Text(
            'Saved Templates',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: StudioSpacing.xs),
          if (customTemplates.isEmpty)
            StudioCapsule(
              padding: const EdgeInsets.all(StudioSpacing.sm),
              child: Text(
                'No custom templates saved yet. Adjust any region and click Save as Template.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textMuted,
                ),
              ),
            )
          else
            Wrap(
              spacing: StudioSpacing.xs,
              runSpacing: StudioSpacing.xs,
              children: [
                for (final template in customTemplates)
                  _TemplateChipTile(
                    label: template.name,
                    isSelected: activeLayout.id == template.id,
                    assignedSongs: songAssignedId == template.id,
                    assignedBible: bibleAssignedId == template.id,
                    onSelect: () => onSelectTemplate(template),
                    onDelete: () => _confirmDelete(context, template),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TemplateChipTile extends StatelessWidget {
  const _TemplateChipTile({
    required this.label,
    required this.isSelected,
    required this.assignedSongs,
    required this.assignedBible,
    required this.onSelect,
    this.onDelete,
  });

  final String label;
  final bool isSelected;
  final bool assignedSongs;
  final bool assignedBible;
  final VoidCallback onSelect;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return StudioCapsule(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      borderColor: isSelected ? palette.accentBorder : palette.border,
      backgroundColor: isSelected ? palette.accentSoft : palette.subPanel,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StudioButton(
            label: label,
            dense: true,
            variant: isSelected
                ? StudioButtonVariant.primary
                : StudioButtonVariant.ghost,
            tooltip: 'Load "$label" into the layout editor',
            onPressed: onSelect,
          ),
          if (assignedSongs) ...[
            const SizedBox(width: StudioSpacing.xs),
            const StudioStatusBadge(
              label: 'Songs',
              status: StudioBadgeStatus.ok,
            ),
          ],
          if (assignedBible) ...[
            const SizedBox(width: StudioSpacing.xs),
            const StudioStatusBadge(
              label: 'Bible',
              status: StudioBadgeStatus.telemetry,
            ),
          ],
          if (onDelete != null) ...[
            const SizedBox(width: 2),
            IconButton(
              tooltip: 'Delete template "$label"',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 15,
                color: palette.emergencyRed,
              ),
              onPressed: onDelete,
            ),
          ],
        ],
      ),
    );
  }
}

/// Shared panel allowing operators to assign separate layout templates for
/// Songs and Bible slides, plus configure the Song Footer Format.
class ContentLayoutAssignmentPanel extends StatelessWidget {
  const ContentLayoutAssignmentPanel({
    super.key,
    required this.settings,
    required this.overlay,
    required this.onAssignSongsLayout,
    required this.onAssignBibleLayout,
    required this.onChangeSongFooterFormat,
  });

  final AppSettings settings;
  final bool overlay;
  final ValueChanged<String?> onAssignSongsLayout;
  final ValueChanged<String?> onAssignBibleLayout;
  final ValueChanged<String> onChangeSongFooterFormat;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final templates = settings.allLayoutTemplates(overlay: overlay);
    final validIds = templates.map((t) => t.id).toSet();

    final rawSongId = overlay
        ? settings.songOverlayLayoutId
        : settings.songBroadcastLayoutId;
    final rawBibleId = overlay
        ? settings.bibleOverlayLayoutId
        : settings.bibleBroadcastLayoutId;
    final songId = validIds.contains(rawSongId) ? rawSongId : null;
    final bibleId = validIds.contains(rawBibleId) ? rawBibleId : null;

    List<DropdownMenuItem<String?>> buildItems() => [
      const DropdownMenuItem<String?>(
        value: null,
        child: Text('Use active layout', overflow: TextOverflow.ellipsis),
      ),
      for (final template in templates)
        DropdownMenuItem<String?>(
          value: template.id,
          child: Text(template.name, overflow: TextOverflow.ellipsis),
        ),
    ];

    final songsField = _LabeledDropdownField(
      label: 'Songs Layout',
      value: songId,
      items: buildItems(),
      onChanged: onAssignSongsLayout,
    );
    final bibleField = _LabeledDropdownField(
      label: 'Bible Layout',
      value: bibleId,
      items: buildItems(),
      onChanged: onAssignBibleLayout,
    );

    return StudioCard(
      radius: StudioRadii.sm,
      padding: const EdgeInsets.all(StudioSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StudioSectionHeader(title: 'Content Layout Assignments'),
          const SizedBox(height: StudioSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 460) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    songsField,
                    const SizedBox(height: StudioSpacing.sm),
                    bibleField,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: songsField),
                  const SizedBox(width: StudioSpacing.md),
                  Expanded(child: bibleField),
                ],
              );
            },
          ),
          const SizedBox(height: StudioSpacing.md),
          Divider(height: 1, color: palette.border),
          const SizedBox(height: StudioSpacing.md),
          Text(
            'Song Footer Format',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: StudioSpacing.xs),
          StudioSegmentedControl<String>(
            labels: const {
              AppSettings.songFooterTitleOnly: 'Song Name',
              AppSettings.songFooterTitleAndAuthor: 'Song Name + Author',
            },
            value:
                settings.songFooterFormat ==
                    AppSettings.songFooterTitleAndAuthor
                ? AppSettings.songFooterTitleAndAuthor
                : AppSettings.songFooterTitleOnly,
            onChanged: onChangeSongFooterFormat,
          ),
          const SizedBox(height: StudioSpacing.sm),
          Text(
            'Slide Decks use their own per-slide layouts defined in Slide Studio.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
          ),
        ],
      ),
    );
  }
}

class _LabeledDropdownField extends StatelessWidget {
  const _LabeledDropdownField({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<DropdownMenuItem<String?>> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: palette.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: StudioSpacing.xs),
        Semantics(
          label: label,
          child: StudioDropdown<String?>(
            value: value,
            isExpanded: true,
            items: items,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _SaveLayoutTemplateDialog extends StatefulWidget {
  const _SaveLayoutTemplateDialog({this.initialName = ''});

  final String initialName;

  static Future<String?> show(
    BuildContext context, {
    String initialName = '',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _SaveLayoutTemplateDialog(initialName: initialName),
    );
  }

  @override
  State<_SaveLayoutTemplateDialog> createState() =>
      _SaveLayoutTemplateDialogState();
}

class _SaveLayoutTemplateDialogState extends State<_SaveLayoutTemplateDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 'Enter a template name before saving.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return StudioDialogFrame(
      title: 'Save Layout Template',
      maxWidth: 440,
      maxHeight: 250,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StudioButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: StudioSpacing.sm),
          StudioButton(
            label: 'Save Template',
            variant: StudioButtonVariant.primary,
            onPressed: _submit,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Name this layout so you can reuse it or assign it to Songs or Bible slides.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: StudioSpacing.sm),
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              hintText: 'Template name (e.g. Sunday Worship Lyrics)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: StudioSpacing.xs),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.emergencyRed),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
