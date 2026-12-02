import 'dart:io';

import 'package:flutter/material.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../domain/models/bible_models.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../settings/services/settings_controller.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';

class BibleTranslationsDialog extends StatelessWidget {
  const BibleTranslationsDialog({
    super.key,
    required this.bibleService,
    required this.repository,
    this.settings,
    this.hub,
  });

  final BibleService bibleService;
  final LibraryRepository repository;
  final SettingsController? settings;
  final BroadcastHub? hub;

  static Future<void> show({
    required BuildContext context,
    required BibleService bibleService,
    required LibraryRepository repository,
    SettingsController? settings,
    BroadcastHub? hub,
  }) => showDialog<void>(
    context: context,
    builder: (_) => BibleTranslationsDialog(
      bibleService: bibleService,
      repository: repository,
      settings: settings,
      hub: hub,
    ),
  );

  @override
  Widget build(BuildContext context) => StudioDialogFrame(
    title: 'Bible Versions',
    maxHeight: 680,
    child: BibleVersionsManager(
      service: bibleService,
      settings: settings,
      hub: hub,
    ),
  );
}

class BibleVersionsManager extends StatefulWidget {
  const BibleVersionsManager({
    super.key,
    required this.service,
    this.settings,
    this.hub,
    this.showHeading = false,
  });

  final BibleService service;
  final SettingsController? settings;
  final BroadcastHub? hub;
  final bool showHeading;

  @override
  State<BibleVersionsManager> createState() => _BibleVersionsManagerState();
}

class _BibleVersionsManagerState extends State<BibleVersionsManager> {
  bool _catalog = false;
  bool _busy = false;
  String _query = '';
  String? _confirming;
  String? _status;
  final _importPath = TextEditingController();

  @override
  void dispose() {
    _importPath.dispose();
    super.dispose();
  }

  bool _uses(ProjectionSlide? slide, BibleMetadata version) {
    final translation = slide?.footer.split('•').first.trim().toLowerCase();
    return slide?.category == SlideCategory.bible &&
        (translation == version.abbreviation.toLowerCase() ||
            translation == version.name.toLowerCase());
  }

  String? _blocked(BibleMetadata version) {
    if (_uses(widget.hub?.frozenSlide, version)) {
      return 'Currently frozen on output';
    }
    if (_uses(widget.hub?.liveSlide, version)) return 'Currently on air';
    if (widget.service.installedVersions.length <= 1) {
      return 'Last remaining installed version';
    }
    return null;
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted) _status = error.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.service,
        widget.settings,
        widget.hub,
      ]),
      builder: (context, _) {
        final installed = widget.service.installedVersions
            .map((version) => version.metadata)
            .toList();
        final catalog = widget.service.allCatalogVersions;
        final ids = installed.map((version) => version.id).toSet();
        final explore = catalog
            .where((version) => !ids.contains(version.id))
            .toList();
        final palette = context.studioPalette;
        final pins = widget.settings?.settings.pinnedBibleVersions ?? const [];
        final items = (_catalog ? explore : installed)
            .where(
              (item) => '${item.name} ${item.abbreviation} ${item.languageName}'
                  .toLowerCase()
                  .contains(_query),
            )
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeading) ...[
              Text(
                'Bible Versions',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontSize: 24),
              ),
              const SizedBox(height: StudioSpacing.xs),
              const Text(
                'Download editions for offline use and pin the ones you use most.',
              ),
              const SizedBox(height: StudioSpacing.lg),
            ],
            StudioSegmentedControl<bool>(
              labels: {
                false: 'Installed (${installed.length})',
                true: 'Explore Catalog (${explore.length})',
              },
              value: _catalog,
              onChanged: (value) => setState(() {
                _catalog = value;
                _confirming = null;
              }),
            ),
            const SizedBox(height: StudioSpacing.sm),
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: palette.subPanel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(StudioRadii.sm),
                  borderSide: BorderSide(color: palette.border),
                ),
                hintText: 'Search by name or abbreviation',
              ),
              onChanged: (query) =>
                  setState(() => _query = query.trim().toLowerCase()),
            ),
            const SizedBox(height: StudioSpacing.sm),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('No matching Bible versions'))
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: StudioSpacing.sm),
                      itemBuilder: (context, index) {
                        final version = items[index];
                        final pinned = pins.contains(version.id);
                        final active =
                            widget.service.activeVersion?.id == version.id;
                        final blocked = _catalog ? null : _blocked(version);
                        final onAir = _uses(widget.hub?.liveSlide, version);
                        final metadata = Row(
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.subPanel,
                                border: Border.all(color: palette.border),
                                borderRadius: BorderRadius.circular(
                                  StudioRadii.xs,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(StudioSpacing.sm),
                                child: Text(
                                  version.abbreviation,
                                  style: StudioTypography.telemetry,
                                ),
                              ),
                            ),
                            const SizedBox(width: StudioSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    version.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (active || pinned || onAir)
                                    Text(
                                      [
                                        if (active) 'Selected',
                                        if (pinned) 'Pinned',
                                        if (onAir) 'On air',
                                      ].join(' · '),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                        final actions = Wrap(
                          spacing: StudioSpacing.sm,
                          children: [
                            if (!active && !_catalog)
                              StudioButton(
                                label: 'Use',
                                dense: true,
                                onPressed: _busy
                                    ? null
                                    : () => _run(() async {
                                        await widget.service
                                            .loadAndActivateVersion(version.id);
                                      }),
                              ),
                            if (_catalog)
                              StudioButton(
                                label: 'Download',
                                dense: true,
                                onPressed: _busy
                                    ? null
                                    : () => _run(() async {
                                        await widget.service.pinVersionOffline(
                                          version.id,
                                        );
                                      }),
                              ),
                            if (!_catalog && widget.settings != null)
                              StudioButton(
                                label: pinned ? 'Unpin' : 'Pin',
                                dense: true,
                                onPressed: !pinned && pins.length >= 3
                                    ? null
                                    : () {
                                        final settings = widget.settings!;
                                        final updated = [
                                          ...settings
                                              .settings
                                              .pinnedBibleVersions,
                                        ];
                                        if (!updated.remove(version.id)) {
                                          updated.add(version.id);
                                        }
                                        settings.updateSettings(
                                          settings.settings.copyWith(
                                            pinnedBibleVersions: updated,
                                          ),
                                        );
                                      },
                              ),
                            if (!_catalog)
                              StudioButton(
                                label: 'Remove',
                                dense: true,
                                onPressed: _busy || blocked != null
                                    ? null
                                    : () => setState(
                                        () => _confirming = version.id,
                                      ),
                              ),
                          ],
                        );
                        return Container(
                          padding: const EdgeInsets.all(StudioSpacing.sm),
                          decoration: BoxDecoration(
                            color: active
                                ? palette.accentSoft
                                : palette.subPanel,
                            border: Border.all(
                              color: active
                                  ? palette.accentBorder
                                  : palette.border,
                            ),
                            borderRadius: BorderRadius.circular(StudioRadii.sm),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  if (constraints.maxWidth < 465) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [metadata, actions],
                                    );
                                  }
                                  return Row(
                                    children: [
                                      Expanded(child: metadata),
                                      const SizedBox(width: StudioSpacing.sm),
                                      actions,
                                    ],
                                  );
                                },
                              ),
                              if (blocked != null) Text(blocked),
                              if (_confirming == version.id && blocked == null)
                                Wrap(
                                  spacing: StudioSpacing.sm,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text('Remove this version?'),
                                    StudioButton(
                                      label: 'Remove',
                                      dense: true,
                                      variant: StudioButtonVariant.danger,
                                      onPressed: _busy
                                          ? null
                                          : () => _run(() async {
                                              final reason = _blocked(version);
                                              if (reason != null) {
                                                throw StateError(reason);
                                              }
                                              if (!await widget.service
                                                  .deleteBibleVersion(
                                                    version.id,
                                                  )) {
                                                throw StateError(
                                                  'Could not remove ${version.abbreviation}',
                                                );
                                              }
                                              final settings = widget.settings;
                                              if (settings != null) {
                                                await settings.updateSettings(
                                                  settings.settings.copyWith(
                                                    pinnedBibleVersions:
                                                        settings
                                                            .settings
                                                            .pinnedBibleVersions
                                                            .where(
                                                              (id) =>
                                                                  id !=
                                                                  version.id,
                                                            )
                                                            .toList(),
                                                  ),
                                                );
                                              }
                                              if (mounted) _confirming = null;
                                            }),
                                    ),
                                    StudioButton(
                                      label: 'Cancel',
                                      dense: true,
                                      onPressed: () =>
                                          setState(() => _confirming = null),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_status != null) Text(_status!),
            if (widget.settings != null)
              Text(
                'Pinned ${pins.length} of 3 for quick access in Live Studio',
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _importPath,
                    decoration: const InputDecoration(
                      hintText: 'Path to a Bible JSON file',
                    ),
                  ),
                ),
                StudioButton(
                  label: 'Import JSON',
                  dense: true,
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await widget.service.importBibleFile(
                            File(_importPath.text.trim()),
                          );
                          if (mounted) _importPath.clear();
                        }),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
