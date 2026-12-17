import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/database/deterministic_bible_autocomplete.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../data/importers/universal_song_importer.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/bible_models.dart';
import '../../../rendering/shaders/procedural_shader_manager.dart';
import '../../../settings/models/app_settings.dart';
import '../common/search_input_field.dart';
import '../common/studio_primitives.dart';
import '../common/studio_button.dart';
import '../slide_studio/slide_studio_modal.dart';
import 'library_item_tile.dart';
import 'scripture_explorer_panel.dart';
import 'shader_preview_card.dart';
import 'song_editor_dialog.dart';
import 'sync_status_footer.dart';

/// 280px left dock managing searchable database items (Songs, Sermon Decks, Scripture).
class ContentLibraryPanel extends StatefulWidget {
  final LibraryRepository repository;
  final BibleService? bibleService;
  final int selectedTabIndex;
  final String searchQuery;
  final TextEditingController searchController;
  final FocusNode? searchFocusNode;
  final String? searchShortcutHint;
  final ValueChanged<int> onTabSelected;
  final ValueChanged<String> onSearchQueryChanged;
  final ValueChanged<String>? onBibleSearchSubmitted;
  final VoidCallback? onBibleTranslationChanged;
  final String? bibleSearchMessage;
  final VoidCallback onClearSearch;
  final ValueChanged<PlaylistItem> onAddItemToService;
  final ValueChanged<PlaylistItem>? onPreviewItem;
  final VoidCallback onImportPressed;
  final VoidCallback? onOpenSongbookCatalog;
  final VoidCallback? onOpenShaderLab;
  final ValueChanged<BackgroundSpec>? onSelectBackground;
  final List<String> pinnedBibleVersions;
  final VoidCallback? onManageBiblesPressed;
  final void Function({String? presentationId})? onOpenSlideStudio;
  final String songFooterFormat;

  const ContentLibraryPanel({
    super.key,
    required this.repository,
    this.bibleService,
    required this.selectedTabIndex,
    required this.searchQuery,
    required this.searchController,
    this.searchFocusNode,
    this.searchShortcutHint,
    required this.onTabSelected,
    required this.onSearchQueryChanged,
    this.onBibleSearchSubmitted,
    this.onBibleTranslationChanged,
    this.bibleSearchMessage,
    required this.onClearSearch,
    required this.onAddItemToService,
    this.onPreviewItem,
    required this.onImportPressed,
    this.onOpenSongbookCatalog,
    this.onOpenShaderLab,
    this.onSelectBackground,
    this.pinnedBibleVersions = const [],
    this.onManageBiblesPressed,
    this.onOpenSlideStudio,
    this.songFooterFormat = AppSettings.songFooterTitleOnly,
  });

  @override
  State<ContentLibraryPanel> createState() => _ContentLibraryPanelState();
}

class _ContentLibraryPanelState extends State<ContentLibraryPanel> {
  String _previousSearchQuery = '';
  String? _selectedSongbookId;

  Future<void> _handleOpenSongEditor({SongItem? song}) async {
    final saved = await SongEditorDialog.show(
      context: context,
      repository: widget.repository,
      initialSong: song,
      defaultSongbookId: _selectedSongbookId,
    );
    if (saved == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _handleDeleteSong(SongItem song) async {
    final dbId = song.dbId ?? int.tryParse(song.id);
    if (dbId == null) return;
    final confirmed = await StudioConfirmDialog.show(
      context,
      title: 'Delete Song?',
      message: 'Remove "${song.title}" from your song library?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed && mounted) {
      widget.repository.deleteSong(dbId);
      setState(() {});
      StudioToastOverlay.show(context, 'Deleted "${song.title}"');
    }
  }

  Future<void> _handleExportCollection(List<SongItem> songs) async {
    if (songs.isEmpty) return;
    try {
      final books = widget.repository.listSongBooks();
      final selectedBook = _selectedSongbookId == null
          ? null
          : books
                .where((b) => b.id == _selectedSongbookId)
                .cast<SongBookSummary?>()
                .firstOrNull;
      final title = selectedBook?.title ?? 'Zestage Song Collection';
      final safeName = title.replaceAll(RegExp(r'[^\w\s\-]'), '').trim();
      final loc = await getSaveLocation(
        suggestedName: '${safeName.isEmpty ? 'songbook' : safeName}.zsongs',
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Zestage Songbook (.zsongs / .json)',
            extensions: ['zsongs', 'json'],
          ),
        ],
      );
      if (loc == null || !mounted) return;
      final collection = SongBookCollection(
        id: selectedBook?.id ?? 'sb_export',
        abbreviation: selectedBook?.abbreviation ?? 'EXP',
        title: title,
        author: selectedBook?.author,
        copyright: selectedBook?.copyright,
        songs: songs,
      );
      await UniversalSongImporter.exportCollectionToFile(
        collection: collection,
        targetFile: File(loc.path),
      );
      if (mounted) {
        StudioToastOverlay.show(
          context,
          'Exported ${songs.length} songs to ${loc.path}',
        );
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Export failed: $e');
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _previousSearchQuery = widget.searchController.text;
  }

  @override
  void didUpdateWidget(covariant ContentLibraryPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery) {
      _previousSearchQuery = widget.searchQuery;
    }
  }

  void _handleSearchQueryChanged(String query) {
    // When on Scripture tab (index 2), auto-complete deterministically as soon as
    // exactly one canonical Bible book matches undoubtedly.
    if (widget.selectedTabIndex == 2) {
      final completed = DeterministicBibleAutocomplete.tryAutocomplete(
        query,
        previousInput: _previousSearchQuery,
      );
      if (completed != null && completed != query) {
        _previousSearchQuery = completed;
        widget.searchController.value = TextEditingValue(
          text: completed,
          selection: TextSelection.collapsed(offset: completed.length),
        );
        widget.onSearchQueryChanged(completed);
        return;
      }
    }
    _previousSearchQuery = query;
    widget.onSearchQueryChanged(query);
  }

  void _handleClearSearch() {
    _previousSearchQuery = '';
    widget.onClearSearch();
  }

  @override
  Widget build(BuildContext context) {
    final stopwatch = Stopwatch()..start();
    final installedBibles = widget.bibleService?.installedVersions ?? const [];
    final totalSongCount = widget.repository.database.songCount;
    final songbooks = widget.repository.listSongBooks();
    if (_selectedSongbookId != null &&
        !songbooks.any((b) => b.id == _selectedSongbookId)) {
      _selectedSongbookId = null;
    }
    final songs = widget.repository.searchSongs(
      widget.searchQuery,
      songbookId: _selectedSongbookId,
    );
    final biblePreviewSearch =
        widget.selectedTabIndex == 2 && widget.onBibleSearchSubmitted != null;
    final verses =
        biblePreviewSearch ||
            widget.searchQuery.trim().isEmpty ||
            widget.bibleService == null
        ? null
        : SmartSearchParser.executeSearch(
            rawQuery: widget.searchQuery,
            bibleService: widget.bibleService!,
            repository: widget.repository,
          ).bibleVerses;
    final sermonDecks = widget.repository.listPresentations(
      query: widget.searchQuery.trim().isEmpty ? null : widget.searchQuery,
    );
    final colors = context.studioColors;

    String searchHint;
    switch (widget.selectedTabIndex) {
      case 1:
        searchHint = 'Search sermon decks...';
        break;
      case 2:
        searchHint = biblePreviewSearch
            ? 'Reference or text (Enter)'
            : 'e.g. jn 3 16, ps23, 1co 13, love...';
        break;
      default:
        searchHint = 'Search songs or #number...';
    }

    return Container(
      width: 280,
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        children: [
          // Row 2: Universal Smart Search Field
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: SearchInputField(
              controller: widget.searchController,
              focusNode: widget.searchFocusNode,
              hintText: searchHint,
              shortcutHint: widget.searchShortcutHint ?? 'Ctrl+K',
              onChanged: _handleSearchQueryChanged,
              onSubmitted: biblePreviewSearch
                  ? widget.onBibleSearchSubmitted
                  : null,
              onClear: _handleClearSearch,
            ),
          ),
          if (biblePreviewSearch && widget.bibleSearchMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  widget.bibleSearchMessage!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),

          // Row 3: Filter Tab Bar (Songs | Sermon Decks | Scripture)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: StudioSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: StudioSegmentedControl<int>(
                    labels: const {
                      2: 'Bible',
                      0: 'Songs',
                      3: 'Shaders',
                      1: 'Decks',
                    },
                    value: widget.selectedTabIndex,
                    onChanged: widget.onTabSelected,
                  ),
                ),
              ],
            ),
          ),
          if (verses != null)
            Text(
              '${songs.length + verses.length + sermonDecks.length} matches · ${stopwatch.elapsedMilliseconds} ms',
              style: StudioTypography.telemetry,
            ),
          if (widget.selectedTabIndex == 2)
            Wrap(
              spacing: StudioSpacing.xs,
              children: [
                for (final version
                    in widget.bibleService?.installedVersions ?? const [])
                  if (widget.pinnedBibleVersions.contains(version.id))
                    StudioButton(
                      label: version.abbreviation,
                      dense: true,
                      onPressed: () {
                        widget.bibleService?.setActiveVersion(version.id);
                        widget.onBibleTranslationChanged?.call();
                      },
                    ),
                StudioButton(
                  label: 'Manage',
                  dense: true,
                  onPressed: widget.onManageBiblesPressed,
                ),
              ],
            ),
          if (widget.selectedTabIndex == 1)
            StudioButton(
              label: 'Open Studio',
              dense: true,
              tooltip: 'New Sermon Deck / Presentation',
              onPressed: () {
                if (widget.onOpenSlideStudio != null) {
                  widget.onOpenSlideStudio!();
                } else if (widget.bibleService != null) {
                  SlideStudioModal.show(
                    context: context,
                    repository: widget.repository,
                    bibleService: widget.bibleService!,
                  );
                }
              },
            ),
          if (widget.selectedTabIndex == 0) ...[
            const SizedBox(height: StudioSpacing.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: StudioSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: StudioSpacing.xs,
                    runSpacing: StudioSpacing.xs,
                    children: [
                      StudioButton(
                        label: '+ New Song',
                        dense: true,
                        variant: StudioButtonVariant.primary,
                        tooltip: 'Create a new song',
                        onPressed: () => _handleOpenSongEditor(),
                      ),
                      StudioButton(
                        label: 'Import',
                        dense: true,
                        tooltip: 'Import songs or songbooks from files',
                        onPressed: widget.onImportPressed,
                      ),
                      if (widget.onOpenSongbookCatalog != null)
                        StudioButton(
                          label: 'Catalog',
                          dense: true,
                          tooltip: 'Browse Songbook Catalog & Custom Feeds',
                          onPressed: widget.onOpenSongbookCatalog,
                        ),
                      if (songs.isNotEmpty)
                        StudioButton(
                          label: 'Export',
                          dense: true,
                          tooltip: 'Export visible songs as .zsongs',
                          onPressed: () => _handleExportCollection(songs),
                        ),
                    ],
                  ),
                  if (songbooks.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    StudioDropdown<String?>(
                      value: _selectedSongbookId,
                      isExpanded: true,
                      hint: Text('All Collections ($totalSongCount)'),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All Collections ($totalSongCount)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final sb in songbooks)
                          DropdownMenuItem<String?>(
                            value: sb.id,
                            child: Text(
                              '${sb.title} (${sb.songCount})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) =>
                          setState(() => _selectedSongbookId = val),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),

          // Row 4: Primary Content List Area
          Expanded(
            child: !biblePreviewSearch && widget.searchQuery.trim().isNotEmpty
                ? _LibrarySearchResults(
                    verses: verses ?? const [],
                    songs: songs,
                    decks: sermonDecks,
                    repository: widget.repository,
                    onSelect: widget.onPreviewItem ?? widget.onAddItemToService,
                    onAdd: widget.onAddItemToService,
                    songFooterFormat: widget.songFooterFormat,
                  )
                : widget.selectedTabIndex == 3
                ? _buildBackdrops()
                : _buildTabContent(
                    context: context,
                    songs: songs,
                    sermonDecks: sermonDecks,
                    colors: colors,
                  ),
          ),

          // Row 5: Database Connection & Sync Status Footer
          SyncStatusFooter(
            songCount: totalSongCount,
            bibleCount: installedBibles.length,
          ),
        ],
      ),
    );
  }

  Widget _buildBackdrops() {
    const gap = StudioSpacing.sm;
    final shaders = [
      for (final preset in ShaderPreset.values)
        (preset.displayName, BackgroundSpec.forShaderPreset(preset.id)),
      for (final shader in widget.repository.getAllCustomShaders())
        (shader.name, shader.toBackgroundSpec()),
    ];
    final selectBackground = widget.onSelectBackground;

    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = constraints.maxWidth - 2 * gap;
        final columns = gridWidth >= 180 ? 2 : 1;
        final cardWidth = (gridWidth - gap * (columns - 1)) / columns;
        final titleHeight = ShaderPreviewCard.titleHeight(context);
        final previewWidth = (cardWidth - 2 * gap).clamp(0.0, double.infinity);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(gap),
              sliver: SliverToBoxAdapter(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        '1-Click Live Backdrop',
                        style: StudioTheme.ofTypography(context).bodySmall,
                      ),
                    ),
                    StudioButton(
                      label: 'Open Lab',
                      dense: true,
                      onPressed: widget.onOpenShaderLab,
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(gap, 0, gap, gap),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: gap,
                  mainAxisExtent: previewWidth * 9 / 16 + titleHeight + 3 * gap,
                ),
                itemCount: shaders.length,
                itemBuilder: (context, index) {
                  final (title, background) = shaders[index];
                  return ShaderPreviewCard(
                    title: title,
                    background: background,
                    onPressed: selectBackground == null
                        ? null
                        : () => selectBackground(background),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTabContent({
    required BuildContext context,
    required List<SongItem> songs,
    required List<PresentationSummary> sermonDecks,
    required StudioPalette colors,
  }) {
    if (widget.selectedTabIndex == 0) {
      if (songs.isEmpty) {
        return Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.music_off_outlined,
                    size: 32,
                    color: colors.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.searchQuery.isEmpty
                        ? 'No songbooks installed'
                        : 'No matching songs',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.searchQuery.isEmpty
                        ? 'Create a song or import ChordPro, OpenLyrics, SongSelect, JSON, or .vpc files above'
                        : 'Try searching by a different title, lyric, or number',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                  if (widget.searchQuery.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _handleClearSearch,
                      style: TextButton.styleFrom(foregroundColor: colors.lime),
                      child: const Text(
                        'Clear Search',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }

      return ListView.builder(
        itemCount: songs.length,
        itemBuilder: (context, idx) {
          final song = songs[idx];
          return Row(
            children: [
              Expanded(
                child: LibraryItemTile(
                  title: song.title,
                  subtitle: '${song.author} • ${song.verses.length} verses',
                  badgeText: song.number != null ? '#${song.number}' : 'S',
                  onTap: () {
                    final playlistItem = PlaylistItem.fromSong(
                      song,
                      songFooterFormat: widget.songFooterFormat,
                    );
                    if (widget.onPreviewItem != null) {
                      widget.onPreviewItem!(playlistItem);
                    } else {
                      widget.onAddItemToService(playlistItem);
                    }
                  },
                  onAddPressed: () {
                    final playlistItem = PlaylistItem.fromSong(
                      song,
                      songFooterFormat: widget.songFooterFormat,
                    );
                    widget.onAddItemToService(playlistItem);
                  },
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Song actions',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 16,
                  color: colors.textMuted,
                ),
                onSelected: (action) {
                  if (action == 'edit') {
                    _handleOpenSongEditor(song: song);
                  } else if (action == 'delete') {
                    _handleDeleteSong(song);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 15),
                        SizedBox(width: 8),
                        Text('Edit Song', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 15,
                          color: colors.emergencyRed,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Delete Song',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.emergencyRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    } else if (widget.selectedTabIndex == 1) {
      // Tab 1: Sermon Decks
      return _buildSermonDecksView(context, sermonDecks, colors);
    } else {
      // Tab 2: Scripture
      return ScriptureExplorerPanel(
        bibleService: widget.bibleService,
        repository: widget.repository,
        searchQuery: widget.searchQuery,
        searchController: widget.searchController,
        onSearchQueryChanged: _handleSearchQueryChanged,
        previewSearch: widget.onBibleSearchSubmitted != null,
        onTranslationChanged: widget.onBibleTranslationChanged,
        onAddItemToService: widget.onAddItemToService,
        onPreviewItem: widget.onPreviewItem,
        onImportPressed: widget.onImportPressed,
        onManageBiblesPressed: widget.onManageBiblesPressed,
      );
    }
  }

  Widget _buildSermonDecksView(
    BuildContext context,
    List<PresentationSummary> sermonDecks,
    StudioPalette colors,
  ) {
    if (sermonDecks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.co_present_rounded, size: 34, color: colors.textMuted),
              const SizedBox(height: 12),
              Text(
                widget.searchQuery.isEmpty
                    ? 'No Sermon Decks yet'
                    : 'No matching sermon decks',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.searchQuery.isEmpty
                    ? 'Build slides or smart-paste sermon outlines into multi-slide presentations.'
                    : 'Try searching by a different title or speaker name',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () {
                  if (widget.onOpenSlideStudio != null) {
                    widget.onOpenSlideStudio!();
                  } else if (widget.bibleService != null) {
                    SlideStudioModal.show(
                      context: context,
                      repository: widget.repository,
                      bibleService: widget.bibleService!,
                    );
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Create Sermon Deck'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.lime,
                  foregroundColor: colors.limeDark,
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: sermonDecks.length,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      itemBuilder: (context, idx) {
        final deckSummary = sermonDecks[idx];

        return _SermonDeckCard(
          summary: deckSummary,
          onTap: () {
            final loadedDeck = widget.repository.loadPresentation(
              deckSummary.id,
            );
            if (loadedDeck != null) {
              final playlistItem = loadedDeck.toPlaylistItem();
              if (widget.onPreviewItem != null) {
                widget.onPreviewItem!(playlistItem);
              } else {
                widget.onAddItemToService(playlistItem);
              }
            }
          },
          onAddPressed: () {
            final loadedDeck = widget.repository.loadPresentation(
              deckSummary.id,
            );
            if (loadedDeck != null) {
              widget.onAddItemToService(loadedDeck.toPlaylistItem());
            }
          },
          onEditPressed: () {
            if (widget.onOpenSlideStudio != null) {
              widget.onOpenSlideStudio!(presentationId: deckSummary.id);
            } else if (widget.bibleService != null) {
              final loadedDeck = widget.repository.loadPresentation(
                deckSummary.id,
              );
              SlideStudioModal.show(
                context: context,
                repository: widget.repository,
                bibleService: widget.bibleService!,
                initialDeck: loadedDeck,
              );
            }
          },
        );
      },
    );
  }
}

class _SermonDeckCard extends StatelessWidget {
  final PresentationSummary summary;
  final VoidCallback onTap;
  final VoidCallback onAddPressed;
  final VoidCallback onEditPressed;

  const _SermonDeckCard({
    required this.summary,
    required this.onTap,
    required this.onAddPressed,
    required this.onEditPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(color: colors.borderLight),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.lime.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.slideshow_rounded,
                      color: colors.lime,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        summary.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (summary.speaker.isNotEmpty) ...[
                            Flexible(
                              child: Text(
                                summary.speaker,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            const Text(' • '),
                          ],
                          Text(
                            '${summary.slideCount} slides',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: colors.lime,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Edit in Slide Studio',
                      child: IconButton(
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                        onPressed: onEditPressed,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'Add to Service Plan',
                      child: IconButton(
                        icon: Icon(
                          Icons.add_circle_outline_rounded,
                          size: 18,
                          color: colors.lime,
                        ),
                        onPressed: onAddPressed,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibrarySearchResults extends StatelessWidget {
  const _LibrarySearchResults({
    required this.verses,
    required this.songs,
    required this.decks,
    required this.repository,
    required this.onSelect,
    required this.onAdd,
    this.songFooterFormat = AppSettings.songFooterTitleOnly,
  });

  final List<BibleVerseItem> verses;
  final List<SongItem> songs;
  final List<PresentationSummary> decks;
  final LibraryRepository repository;
  final ValueChanged<PlaylistItem> onSelect;
  final ValueChanged<PlaylistItem> onAdd;
  final String songFooterFormat;

  @override
  Widget build(BuildContext context) {
    final results = [
      for (final verse in verses)
        (
          verse.fullHeader,
          verse.text,
          'Bible',
          () => PlaylistItem.fromVerse(verse),
        ),
      for (final song in songs)
        (
          song.title,
          song.author,
          'Song',
          () => PlaylistItem.fromSong(song, songFooterFormat: songFooterFormat),
        ),
      for (final deck in decks)
        (
          deck.title,
          'Slide deck',
          'Deck',
          () => repository.loadPresentation(deck.id)?.toPlaylistItem(),
        ),
    ];
    if (results.isEmpty) return const Center(child: Text('No matching cues'));
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, index) {
        final (title, subtitle, category, load) = results[index];
        void use(ValueChanged<PlaylistItem> run) {
          final item = load();
          if (item != null) run(item);
        }

        return LibraryItemTile(
          title: title,
          subtitle: subtitle,
          badgeText: category,
          onTap: () => use(onSelect),
          onAddPressed: () => use(onAdd),
        );
      },
    );
  }
}
