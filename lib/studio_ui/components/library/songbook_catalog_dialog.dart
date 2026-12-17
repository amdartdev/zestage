import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/services/songbook_catalog_service.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/songbook_catalog.dart';
import '../../../settings/services/settings_controller.dart';
import '../common/studio_button.dart';
import '../common/studio_catalog_widgets.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';

/// Offline-first Songbook Catalog & Custom Feeds browser dialog.
///
/// Allows operators to:
/// 1. Browse, multi-select, and 1-click or bulk install/update/remove
///    public-domain starter songbooks and collections from custom church or
///    denomination `manifest.json` feeds.
/// 2. Subscribe to custom feed URLs (`https://`, `http://`, `file://`) and
///    install an entire feed in one action.
/// 3. Publish one or more local Songbooks as a ready-to-host `.zsongs` +
///    `manifest.json` bundle with auto-computed SHA-256 checksums.
class SongbookCatalogDialog extends StatefulWidget {
  final LibraryRepository repository;
  final BibleService bibleService;
  final SettingsController settingsController;
  final SongbookCatalogService catalogService;
  final VoidCallback? onLibraryChanged;

  const SongbookCatalogDialog({
    super.key,
    required this.repository,
    required this.bibleService,
    required this.settingsController,
    this.catalogService = const SongbookCatalogService(),
    this.onLibraryChanged,
  });

  static Future<void> show({
    required BuildContext context,
    required LibraryRepository repository,
    required BibleService bibleService,
    required SettingsController settingsController,
    SongbookCatalogService catalogService = const SongbookCatalogService(),
    VoidCallback? onLibraryChanged,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => SongbookCatalogDialog(
        repository: repository,
        bibleService: bibleService,
        settingsController: settingsController,
        catalogService: catalogService,
        onLibraryChanged: onLibraryChanged,
      ),
    );
  }

  @override
  State<SongbookCatalogDialog> createState() => _SongbookCatalogDialogState();
}

class _SongbookCatalogDialogState extends State<SongbookCatalogDialog> {
  int _activeTab = 0; // 0 = Browse Catalog, 1 = Custom Feeds & Publish
  bool _isLoading = true;
  String _searchQuery = '';
  String? _selectedLanguage;
  String? _selectedFeedId;
  CatalogLoadResult _result = const CatalogLoadResult(entries: []);

  // Per-item download progress (single-item or batch)
  final Map<String, double> _downloadProgress = {};

  // Multi-select & batch orchestration state
  final Set<String> _selectedEntryIds = {};
  bool _isBatchRunning = false;
  bool _isBatchCancelling = false;
  CatalogBatchCancelToken? _cancelToken;
  CatalogBatchProgress? _batchProgress;
  final Map<String, StudioCatalogItemBatchState> _batchStates = {};
  final Map<String, String> _batchErrors = {};
  List<SongbookCatalogEntry> _failedBatchEntries = const [];
  String? _batchSummaryMessage;

  // Custom feeds & multi-collection publish state
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _feedNameController = TextEditingController();
  final TextEditingController _feedUrlController = TextEditingController();
  final TextEditingController _publishBaseUrlController =
      TextEditingController();
  final Set<String> _publishSongbookIds = {};
  bool _mergeExistingManifest = false;
  String? _feedFormError;

  @override
  void initState() {
    super.initState();
    _syncLocalPublishSelection();
    _refreshCatalog();
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _searchController.dispose();
    _feedNameController.dispose();
    _feedUrlController.dispose();
    _publishBaseUrlController.dispose();
    super.dispose();
  }

  void _syncLocalPublishSelection() {
    final localIds = widget.repository.listSongBooks().map((b) => b.id).toSet();
    _publishSongbookIds.removeWhere((id) => !localIds.contains(id));
    if (_publishSongbookIds.isEmpty && localIds.isNotEmpty) {
      _publishSongbookIds.add(localIds.first);
    }
  }

  Future<void> _refreshCatalog() async {
    setState(() => _isLoading = true);
    final res = await widget.catalogService.loadCatalog(
      customFeeds: widget.settingsController.settings.customSongbookFeeds,
    );
    if (!mounted) return;
    final availableIds = res.entries.map((e) => e.id).toSet();
    setState(() {
      _result = res;
      _selectedEntryIds.removeWhere((id) => !availableIds.contains(id));
      _syncLocalPublishSelection();
      _isLoading = false;
    });
  }

  Future<void> _handleInstallSingle(SongbookCatalogEntry entry) async {
    if (_isBatchRunning) return;
    setState(() {
      _downloadProgress[entry.id] = 0.05;
      _batchErrors.remove(entry.id);
    });
    final res = await widget.catalogService.installEntry(
      entry: entry,
      database: widget.repository.database,
      bibleService: widget.bibleService,
      onProgress: (p) {
        if (mounted) {
          setState(() => _downloadProgress[entry.id] = p);
        }
      },
    );
    if (!mounted) return;
    setState(() => _downloadProgress.remove(entry.id));

    if (!res.success) {
      StudioToastOverlay.show(
        context,
        res.errorMessage ?? 'Failed to install "${entry.title}".',
      );
      return;
    }

    await widget.settingsController.recordInstalledSongbookVersion(
      entry.id,
      entry.version,
    );
    if (!mounted) return;
    setState(() {
      _syncLocalPublishSelection();
    });
    widget.onLibraryChanged?.call();
    StudioToastOverlay.show(
      context,
      'Installed "${entry.title}" (${res.importedCount} songs)',
    );
  }

  Future<void> _handleBatchInstall(
    List<SongbookCatalogEntry> entries, {
    bool skipUpToDate = false,
  }) async {
    if (_isBatchRunning || entries.isEmpty) return;

    final token = CatalogBatchCancelToken();
    final installedVersions =
        widget.settingsController.settings.installedSongbookCatalogVersions;

    setState(() {
      _isBatchRunning = true;
      _isBatchCancelling = false;
      _cancelToken = token;
      _batchSummaryMessage = null;
      _failedBatchEntries = const [];
      _batchStates
        ..clear()
        ..addEntries(
          entries.map(
            (e) => MapEntry(e.id, StudioCatalogItemBatchState.queued),
          ),
        );
      _batchErrors.clear();
      _downloadProgress.clear();
      _batchProgress = CatalogBatchProgress(
        totalEntries: entries.length,
        completedEntries: 0,
        overallProgress: 0.0,
      );
    });

    final res = await widget.catalogService.installEntries(
      entries: entries,
      database: widget.repository.database,
      bibleService: widget.bibleService,
      installedVersions: installedVersions,
      skipUpToDate: skipUpToDate,
      cancelToken: token,
      onProgress: (p) {
        if (!mounted) return;
        setState(() {
          _batchProgress = p;
          for (final entryProgress in p.perEntryProgress.entries) {
            final id = entryProgress.key;
            final val = entryProgress.value;
            if (val >= 1.0) {
              _downloadProgress.remove(id);
              _batchStates[id] = StudioCatalogItemBatchState.done;
            } else if (val > 0.0) {
              _downloadProgress[id] = val;
              _batchStates[id] = StudioCatalogItemBatchState.running;
            }
          }
        });
      },
    );

    if (res.installedVersionsMap.isNotEmpty) {
      await widget.settingsController.recordInstalledSongbookVersions(
        res.installedVersionsMap,
      );
    }

    if (!mounted) return;
    final entryById = {for (final e in entries) e.id: e};
    final failedEntries = [
      for (final id in res.failuresByEntryId.keys)
        if (entryById.containsKey(id)) entryById[id]!,
    ];

    setState(() {
      _isBatchRunning = false;
      _isBatchCancelling = false;
      _cancelToken = null;
      _batchProgress = null;
      _downloadProgress.clear();
      _batchStates.clear();
      for (final installed in res.installedEntries) {
        _selectedEntryIds.remove(installed.id);
      }
      _batchErrors
        ..clear()
        ..addAll(res.failuresByEntryId);
      _failedBatchEntries = failedEntries;
      _syncLocalPublishSelection();

      if (res.hasFailures || res.cancelled) {
        final parts = <String>[
          'Installed ${res.succeededCount} of ${entries.length}',
          if (res.failuresByEntryId.isNotEmpty)
            '${res.failuresByEntryId.length} failed',
          if (res.cancelled) 'cancelled',
        ];
        _batchSummaryMessage = parts.join(' · ');
      } else {
        _batchSummaryMessage = null;
      }
    });

    if (res.succeededCount > 0) {
      widget.onLibraryChanged?.call();
    }

    if (!res.hasFailures && !res.cancelled) {
      StudioToastOverlay.show(
        context,
        'Installed ${res.succeededCount} '
        '${res.succeededCount == 1 ? 'songbook' : 'songbooks'} '
        '(${res.totalSongsImported} songs)',
      );
    }
  }

  Future<void> _handleInstallFeed(SongbookFeedSource feed) async {
    if (_isBatchRunning) return;
    final feedEntries = _result.entries
        .where((e) => e.feedId == feed.id)
        .toList();
    if (feedEntries.isEmpty) {
      StudioToastOverlay.show(
        context,
        'No songbooks available from "${feed.name}". Try refreshing first.',
      );
      return;
    }
    setState(() => _activeTab = 0);
    await _handleBatchInstall(feedEntries, skipUpToDate: true);
  }

  Future<void> _handleUninstall(SongbookCatalogEntry entry) async {
    if (_isBatchRunning) return;
    final confirmed = await StudioConfirmDialog.show(
      context,
      title: 'Remove Catalog Songbook?',
      message:
          'Remove "${entry.title}" from your local library? Your own custom songbooks will not be affected.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    widget.catalogService.uninstallEntry(
      songbookId: entry.id,
      database: widget.repository.database,
    );
    await widget.settingsController.removeInstalledSongbookVersion(entry.id);
    if (!mounted) return;
    setState(() {
      _selectedEntryIds.remove(entry.id);
      _syncLocalPublishSelection();
    });
    widget.onLibraryChanged?.call();
    StudioToastOverlay.show(context, 'Removed "${entry.title}"');
  }

  Future<void> _handleRemoveSelected(
    List<SongbookCatalogEntry> installedSelection,
  ) async {
    if (_isBatchRunning || installedSelection.isEmpty) return;
    final confirmed = await StudioConfirmDialog.show(
      context,
      title: 'Remove ${installedSelection.length} Songbooks?',
      message:
          'Remove ${installedSelection.length} selected songbooks from your local library? Your own custom songbooks will not be affected.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    for (final entry in installedSelection) {
      widget.catalogService.uninstallEntry(
        songbookId: entry.id,
        database: widget.repository.database,
      );
      await widget.settingsController.removeInstalledSongbookVersion(entry.id);
    }
    if (!mounted) return;
    setState(() {
      for (final entry in installedSelection) {
        _selectedEntryIds.remove(entry.id);
      }
      _syncLocalPublishSelection();
    });
    widget.onLibraryChanged?.call();
    StudioToastOverlay.show(
      context,
      'Removed ${installedSelection.length} songbooks',
    );
  }

  Future<void> _handleAddFeed() async {
    final name = _feedNameController.text.trim();
    final url = _feedUrlController.text.trim();
    if (name.isEmpty) {
      setState(() => _feedFormError = 'Please enter a feed name.');
      return;
    }
    if (!SongbookCatalogService.isValidFeedUrl(url)) {
      setState(
        () => _feedFormError =
            'URL must start with https://, http://, or file://',
      );
      return;
    }

    final feed = SongbookFeedSource(
      id: 'feed_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      manifestUrl: url,
      enabled: true,
    );
    await widget.settingsController.addCustomSongbookFeed(feed);
    if (!mounted) return;
    _feedNameController.clear();
    _feedUrlController.clear();
    setState(() => _feedFormError = null);
    await _refreshCatalog();
    if (mounted) {
      StudioToastOverlay.show(context, 'Added feed "${feed.name}"');
    }
  }

  Future<void> _handleDeleteFeed(SongbookFeedSource feed) async {
    final confirmed = await StudioConfirmDialog.show(
      context,
      title: 'Remove Custom Feed?',
      message:
          'Unsubscribe from "${feed.name}"? Songbooks already installed from this feed will remain in your library.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await widget.settingsController.removeCustomSongbookFeed(feed.id);
    if (!mounted) return;
    if (_selectedFeedId == feed.id) {
      _selectedFeedId = null;
    }
    await _refreshCatalog();
    if (mounted) {
      StudioToastOverlay.show(context, 'Removed feed "${feed.name}"');
    }
  }

  Future<void> _handlePublishLocalFeed() async {
    final localBooks = widget.repository.listSongBooks();
    if (localBooks.isEmpty) {
      StudioToastOverlay.show(
        context,
        'Create or import a songbook first before publishing a feed.',
      );
      return;
    }
    final selectedBooks = localBooks
        .where((b) => _publishSongbookIds.contains(b.id))
        .toList();
    if (selectedBooks.isEmpty) {
      StudioToastOverlay.show(
        context,
        'Select at least one local songbook to publish.',
      );
      return;
    }

    final collections = <SongBookCollection>[];
    for (final book in selectedBooks) {
      final songs = widget.repository.getSongsInBook(book.id);
      if (songs.isEmpty) continue;
      collections.add(
        SongBookCollection(
          id: book.id,
          abbreviation: book.abbreviation,
          title: book.title,
          author: book.author,
          copyright: book.copyright,
          songs: songs,
        ),
      );
    }
    if (collections.isEmpty) {
      StudioToastOverlay.show(
        context,
        'Selected songbooks have no songs to publish.',
      );
      return;
    }

    try {
      final dirPath = await getDirectoryPath(
        confirmButtonText: 'Export Feed Here',
      );
      if (dirPath == null || !mounted) return;

      final published = await widget.catalogService.publishCollectionsAsFeed(
        collections: collections,
        outputDir: Directory(dirPath),
        baseDownloadUrl: _publishBaseUrlController.text.trim(),
        mergeExistingManifest: _mergeExistingManifest,
      );
      if (mounted) {
        StudioToastOverlay.show(
          context,
          'Exported ${published.songbookFiles.length} '
          '${published.songbookFiles.length == 1 ? 'songbook' : 'songbooks'} '
          '& manifest.json to ${published.manifestFile.parent.path}',
        );
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Publish failed: $e');
      }
    }
  }

  Future<void> _requestClose() async {
    if (!_isBatchRunning) {
      Navigator.of(context).pop();
      return;
    }
    final confirmCancel = await StudioConfirmDialog.show(
      context,
      title: 'Cancel Batch Install?',
      message:
          'A batch songbook installation is currently running. Cancel remaining items and close?',
      confirmLabel: 'Cancel & Close',
      destructive: true,
    );
    if (!confirmCancel || !mounted) return;
    _cancelToken?.cancel();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return PopScope(
      canPop: !_isBatchRunning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isBatchRunning) {
          _requestClose();
        }
      },
      child: StudioDialogFrame(
        title: 'Songbook Catalog & Custom Feeds',
        maxWidth: 840,
        maxHeight: 680,
        footer: Row(
          children: [
            Expanded(
              child: Text(
                '${_result.entries.length} catalog '
                '${_result.entries.length == 1 ? 'collection' : 'collections'} available',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ),
            const SizedBox(width: StudioSpacing.sm),
            StudioButton(
              label: 'Close',
              dense: true,
              tooltip: 'Close catalog dialog',
              onPressed: _requestClose,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.xs,
              children: [
                StudioSegmentedControl<int>(
                  labels: const {
                    0: 'Browse Catalog',
                    1: 'Custom Feeds & Publish',
                  },
                  value: _activeTab,
                  onChanged: (t) => setState(() => _activeTab = t),
                ),
                StudioButton(
                  label: 'Refresh',
                  dense: true,
                  icon: Icons.refresh_rounded,
                  tooltip: 'Reload all enabled songbook feeds',
                  onPressed: _isLoading || _isBatchRunning
                      ? null
                      : _refreshCatalog,
                ),
              ],
            ),
            const SizedBox(height: StudioSpacing.md),
            Expanded(
              child: _activeTab == 0
                  ? _CatalogBrowseTab(
                      result: _result,
                      isLoading: _isLoading,
                      searchController: _searchController,
                      searchQuery: _searchQuery,
                      selectedLanguage: _selectedLanguage,
                      selectedFeedId: _selectedFeedId,
                      installedIds: widget.repository
                          .listSongBooks()
                          .map((b) => b.id)
                          .toSet(),
                      installedVersions: widget
                          .settingsController
                          .settings
                          .installedSongbookCatalogVersions,
                      selectedEntryIds: _selectedEntryIds,
                      downloadProgress: _downloadProgress,
                      isBatchRunning: _isBatchRunning,
                      isBatchCancelling: _isBatchCancelling,
                      batchProgress: _batchProgress,
                      batchStates: _batchStates,
                      batchErrors: _batchErrors,
                      batchSummaryMessage: _batchSummaryMessage,
                      failedBatchEntries: _failedBatchEntries,
                      onSearchChanged: (v) => setState(() => _searchQuery = v),
                      onClearSearch: () => setState(() {
                        _searchController.clear();
                        _searchQuery = '';
                      }),
                      onLanguageChanged: (lang) =>
                          setState(() => _selectedLanguage = lang),
                      onFeedChanged: (feedId) =>
                          setState(() => _selectedFeedId = feedId),
                      onRetryFeeds: _refreshCatalog,
                      onToggleEntrySelected: (id, selected) {
                        setState(() {
                          if (selected) {
                            _selectedEntryIds.add(id);
                          } else {
                            _selectedEntryIds.remove(id);
                          }
                        });
                      },
                      onToggleSelectAllVisible: (visibleIds, selectAll) {
                        setState(() {
                          if (selectAll) {
                            _selectedEntryIds.addAll(visibleIds);
                          } else {
                            _selectedEntryIds.removeAll(visibleIds);
                          }
                        });
                      },
                      onClearSelection: () =>
                          setState(() => _selectedEntryIds.clear()),
                      onInstallSingle: _handleInstallSingle,
                      onUninstallSingle: _handleUninstall,
                      onBatchInstall: _handleBatchInstall,
                      onRemoveSelected: _handleRemoveSelected,
                      onCancelBatch: () {
                        setState(() => _isBatchCancelling = true);
                        _cancelToken?.cancel();
                      },
                      onRetryFailed: () =>
                          _handleBatchInstall(_failedBatchEntries),
                      onDismissBatchSummary: () => setState(() {
                        _batchSummaryMessage = null;
                        _failedBatchEntries = const [];
                        _batchErrors.clear();
                      }),
                    )
                  : _CustomFeedsTab(
                      feeds: widget
                          .settingsController
                          .settings
                          .customSongbookFeeds,
                      catalogEntries: _result.entries,
                      installedIds: widget.repository
                          .listSongBooks()
                          .map((b) => b.id)
                          .toSet(),
                      installedVersions: widget
                          .settingsController
                          .settings
                          .installedSongbookCatalogVersions,
                      localBooks: widget.repository.listSongBooks(),
                      feedNameController: _feedNameController,
                      feedUrlController: _feedUrlController,
                      publishBaseUrlController: _publishBaseUrlController,
                      feedFormError: _feedFormError,
                      isBatchRunning: _isBatchRunning,
                      publishSongbookIds: _publishSongbookIds,
                      mergeExistingManifest: _mergeExistingManifest,
                      onAddFeed: _handleAddFeed,
                      onToggleFeed: (feed, val) async {
                        await widget.settingsController
                            .toggleCustomSongbookFeed(feed.id, val);
                        if (mounted) await _refreshCatalog();
                      },
                      onDeleteFeed: _handleDeleteFeed,
                      onInstallFeed: _handleInstallFeed,
                      onTogglePublishBook: (bookId, checked) {
                        setState(() {
                          if (checked) {
                            _publishSongbookIds.add(bookId);
                          } else {
                            _publishSongbookIds.remove(bookId);
                          }
                        });
                      },
                      onToggleSelectAllPublishBooks: (allIds, selectAll) {
                        setState(() {
                          if (selectAll) {
                            _publishSongbookIds.addAll(allIds);
                          } else {
                            _publishSongbookIds.clear();
                          }
                        });
                      },
                      onToggleMergeManifest: (val) =>
                          setState(() => _mergeExistingManifest = val),
                      onPublish: _handlePublishLocalFeed,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogBrowseTab extends StatelessWidget {
  const _CatalogBrowseTab({
    required this.result,
    required this.isLoading,
    required this.searchController,
    required this.searchQuery,
    required this.selectedLanguage,
    required this.selectedFeedId,
    required this.installedIds,
    required this.installedVersions,
    required this.selectedEntryIds,
    required this.downloadProgress,
    required this.isBatchRunning,
    required this.isBatchCancelling,
    required this.batchProgress,
    required this.batchStates,
    required this.batchErrors,
    required this.batchSummaryMessage,
    required this.failedBatchEntries,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onLanguageChanged,
    required this.onFeedChanged,
    required this.onRetryFeeds,
    required this.onToggleEntrySelected,
    required this.onToggleSelectAllVisible,
    required this.onClearSelection,
    required this.onInstallSingle,
    required this.onUninstallSingle,
    required this.onBatchInstall,
    required this.onRemoveSelected,
    required this.onCancelBatch,
    required this.onRetryFailed,
    required this.onDismissBatchSummary,
  });

  final CatalogLoadResult result;
  final bool isLoading;
  final TextEditingController searchController;
  final String searchQuery;
  final String? selectedLanguage;
  final String? selectedFeedId;
  final Set<String> installedIds;
  final Map<String, String> installedVersions;
  final Set<String> selectedEntryIds;
  final Map<String, double> downloadProgress;
  final bool isBatchRunning;
  final bool isBatchCancelling;
  final CatalogBatchProgress? batchProgress;
  final Map<String, StudioCatalogItemBatchState> batchStates;
  final Map<String, String> batchErrors;
  final String? batchSummaryMessage;
  final List<SongbookCatalogEntry> failedBatchEntries;

  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<String?> onLanguageChanged;
  final ValueChanged<String?> onFeedChanged;
  final VoidCallback onRetryFeeds;
  final void Function(String entryId, bool selected) onToggleEntrySelected;
  final void Function(List<String> visibleIds, bool selectAll)
  onToggleSelectAllVisible;
  final VoidCallback onClearSelection;
  final ValueChanged<SongbookCatalogEntry> onInstallSingle;
  final ValueChanged<SongbookCatalogEntry> onUninstallSingle;
  final Future<void> Function(
    List<SongbookCatalogEntry> entries, {
    bool skipUpToDate,
  })
  onBatchInstall;
  final ValueChanged<List<SongbookCatalogEntry>> onRemoveSelected;
  final VoidCallback onCancelBatch;
  final VoidCallback onRetryFailed;
  final VoidCallback onDismissBatchSummary;

  @override
  Widget build(BuildContext context) {
    final languages =
        result.entries
            .map((e) => e.language)
            .where((l) => l.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final languageOptions = {for (final l in languages) l: l.toUpperCase()};

    final feedOptions = <String, String>{};
    for (final entry in result.entries) {
      feedOptions.putIfAbsent(entry.feedId, () => entry.feedName);
    }

    final q = searchQuery.trim().toLowerCase();
    final filtered = result.entries.where((entry) {
      if (selectedLanguage != null && entry.language != selectedLanguage) {
        return false;
      }
      if (selectedFeedId != null && entry.feedId != selectedFeedId) {
        return false;
      }
      if (q.isEmpty) return true;
      return entry.title.toLowerCase().contains(q) ||
          entry.description.toLowerCase().contains(q) ||
          entry.abbreviation.toLowerCase().contains(q) ||
          entry.language.toLowerCase().contains(q) ||
          entry.feedName.toLowerCase().contains(q) ||
          entry.license.toLowerCase().contains(q);
    }).toList();

    final visibleIds = filtered.map((e) => e.id).toList();
    final isAllVisibleSelected =
        visibleIds.isNotEmpty && visibleIds.every(selectedEntryIds.contains);
    final isAnyVisibleSelected = visibleIds.any(selectedEntryIds.contains);

    final uninstalledVisible = filtered
        .where((e) => !installedIds.contains(e.id))
        .toList();
    final outdatedVisible = filtered
        .where(
          (e) =>
              installedIds.contains(e.id) &&
              e.isNewerThan(installedVersions[e.id]),
        )
        .toList();
    final selectedEntries = result.entries
        .where((e) => selectedEntryIds.contains(e.id))
        .toList();
    final selectedInstalled = selectedEntries
        .where((e) => installedIds.contains(e.id))
        .toList();

    final batchPct = ((batchProgress?.overallProgress ?? 0.0) * 100).round();
    final batchStatusTitle = batchProgress == null
        ? 'Installing songbooks...'
        : 'Installing ${(batchProgress!.processedEntries + 1).clamp(1, batchProgress!.totalEntries)} '
              'of ${batchProgress!.totalEntries} songbooks · $batchPct%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioCatalogFilterBar(
          searchController: searchController,
          searchHint: 'Search hymnals, languages, or feeds...',
          onSearchChanged: onSearchChanged,
          onClearSearch: onClearSearch,
          selectedLanguage: selectedLanguage,
          languageOptions: languageOptions,
          onLanguageChanged: onLanguageChanged,
          selectedFeedId: selectedFeedId,
          feedOptions: feedOptions,
          onFeedChanged: onFeedChanged,
        ),
        if (result.feedErrors.isNotEmpty) ...[
          const SizedBox(height: StudioSpacing.sm),
          Semantics(
            liveRegion: true,
            child: StudioAlertBanner(
              tone: StudioAlertTone.warning,
              label: result.cachedFeedIds.isNotEmpty ? 'OFFLINE' : 'FEED',
              message: result.feedErrors.values
                  .map(
                    (e) => e.usedCachedFallback
                        ? '${e.feedName}: offline (showing cached catalog)'
                        : '${e.feedName}: ${e.message}',
                  )
                  .join(' · '),
              action: StudioButton(
                label: 'Retry',
                dense: true,
                tooltip: 'Retry loading unavailable feeds',
                onPressed: isLoading || isBatchRunning ? null : onRetryFeeds,
              ),
            ),
          ),
        ],
        if (!isLoading && filtered.isNotEmpty) ...[
          const SizedBox(height: StudioSpacing.sm),
          StudioCatalogBatchBar(
            visibleCount: filtered.length,
            selectedCount: selectedEntries.length,
            uninstalledCount: uninstalledVisible.length,
            outdatedCount: outdatedVisible.length,
            selectedInstalledCount: selectedInstalled.length,
            isAllVisibleSelected: isAllVisibleSelected,
            isAnyVisibleSelected: isAnyVisibleSelected,
            isBatchRunning: isBatchRunning,
            scopedFeedName: selectedFeedId != null
                ? feedOptions[selectedFeedId!]
                : null,
            onToggleSelectAll: (selectAll) =>
                onToggleSelectAllVisible(visibleIds, selectAll),
            onClearSelection: onClearSelection,
            onInstallSelected: selectedEntries.isEmpty
                ? null
                : () => onBatchInstall(selectedEntries),
            onRemoveSelected: selectedInstalled.isEmpty
                ? null
                : () => onRemoveSelected(selectedInstalled),
            onInstallAll: uninstalledVisible.isEmpty
                ? null
                : () => onBatchInstall(uninstalledVisible, skipUpToDate: true),
            onUpdateAll: outdatedVisible.isEmpty
                ? null
                : () => onBatchInstall(outdatedVisible),
          ),
        ],
        if (isBatchRunning || batchSummaryMessage != null) ...[
          const SizedBox(height: StudioSpacing.sm),
          StudioBatchProgressBanner(
            isRunning: isBatchRunning,
            statusTitle: batchStatusTitle,
            currentItemLabel: batchProgress?.currentEntryTitle,
            progress: batchProgress?.overallProgress ?? 0.0,
            isCancelling: isBatchCancelling,
            onCancel: onCancelBatch,
            summaryMessage: batchSummaryMessage,
            failedCount: failedBatchEntries.length,
            onRetryFailed: failedBatchEntries.isEmpty ? null : onRetryFailed,
            onDismiss: onDismissBatchSummary,
          ),
        ],
        const SizedBox(height: StudioSpacing.sm),
        Expanded(
          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Loading songbook catalog',
                  ),
                )
              : filtered.isEmpty
              ? StudioEmptyState(
                  icon: Icons.library_music_outlined,
                  title: 'No matching songbooks found',
                  subtitle:
                      searchQuery.isNotEmpty ||
                          selectedLanguage != null ||
                          selectedFeedId != null
                      ? 'Try clearing your search or language/feed filters.'
                      : 'Add a custom feed or refresh to load songbook collections.',
                  action:
                      searchQuery.isNotEmpty ||
                          selectedLanguage != null ||
                          selectedFeedId != null
                      ? StudioButton(
                          label: 'Clear Filters',
                          dense: true,
                          onPressed: () {
                            onClearSearch();
                            onLanguageChanged(null);
                            onFeedChanged(null);
                          },
                        )
                      : null,
                )
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: StudioSpacing.sm),
                  itemBuilder: (context, idx) {
                    final entry = filtered[idx];
                    final isInstalled = installedIds.contains(entry.id);
                    final installedVer = installedVersions[entry.id];
                    final hasUpdate =
                        isInstalled && entry.isNewerThan(installedVer);
                    final progress = downloadProgress[entry.id];
                    final batchState =
                        batchStates[entry.id] ??
                        StudioCatalogItemBatchState.none;
                    final errorText = batchErrors[entry.id];
                    final isSelected = selectedEntryIds.contains(entry.id);

                    return StudioCatalogItemCard(
                      title: entry.title,
                      description: entry.description,
                      metaLine:
                          '${entry.songCount} songs · v${entry.version}'
                          '${entry.formattedSize.isNotEmpty ? ' · ${entry.formattedSize}' : ''}'
                          ' · ${entry.feedName}',
                      highlighted: isInstalled,
                      selected: isSelected,
                      selectionEnabled: !isBatchRunning,
                      onSelectedChanged: (checked) =>
                          onToggleEntrySelected(entry.id, checked == true),
                      progress: progress,
                      batchState: batchState,
                      errorText: errorText,
                      badges: [
                        StudioStatusBadge(
                          label: entry.language,
                          status: StudioBadgeStatus.neutral,
                        ),
                        StudioStatusBadge(
                          label: entry.license,
                          status: StudioBadgeStatus.accent,
                        ),
                        if (isInstalled && !hasUpdate)
                          const StudioStatusBadge(
                            label: 'Installed',
                            status: StudioBadgeStatus.ok,
                          ),
                        if (hasUpdate)
                          const StudioStatusBadge(
                            label: 'Update',
                            status: StudioBadgeStatus.telemetry,
                          ),
                      ],
                      actions: _CatalogEntryActions(
                        entry: entry,
                        isInstalled: isInstalled,
                        hasUpdate: hasUpdate,
                        disabled: isBatchRunning,
                        onInstall: () => onInstallSingle(entry),
                        onUninstall: () => onUninstallSingle(entry),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _CatalogEntryActions extends StatelessWidget {
  const _CatalogEntryActions({
    required this.entry,
    required this.isInstalled,
    required this.hasUpdate,
    required this.disabled,
    required this.onInstall,
    required this.onUninstall,
  });

  final SongbookCatalogEntry entry;
  final bool isInstalled;
  final bool hasUpdate;
  final bool disabled;
  final VoidCallback onInstall;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    if (hasUpdate) {
      return Wrap(
        spacing: StudioSpacing.xs,
        runSpacing: StudioSpacing.xs,
        children: [
          StudioButton(
            label: 'Update',
            dense: true,
            variant: StudioButtonVariant.primary,
            tooltip: 'Update "${entry.title}" to v${entry.version}',
            onPressed: disabled ? null : onInstall,
          ),
          StudioButton(
            label: 'Remove',
            dense: true,
            tooltip: 'Remove "${entry.title}" from library',
            onPressed: disabled ? null : onUninstall,
          ),
        ],
      );
    }
    if (isInstalled) {
      return StudioButton(
        label: 'Remove',
        dense: true,
        tooltip: 'Remove "${entry.title}" from library',
        onPressed: disabled ? null : onUninstall,
      );
    }
    return StudioButton(
      label: 'Install',
      dense: true,
      variant: StudioButtonVariant.primary,
      tooltip: 'Install "${entry.title}"',
      onPressed: disabled ? null : onInstall,
    );
  }
}

class _CustomFeedsTab extends StatelessWidget {
  const _CustomFeedsTab({
    required this.feeds,
    required this.catalogEntries,
    required this.installedIds,
    required this.installedVersions,
    required this.localBooks,
    required this.feedNameController,
    required this.feedUrlController,
    required this.publishBaseUrlController,
    required this.feedFormError,
    required this.isBatchRunning,
    required this.publishSongbookIds,
    required this.mergeExistingManifest,
    required this.onAddFeed,
    required this.onToggleFeed,
    required this.onDeleteFeed,
    required this.onInstallFeed,
    required this.onTogglePublishBook,
    required this.onToggleSelectAllPublishBooks,
    required this.onToggleMergeManifest,
    required this.onPublish,
  });

  final List<SongbookFeedSource> feeds;
  final List<SongbookCatalogEntry> catalogEntries;
  final Set<String> installedIds;
  final Map<String, String> installedVersions;
  final List<SongBookSummary> localBooks;
  final TextEditingController feedNameController;
  final TextEditingController feedUrlController;
  final TextEditingController publishBaseUrlController;
  final String? feedFormError;
  final bool isBatchRunning;
  final Set<String> publishSongbookIds;
  final bool mergeExistingManifest;

  final VoidCallback onAddFeed;
  final Future<void> Function(SongbookFeedSource feed, bool enabled)
  onToggleFeed;
  final ValueChanged<SongbookFeedSource> onDeleteFeed;
  final ValueChanged<SongbookFeedSource> onInstallFeed;
  final void Function(String bookId, bool checked) onTogglePublishBook;
  final void Function(List<String> allIds, bool selectAll)
  onToggleSelectAllPublishBooks;
  final ValueChanged<bool> onToggleMergeManifest;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;

    return ListView(
      children: [
        const StudioSectionHeader(
          title: 'Subscribe to Custom Church / Denomination Feeds',
        ),
        const SizedBox(height: StudioSpacing.xs),
        Text(
          'Add any manifest.json URL hosted on GitHub, your church website, or a local LAN/shared folder (https://, http://, or file://).',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: StudioSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 600.0;
            return Wrap(
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxW < 420 ? maxW : 190.0,
                  ),
                  child: TextField(
                    controller: feedNameController,
                    textInputAction: TextInputAction.next,
                    style: TextStyle(fontSize: 12, color: palette.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Feed Name (e.g. Grace Church)',
                      isDense: true,
                      filled: true,
                      fillColor: palette.subPanel,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(StudioRadii.sm),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxW < 420 ? maxW : 340.0,
                  ),
                  child: TextField(
                    controller: feedUrlController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onAddFeed(),
                    style: TextStyle(fontSize: 12, color: palette.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'https://example.org/songs/manifest.json',
                      isDense: true,
                      filled: true,
                      fillColor: palette.subPanel,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(StudioRadii.sm),
                        borderSide: BorderSide(color: palette.border),
                      ),
                    ),
                  ),
                ),
                StudioButton(
                  label: 'Add Feed',
                  dense: true,
                  variant: StudioButtonVariant.primary,
                  tooltip: 'Subscribe to this manifest.json feed',
                  onPressed: onAddFeed,
                ),
              ],
            );
          },
        ),
        if (feedFormError != null) ...[
          const SizedBox(height: StudioSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              feedFormError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.emergencyRed),
            ),
          ),
        ],
        const SizedBox(height: StudioSpacing.md),
        if (feeds.isEmpty)
          const StudioCard(
            radius: StudioRadii.sm,
            child: StudioEmptyState(
              icon: Icons.rss_feed_rounded,
              title: 'No custom feeds added yet',
              subtitle: 'Built-in Zestage Starter Catalog is always active.',
            ),
          )
        else
          for (final feed in feeds)
            Padding(
              padding: const EdgeInsets.only(bottom: StudioSpacing.sm),
              child: _FeedSourceCard(
                feed: feed,
                feedEntries: catalogEntries
                    .where((e) => e.feedId == feed.id)
                    .toList(),
                installedIds: installedIds,
                installedVersions: installedVersions,
                isBatchRunning: isBatchRunning,
                onToggle: (val) => onToggleFeed(feed, val),
                onInstallAll: () => onInstallFeed(feed),
                onDelete: () => onDeleteFeed(feed),
              ),
            ),
        const SizedBox(height: StudioSpacing.md),
        Divider(height: 1, color: palette.border),
        const SizedBox(height: StudioSpacing.md),
        _MultiCollectionPublishSection(
          localBooks: localBooks,
          selectedBookIds: publishSongbookIds,
          baseUrlController: publishBaseUrlController,
          mergeExistingManifest: mergeExistingManifest,
          onToggleBook: onTogglePublishBook,
          onToggleSelectAll: onToggleSelectAllPublishBooks,
          onToggleMergeManifest: onToggleMergeManifest,
          onPublish: onPublish,
        ),
      ],
    );
  }
}

class _FeedSourceCard extends StatelessWidget {
  const _FeedSourceCard({
    required this.feed,
    required this.feedEntries,
    required this.installedIds,
    required this.installedVersions,
    required this.isBatchRunning,
    required this.onToggle,
    required this.onInstallAll,
    required this.onDelete,
  });

  final SongbookFeedSource feed;
  final List<SongbookCatalogEntry> feedEntries;
  final Set<String> installedIds;
  final Map<String, String> installedVersions;
  final bool isBatchRunning;
  final ValueChanged<bool> onToggle;
  final VoidCallback onInstallAll;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final pendingCount = feedEntries
        .where(
          (e) =>
              !installedIds.contains(e.id) ||
              e.isNewerThan(installedVersions[e.id]),
        )
        .length;
    final allUpToDate = feedEntries.isNotEmpty && pendingCount == 0;

    return StudioCard(
      radius: StudioRadii.sm,
      padding: const EdgeInsets.symmetric(
        horizontal: StudioSpacing.md,
        vertical: StudioSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feed.name,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  feed.manifestUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StudioTypography.telemetry.copyWith(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: StudioSpacing.sm),
          if (feed.enabled && allUpToDate)
            const StudioStatusBadge(
              label: 'Up to date',
              status: StudioBadgeStatus.ok,
            )
          else if (feed.enabled && feedEntries.isNotEmpty)
            StudioButton(
              label: 'Install All ($pendingCount)',
              icon: Icons.download_rounded,
              dense: true,
              tooltip: 'Install all songbooks from "${feed.name}"',
              onPressed: isBatchRunning ? null : onInstallAll,
            ),
          const SizedBox(width: StudioSpacing.xs),
          Semantics(
            label: 'Enable ${feed.name} feed',
            child: Tooltip(
              message: feed.enabled ? 'Disable feed' : 'Enable feed',
              child: Switch(
                value: feed.enabled,
                activeThumbColor: palette.accent,
                onChanged: onToggle,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove feed',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 16,
              color: palette.emergencyRed,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _MultiCollectionPublishSection extends StatelessWidget {
  const _MultiCollectionPublishSection({
    required this.localBooks,
    required this.selectedBookIds,
    required this.baseUrlController,
    required this.mergeExistingManifest,
    required this.onToggleBook,
    required this.onToggleSelectAll,
    required this.onToggleMergeManifest,
    required this.onPublish,
  });

  final List<SongBookSummary> localBooks;
  final Set<String> selectedBookIds;
  final TextEditingController baseUrlController;
  final bool mergeExistingManifest;
  final void Function(String bookId, bool checked) onToggleBook;
  final void Function(List<String> allIds, bool selectAll) onToggleSelectAll;
  final ValueChanged<bool> onToggleMergeManifest;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final allIds = localBooks.map((b) => b.id).toList();
    final allSelected =
        allIds.isNotEmpty && allIds.every(selectedBookIds.contains);
    final anySelected = allIds.any(selectedBookIds.contains);
    final selectedCount = allIds.where(selectedBookIds.contains).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StudioSectionHeader(title: 'Publish Local Songbooks as Feed'),
        const SizedBox(height: StudioSpacing.xs),
        Text(
          'Export one or more local Songbooks into a hostable .zsongs archive + manifest.json (with auto-computed SHA-256) so other sanctuary PCs can subscribe to it.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: StudioSpacing.sm),
        if (localBooks.isEmpty)
          const StudioCard(
            radius: StudioRadii.sm,
            child: StudioEmptyState(
              icon: Icons.library_books_outlined,
              title: 'No local songbooks yet',
              subtitle: 'Create or import a songbook first to publish a feed.',
            ),
          )
        else ...[
          StudioCard(
            radius: StudioRadii.sm,
            padding: const EdgeInsets.all(StudioSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Semantics(
                      label: allSelected
                          ? 'Deselect all local songbooks'
                          : 'Select all local songbooks',
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          tristate: true,
                          value: allSelected
                              ? true
                              : (anySelected ? null : false),
                          activeColor: palette.accent,
                          checkColor: palette.onAccent,
                          onChanged: (_) =>
                              onToggleSelectAll(allIds, !allSelected),
                        ),
                      ),
                    ),
                    const SizedBox(width: StudioSpacing.xs),
                    Text(
                      'Select All Local Songbooks ($selectedCount of ${localBooks.length})',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: StudioSpacing.xs),
                Divider(height: 1, color: palette.border),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 150),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: localBooks.length,
                    itemBuilder: (context, idx) {
                      final sb = localBooks[idx];
                      final checked = selectedBookIds.contains(sb.id);
                      return InkWell(
                        onTap: () => onToggleBook(sb.id, !checked),
                        borderRadius: BorderRadius.circular(StudioRadii.xs),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Semantics(
                                label: 'Publish ${sb.title}',
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Checkbox(
                                    value: checked,
                                    activeColor: palette.accent,
                                    checkColor: palette.onAccent,
                                    onChanged: (v) =>
                                        onToggleBook(sb.id, v == true),
                                  ),
                                ),
                              ),
                              const SizedBox(width: StudioSpacing.sm),
                              Expanded(
                                child: Text(
                                  sb.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.textPrimary),
                                ),
                              ),
                              const SizedBox(width: StudioSpacing.sm),
                              Text(
                                '${sb.songCount} songs',
                                style: StudioTypography.telemetry.copyWith(
                                  fontSize: 11,
                                  color: palette.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: StudioSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 600.0;
              return Wrap(
                spacing: StudioSpacing.sm,
                runSpacing: StudioSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxW < 420 ? maxW : 280.0,
                    ),
                    child: TextField(
                      controller: baseUrlController,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Base URL (optional — blank for relative)',
                        isDense: true,
                        filled: true,
                        fillColor: palette.subPanel,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(StudioRadii.sm),
                          borderSide: BorderSide(color: palette.border),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: mergeExistingManifest,
                          activeColor: palette.accent,
                          checkColor: palette.onAccent,
                          onChanged: (v) => onToggleMergeManifest(v == true),
                        ),
                      ),
                      const SizedBox(width: StudioSpacing.xs),
                      Text(
                        'Merge existing manifest',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  StudioButton(
                    label: selectedCount > 1
                        ? 'Export Feed Bundle ($selectedCount)...'
                        : 'Export Feed Bundle...',
                    dense: true,
                    icon: Icons.publish_rounded,
                    tooltip:
                        'Export selected songbooks and manifest.json to a folder',
                    onPressed: selectedCount == 0 ? null : onPublish,
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}
