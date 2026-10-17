import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../broadcast/broadcast_hub.dart';
import '../core/config/app_branding.dart';
import '../core/theme/studio_theme.dart';
import '../data/database/app_database.dart';
import '../data/database/bible_service.dart';
import '../data/database/smart_search_parser.dart';
import '../data/importers/vpc_importer.dart';
import '../domain/models/bible_models.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/service_playlist.dart';
import '../domain/models/slide_style.dart';
import '../domain/models/song_models.dart';
import '../rendering/canvas/virtual_slide_canvas.dart';
import 'live_monitor_panel/interactive_verse_preview.dart';

/// Main 3-Pane Producer Studio Interface with Instant FTS5 Search,
/// Physical Bible File Engine, and Live Service Schedule.
class StudioShell extends StatefulWidget {
  final BroadcastHub hub;
  final LibraryRepository repository;
  final BibleService? bibleService;
  final ServicePlaylist? playlist;

  const StudioShell({
    super.key,
    required this.hub,
    required this.repository,
    this.bibleService,
    this.playlist,
  });

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  String _searchQuery = '';
  int _selectedLibraryTab = 0; // 0 = Scripture, 1 = Songs, 2 = Service Order
  SongItem? _selectedSong;
  late final ServicePlaylist _playlist;
  late final BibleService _bibleService;

  @override
  void initState() {
    super.initState();
    _bibleService = widget.bibleService ?? widget.repository.bibleService;
    _playlist = widget.playlist ?? ServicePlaylist();

    final songs = widget.repository.searchSongs('');
    if (songs.isNotEmpty) {
      _selectedSong = songs.first;
    }
  }

  void _projectBibleVerse(BibleVerseItem verse) {
    widget.hub.projectSlide(
      ProjectionSlide(
        id: verse.id,
        category: SlideCategory.bible,
        header: verse.fullHeader,
        body: verse.text,
        footer: '${_bibleService.activeVersion?.name ?? 'Bible'} • Public Domain',
        verseNumber: verse.verse,
        background: widget.hub.liveSlide.background,
      ),
    );
  }

  void _projectSongVerse(SongItem song, SongVerseItem verse) {
    widget.hub.projectSlide(
      ProjectionSlide(
        id: '${song.id}_${verse.id}',
        category: SlideCategory.song,
        header: '${song.title} — ${verse.label}',
        body: verse.rawLyrics,
        footer: '${song.author} • Key: ${song.musicalKey}',
        stanzaTag: verse.tag,
        showChords: widget.hub.liveSlide.showChords,
        chordTransposeSemitones: widget.hub.liveSlide.chordTransposeSemitones,
        background: widget.hub.liveSlide.background,
      ),
    );
  }

  void _addVerseToPlaylist(BibleVerseItem verse) {
    _playlist.addItem(
      PlaylistItem(
        id: 'pl_${verse.id}',
        category: SlideCategory.bible,
        title: verse.fullHeader,
        subtitle: verse.text,
        slides: [
          ProjectionSlide(
            id: verse.id,
            category: SlideCategory.bible,
            header: verse.fullHeader,
            body: verse.text,
            footer: '${_bibleService.activeVersion?.name ?? 'Bible'} • Public Domain',
            verseNumber: verse.verse,
            background: widget.hub.liveSlide.background,
          ),
        ],
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${verse.reference}" to Service Order'),
        duration: const Duration(seconds: 2),
        backgroundColor: StudioColors.elevatedSurface,
      ),
    );
  }

  void _addSongToPlaylist(SongItem song) {
    final slides = song.verses.map((v) {
      return ProjectionSlide(
        id: '${song.id}_${v.id}',
        category: SlideCategory.song,
        header: '${song.title} — ${v.label}',
        body: v.rawLyrics,
        footer: '${song.author} • Key: ${song.musicalKey}',
        stanzaTag: v.tag,
        showChords: widget.hub.liveSlide.showChords,
        chordTransposeSemitones: widget.hub.liveSlide.chordTransposeSemitones,
        background: widget.hub.liveSlide.background,
      );
    }).toList();

    _playlist.addItem(
      PlaylistItem(
        id: 'pl_${song.id}',
        category: SlideCategory.song,
        title: song.title,
        subtitle: '${song.verses.length} verses • Key: ${song.musicalKey}',
        slides: slides,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${song.title}" to Service Order'),
        duration: const Duration(seconds: 2),
        backgroundColor: StudioColors.elevatedSurface,
      ),
    );
  }

  void _cueNextPlaylistItem() {
    final slide = _playlist.advanceNext();
    if (slide != null) {
      widget.hub.projectSlide(slide);
    }
  }

  void _cuePreviousPlaylistItem() {
    final slide = _playlist.advancePrevious();
    if (slide != null) {
      widget.hub.projectSlide(slide);
    }
  }

  Future<void> _showImportArchiveDialog() async {
    final textController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: StudioColors.panelSurface,
        title: const Row(
          children: [
            Icon(Icons.file_upload_rounded, color: StudioColors.accentCyan),
            SizedBox(width: 8),
            Text('Import VideoPsalm (.vpc / .json)', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the full path to a VideoPsalm Songbook or Bible (.vpc archive or .json file):',
              style: TextStyle(fontSize: 12.5, color: StudioColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: textController,
              autofocus: true,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: r'C:\Users\...\SongBook.vpc',
                filled: true,
                fillColor: StudioColors.background,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, textController.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      final file = File(result);
      if (!file.existsSync()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File not found: $result'),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      final importRes = await VpcImporter.importFile(
        file: file,
        database: widget.repository.database,
        bibleService: _bibleService,
      );

      if (mounted) {
        if (importRes.success) {
          setState(() {
            final songs = widget.repository.searchSongs('');
            if (songs.isNotEmpty) _selectedSong = songs.first;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Successfully imported ${importRes.contentType == ImportedContentType.bible ? 'Bible' : 'Songbook'} "${importRes.title}" (${importRes.itemCount} items) in ${importRes.durationMs}ms!',
              ),
              backgroundColor: StudioColors.previewGreen,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Import failed: ${importRes.errorMessage}'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape):
            widget.hub.clearAnnotations,
        const SingleActivator(LogicalKeyboardKey.pageDown): _cueNextPlaylistItem,
        const SingleActivator(LogicalKeyboardKey.pageUp): _cuePreviousPlaylistItem,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.hub, _bibleService, _playlist]),
          builder: (context, _) {
            // Smart Search Analysis
            final searchResult = SmartSearchParser.executeSearch(
              rawQuery: _searchQuery,
              bibleService: _bibleService,
              repository: widget.repository,
            );

            final verses = _searchQuery.isEmpty
                ? widget.repository.searchVerses('')
                : searchResult.bibleVerses;

            final songs = _searchQuery.isEmpty
                ? widget.repository.searchSongs('')
                : searchResult.songs;

            return Scaffold(
              body: Column(
                children: [
                  _StudioTopBar(
                    hub: widget.hub,
                    onImportPressed: _showImportArchiveDialog,
                    onCuePrevPressed: _cuePreviousPlaylistItem,
                    onCueNextPressed: _cueNextPlaylistItem,
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        // PANE 1: Instant Search & Library Browser / Service Order
                        SizedBox(
                          width: 360,
                          child: _LibraryPane(
                            selectedTab: _selectedLibraryTab,
                            onTabChanged: (idx) =>
                                setState(() => _selectedLibraryTab = idx),
                            onSearchChanged: (q) =>
                                setState(() => _searchQuery = q),
                            searchQuery: _searchQuery,
                            parsedQuery: searchResult.parsedQuery,
                            verses: verses,
                            songs: songs,
                            selectedSong: _selectedSong,
                            activeSlideId: widget.hub.liveSlide.id,
                            bibleService: _bibleService,
                            playlist: _playlist,
                            onVerseTap: _projectBibleVerse,
                            onAddVerseToService: _addVerseToPlaylist,
                            onSongTap: (song) {
                              setState(() => _selectedSong = song);
                              if (song.verses.isNotEmpty) {
                                _projectSongVerse(song, song.verses.first);
                              }
                            },
                            onAddSongToService: _addSongToPlaylist,
                            onPlaylistItemTap: (item) {
                              widget.hub.projectSlide(item.primarySlide);
                            },
                          ),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),

                        // PANE 2: Active Deck / Stanzas & Visual Background Selector
                        Expanded(
                          flex: 5,
                          child: _CenterDeckPane(
                            hub: widget.hub,
                            selectedTab: _selectedLibraryTab,
                            verses: verses,
                            selectedSong: _selectedSong,
                            playlist: _playlist,
                            onVerseSelect: _projectBibleVerse,
                            onSongVerseSelect: _projectSongVerse,
                          ),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),

                        // PANE 3: Live Broadcast Monitors + Interactive Verse Highlighter
                        Expanded(
                          flex: 6,
                          child: _LiveMonitorPane(hub: widget.hub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StudioTopBar extends StatelessWidget {
  final BroadcastHub hub;
  final VoidCallback onImportPressed;
  final VoidCallback onCuePrevPressed;
  final VoidCallback onCueNextPressed;

  const _StudioTopBar({
    required this.hub,
    required this.onImportPressed,
    required this.onCuePrevPressed,
    required this.onCueNextPressed,
  });

  @override
  Widget build(BuildContext context) {
    final state = hub.displayState;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: StudioColors.panelSurface,
        border: Border(
          bottom: BorderSide(color: StudioColors.borderSubtle),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: StudioColors.liveProgramRed,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            AppBranding.displayName,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: StudioColors.textPrimary,
            ),
          ),
          const SizedBox(width: 10),
          if (AppBranding.isPlaceholderName)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: StudioColors.accentAmber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: StudioColors.accentAmber.withValues(alpha: 0.45),
                ),
              ),
              child: const Text(
                AppBranding.codenameBadge,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: StudioColors.accentAmber,
                ),
              ),
            ),

          const SizedBox(width: 16),
          // Import Archive Button
          _PanicButton(
            label: 'Import .vpc',
            icon: Icons.file_upload_outlined,
            isActive: false,
            activeColor: StudioColors.accentCyan,
            onPressed: onImportPressed,
          ),
          const SizedBox(width: 8),
          // Service Order Cue Controls
          _PanicButton(
            label: 'Prev [PgUp]',
            icon: Icons.skip_previous_rounded,
            isActive: false,
            activeColor: StudioColors.accentCyan,
            onPressed: onCuePrevPressed,
          ),
          const SizedBox(width: 4),
          _PanicButton(
            label: 'Next [PgDn]',
            icon: Icons.skip_next_rounded,
            isActive: false,
            activeColor: StudioColors.previewGreen,
            onPressed: onCueNextPressed,
          ),

          const Spacer(),

          // Panic / Live Screen Override Controls
          _PanicButton(
            label: 'Freeze [F]',
            icon: Icons.ac_unit_rounded,
            isActive: state == ScreenDisplayState.frozen,
            activeColor: StudioColors.accentCyan,
            onPressed: () => hub.setDisplayState(ScreenDisplayState.frozen),
          ),
          const SizedBox(width: 6),
          _PanicButton(
            label: 'Logo [L]',
            icon: Icons.auto_awesome_rounded,
            isActive: state == ScreenDisplayState.logoScreen,
            activeColor: StudioColors.accentBlue,
            onPressed: () =>
                hub.setDisplayState(ScreenDisplayState.logoScreen),
          ),
          const SizedBox(width: 6),
          _PanicButton(
            label: 'Clear Text [C]',
            icon: Icons.format_clear_rounded,
            isActive: state == ScreenDisplayState.textCleared,
            activeColor: StudioColors.accentAmber,
            onPressed: () =>
                hub.setDisplayState(ScreenDisplayState.textCleared),
          ),
          const SizedBox(width: 6),
          _PanicButton(
            label: 'Blackout [B]',
            icon: Icons.visibility_off_rounded,
            isActive: state == ScreenDisplayState.blackScreen,
            activeColor: StudioColors.liveProgramRed,
            onPressed: () =>
                hub.setDisplayState(ScreenDisplayState.blackScreen),
          ),
          const SizedBox(width: 14),

          // NDI Toggle
          _PanicButton(
            label: hub.ndiOutputEnabled ? 'NDI: ON (60fps RGBA)' : 'NDI: OFF',
            icon: Icons.cast_connected_rounded,
            isActive: hub.ndiOutputEnabled,
            activeColor: StudioColors.previewGreen,
            onPressed: hub.toggleNdiOutput,
          ),
        ],
      ),
    );
  }
}

class _PanicButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final Color activeColor;
  final VoidCallback onPressed;

  const _PanicButton({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.activeColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? activeColor.withValues(alpha: 0.2)
              : StudioColors.cardSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isActive ? activeColor : StudioColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isActive ? activeColor : StudioColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isActive ? activeColor : StudioColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryPane extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final ValueChanged<String> onSearchChanged;
  final String searchQuery;
  final ParsedSearchQuery parsedQuery;
  final List<BibleVerseItem> verses;
  final List<SongItem> songs;
  final SongItem? selectedSong;
  final String activeSlideId;
  final BibleService bibleService;
  final ServicePlaylist playlist;
  final ValueChanged<BibleVerseItem> onVerseTap;
  final ValueChanged<BibleVerseItem> onAddVerseToService;
  final ValueChanged<SongItem> onSongTap;
  final ValueChanged<SongItem> onAddSongToService;
  final ValueChanged<PlaylistItem> onPlaylistItemTap;

  const _LibraryPane({
    required this.selectedTab,
    required this.onTabChanged,
    required this.onSearchChanged,
    required this.searchQuery,
    required this.parsedQuery,
    required this.verses,
    required this.songs,
    required this.selectedSong,
    required this.activeSlideId,
    required this.bibleService,
    required this.playlist,
    required this.onVerseTap,
    required this.onAddVerseToService,
    required this.onSongTap,
    required this.onAddSongToService,
    required this.onPlaylistItemTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StudioColors.panelSurface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  onChanged: onSearchChanged,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Smart search (e.g. Jn 3:16, #2, grace)...',
                    hintStyle: const TextStyle(
                      color: StudioColors.textMuted,
                      fontSize: 12.5,
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    filled: true,
                    fillColor: StudioColors.background,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide:
                          const BorderSide(color: StudioColors.borderSubtle),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide:
                          const BorderSide(color: StudioColors.borderFocused),
                    ),
                  ),
                ),
                if (searchQuery.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _SearchIntentBadge(parsed: parsedQuery),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _TabPill(
                        title: 'Bible (${verses.length})',
                        icon: Icons.menu_book_rounded,
                        selected: selectedTab == 0,
                        onTap: () => onTabChanged(0),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _TabPill(
                        title: 'Songs (${songs.length})',
                        icon: Icons.music_note_rounded,
                        selected: selectedTab == 1,
                        onTap: () => onTabChanged(1),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _TabPill(
                        title: 'Service (${playlist.items.length})',
                        icon: Icons.queue_play_next_rounded,
                        selected: selectedTab == 2,
                        onTap: () => onTabChanged(2),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Scripture Header with Physical Bible Version Dropdown
          if (selectedTab == 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: StudioColors.elevatedSurface,
              child: Row(
                children: [
                  const Icon(Icons.description_outlined,
                      size: 14, color: StudioColors.textSecondary),
                  const SizedBox(width: 6),
                  const Text(
                    'FILE:',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isDense: true,
                        isExpanded: true,
                        value: bibleService.activeVersion?.id,
                        dropdownColor: StudioColors.panelSurface,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: StudioColors.accentCyan,
                        ),
                        items: bibleService.installedVersions.map((v) {
                          return DropdownMenuItem(
                            value: v.id,
                            child: Text(
                              '${v.abbreviation} • ${v.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) bibleService.setActiveVersion(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const Divider(height: 1),

          // Content List according to Tab
          Expanded(
            child: _buildTabContent(context),
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context) {
    if (selectedTab == 0) {
      // Bible Verses
      return ListView.separated(
        itemCount: verses.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final verse = verses[index];
          final isLive = activeSlideId == verse.id;
          return ListTile(
            dense: true,
            selected: isLive,
            selectedTileColor:
                StudioColors.accentBlue.withValues(alpha: 0.14),
            onTap: () => onVerseTap(verse),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    verse.fullHeader,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isLive
                          ? StudioColors.accentCyan
                          : StudioColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.playlist_add_rounded, size: 16),
                  tooltip: 'Add to Service Order',
                  color: StudioColors.textMuted,
                  onPressed: () => onAddVerseToService(verse),
                ),
              ],
            ),
            subtitle: Text(
              verse.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: StudioColors.textSecondary,
              ),
            ),
          );
        },
      );
    } else if (selectedTab == 1) {
      // Songs
      return ListView.separated(
        itemCount: songs.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final song = songs[index];
          final isSelected = selectedSong?.id == song.id;
          return ListTile(
            dense: true,
            selected: isSelected,
            selectedTileColor:
                StudioColors.accentBlue.withValues(alpha: 0.14),
            onTap: () => onSongTap(song),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    song.number != null
                        ? '#${song.number} ${song.title}'
                        : song.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.playlist_add_rounded, size: 16),
                  tooltip: 'Add to Service Order',
                  color: StudioColors.textMuted,
                  onPressed: () => onAddSongToService(song),
                ),
              ],
            ),
            subtitle: Text(
              '${song.author} • Key: ${song.musicalKey}',
              style: const TextStyle(
                fontSize: 11.5,
                color: StudioColors.textSecondary,
              ),
            ),
          );
        },
      );
    } else {
      // Service Order Queue (Reorderable)
      if (playlist.items.isEmpty) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Service Order is empty.\nClick "+ Add to Service" on any song or scripture verse.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: StudioColors.textMuted,
                height: 1.5,
              ),
            ),
          ),
        );
      }

      return ReorderableListView.builder(
        itemCount: playlist.items.length,
        onReorder: playlist.reorderItem,
        itemBuilder: (context, index) {
          final item = playlist.items[index];
          final isCurrent = playlist.currentItemIndex == index;

          return Container(
            key: ValueKey(item.id),
            color: isCurrent
                ? StudioColors.liveProgramRed.withValues(alpha: 0.12)
                : Colors.transparent,
            child: ListTile(
              dense: true,
              leading: Text(
                '${index + 1}.',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: StudioColors.textMuted,
                ),
              ),
              title: Text(
                item.title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isCurrent
                      ? StudioColors.accentCyan
                      : StudioColors.textPrimary,
                ),
              ),
              subtitle: Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: StudioColors.textSecondary,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    color: StudioColors.textMuted,
                    onPressed: () => playlist.removeItem(index),
                  ),
                  const Icon(Icons.drag_handle_rounded,
                      size: 16, color: StudioColors.textMuted),
                ],
              ),
              onTap: () {
                playlist.selectItem(index);
                onPlaylistItemTap(item);
              },
            ),
          );
        },
      );
    }
  }
}

class _SearchIntentBadge extends StatelessWidget {
  final ParsedSearchQuery parsed;

  const _SearchIntentBadge({required this.parsed});

  @override
  Widget build(BuildContext context) {
    Color badgeColor;
    IconData icon;

    switch (parsed.type) {
      case SearchIntentType.scriptureReference:
        badgeColor = StudioColors.previewGreen;
        icon = Icons.auto_stories_rounded;
      case SearchIntentType.songNumber:
        badgeColor = StudioColors.accentAmber;
        icon = Icons.tag_rounded;
      case SearchIntentType.fullTextSearch:
        badgeColor = StudioColors.accentCyan;
        icon = Icons.manage_search_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: badgeColor),
          const SizedBox(width: 5),
          Text(
            parsed.summaryLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? StudioColors.elevatedSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected
                ? StudioColors.borderFocused
                : StudioColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected
                  ? StudioColors.accentCyan
                  : StudioColors.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? StudioColors.textPrimary
                      : StudioColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterDeckPane extends StatelessWidget {
  final BroadcastHub hub;
  final int selectedTab;
  final List<BibleVerseItem> verses;
  final SongItem? selectedSong;
  final ServicePlaylist playlist;
  final ValueChanged<BibleVerseItem> onVerseSelect;
  final void Function(SongItem, SongVerseItem) onSongVerseSelect;

  const _CenterDeckPane({
    required this.hub,
    required this.selectedTab,
    required this.verses,
    required this.selectedSong,
    required this.playlist,
    required this.onVerseSelect,
    required this.onSongVerseSelect,
  });

  @override
  Widget build(BuildContext context) {
    final slide = hub.liveSlide;

    return ColoredBox(
      color: StudioColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Background Theme & Musician Chord Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: StudioColors.panelSurface,
              border: Border(
                bottom: BorderSide(color: StudioColors.borderSubtle),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'BACKGROUND:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: StudioColors.textSecondary,
                  ),
                ),
                _BgSwatchButton(
                  label: 'Royal Sanctuary',
                  spec: BackgroundSpec.royalSanctuary,
                  current: slide.background,
                  onTap: () =>
                      hub.setBackground(BackgroundSpec.royalSanctuary),
                ),
                _BgSwatchButton(
                  label: 'Warm Gold',
                  spec: BackgroundSpec.warmGoldGlow,
                  current: slide.background,
                  onTap: () => hub.setBackground(BackgroundSpec.warmGoldGlow),
                ),
                _BgSwatchButton(
                  label: 'Deep Ocean',
                  spec: BackgroundSpec.deepOcean,
                  current: slide.background,
                  onTap: () => hub.setBackground(BackgroundSpec.deepOcean),
                ),
                const SizedBox(width: 8),
                _PanicButton(
                  label: slide.showChords
                      ? 'Chords: ON (${slide.chordTransposeSemitones >= 0 ? '+${slide.chordTransposeSemitones}' : slide.chordTransposeSemitones})'
                      : 'Chords: OFF',
                  icon: Icons.piano_rounded,
                  isActive: slide.showChords,
                  activeColor: StudioColors.accentAmber,
                  onPressed: hub.toggleShowChords,
                ),
                if (slide.showChords) ...[
                  _PanicButton(
                    label: '-1',
                    icon: Icons.remove_rounded,
                    isActive: false,
                    activeColor: StudioColors.accentAmber,
                    onPressed: () => hub.transposeChords(-1),
                  ),
                  _PanicButton(
                    label: '+1',
                    icon: Icons.add_rounded,
                    isActive: false,
                    activeColor: StudioColors.accentAmber,
                    onPressed: () => hub.transposeChords(1),
                  ),
                ],
              ],
            ),
          ),

          // Slide Cards Grid
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _buildDeckList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeckList() {
    if (selectedTab == 0) {
      // Bible Verses
      return ListView.separated(
        itemCount: verses.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final v = verses[index];
          final isLive = hub.liveSlide.id == v.id;
          return _SlideDeckCard(
            badge: v.reference,
            body: v.text,
            isLive: isLive,
            onTap: () => onVerseSelect(v),
          );
        },
      );
    } else if (selectedTab == 1) {
      // Songs
      if (selectedSong == null) {
        return const Center(child: Text('Select a song'));
      }
      return ListView.separated(
        itemCount: selectedSong!.verses.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final stanza = selectedSong!.verses[index];
          final slideId = '${selectedSong!.id}_${stanza.id}';
          final isLive = hub.liveSlide.id == slideId;
          return _SlideDeckCard(
            badge: '${stanza.tag} • ${stanza.label}',
            body: stanza.cleanLyrics,
            subtitle: 'Chords: ${stanza.rawLyrics.replaceAll('\n', ' / ')}',
            isLive: isLive,
            onTap: () => onSongVerseSelect(selectedSong!, stanza),
          );
        },
      );
    } else {
      // Service Order active item stanzas
      final cued = playlist.currentItem;
      if (cued == null) {
        return const Center(
          child: Text('Select an item in the Service Order to cue its slides'),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Icon(Icons.playlist_play_rounded,
                    size: 18, color: StudioColors.accentCyan),
                const SizedBox(width: 6),
                Text(
                  'CUED SETLIST ITEM: ${cued.title}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: StudioColors.accentCyan,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: cued.slides.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final s = cued.slides[index];
                final isLive = hub.liveSlide.id == s.id;
                return _SlideDeckCard(
                  badge: s.header,
                  body: s.body,
                  subtitle: s.footer,
                  isLive: isLive,
                  onTap: () => hub.projectSlide(s),
                );
              },
            ),
          ),
        ],
      );
    }
  }
}

class _BgSwatchButton extends StatelessWidget {
  final String label;
  final BackgroundSpec spec;
  final BackgroundSpec current;
  final VoidCallback onTap;

  const _BgSwatchButton({
    required this.label,
    required this.spec,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final selected = current.presetIdOrPath == spec.presetIdOrPath;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: StudioColors.cardSurface,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: selected
                ? StudioColors.accentCyan
                : StudioColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [spec.primaryColor, spec.accentColor],
                ),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideDeckCard extends StatelessWidget {
  final String badge;
  final String body;
  final String? subtitle;
  final bool isLive;
  final VoidCallback onTap;

  const _SlideDeckCard({
    required this.badge,
    required this.body,
    this.subtitle,
    required this.isLive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: StudioColors.cardSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isLive
                ? StudioColors.liveProgramRed
                : StudioColors.borderSubtle,
            width: isLive ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isLive
                        ? StudioColors.liveProgramRed
                        : StudioColors.elevatedSurface,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isLive ? 'LIVE • $badge' : badge,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: StudioColors.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: StudioColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LiveMonitorPane extends StatelessWidget {
  final BroadcastHub hub;

  const _LiveMonitorPane({required this.hub});

  @override
  Widget build(BuildContext context) {
    final isFrozen = hub.displayState == ScreenDisplayState.frozen;

    return ColoredBox(
      color: StudioColors.panelSurface,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Main Projector Output Monitor (16:9 VirtualSlideCanvas)
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isFrozen
                        ? StudioColors.accentCyan
                        : StudioColors.liveProgramRed,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isFrozen
                      ? 'MAIN PROJECTOR OUTPUT (FROZEN ON LIVE SCREEN)'
                      : 'MAIN PROJECTOR OUTPUT (10000×10000 VIRTUAL CANVAS)',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isFrozen
                      ? StudioColors.accentCyan
                      : StudioColors.liveProgramRed.withValues(alpha: 0.7),
                  width: 1.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: VirtualSlideCanvas(
                slide: hub.projectedSlide,
                style: SlideStyle.fullScreenDefault,
                displayState: hub.displayState,
              ),
            ),
            const SizedBox(height: 14),

            // 2. Interactive Live Scripture Highlighter & Formatter
            InteractiveVerseHighlighter(hub: hub),
            const SizedBox(height: 14),

            // 3. NDI / OBS Lower-Third Transparent Stream Preview
            const Row(
              children: [
                Icon(
                  Icons.layers_rounded,
                  size: 14,
                  color: StudioColors.previewGreen,
                ),
                SizedBox(width: 6),
                Text(
                  'SIMULTANEOUS NDI / OBS LOWER-THIRD OVERLAY (ALPHA RGBA)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: StudioColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF141B24),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: StudioColors.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: VirtualSlideCanvas(
                slide: hub.projectedSlide,
                style: SlideStyle.lowerThirdDefault,
                displayState: hub.displayState,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
