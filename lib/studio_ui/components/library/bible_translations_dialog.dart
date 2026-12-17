import 'dart:io';

import 'package:material_ui/material_ui.dart';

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
    this.header,
  });

  final BibleService service;
  final SettingsController? settings;
  final BroadcastHub? hub;
  final Widget? header;

  @override
  State<BibleVersionsManager> createState() => _BibleVersionsManagerState();
}

class _BibleVersionsManagerState extends State<BibleVersionsManager> {
  bool _catalog = false;
  bool _busy = false;
  String _query = '';
  String? _catalogLanguage;
  String? _confirming;
  String? _status;
  final _importPath = TextEditingController();
  final _dialogResultsScroll = ScrollController();

  @override
  void dispose() {
    _importPath.dispose();
    _dialogResultsScroll.dispose();
    super.dispose();
  }

  bool _uses(ProjectionSlide? slide, BibleMetadata version) {
    final translation = slide?.footer.split('•').first.trim().toLowerCase();
    return slide?.category == SlideCategory.bible &&
        (translation == version.abbreviation.toLowerCase() ||
            translation == version.name.toLowerCase());
  }

  void _resetDialogResultsScroll() {
    if (_dialogResultsScroll.hasClients) _dialogResultsScroll.jumpTo(0);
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
        final languageNames = <String, String>{};
        final matchingByLanguage = <String, List<BibleMetadata>>{};
        bool matchesSearch(BibleMetadata version) =>
            '${version.name} ${version.abbreviation} ${version.languageName}'
                .toLowerCase()
                .contains(_query);
        if (_catalog) {
          for (final version in explore) {
            final language = version.language.trim().toLowerCase();
            final code = language.isEmpty ? 'und' : language;
            final name = version.languageName.trim();
            languageNames.putIfAbsent(
              code,
              () => name.isNotEmpty
                  ? name
                  : (code == 'und' ? 'Unknown language' : code),
            );
            if (matchesSearch(version)) {
              (matchingByLanguage[code] ??= []).add(version);
            }
          }
        }
        final languages = languageNames.entries.toList()
          ..sort(
            (a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()),
          );
        final selectedLanguage = languageNames.containsKey(_catalogLanguage)
            ? _catalogLanguage
            : null;
        final items = <BibleMetadata>[];
        final languageHeadings = <int, String>{};
        if (_catalog) {
          for (final language in languages) {
            if (selectedLanguage != null && selectedLanguage != language.key) {
              continue;
            }
            final group = matchingByLanguage[language.key];
            if (group == null) continue;
            languageHeadings[items.length] = language.value;
            items.addAll(group);
          }
        } else {
          items.addAll(installed.where(matchesSearch));
        }
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.header case final heading?) ...[
              heading,
              const SizedBox(height: StudioSpacing.lg),
            ],
            StudioSegmentedControl<bool>(
              labels: {
                false: 'Installed (${installed.length})',
                true: 'Explore Catalog (${explore.length})',
              },
              value: _catalog,
              onChanged: (value) {
                _resetDialogResultsScroll();
                setState(() {
                  _catalog = value;
                  _confirming = null;
                });
              },
            ),
            const SizedBox(height: StudioSpacing.sm),
            if (_catalog && languages.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: selectedLanguage ?? '',
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Language',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(StudioRadii.sm),
                  ),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All languages'),
                  ),
                  for (final language in languages)
                    DropdownMenuItem(
                      value: language.key,
                      child: Text(
                        language.value,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  _resetDialogResultsScroll();
                  setState(() => _catalogLanguage = value == '' ? null : value);
                },
              ),
              const SizedBox(height: StudioSpacing.sm),
            ],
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
          ],
        );
        final results = items.isEmpty
            ? const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(StudioSpacing.lg),
                  child: Center(child: Text('No matching Bible versions')),
                ),
              )
            : SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: StudioSpacing.sm),
                itemBuilder: (context, index) {
                  final version = items[index];
                  final pinned = pins.contains(version.id);
                  final active = widget.service.activeVersion?.id == version.id;
                  final blocked = _catalog ? null : _blocked(version);
                  final onAir = _uses(widget.hub?.liveSlide, version);
                  final metadata = Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.subPanel,
                          border: Border.all(color: palette.border),
                          borderRadius: BorderRadius.circular(StudioRadii.xs),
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
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (active || pinned || onAir)
                              Text(
                                [
                                  if (active) 'Selected',
                                  if (pinned) 'Pinned',
                                  if (onAir) 'On air',
                                ].join(' · '),
                                style: Theme.of(context).textTheme.bodySmall,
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
                                  await widget.service.loadAndActivateVersion(
                                    version.id,
                                  );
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
                                    ...settings.settings.pinnedBibleVersions,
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
                              : () => setState(() => _confirming = version.id),
                        ),
                    ],
                  );
                  final card = Container(
                    padding: const EdgeInsets.all(StudioSpacing.sm),
                    decoration: BoxDecoration(
                      color: active ? palette.accentSoft : palette.subPanel,
                      border: Border.all(
                        color: active ? palette.accentBorder : palette.border,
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                            .deleteBibleVersion(version.id)) {
                                          throw StateError(
                                            'Could not remove ${version.abbreviation}',
                                          );
                                        }
                                        final settings = widget.settings;
                                        if (settings != null) {
                                          await settings.updateSettings(
                                            settings.settings.copyWith(
                                              pinnedBibleVersions: settings
                                                  .settings
                                                  .pinnedBibleVersions
                                                  .where(
                                                    (id) => id != version.id,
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
                  final languageHeading = languageHeadings[index];
                  if (languageHeading == null) return card;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: StudioSpacing.sm,
                        ),
                        child: Semantics(
                          header: true,
                          child: Text(
                            languageHeading,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ),
                      card,
                    ],
                  );
                },
              );
        final footer = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
        if (widget.header != null) {
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: header),
              results,
              SliverToBoxAdapter(child: footer),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: CustomScrollView(
                controller: _dialogResultsScroll,
                slivers: [results],
              ),
            ),
            footer,
          ],
        );
      },
    );
  }
}
