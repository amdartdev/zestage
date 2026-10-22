import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../domain/models/bible_models.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../domain/models/song_models.dart';
import '../common/search_input_field.dart';
import 'content_filter_tab_bar.dart';
import 'library_item_tile.dart';
import 'sync_status_footer.dart';

/// 280px left dock managing searchable database items (Songs, Scripture, Media).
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
  final VoidCallback onImportPressed;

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
    required this.onImportPressed,
  });

  @override
  Widget build(BuildContext context) {
    final List<SongItem> songs;
    final List<BibleVerseItem> verses;

    if (searchQuery.trim().isEmpty) {
      songs = repository.searchSongs('');
      verses = repository.searchVerses('Psalm');
    } else {
      songs = repository.searchSongs(searchQuery);
      verses = repository.searchVerses(searchQuery);
    }

    final totalItems = repository.database.songCount +
        (bibleService?.installedVersions.length ?? 1) * 31102;

    return Container(
      width: 280,
      decoration: const BoxDecoration(
        color: StudioColors.panel,
        border: Border(right: BorderSide(color: StudioColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: LIBRARY • Content Repository
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: StudioColors.panel,
              border: Border(bottom: BorderSide(color: StudioColors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'LIBRARY',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: StudioColors.textSecondary,
                        ),
                      ),
                      Text(
                        'Content Repository',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: StudioColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onImportPressed,
                  icon: const Icon(
                    Icons.add_rounded,
                    color: StudioColors.lime,
                    size: 18,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: StudioColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: StudioColors.borderLight),
                    ),
                  ),
                  tooltip: 'Import or Add Content',
                ),
              ],
            ),
          ),

          // Tabs: Songs / Scripture / Media
          ContentFilterTabBar(
            selectedTabIndex: selectedTabIndex,
            songsCount: songs.length,
            scriptureCount: verses.length,
            onTabSelected: onTabSelected,
          ),
          const Divider(height: 1, thickness: 1, color: StudioColors.border),

          // Search Bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchInputField(
              controller: searchController,
              hintText: 'Search songs or scripture...',
              onChanged: onSearchQueryChanged,
              onClear: onClearSearch,
            ),
          ),

          // Content List based on selected tab
          Expanded(
            child: _buildTabList(context, songs, verses),
          ),

          // Pinned Footer
          SyncStatusFooter(totalItemCount: totalItems),
        ],
      ),
    );
  }

  Widget _buildTabList(
    BuildContext context,
    List<SongItem> songs,
    List<BibleVerseItem> verses,
  ) {
    if (selectedTabIndex == 0) {
      if (songs.isEmpty) {
        return const Center(
          child: Text(
            'No matching songs found',
            style: TextStyle(color: StudioColors.textMuted, fontSize: 12),
          ),
        );
      }
      return ListView.builder(
        itemCount: songs.length,
        itemBuilder: (context, idx) {
          final song = songs[idx];
          return LibraryItemTile(
            title: song.title,
            subtitle: '${song.author} • ${song.verses.length} verses',
            badgeText: song.number != null ? '#${song.number}' : 'S',
            onTap: () {
              final playlistItem = PlaylistItem(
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
              onAddItemToService(playlistItem);
            },
            onAddPressed: () {
              final playlistItem = PlaylistItem(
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
              onAddItemToService(playlistItem);
            },
          );
        },
      );
    } else if (selectedTabIndex == 1) {
      if (verses.isEmpty) {
        return const Center(
          child: Text(
            'No matching scripture found',
            style: TextStyle(color: StudioColors.textMuted, fontSize: 12),
          ),
        );
      }
      return ListView.builder(
        itemCount: verses.length,
        itemBuilder: (context, idx) {
          final verse = verses[idx];
          return LibraryItemTile(
            title: verse.fullHeader,
            subtitle: verse.text,
            badgeText: '${verse.chapter}:${verse.verse}',
            onTap: () {
              final playlistItem = PlaylistItem(
                id: 'pl_${verse.id}_${DateTime.now().millisecondsSinceEpoch}',
                category: SlideCategory.bible,
                title: verse.fullHeader,
                subtitle: verse.translationAbbrev,
                slides: [
                  ProjectionSlide(
                    id: verse.id,
                    category: SlideCategory.bible,
                    header: verse.fullHeader,
                    body: verse.text,
                    footer: verse.translationAbbrev,
                  ),
                ],
              );
              onAddItemToService(playlistItem);
            },
            onAddPressed: () {
              final playlistItem = PlaylistItem(
                id: 'pl_${verse.id}_${DateTime.now().millisecondsSinceEpoch}',
                category: SlideCategory.bible,
                title: verse.fullHeader,
                subtitle: verse.translationAbbrev,
                slides: [
                  ProjectionSlide(
                    id: verse.id,
                    category: SlideCategory.bible,
                    header: verse.fullHeader,
                    body: verse.text,
                    footer: verse.translationAbbrev,
                  ),
                ],
              );
              onAddItemToService(playlistItem);
            },
          );
        },
      );
    } else {
      // Media Tab
      return ListView(
        padding: const EdgeInsets.all(10),
        children: [
          _MediaPresetCard(
            title: 'Dynamic Stage Aurora',
            description: '1080p Stage Loop • 60fps',
            color: const Color(0xFF0D3B24),
            onAdd: () {},
          ),
          const SizedBox(height: 8),
          _MediaPresetCard(
            title: 'Deep Obsidian Glow',
            description: 'Dark Ambient Motion',
            color: const Color(0xFF14243B),
            onAdd: () {},
          ),
          const SizedBox(height: 8),
          _MediaPresetCard(
            title: 'Eucharist Crimson Mist',
            description: 'Communion Still Frame',
            color: const Color(0xFF381418),
            onAdd: () {},
          ),
        ],
      );
    }
  }
}

class _MediaPresetCard extends StatelessWidget {
  final String title;
  final String description;
  final Color color;
  final VoidCallback onAdd;

  const _MediaPresetCard({
    required this.title,
    required this.description,
    required this.color,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: StudioColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: StudioColors.borderLight),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: StudioColors.borderActive),
            ),
            child: const Icon(
              Icons.movie_creation_outlined,
              size: 18,
              color: StudioColors.lime,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: StudioColors.textPrimary,
                  ),
                ),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onAdd,
            icon: const Icon(
              Icons.add_circle_outline_rounded,
              color: StudioColors.lime,
              size: 18,
            ),
            splashRadius: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      ),
    );
  }
}
