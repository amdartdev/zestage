import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../domain/models/song_models.dart';
import '../common/search_input_field.dart';
import 'content_filter_tab_bar.dart';
import 'library_item_tile.dart';
import 'scripture_explorer_panel.dart';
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
  final ValueChanged<PlaylistItem>? onPreviewItem;
  final VoidCallback onImportPressed;
  final VoidCallback? onManageBiblesPressed;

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
    final colors = context.studioColors;

    String searchHint;
    switch (selectedTabIndex) {
      case 1:
        searchHint = 'e.g. jn 3 16, ps23, 1co 13, love...';
        break;
      case 2:
        searchHint = 'Search motion backgrounds...';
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: LIBRARY • Content Repository
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: colors.panel,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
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
                          color: colors.textSecondary,
                        ),
                      ),
                      Text(
                        'Content Repository',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onImportPressed,
                  icon: Icon(
                    Icons.add_rounded,
                    color: colors.lime,
                    size: 18,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: colors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: colors.borderLight),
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
            scriptureCount: scriptureCount,
            onTabSelected: onTabSelected,
          ),
          Divider(height: 1, thickness: 1, color: colors.border),

          // Search Bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: SearchInputField(
              controller: searchController,
              hintText: searchHint,
              onChanged: onSearchQueryChanged,
              onClear: onClearSearch,
            ),
          ),

          // Content List based on selected tab
          Expanded(
            child: _buildTabList(context, songs, totalSongCount),
          ),

          // Pinned Footer
          SyncStatusFooter(
            songCount: totalSongCount,
            bibleCount: installedBibles.length,
          ),
        ],
      ),
    );
  }

  Widget _buildTabList(
    BuildContext context,
    List<SongItem> songs,
    int totalSongCount,
  ) {
    final colors = context.studioColors;
    if (selectedTabIndex == 0) {
      if (totalSongCount == 0) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.borderLight),
                  ),
                  child: Icon(
                    Icons.library_music_outlined,
                    size: 22,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'No songbooks installed',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Import a VideoPsalm (.vpc) archive or JSON songbook to browse and project lyrics.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: onImportPressed,
                  icon: const Icon(Icons.file_upload_outlined, size: 15),
                  label: const Text('Import Songbook (.vpc)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.lime,
                    foregroundColor: const Color(0xFF0F172A),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      if (songs.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_off_rounded,
                  size: 28,
                  color: colors.textMuted,
                ),
                const SizedBox(height: 8),
                Text(
                  'No matching songs found',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'No songs match "$searchQuery"',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: onClearSearch,
                  style: TextButton.styleFrom(foregroundColor: colors.lime),
                  child: const Text(
                    'Clear Search',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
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
    } else {
      // Media Tab
      PlaylistItem buildMediaPresetItem({
        required String idSuffix,
        required String title,
        required String description,
        required BackgroundSpec background,
      }) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        return PlaylistItem(
          id: 'pl_media_${idSuffix}_$timestamp',
          category: SlideCategory.custom,
          title: title,
          subtitle: description,
          slides: [
            ProjectionSlide(
              id: 'slide_media_${idSuffix}_$timestamp',
              category: SlideCategory.custom,
              header: title,
              body: title,
              footer: description,
              stanzaTag: 'BACKGROUND',
              background: background,
            ),
          ],
        );
      }

      final presets = [
        (
          id: 'aurora',
          title: 'Dynamic Stage Aurora',
          description: '1080p Stage Loop • 60fps',
          color: const Color(0xFF0D3B24),
          background: BackgroundSpec.shaderAurora,
        ),
        (
          id: 'ocean',
          title: 'Deep Obsidian Glow',
          description: 'Dark Ambient Motion',
          color: const Color(0xFF14243B),
          background: BackgroundSpec.shaderDeepOcean,
        ),
        (
          id: 'bokeh',
          title: 'Eucharist Crimson Mist',
          description: 'Communion Still Frame',
          color: const Color(0xFF381418),
          background: BackgroundSpec.shaderWarmBokeh,
        ),
      ];

      final query = searchQuery.trim().toLowerCase();
      final filteredPresets = presets.where((p) {
        if (query.isEmpty) return true;
        return p.title.toLowerCase().contains(query) ||
            p.description.toLowerCase().contains(query);
      }).toList();

      if (filteredPresets.isEmpty) {
        return Center(
          child: Text(
            'No motion backgrounds match "$searchQuery"',
            style: TextStyle(color: colors.textSecondary, fontSize: 12),
          ),
        );
      }

      return ListView.separated(
        padding: const EdgeInsets.all(10),
        itemCount: filteredPresets.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, idx) {
          final preset = filteredPresets[idx];
          return _MediaPresetCard(
            title: preset.title,
            description: preset.description,
            color: preset.color,
            onTap: () {
              final item = buildMediaPresetItem(
                idSuffix: preset.id,
                title: preset.title,
                description: preset.description,
                background: preset.background,
              );
              if (onPreviewItem != null) {
                onPreviewItem!(item);
              } else {
                onAddItemToService(item);
              }
            },
            onAdd: () {
              final item = buildMediaPresetItem(
                idSuffix: preset.id,
                title: preset.title,
                description: preset.description,
                background: preset.background,
              );
              onAddItemToService(item);
            },
          );
        },
      );
    }
  }
}

class _MediaPresetCard extends StatelessWidget {
  final String title;
  final String description;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  const _MediaPresetCard({
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.borderLight),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.borderActive),
                ),
                child: Icon(
                  Icons.movie_creation_outlined,
                  size: 18,
                  color: colors.lime,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onAdd,
                tooltip: 'Add background to service',
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  color: colors.lime,
                  size: 18,
                ),
                splashRadius: 16,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
