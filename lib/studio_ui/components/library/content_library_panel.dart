import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../domain/models/song_models.dart';
import '../common/search_input_field.dart';
import '../slide_studio/slide_studio_modal.dart';
import 'content_filter_tab_bar.dart';
import 'library_item_tile.dart';
import 'scripture_explorer_panel.dart';
import 'sync_status_footer.dart';

/// 280px left dock managing searchable database items (Songs, Sermon Decks, Scripture).
class ContentLibraryPanel extends StatelessWidget {
  final LibraryRepository repository;
  final BibleService? bibleService;
  final int selectedTabIndex;
  final String searchQuery;
  final TextEditingController searchController;
  final ValueChanged<int> onTabSelected;
  final ValueChanged<String> onSearchQueryChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<PlaylistItem> onAddItemToService;
  final ValueChanged<PlaylistItem>? onPreviewItem;
  final VoidCallback onImportPressed;
  final VoidCallback? onManageBiblesPressed;
  final void Function({String? presentationId})? onOpenSlideStudio;

  const ContentLibraryPanel({
    super.key,
    required this.repository,
    this.bibleService,
    required this.selectedTabIndex,
    required this.searchQuery,
    required this.searchController,
    required this.onTabSelected,
    required this.onSearchQueryChanged,
    required this.onClearSearch,
    required this.onAddItemToService,
    this.onPreviewItem,
    required this.onImportPressed,
    this.onManageBiblesPressed,
    this.onOpenSlideStudio,
  });

  @override
  Widget build(BuildContext context) {
    final List<SongItem> songs;
    final installedBibles = bibleService?.installedVersions ?? const [];
    int scriptureCount = 0;

    if (searchQuery.trim().isEmpty) {
      songs = repository.searchSongs('');
      if (installedBibles.isNotEmpty) {
        final activeBooksCount = bibleService?.activeVersion?.books.length ?? 0;
        scriptureCount = activeBooksCount > 0 ? activeBooksCount : 66;
      } else {
        scriptureCount = 0;
      }
    } else {
      songs = repository.searchSongs(searchQuery);
      if (bibleService != null && installedBibles.isNotEmpty) {
        final res = SmartSearchParser.executeSearch(
          rawQuery: searchQuery,
          bibleService: bibleService!,
          repository: repository,
        );
        scriptureCount = res.bibleVerses.length;
      }
    }

    final totalSongCount = repository.database.songCount;
    final sermonDecks = repository.listPresentations(
      query: selectedTabIndex == 1 ? searchQuery : null,
    );
    final colors = context.studioColors;

    String searchHint;
    switch (selectedTabIndex) {
      case 1:
        searchHint = 'Search sermon decks...';
        break;
      case 2:
        searchHint = 'e.g. jn 3 16, ps23, 1co 13, love...';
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
          // Row 1: Section Header with Database Indicators & Action Buttons
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.elevated,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.folder_copy_rounded,
                      size: 15,
                      color: colors.lime,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'CONTENT LIBRARY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selectedTabIndex == 1) ...[
                      Tooltip(
                        message: 'New Sermon Deck / Presentation',
                        child: InkWell(
                          onTap: () {
                            if (onOpenSlideStudio != null) {
                              onOpenSlideStudio!();
                            } else if (bibleService != null) {
                              SlideStudioModal.show(
                                context: context,
                                repository: repository,
                                bibleService: bibleService!,
                              );
                            }
                          },
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.lime.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: colors.lime.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_rounded,
                                  size: 13,
                                  color: colors.lime,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  'New',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: colors.lime,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (selectedTabIndex == 2 &&
                        onManageBiblesPressed != null) ...[
                      Tooltip(
                        message: 'Manage Bible Translations (Catalog)',
                        child: InkWell(
                          onTap: onManageBiblesPressed,
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.menu_book_rounded,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                    Tooltip(
                      message: 'Import Legacy VideoPsalm Archive (.vpc)',
                      child: InkWell(
                        onTap: onImportPressed,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.file_upload_outlined,
                            size: 15,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Row 2: Universal Smart Search Field
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: SearchInputField(
              controller: searchController,
              hintText: searchHint,
              onChanged: onSearchQueryChanged,
              onClear: onClearSearch,
            ),
          ),

          // Row 3: Filter Tab Bar (Songs | Sermon Decks | Scripture)
          ContentFilterTabBar(
            selectedTabIndex: selectedTabIndex,
            songsCount: totalSongCount,
            sermonDecksCount: sermonDecks.length,
            scriptureCount: scriptureCount,
            onTabSelected: onTabSelected,
          ),
          const SizedBox(height: 6),

          // Row 4: Primary Content List Area
          Expanded(
            child: _buildTabContent(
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

  Widget _buildTabContent({
    required BuildContext context,
    required List<SongItem> songs,
    required List<PresentationSummary> sermonDecks,
    required StudioPalette colors,
  }) {
    if (selectedTabIndex == 0) {
      if (songs.isEmpty) {
        return Center(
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
                  searchQuery.isEmpty ? 'No songs found' : 'No matching songs',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  searchQuery.isEmpty
                      ? 'Import a .vpc archive using the button above'
                      : 'Try searching by a different title, lyric, or number',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textMuted,
                  ),
                ),
                if (searchQuery.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: onClearSearch,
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
        );
      }

      return ListView.builder(
        itemCount: songs.length,
        itemBuilder: (context, idx) {
          final song = songs[idx];
          PlaylistItem songToPlaylistItem() => PlaylistItem(
                id: 'pl_${song.id}_${DateTime.now().millisecondsSinceEpoch}',
                category: SlideCategory.song,
                title: song.title,
                subtitle: song.author,
                slides: song.verses
                    .map(
                      (v) => ProjectionSlide(
                        id: '${song.id}_${v.id}',
                        category: SlideCategory.song,
                        header: '${song.title} - ${v.label}',
                        body: v.rawLyrics,
                        footer: song.author,
                      ),
                    )
                    .toList(),
              );

          return LibraryItemTile(
            title: song.title,
            subtitle: '${song.author} • ${song.verses.length} verses',
            badgeText: song.number != null ? '#${song.number}' : 'S',
            onTap: () {
              final playlistItem = songToPlaylistItem();
              if (onPreviewItem != null) {
                onPreviewItem!(playlistItem);
              } else {
                onAddItemToService(playlistItem);
              }
            },
            onAddPressed: () {
              final playlistItem = songToPlaylistItem();
              onAddItemToService(playlistItem);
            },
          );
        },
      );
    } else if (selectedTabIndex == 1) {
      // Tab 1: Sermon Decks
      return _buildSermonDecksView(context, sermonDecks, colors);
    } else {
      // Tab 2: Scripture
      return ScriptureExplorerPanel(
        bibleService: bibleService,
        repository: repository,
        searchQuery: searchQuery,
        searchController: searchController,
        onSearchQueryChanged: onSearchQueryChanged,
        onAddItemToService: onAddItemToService,
        onPreviewItem: onPreviewItem,
        onImportPressed: onImportPressed,
        onManageBiblesPressed: onManageBiblesPressed,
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
              Icon(
                Icons.co_present_rounded,
                size: 34,
                color: colors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                searchQuery.isEmpty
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
                searchQuery.isEmpty
                    ? 'Build slides or smart-paste sermon outlines into multi-slide presentations.'
                    : 'Try searching by a different title or speaker name',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () {
                  if (onOpenSlideStudio != null) {
                    onOpenSlideStudio!();
                  } else if (bibleService != null) {
                    SlideStudioModal.show(
                      context: context,
                      repository: repository,
                      bibleService: bibleService!,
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
            final loadedDeck = repository.loadPresentation(deckSummary.id);
            if (loadedDeck != null) {
              final playlistItem = loadedDeck.toPlaylistItem();
              if (onPreviewItem != null) {
                onPreviewItem!(playlistItem);
              } else {
                onAddItemToService(playlistItem);
              }
            }
          },
          onAddPressed: () {
            final loadedDeck = repository.loadPresentation(deckSummary.id);
            if (loadedDeck != null) {
              onAddItemToService(loadedDeck.toPlaylistItem());
            }
          },
          onEditPressed: () {
            if (onOpenSlideStudio != null) {
              onOpenSlideStudio!(presentationId: deckSummary.id);
            } else if (bibleService != null) {
              final loadedDeck = repository.loadPresentation(deckSummary.id);
              SlideStudioModal.show(
                context: context,
                repository: repository,
                bibleService: bibleService!,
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
