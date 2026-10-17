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
import '../domain/models/song_models.dart';
import '../domain/models/verse_annotation.dart';

/// Main Broadcast Studio Console for Zestage, implementing the
/// "Sanctuary Live Deck" modern dark broadcast ergonomics.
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
  // Navigation & View state
  int _activeRailIndex = 0; // 0 = Service, 1 = Library, 2 = Media, 3 = Team
  int _selectedLibraryTab = 0; // 0 = Scripture, 1 = Songs, 2 = Media
  int _viewMode = 0; // 0 = Slides, 1 = Stage
  bool _isBroadcasting = false;

  // Search & Content state
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  late final ServicePlaylist _playlist;
  late final BibleService _bibleService;

  // Active Presentation state
  int _activeItemIndex = 1; // Default to Great Are You Lord
  int _activeSlideIndex = 0; // Default to Verse 1
  SongItem? _selectedSong;

  // Slide Styler / Formatting Toolbar state
  String _fontFamily = 'Cormorant Garamond';
  double _fontSize = 32.0;
  bool _isBold = true;
  bool _isItalic = false;
  bool _isStrikethrough = false;
  TextAlign _textAlign = TextAlign.center;
  Color? _customTextColor;

  // Selection state for character-level formatting
  TextSelection _currentSelection = const TextSelection.collapsed(offset: -1);
  String? _selectionSlideId;
  int? _selectionSlideIndex;

  ProjectionSlide? get _selectedVerseSlide {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return null;
    if (_selectionSlideIndex != null &&
        _selectionSlideIndex! >= 0 &&
        _selectionSlideIndex! < item.slides.length) {
      return item.slides[_selectionSlideIndex!];
    }
    final slideIdx = _activeSlideIndex.clamp(0, item.slides.length - 1);
    return item.slides[slideIdx];
  }

  bool get _hasActiveSelection {
    final slide = _selectedVerseSlide;
    return slide != null &&
        _selectionSlideId == slide.id &&
        _currentSelection.isValid &&
        !_currentSelection.isCollapsed &&
        _currentSelection.start != _currentSelection.end;
  }

  String get _selectedTextSnippet {
    if (!_hasActiveSelection) return '';
    final slide = _selectedVerseSlide;
    if (slide == null) return '';
    final clean = ChordParser.stripChords(slide.body);
    final rawStart = _currentSelection.start;
    final rawEnd = _currentSelection.end;
    final start = (rawStart < rawEnd ? rawStart : rawEnd).clamp(0, clean.length);
    final end = (rawStart < rawEnd ? rawEnd : rawStart).clamp(0, clean.length);
    if (start >= end) return '';
    final raw = clean.substring(start, end).replaceAll('\n', ' ');
    return raw.length > 25 ? '${raw.substring(0, 22)}...' : raw;
  }

  bool _selectionHasType(EmphasisType type) {
    if (!_hasActiveSelection) return false;
    final slide = _selectedVerseSlide;
    if (slide == null) return false;
    final clean = ChordParser.stripChords(slide.body);
    final rawStart = _currentSelection.start;
    final rawEnd = _currentSelection.end;
    final start = (rawStart < rawEnd ? rawStart : rawEnd).clamp(0, clean.length);
    final end = (rawStart < rawEnd ? rawEnd : rawStart).clamp(0, clean.length);
    return slide.annotations.any((a) =>
        a.isValid &&
        a.startOffset <= start &&
        a.endOffset >= end &&
        a.types.contains(type));
  }

  Color? get _selectionTextColor {
    if (!_hasActiveSelection) return null;
    final slide = _selectedVerseSlide;
    if (slide == null) return null;
    final clean = ChordParser.stripChords(slide.body);
    final rawStart = _currentSelection.start;
    final rawEnd = _currentSelection.end;
    final start = (rawStart < rawEnd ? rawStart : rawEnd).clamp(0, clean.length);
    final end = (rawStart < rawEnd ? rawEnd : rawStart).clamp(0, clean.length);
    final ann = slide.annotations.firstWhere(
      (a) =>
          a.isValid &&
          a.startOffset <= start &&
          a.endOffset >= end &&
          a.types.contains(EmphasisType.textColor) &&
          a.customTextColorArgb != null,
      orElse: () => VerseAnnotation(
        id: '',
        startOffset: -1,
        endOffset: -1,
        types: const {},
        createdAt: DateTime.fromMicrosecondsSinceEpoch(0),
      ),
    );
    return ann.isValid ? ann.effectiveTextColor : null;
  }

  void _applySelectionEmphasis(
    EmphasisType type, {
    Color? color,
  }) {
    final slide = _selectedVerseSlide;
    final targetSlideIndex = _selectionSlideIndex ?? _activeSlideIndex;
    if (slide == null || !_hasActiveSelection) return;

    final cleanText = ChordParser.stripChords(slide.body);
    final rawStart = _currentSelection.start;
    final rawEnd = _currentSelection.end;
    final start = (rawStart < rawEnd ? rawStart : rawEnd).clamp(0, cleanText.length);
    final end = (rawStart < rawEnd ? rawEnd : rawStart).clamp(0, cleanText.length);
    if (start >= end) return;

    final existingAnnotations = List<VerseAnnotation>.from(slide.annotations);

    final exactIndex = existingAnnotations.indexWhere(
      (a) => a.startOffset == start && a.endOffset == end,
    );

    if (exactIndex >= 0) {
      final existing = existingAnnotations[exactIndex];
      final newTypes = Set<EmphasisType>.from(existing.types);

      if (type == EmphasisType.textColor && color != null) {
        newTypes.add(EmphasisType.textColor);
      } else if (type == EmphasisType.markerHighlight && color != null) {
        newTypes.add(EmphasisType.markerHighlight);
      } else if (newTypes.contains(type)) {
        newTypes.remove(type);
      } else {
        newTypes.add(type);
      }

      if (newTypes.isEmpty) {
        existingAnnotations.removeAt(exactIndex);
      } else {
        existingAnnotations[exactIndex] = VerseAnnotation(
          id: existing.id,
          startOffset: start,
          endOffset: end,
          types: newTypes,
          customTextColorArgb: newTypes.contains(EmphasisType.textColor)
              ? (color != null && type == EmphasisType.textColor
                  ? color.toARGB32()
                  : existing.customTextColorArgb ?? StudioColors.lime.toARGB32())
              : null,
          customHighlightColorArgb: newTypes.contains(EmphasisType.markerHighlight)
              ? (color != null && type == EmphasisType.markerHighlight
                  ? color.toARGB32()
                  : existing.customHighlightColorArgb ?? StudioColors.highlightGoldArgb)
              : null,
          createdAt: DateTime.now(),
        );
      }
    } else {
      existingAnnotations.add(
        VerseAnnotation(
          id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
          startOffset: start,
          endOffset: end,
          types: {type},
          customTextColorArgb: type == EmphasisType.textColor
              ? (color ?? _customTextColor ?? StudioColors.lime).toARGB32()
              : null,
          customHighlightColorArgb: type == EmphasisType.markerHighlight
              ? (color ?? const Color(StudioColors.highlightGoldArgb)).toARGB32()
              : null,
          createdAt: DateTime.now(),
        ),
      );
    }

    final updatedSlide = slide.copyWith(annotations: existingAnnotations);
    _playlist.updateSlide(_activeItemIndex, targetSlideIndex, updatedSlide);
    if (targetSlideIndex == _activeSlideIndex) {
      widget.hub.projectSlide(updatedSlide);
    }
    setState(() {});
  }

  void _clearSelectionFormatting() {
    final slide = _selectedVerseSlide;
    final targetSlideIndex = _selectionSlideIndex ?? _activeSlideIndex;
    if (slide == null || !_hasActiveSelection) return;

    final cleanText = ChordParser.stripChords(slide.body);
    final rawStart = _currentSelection.start;
    final rawEnd = _currentSelection.end;
    final start = (rawStart < rawEnd ? rawStart : rawEnd).clamp(0, cleanText.length);
    final end = (rawStart < rawEnd ? rawEnd : rawStart).clamp(0, cleanText.length);

    final remaining = slide.annotations.where((a) {
      final overlaps = a.startOffset < end && a.endOffset > start;
      return !overlaps;
    }).toList();

    final updatedSlide = slide.copyWith(annotations: remaining);
    _playlist.updateSlide(_activeItemIndex, targetSlideIndex, updatedSlide);
    if (targetSlideIndex == _activeSlideIndex) {
      widget.hub.projectSlide(updatedSlide);
    }
    setState(() {});
  }

  void _deselectText() {
    setState(() {
      _currentSelection = const TextSelection.collapsed(offset: -1);
      _selectionSlideId = null;
      _selectionSlideIndex = null;
    });
  }

  void _resetSlideFormatting() {
    setState(() {
      _fontFamily = 'Cormorant Garamond';
      _fontSize = 32.0;
      _isBold = true;
      _isItalic = false;
      _isStrikethrough = false;
      _textAlign = TextAlign.center;
      _customTextColor = null;
      _currentSelection = const TextSelection.collapsed(offset: -1);
      _selectionSlideId = null;
      _selectionSlideIndex = null;
    });
    final slide = _currentSlide;
    if (slide != null && slide.annotations.isNotEmpty) {
      final updatedSlide = slide.copyWith(annotations: const []);
      _playlist.updateSlide(_activeItemIndex, _activeSlideIndex, updatedSlide);
      widget.hub.projectSlide(updatedSlide);
    }
  }

  void _onHubUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _bibleService = widget.bibleService ?? widget.repository.bibleService;
    _playlist = widget.playlist ?? ServicePlaylist();
    widget.hub.addListener(_onHubUpdated);

    // Populate service plan with initial Sunday Service items if empty
    _initializeDefaultServicePlan();
  }

  @override
  void dispose() {
    widget.hub.removeListener(_onHubUpdated);
    _searchController.dispose();
    super.dispose();
  }

  void _initializeDefaultServicePlan() {
    if (_playlist.items.isNotEmpty) return;

    // 1. Welcome & Announcements
    _playlist.addItem(
      PlaylistItem(
        id: 'item_welcome',
        category: SlideCategory.custom,
        title: 'Welcome & Announcements',
        subtitle: '2 min',
        slides: const [
          ProjectionSlide(
            id: 'slide_welcome_1',
            category: SlideCategory.custom,
            header: 'Welcome to Worship',
            body: 'We are delighted to worship with you today.\nPlease take a moment to silence all mobile devices.',
            footer: 'Morning Worship • Welcome',
          ),
        ],
      ),
    );

    // 2. Great Are You Lord (4 sections)
    _playlist.addItem(
      PlaylistItem(
        id: 'item_great_are_you_lord',
        category: SlideCategory.song,
        title: 'Great Are You Lord',
        subtitle: '4 slides',
        slides: const [
          ProjectionSlide(
            id: 'gayl_v1',
            category: SlideCategory.song,
            header: 'Great Are You Lord — Verse 1',
            body: 'You give life, You are love\nYou bring light to the darkness',
            footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
            stanzaTag: 'VERSE 1',
          ),
          ProjectionSlide(
            id: 'gayl_c',
            category: SlideCategory.song,
            header: 'Great Are You Lord — Chorus',
            body: "It's Your breath in our lungs\nSo we pour out our praise",
            footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
            stanzaTag: 'CHORUS',
          ),
          ProjectionSlide(
            id: 'gayl_v2',
            category: SlideCategory.song,
            header: 'Great Are You Lord — Verse 2',
            body: 'You give hope, You restore\nEvery heart that is broken',
            footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
            stanzaTag: 'VERSE 2',
          ),
          ProjectionSlide(
            id: 'gayl_b',
            category: SlideCategory.song,
            header: 'Great Are You Lord — Bridge',
            body: 'And all the earth will shout Your praise\nOur hearts will cry, these bones will sing',
            footer: 'David Leonard, Jason Ingram, Leslie Jordan • Key: G',
            stanzaTag: 'BRIDGE',
          ),
        ],
      ),
    );

    // 3. Psalm 23:1-6
    _playlist.addItem(
      PlaylistItem(
        id: 'item_psalm_23',
        category: SlideCategory.bible,
        title: 'Psalm 23:1–6',
        subtitle: 'ESV • 3 slides',
        slides: const [
          ProjectionSlide(
            id: 'ps23_1',
            category: SlideCategory.bible,
            header: 'Psalm 23:1-2 (ESV)',
            body: 'The LORD is my shepherd; I shall not want.\nHe makes me lie down in green pastures.\nHe leads me beside still waters.',
            footer: 'English Standard Version • Public Domain',
            stanzaTag: 'PSALM 23:1-2',
          ),
          ProjectionSlide(
            id: 'ps23_2',
            category: SlideCategory.bible,
            header: 'Psalm 23:3-4 (ESV)',
            body: 'He restores my soul.\nHe leads me in paths of righteousness for his name\'s sake.\nEven though I walk through the valley of the shadow of death, I will fear no evil.',
            footer: 'English Standard Version • Public Domain',
            stanzaTag: 'PSALM 23:3-4',
          ),
          ProjectionSlide(
            id: 'ps23_3',
            category: SlideCategory.bible,
            header: 'Psalm 23:5-6 (ESV)',
            body: 'You prepare a table before me in the presence of my enemies;\nyou anoint my head with oil; my cup overflows.\nSurely goodness and mercy shall follow me all the days of my life.',
            footer: 'English Standard Version • Public Domain',
            stanzaTag: 'PSALM 23:5-6',
          ),
        ],
      ),
    );

    // 4. Goodness of God
    _playlist.addItem(
      PlaylistItem(
        id: 'item_goodness_of_god',
        category: SlideCategory.song,
        title: 'Goodness of God',
        subtitle: '5 slides',
        slides: const [
          ProjectionSlide(
            id: 'gog_v1',
            category: SlideCategory.song,
            header: 'Goodness of God — Verse 1',
            body: 'I love You, Lord\nFor Your mercy never fails me\nAll my days, I\'ve been held in Your hands',
            footer: 'Bethel Music • Key: Ab',
            stanzaTag: 'VERSE 1',
          ),
          ProjectionSlide(
            id: 'gog_c',
            category: SlideCategory.song,
            header: 'Goodness of God — Chorus',
            body: 'All my life You have been faithful\nAll my life You have been so, so good\nWith every breath that I am able\nI will sing of the goodness of God',
            footer: 'Bethel Music • Key: Ab',
            stanzaTag: 'CHORUS',
          ),
        ],
      ),
    );

    // 5. Sermon Message
    _playlist.addItem(
      PlaylistItem(
        id: 'item_sermon',
        category: SlideCategory.custom,
        title: 'Walking in His Presence',
        subtitle: 'Pastor James',
        slides: const [
          ProjectionSlide(
            id: 'sermon_1',
            category: SlideCategory.custom,
            header: 'Walking in His Presence',
            body: 'Key Principle 1: Abiding Daily in the Secret Place\n"He who dwells in the shelter of the Most High will abide in the shadow of the Almighty."',
            footer: 'Pastor James • Morning Sermon',
            stanzaTag: 'SERMON',
          ),
        ],
      ),
    );
  }

  PlaylistItem? get _currentPlaylistItem {
    if (_playlist.items.isEmpty) return null;
    final index = _activeItemIndex.clamp(0, _playlist.items.length - 1);
    return _playlist.items[index];
  }

  ProjectionSlide? get _currentSlide {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return null;
    final slideIdx = _activeSlideIndex.clamp(0, item.slides.length - 1);
    return item.slides[slideIdx];
  }

  void _selectPlaylistItem(int itemIndex) {
    if (itemIndex < 0 || itemIndex >= _playlist.items.length) return;
    _deselectText();
    setState(() {
      _activeItemIndex = itemIndex;
      _activeSlideIndex = 0;
    });
    final slide = _currentSlide;
    if (slide != null) {
      widget.hub.projectSlide(slide);
    }
  }

  void _selectSlide(int slideIndex) {
    final item = _currentPlaylistItem;
    if (item == null || slideIndex < 0 || slideIndex >= item.slides.length) return;
    _deselectText();
    setState(() {
      _activeSlideIndex = slideIndex;
    });
    widget.hub.projectSlide(item.slides[slideIndex]);
  }

  void _stepSlide(int delta) {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return;

    final targetIndex = _activeSlideIndex + delta;
    if (targetIndex >= 0 && targetIndex < item.slides.length) {
      _selectSlide(targetIndex);
    } else if (targetIndex >= item.slides.length && _activeItemIndex + 1 < _playlist.items.length) {
      // Advance to next service item
      _selectPlaylistItem(_activeItemIndex + 1);
    } else if (targetIndex < 0 && _activeItemIndex - 1 >= 0) {
      // Step to previous service item's last slide
      _deselectText();
      final prevItem = _playlist.items[_activeItemIndex - 1];
      setState(() {
        _activeItemIndex = _activeItemIndex - 1;
        _activeSlideIndex = prevItem.slides.isNotEmpty ? prevItem.slides.length - 1 : 0;
      });
      final slide = _currentSlide;
      if (slide != null) {
        widget.hub.projectSlide(slide);
      }
    }
  }

  void _addVerseToService(BibleVerseItem verse) {
    final item = PlaylistItem(
      id: 'pl_${verse.id}',
      category: SlideCategory.bible,
      title: verse.fullHeader,
      subtitle: verse.reference,
      slides: [
        ProjectionSlide(
          id: verse.id,
          category: SlideCategory.bible,
          header: verse.fullHeader,
          body: verse.text,
          footer: '${_bibleService.activeVersion?.name ?? 'Bible'} • Public Domain',
          verseNumber: verse.verse,
        ),
      ],
    );
    _playlist.addItem(item);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${verse.reference}" to Service Plan'),
        duration: const Duration(seconds: 2),
        backgroundColor: StudioColors.elevated,
      ),
    );
  }

  void _addSongToService(SongItem song) {
    final slides = song.verses.map((v) {
      return ProjectionSlide(
        id: '${song.id}_${v.id}',
        category: SlideCategory.song,
        header: '${song.title} — ${v.label}',
        body: v.rawLyrics,
        footer: '${song.author} • Key: ${song.musicalKey}',
        stanzaTag: v.tag,
      );
    }).toList();

    final item = PlaylistItem(
      id: 'pl_song_${song.id}',
      category: SlideCategory.song,
      title: song.title,
      subtitle: '${song.verses.length} slides',
      slides: slides,
    );
    _playlist.addItem(item);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${song.title}" to Service Plan'),
        duration: const Duration(seconds: 2),
        backgroundColor: StudioColors.elevated,
      ),
    );
  }

  Future<void> _showImportArchiveDialog() async {
    final pathController = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: StudioColors.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: StudioColors.borderLight),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: StudioColors.deepGreen,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.file_upload_outlined, color: StudioColors.lime, size: 20),
              ),
              const SizedBox(width: 12),
              const Text(
                'Import VideoPsalm .vpc Archive',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: StudioColors.textPrimary),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select a legacy .vpc songbook package or VideoPsalm uncompressed JSON file to import into the Zestage SQLite library:',
                style: TextStyle(fontSize: 12.5, color: StudioColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pathController,
                style: const TextStyle(fontSize: 13, color: StudioColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'C:\\Path\\To\\Songbook.vpc',
                  hintStyle: const TextStyle(color: StudioColors.textMuted, fontSize: 12),
                  filled: true,
                  fillColor: StudioColors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: StudioColors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: StudioColors.lime),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: StudioColors.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: StudioColors.lime,
                foregroundColor: StudioColors.textDark,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final path = pathController.text.trim();
                Navigator.of(ctx).pop();
                if (path.isEmpty) return;
                try {
                  final file = File(path);
                  if (!file.existsSync()) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('File not found: $path'), backgroundColor: StudioColors.emergencyRed),
                    );
                    return;
                  }
                  final result = await VpcImporter.importFile(
                    file: file,
                    database: widget.repository.database,
                    bibleService: _bibleService,
                  );
                  if (mounted) {
                    setState(() {});
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(result.success
                            ? 'Successfully imported ${result.itemCount} items (${result.title}) into Zestage!'
                            : 'Import failed: ${result.errorMessage}'),
                        backgroundColor: result.success ? StudioColors.deepGreen : StudioColors.emergencyRed,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Import failed: $e'), backgroundColor: StudioColors.emergencyRed),
                    );
                  }
                }
              },
              child: const Text('Import Now', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.hub.clearAnnotations,
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _stepSlide(1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _stepSlide(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _stepSlide(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _stepSlide(-1),
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.hub, _bibleService, _playlist]),
          builder: (context, _) {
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
              backgroundColor: StudioColors.background,
              body: Row(
                children: [
                  // ==========================================
                  // 1. LEFT NAVIGATION RAIL (68px wide)
                  // ==========================================
                  _buildNavigationRail(),

                  // ==========================================
                  // 2. MAIN WORKSPACE CONTAINER (Header + 3-Panes)
                  // ==========================================
                  Expanded(
                    child: Column(
                      children: [
                        // Top Header Bar
                        _buildTopHeader(),

                        // 3-Column Studio Rack
                        Expanded(
                          child: Row(
                            children: [
                              // Column 1: Content Library (280px)
                              SizedBox(
                                width: 280,
                                child: _buildContentLibraryColumn(verses, songs),
                              ),
                              const VerticalDivider(width: 1, thickness: 1, color: StudioColors.border),

                              // Column 2: Run of Show / Service Plan (330px)
                              SizedBox(
                                width: 330,
                                child: _buildRunOfShowColumn(),
                              ),
                              const VerticalDivider(width: 1, thickness: 1, color: StudioColors.border),

                              // Column 3: Sanctuary Display / Main Stage (Flex-1)
                              Expanded(
                                child: _buildSanctuaryDisplayColumn(),
                              ),
                            ],
                          ),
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

  // =========================================================================
  // LEFT NAVIGATION RAIL
  // =========================================================================
  Widget _buildNavigationRail() {
    return Container(
      width: 68,
      decoration: const BoxDecoration(
        color: StudioColors.rail,
        border: Border(right: BorderSide(color: StudioColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top Brand Sparkle Icon Button & Nav Items
          Column(
            children: [
              // Brand Icon
              Tooltip(
                message: '${AppBranding.displayName} Presentation Studio',
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: StudioColors.lime,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: StudioColors.lime.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.auto_awesome_rounded, color: StudioColors.limeDark, size: 22),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Nav item: Service
              _buildRailButton(
                index: 0,
                icon: Icons.grid_view_rounded,
                label: 'Service',
              ),
              const SizedBox(height: 14),

              // Nav item: Library
              _buildRailButton(
                index: 1,
                icon: Icons.library_books_rounded,
                label: 'Library',
              ),
              const SizedBox(height: 14),

              // Nav item: Media
              _buildRailButton(
                index: 2,
                icon: Icons.photo_library_rounded,
                label: 'Media',
              ),
              const SizedBox(height: 14),

              // Nav item: Team
              _buildRailButton(
                index: 3,
                icon: Icons.people_alt_rounded,
                label: 'Team',
              ),
            ],
          ),

          // Bottom Settings & Operator Avatar
          Column(
            children: [
              IconButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Settings • Audio, NDI Outputs, Displays & Hotkeys'),
                      backgroundColor: StudioColors.elevated,
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                icon: const Icon(Icons.settings_outlined, color: StudioColors.textSecondary, size: 20),
                tooltip: 'Settings',
              ),
              const SizedBox(height: 12),
              // User Avatar
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: StudioColors.card,
                  border: Border.all(color: StudioColors.borderLight),
                ),
                child: const Center(
                  child: Text(
                    'JD',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: StudioColors.lime,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRailButton({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final isActive = _activeRailIndex == index;
    return InkWell(
      onTap: () => setState(() => _activeRailIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive ? StudioColors.deepGreen : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive ? StudioColors.lime.withValues(alpha: 0.4) : Colors.transparent,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isActive ? StudioColors.lime : StudioColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive ? const Color(0xFF6EE7B7) : StudioColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // TOP NAVIGATION BAR
  // =========================================================================
  Widget _buildTopHeader() {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: StudioColors.panel,
        border: Border(bottom: BorderSide(color: StudioColors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Event Title with Live Indicator
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: StudioColors.lime,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: StudioColors.lime.withValues(alpha: 0.4),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SUNDAY SERVICE',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                  InkWell(
                    onTap: () {},
                    child: const Row(
                      children: [
                        Text(
                          'Morning Worship',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: StudioColors.textPrimary,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: StudioColors.textSecondary),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Center: App Menu Pill Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            decoration: BoxDecoration(
              color: StudioColors.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: StudioColors.borderLight),
            ),
            child: Row(
              children: [
                _buildMenuPill('File', onTap: _showImportArchiveDialog),
                _buildMenuPill('Edit'),
                _buildMenuPill('View'),
                _buildMenuPill('Present', isActive: true),
                _buildMenuPill('Tools'),
                _buildMenuPill('Help'),
              ],
            ),
          ),

          // Quick cue buttons & Right Action Bar
          Row(
            children: [
              // Import .vpc Quick Trigger
              OutlinedButton.icon(
                onPressed: _showImportArchiveDialog,
                icon: const Icon(Icons.file_upload_outlined, size: 14, color: StudioColors.textSecondary),
                label: const Text('Import .vpc', style: TextStyle(fontSize: 11, color: StudioColors.textSecondary)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: StudioColors.card,
                  side: const BorderSide(color: StudioColors.borderLight),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 8),

              // Prev / Next quick cue buttons
              OutlinedButton(
                onPressed: () => _stepSlide(-1),
                style: OutlinedButton.styleFrom(
                  backgroundColor: StudioColors.card,
                  side: const BorderSide(color: StudioColors.borderLight),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Prev [PgUp]', style: TextStyle(fontSize: 11, color: StudioColors.textSecondary)),
              ),
              const SizedBox(width: 4),
              OutlinedButton(
                onPressed: () => _stepSlide(1),
                style: OutlinedButton.styleFrom(
                  backgroundColor: StudioColors.card,
                  side: const BorderSide(color: StudioColors.borderLight),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Next [PgDn]', style: TextStyle(fontSize: 11, color: StudioColors.textSecondary)),
              ),
              const SizedBox(width: 12),

              // Share Button
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.share_rounded, size: 14, color: StudioColors.textSecondary),
                label: const Text('Share', style: TextStyle(fontSize: 11.5, color: StudioColors.textPrimary)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: StudioColors.card,
                  side: const BorderSide(color: StudioColors.borderLight),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 8),

              // GO LIVE / ON AIR Button
              ElevatedButton.icon(
                onPressed: () {
                  setState(() => _isBroadcasting = !_isBroadcasting);
                  widget.hub.toggleNdiOutput();
                },
                icon: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _isBroadcasting ? Colors.white : StudioColors.limeDark,
                    shape: BoxShape.circle,
                  ),
                ),
                label: Text(
                  _isBroadcasting ? 'ON AIR' : 'Go live',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _isBroadcasting ? Colors.white : StudioColors.limeDark,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isBroadcasting ? StudioColors.emergencyRed : StudioColors.lime,
                  elevation: 2,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMenuPill(String title, {bool isActive = false, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? Colors.white : StudioColors.textSecondary,
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // COLUMN 1: CONTENT LIBRARY (280px)
  // =========================================================================
  Widget _buildContentLibraryColumn(List<BibleVerseItem> verses, List<SongItem> songs) {
    return Container(
      color: StudioColors.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: CONTENT • Library + Add button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONTENT',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Library',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: _showImportArchiveDialog,
                  icon: const Icon(Icons.add, color: StudioColors.textPrimary, size: 18),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _buildLibraryTab(0, 'Songs (${songs.length})'),
                const SizedBox(width: 14),
                _buildLibraryTab(1, 'Scripture (${verses.length})'),
                const SizedBox(width: 14),
                _buildLibraryTab(2, 'Media'),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: StudioColors.border),

          // Search Bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: StudioColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: StudioColors.borderLight),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  const Icon(Icons.search, size: 16, color: StudioColors.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: const TextStyle(fontSize: 12, color: StudioColors.textPrimary),
                      decoration: const InputDecoration(
                        hintText: 'Search songs or scripture...',
                        hintStyle: TextStyle(fontSize: 12, color: StudioColors.textMuted),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: StudioColors.elevated,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: StudioColors.borderLight),
                    ),
                    child: const Text(
                      '⌘K',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Content List based on selected tab
          Expanded(
            child: _buildLibraryTabContent(verses, songs),
          ),

          // Col 1 Footer: 842 items • Synced just now
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFF0E141C),
              border: Border(top: BorderSide(color: StudioColors.border)),
            ),
            child: const Row(
              children: [
                Icon(Icons.cloud_done_outlined, size: 14, color: StudioColors.textMuted),
                SizedBox(width: 8),
                Text(
                  '842 items • Synced just now',
                  style: TextStyle(fontSize: 11, color: StudioColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryTab(int tabIndex, String label) {
    final isSelected = _selectedLibraryTab == tabIndex;
    return InkWell(
      onTap: () => setState(() => _selectedLibraryTab = tabIndex),
      child: Container(
        padding: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? StudioColors.lime : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? StudioColors.lime : StudioColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryTabContent(List<BibleVerseItem> verses, List<SongItem> songs) {
    if (_selectedLibraryTab == 0) {
      // SONGS TAB
      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: songs.length,
        separatorBuilder: (context, index) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final song = songs[index];
          final isSelectedSong = _selectedSong?.id == song.id;
          return InkWell(
            onTap: () {
              setState(() => _selectedSong = song);
              _addSongToService(song);
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isSelectedSong ? StudioColors.deepGreen : StudioColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelectedSong ? StudioColors.lime : StudioColors.borderLight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: StudioColors.deepGreen,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Center(
                      child: Text(
                        '${song.number ?? (index + 1)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: StudioColors.lime,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.title,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: StudioColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${song.author} • ${song.verses.length} stanzas',
                          style: const TextStyle(fontSize: 10.5, color: StudioColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _addSongToService(song),
                    icon: const Icon(Icons.add_circle_outline, size: 18, color: StudioColors.lime),
                    tooltip: 'Add to Service Plan',
                  ),
                ],
              ),
            ),
          );
        },
      );
    } else if (_selectedLibraryTab == 1) {
      // SCRIPTURE TAB
      if (verses.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: StudioColors.deepGreen,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: StudioColors.lime.withValues(alpha: 0.2)),
                ),
                child: const Icon(Icons.menu_book_rounded, color: StudioColors.lime, size: 24),
              ),
              const SizedBox(height: 12),
              const Text(
                'Scripture library',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: StudioColors.textPrimary),
              ),
              const SizedBox(height: 4),
              const Text(
                'Search or browse scriptures to add to your service.',
                style: TextStyle(fontSize: 11, color: StudioColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() => _searchController.text = 'Psalm 23');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: StudioColors.deepGreen,
                  foregroundColor: StudioColors.lime,
                  side: BorderSide(color: StudioColors.lime.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Browse Scripture', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        );
      }

      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: verses.length,
        separatorBuilder: (context, index) => const SizedBox(height: 6),
        itemBuilder: (context, index) {
          final verse = verses[index];
          return InkWell(
            onTap: () => _addVerseToService(verse),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: StudioColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: StudioColors.borderLight),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          verse.fullHeader,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: StudioColors.lime,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          verse.text,
                          style: const TextStyle(fontSize: 11, color: StudioColors.textSecondary, height: 1.3),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _addVerseToService(verse),
                    icon: const Icon(Icons.add_circle_outline, size: 18, color: StudioColors.lime),
                    tooltip: 'Add to Service Plan',
                  ),
                ],
              ),
            ),
          );
        },
      );
    } else {
      // MEDIA TAB
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Text(
            'Stage Background Presets',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: StudioColors.textSecondary),
          ),
          const SizedBox(height: 8),
          _buildMediaPresetCard('Deep Sanctuary Emerald', 'Radial deep green stage gradient', const Color(0xFF0D3B24)),
          const SizedBox(height: 8),
          _buildMediaPresetCard('Obsidian Midnight', 'Pure dark high-contrast sanctuary view', const Color(0xFF0A0F17)),
          const SizedBox(height: 8),
          _buildMediaPresetCard('Sacred Amber', 'Warm twilight liturgical glow', const Color(0xFF281C08)),
        ],
      );
    }
  }

  Widget _buildMediaPresetCard(String name, String desc, Color color) {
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
              border: Border.all(color: Colors.white24),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                Text(desc, style: const TextStyle(fontSize: 10.5, color: StudioColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // COLUMN 2: RUN OF SHOW / SERVICE PLAN (330px)
  // =========================================================================
  Widget _buildRunOfShowColumn() {
    return Container(
      color: StudioColors.subPanel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: RUN OF SHOW • Service plan
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RUN OF SHOW',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Service plan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.more_horiz, color: StudioColors.textSecondary, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: StudioColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: StudioColors.borderLight),
                    ),
                  ),
                  tooltip: 'Options',
                ),
              ],
            ),
          ),

          // Telemetry badge pill: 46 min • 5 items • Ready
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF151E2A),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: StudioColors.borderLight),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 14, color: StudioColors.textSecondary),
                      const SizedBox(width: 6),
                      const Text(
                        '46 min',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: StudioColors.textPrimary),
                      ),
                      const SizedBox(width: 8),
                      const Text('•', style: TextStyle(color: StudioColors.textMuted)),
                      const SizedBox(width: 8),
                      Text(
                        '${_playlist.items.length} items',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: StudioColors.textPrimary),
                      ),
                    ],
                  ),
                  const Row(
                    children: [
                      Icon(Icons.circle, size: 6, color: StudioColors.lime),
                      SizedBox(width: 5),
                      Text(
                        'Ready',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: StudioColors.lime),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Draggable / Selectable Service Items List
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: _playlist.items.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _playlist.items[index];
                final isActive = _activeItemIndex == index;

                return InkWell(
                  onTap: () => _selectPlaylistItem(index),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isActive ? StudioColors.deepGreen : const Color(0xFF141D28),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isActive ? StudioColors.lime : StudioColors.borderLight,
                        width: isActive ? 2 : 1,
                      ),
                      boxShadow: isActive
                          ? [
                              BoxShadow(
                                color: StudioColors.lime.withValues(alpha: 0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      children: [
                        // Drag handle grip dots
                        const Icon(Icons.drag_indicator, size: 16, color: StudioColors.textMuted),
                        const SizedBox(width: 6),

                        // Category Icon box
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: isActive ? const Color(0xFF183925) : const Color(0xFF1C2837),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isActive ? StudioColors.lime.withValues(alpha: 0.3) : Colors.transparent,
                            ),
                          ),
                          child: Icon(
                            _getItemIcon(item.category),
                            size: 16,
                            color: isActive ? StudioColors.lime : StudioColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Title & Metadata
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _getItemCategoryLabel(item.category),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: isActive ? StudioColors.lime : StudioColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.title,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isActive ? Colors.white : const Color(0xFFE2E8F0),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                item.subtitle.isNotEmpty ? item.subtitle : '${item.slides.length} slides',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isActive ? const Color(0xFF6EE7B7) : StudioColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Equalizer bars for active song
                        if (isActive && item.category == SlideCategory.song)
                          const Row(
                            children: [
                              _AudioEqualizerBar(height: 10),
                              SizedBox(width: 2),
                              _AudioEqualizerBar(height: 16),
                              SizedBox(width: 2),
                              _AudioEqualizerBar(height: 8),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Add Service Item Dotted Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: InkWell(
              onTap: () {
                setState(() => _selectedLibraryTab = 0);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0x33121A24),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF2B3A4E),
                    style: BorderStyle.solid,
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, size: 14, color: StudioColors.textSecondary),
                    SizedBox(width: 6),
                    Text(
                      'Add service item',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: StudioColors.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Notification Banner: Everything is ready
          Padding(
            padding: const EdgeInsets.all(12),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: StudioColors.bannerGreen,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: StudioColors.bannerGreenBorder),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: StudioColors.lime),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Everything is ready.',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF6EE7B7)),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'All media is synced for presenting.',
                          style: TextStyle(fontSize: 10.5, color: Color(0xFF34D399)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _getItemIcon(SlideCategory cat) {
    switch (cat) {
      case SlideCategory.song:
        return Icons.music_note_rounded;
      case SlideCategory.bible:
        return Icons.menu_book_rounded;
      case SlideCategory.announcement:
        return Icons.campaign_rounded;
      case SlideCategory.custom:
        return Icons.dashboard_customize_rounded;
    }
  }

  String _getItemCategoryLabel(SlideCategory cat) {
    switch (cat) {
      case SlideCategory.song:
        return 'SONG';
      case SlideCategory.bible:
        return 'SCRIPTURE';
      case SlideCategory.announcement:
        return 'ANNOUNCEMENT';
      case SlideCategory.custom:
        return 'SERVICE ITEM';
    }
  }

  // =========================================================================
  // COLUMN 3: SANCTUARY DISPLAY / OUTPUT 1 (Flex-1 Main Stage)
  // =========================================================================
  Widget _buildSanctuaryDisplayColumn() {
    final currentItem = _currentPlaylistItem;
    final currentSlide = _currentSlide;
    final totalSlides = currentItem?.slides.length ?? 0;

    return Container(
      color: StudioColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sanctuary Display Top Header: OUTPUT 1 • Sanctuary display
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: const BoxDecoration(
              color: StudioColors.panel,
              border: Border(bottom: BorderSide(color: StudioColors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OUTPUT 1',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Sanctuary display',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                ),

                // Stage / Slides Segmented Toggle & Output Settings
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: StudioColors.card,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: StudioColors.borderLight),
                      ),
                      child: Row(
                        children: [
                          _buildViewToggle(0, 'Stage', Icons.tv_rounded),
                          _buildViewToggle(1, 'Slides', Icons.grid_view_rounded),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () {},
                      icon: const Icon(Icons.settings_outlined, size: 18, color: StudioColors.textSecondary),
                      style: IconButton.styleFrom(
                        backgroundColor: StudioColors.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: StudioColors.borderLight),
                        ),
                      ),
                      tooltip: 'Output Settings',
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Scrollable Workspace for Styler, Slide Rows & Live Preview
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Item Subheader
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.music_note_rounded, size: 16, color: StudioColors.lime),
                        const SizedBox(width: 6),
                        Text(
                          _getItemCategoryLabel(currentItem?.category ?? SlideCategory.song),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: StudioColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          currentItem?.title ?? 'No Active Item',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: StudioColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '$totalSlides sections',
                      style: const TextStyle(fontSize: 11, color: StudioColors.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Slide Styler / Formatting Toolbar
                _buildSlideFormattingToolbar(),
                const SizedBox(height: 14),

                // Slide Sequence Rows (01, 02, 03, 04...)
                if (currentItem != null && currentItem.slides.isNotEmpty)
                  Column(
                    children: List.generate(currentItem.slides.length, (idx) {
                      final slide = currentItem.slides[idx];
                      final isSelectedSlide = _activeSlideIndex == idx;
                      final isSlideWithSelection = _selectionSlideId == slide.id;
                      final cleanVerseText = ChordParser.stripChords(slide.body);
                      final verseSegments = sliceTextWithAnnotations(cleanVerseText, slide.annotations);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelectedSlide ? StudioColors.bannerGreen : StudioColors.panel,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSlideWithSelection
                                  ? StudioColors.lime
                                  : (isSelectedSlide
                                      ? StudioColors.lime.withValues(alpha: 0.8)
                                      : StudioColors.borderLight),
                              width: (isSelectedSlide || isSlideWithSelection) ? 1.5 : 1,
                            ),
                            boxShadow: isSelectedSlide
                                ? [
                                    BoxShadow(
                                      color: StudioColors.lime.withValues(alpha: 0.1),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top Bar: Verse number + Stanza tag + Cue / Preview status button
                              InkWell(
                                onTap: () => _selectSlide(idx),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            (idx + 1).toString().padLeft(2, '0'),
                                            style: TextStyle(
                                              fontFamily: 'JetBrains Mono',
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: isSelectedSlide ? StudioColors.lime : StudioColors.textMuted,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            slide.stanzaTag ?? 'SLIDE ${idx + 1}',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                              color: isSelectedSlide ? const Color(0xFF6EE7B7) : StudioColors.textSecondary,
                                            ),
                                          ),
                                          if (isSlideWithSelection && _hasActiveSelection) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: StudioColors.deepGreen,
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: StudioColors.lime.withValues(alpha: 0.6)),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.format_paint, size: 10, color: StudioColors.lime),
                                                  SizedBox(width: 3),
                                                  Text(
                                                    'Selecting',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.bold,
                                                      color: StudioColors.lime,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (isSelectedSlide)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: StudioColors.deepGreenBorder,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: StudioColors.lime.withValues(alpha: 0.4)),
                                          ),
                                          child: const Row(
                                            children: [
                                              Text(
                                                'In preview',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: StudioColors.lime,
                                                ),
                                              ),
                                              SizedBox(width: 4),
                                              Icon(Icons.play_arrow, size: 12, color: StudioColors.lime),
                                            ],
                                          ),
                                        )
                                      else
                                        InkWell(
                                          onTap: () => _selectSlide(idx),
                                          borderRadius: BorderRadius.circular(4),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: StudioColors.card,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: StudioColors.borderLight),
                                            ),
                                            child: const Row(
                                              children: [
                                                Text(
                                                  'Cue',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    color: StudioColors.textSecondary,
                                                  ),
                                                ),
                                                SizedBox(width: 3),
                                                Icon(Icons.arrow_forward, size: 10, color: StudioColors.textSecondary),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              // Selectable Verse Body Text
                              SelectableText.rich(
                                TextSpan(
                                  children: verseSegments.map((seg) {
                                    return TextSpan(
                                      text: seg.text,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: seg.isBold
                                            ? FontWeight.bold
                                            : (isSelectedSlide ? FontWeight.w600 : FontWeight.w400),
                                        fontStyle: seg.isItalic ? FontStyle.italic : FontStyle.normal,
                                        decoration: TextDecoration.combine([
                                          if (seg.isUnderlined) TextDecoration.underline,
                                          if (seg.isStrikethrough) TextDecoration.lineThrough,
                                        ]),
                                        color: seg.foregroundColor ??
                                            (isSelectedSlide ? Colors.white : const Color(0xFFCBD5E1)),
                                        backgroundColor: seg.isHighlighted
                                            ? (seg.highlightColor ??
                                                const Color(StudioColors.highlightGoldArgb).withValues(alpha: 0.35))
                                            : null,
                                      ),
                                    );
                                  }).toList(),
                                ),
                                cursorColor: StudioColors.lime,
                                showCursor: false,
                                style: const TextStyle(height: 1.4),
                                onSelectionChanged: (selection, cause) {
                                  setState(() {
                                    if (selection.isValid &&
                                        !selection.isCollapsed &&
                                        selection.start != selection.end) {
                                      _currentSelection = selection;
                                      _selectionSlideId = slide.id;
                                      _selectionSlideIndex = idx;
                                      _activeSlideIndex = idx;
                                      widget.hub.projectSlide(slide);
                                    } else if (_selectionSlideId == slide.id) {
                                      _currentSelection = const TextSelection.collapsed(offset: -1);
                                      _selectionSlideId = null;
                                      _selectionSlideIndex = null;
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                const SizedBox(height: 16),

                // 16:9 LIVE STAGE PREVIEW CANVAS
                _buildStagePreviewCanvas(currentSlide, totalSlides),
                const SizedBox(height: 12),

                // Playback Bar Controls & Resolution Status
                _buildPlaybackControlBar(totalSlides),
                const SizedBox(height: 14),

                // UP NEXT Cue Drawer
                _buildUpNextDrawer(currentItem),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewToggle(int mode, String label, IconData icon) {
    final isSelected = _viewMode == mode;
    return InkWell(
      onTap: () => setState(() => _viewMode = mode),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : StudioColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : StudioColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // SLIDE FORMATTING TOOLBAR
  // =========================================================================
  Widget _buildSlideFormattingToolbar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_hasActiveSelection)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: StudioColors.bannerGreen,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: StudioColors.lime.withValues(alpha: 0.6)),
              boxShadow: [
                BoxShadow(
                  color: StudioColors.lime.withValues(alpha: 0.1),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.format_paint_rounded, size: 13, color: StudioColors.lime),
                const SizedBox(width: 6),
                const Text(
                  'SELECTION: ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: StudioColors.lime,
                  ),
                ),
                Expanded(
                  child: Text(
                    '"$_selectedTextSnippet"',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _clearSelectionFormatting,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: StudioColors.emergencyRed.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.remove_circle_outline, size: 11, color: StudioColors.emergencyRed),
                        SizedBox(width: 3),
                        Text(
                          'Clear Format',
                          style: TextStyle(
                            fontSize: 10,
                            color: StudioColors.emergencyRed,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: _deselectText,
                  borderRadius: BorderRadius.circular(10),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 14, color: StudioColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF121923),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hasActiveSelection
                  ? StudioColors.lime.withValues(alpha: 0.6)
                  : StudioColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              // Font Family Dropdown
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _fontFamily,
                  dropdownColor: StudioColors.card,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600),
                  icon: const Icon(Icons.keyboard_arrow_down, size: 14, color: StudioColors.textSecondary),
                  items: const [
                    DropdownMenuItem(value: 'Cormorant Garamond', child: Text('Cormorant Garamond (Serif)')),
                    DropdownMenuItem(value: 'Inter', child: Text('Inter (Sans)')),
                    DropdownMenuItem(value: 'Space Grotesk', child: Text('Space Grotesk')),
                    DropdownMenuItem(value: 'JetBrains Mono', child: Text('JetBrains Mono')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _fontFamily = val);
                  },
                ),
              ),
              const SizedBox(width: 8),

              // Font Size Dropdown
              DropdownButtonHideUnderline(
                child: DropdownButton<double>(
                  value: _fontSize,
                  dropdownColor: StudioColors.card,
                  style: const TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 11.5,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  icon: const Icon(Icons.keyboard_arrow_down, size: 14, color: StudioColors.textSecondary),
                  items: const [
                    DropdownMenuItem(value: 20.0, child: Text('20px')),
                    DropdownMenuItem(value: 24.0, child: Text('24px')),
                    DropdownMenuItem(value: 28.0, child: Text('28px')),
                    DropdownMenuItem(value: 32.0, child: Text('32px')),
                    DropdownMenuItem(value: 36.0, child: Text('36px')),
                    DropdownMenuItem(value: 44.0, child: Text('44px')),
                    DropdownMenuItem(value: 48.0, child: Text('48px')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _fontSize = val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              const VerticalDivider(width: 1, thickness: 1, color: StudioColors.borderLight),
              const SizedBox(width: 8),

              // Style Buttons: Bold, Italic, Strikethrough, Underline
              _buildStyleButton(
                'B',
                isBold: true,
                isActive: _hasActiveSelection ? _selectionHasType(EmphasisType.bold) : _isBold,
                tooltip: _hasActiveSelection ? 'Bold (Selection)' : 'Bold (Entire Slide)',
                onTap: () {
                  if (_hasActiveSelection) {
                    _applySelectionEmphasis(EmphasisType.bold);
                  } else {
                    setState(() => _isBold = !_isBold);
                  }
                },
              ),
              const SizedBox(width: 3),
              _buildStyleButton(
                'I',
                isItalic: true,
                isActive: _hasActiveSelection ? _selectionHasType(EmphasisType.italic) : _isItalic,
                tooltip: _hasActiveSelection ? 'Italic (Selection)' : 'Italic (Entire Slide)',
                onTap: () {
                  if (_hasActiveSelection) {
                    _applySelectionEmphasis(EmphasisType.italic);
                  } else {
                    setState(() => _isItalic = !_isItalic);
                  }
                },
              ),
              const SizedBox(width: 3),
              _buildStyleButton(
                'S',
                isStrikethrough: true,
                isActive: _hasActiveSelection ? _selectionHasType(EmphasisType.strikethrough) : _isStrikethrough,
                tooltip: _hasActiveSelection ? 'Strikethrough (Selection)' : 'Strikethrough (Entire Slide)',
                onTap: () {
                  if (_hasActiveSelection) {
                    _applySelectionEmphasis(EmphasisType.strikethrough);
                  } else {
                    setState(() => _isStrikethrough = !_isStrikethrough);
                  }
                },
              ),
              const SizedBox(width: 3),
              _buildStyleButton(
                'U',
                isUnderlined: true,
                isActive: _selectionHasType(EmphasisType.underline),
                tooltip: 'Underline (Selection)',
                onTap: () {
                  if (_hasActiveSelection) {
                    _applySelectionEmphasis(EmphasisType.underline);
                  }
                },
              ),
              const SizedBox(width: 6),

              // Marker Highlight Picker
              _buildMarkerHighlightPicker(),
              const SizedBox(width: 3),

              // Text Color Picker
              _buildTextColorPicker(),
              const SizedBox(width: 8),
              const VerticalDivider(width: 1, thickness: 1, color: StudioColors.borderLight),
              const SizedBox(width: 8),

              // Alignment Buttons
              _buildAlignmentButton(TextAlign.left, Icons.format_align_left_rounded),
              const SizedBox(width: 3),
              _buildAlignmentButton(TextAlign.center, Icons.format_align_center_rounded),
              const SizedBox(width: 3),
              _buildAlignmentButton(TextAlign.right, Icons.format_align_right_rounded),
              const Spacer(),

              // Reset Button
              TextButton.icon(
                onPressed: _hasActiveSelection ? _clearSelectionFormatting : _resetSlideFormatting,
                icon: Icon(
                  _hasActiveSelection ? Icons.format_clear_rounded : Icons.refresh_rounded,
                  size: 13,
                  color: _hasActiveSelection ? StudioColors.emergencyRed : StudioColors.textSecondary,
                ),
                label: Text(
                  _hasActiveSelection ? 'Clear Sel' : 'Reset',
                  style: TextStyle(
                    fontSize: 11,
                    color: _hasActiveSelection ? StudioColors.emergencyRed : StudioColors.textSecondary,
                  ),
                ),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMarkerHighlightPicker() {
    final isHighlighted = _hasActiveSelection && _selectionHasType(EmphasisType.markerHighlight);
    return PopupMenuButton<int>(
      tooltip: _hasActiveSelection ? 'Highlight Marker (Selection)' : 'Highlight Marker',
      padding: EdgeInsets.zero,
      color: StudioColors.card,
      elevation: 8,
      offset: const Offset(0, 32),
      onSelected: (colorArgb) {
        if (_hasActiveSelection) {
          _applySelectionEmphasis(
            EmphasisType.markerHighlight,
            color: Color(colorArgb),
          );
        }
      },
      itemBuilder: (ctx) => const [
        PopupMenuItem(
          value: StudioColors.highlightGoldArgb,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFF59E0B), size: 12),
              SizedBox(width: 8),
              Text('Gold Marker', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: StudioColors.highlightLimeArgb,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: StudioColors.lime, size: 12),
              SizedBox(width: 8),
              Text('Lime Marker', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: StudioColors.highlightBlueArgb,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFF0284C7), size: 12),
              SizedBox(width: 8),
              Text('Blue Marker', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: StudioColors.highlightEmeraldArgb,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFF059669), size: 12),
              SizedBox(width: 8),
              Text('Emerald Marker', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
      child: InkWell(
        onTap: () {
          if (_hasActiveSelection) {
            _applySelectionEmphasis(EmphasisType.markerHighlight);
          }
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: isHighlighted ? StudioColors.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: isHighlighted
                ? Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.6), width: 1)
                : null,
          ),
          child: Center(
            child: Icon(
              Icons.border_color_rounded,
              size: 13,
              color: isHighlighted ? const Color(0xFFF59E0B) : StudioColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextColorPicker() {
    final isCustomColor = _hasActiveSelection
        ? _selectionHasType(EmphasisType.textColor)
        : _customTextColor != null;
    final activeColor = _hasActiveSelection
        ? (_selectionTextColor ?? StudioColors.lime)
        : (_customTextColor ?? StudioColors.lime);

    return PopupMenuButton<Color?>(
      tooltip: _hasActiveSelection ? 'Text Color (Selection)' : 'Text Color (Slide)',
      padding: EdgeInsets.zero,
      color: StudioColors.card,
      elevation: 8,
      offset: const Offset(0, 32),
      onSelected: (color) {
        if (_hasActiveSelection) {
          if (color == null) {
            if (_selectionHasType(EmphasisType.textColor)) {
              _applySelectionEmphasis(EmphasisType.textColor);
            }
          } else {
            _applySelectionEmphasis(EmphasisType.textColor, color: color);
          }
        } else {
          setState(() => _customTextColor = color);
        }
      },
      itemBuilder: (ctx) => const [
        PopupMenuItem(
          value: StudioColors.lime,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: StudioColors.lime, size: 12),
              SizedBox(width: 8),
              Text('Electric Lime', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: Color(0xFFFDE047),
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFFDE047), size: 12),
              SizedBox(width: 8),
              Text('Warm Gold', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: Color(0xFF38BDF8),
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFF38BDF8), size: 12),
              SizedBox(width: 8),
              Text('Sky Cyan', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: Color(0xFFFB7185),
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Color(0xFFFB7185), size: 12),
              SizedBox(width: 8),
              Text('Coral Rose', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        PopupMenuItem(
          value: Colors.white,
          height: 32,
          child: Row(
            children: [
              Icon(Icons.circle, color: Colors.white, size: 12),
              SizedBox(width: 8),
              Text('Pure White', style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ],
      child: InkWell(
        onTap: () {
          if (_hasActiveSelection) {
            _applySelectionEmphasis(EmphasisType.textColor, color: StudioColors.lime);
          } else {
            setState(() {
              _customTextColor = _customTextColor == null ? StudioColors.lime : null;
            });
          }
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: isCustomColor ? StudioColors.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: isCustomColor
                ? Border.all(color: activeColor.withValues(alpha: 0.6), width: 1)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('A', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
              Container(
                width: 12,
                height: 2,
                decoration: BoxDecoration(
                  color: isCustomColor ? activeColor : StudioColors.lime,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStyleButton(
    String label, {
    bool isBold = false,
    bool isItalic = false,
    bool isStrikethrough = false,
    bool isUnderlined = false,
    bool isActive = false,
    String? tooltip,
    required VoidCallback onTap,
  }) {
    final btn = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: isActive ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: isActive
              ? Border.all(color: StudioColors.lime.withValues(alpha: 0.6), width: 1)
              : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
              decoration: TextDecoration.combine([
                if (isUnderlined) TextDecoration.underline,
                if (isStrikethrough) TextDecoration.lineThrough,
              ]),
              color: isActive ? StudioColors.lime : StudioColors.textSecondary,
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: btn);
    }
    return btn;
  }

  Widget _buildAlignmentButton(TextAlign align, IconData icon) {
    final isActive = _textAlign == align;
    return InkWell(
      onTap: () => setState(() => _textAlign = align),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: isActive ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: Icon(
            icon,
            size: 14,
            color: isActive ? StudioColors.lime : StudioColors.textSecondary,
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // 16:9 LIVE STAGE PREVIEW CANVAS
  // =========================================================================
  Widget _buildStagePreviewCanvas(ProjectionSlide? slide, int totalSlides) {
    final isBlanked = widget.hub.displayState == ScreenDisplayState.blackScreen;
    final cleanText = slide != null
        ? ChordParser.stripChords(slide.body)
        : 'No Slide Selected';
    final annotations = slide?.annotations ?? const <VerseAnnotation>[];
    final segments = sliceTextWithAnnotations(cleanText, annotations);

    final List<TextSpan> textSpans = segments.map((seg) {
      final isBold = seg.isBold || _isBold;
      final isItalic = seg.isItalic || _isItalic;
      final isStrikethrough = seg.isStrikethrough || _isStrikethrough;
      final isUnderlined = seg.isUnderlined;
      final isDimmed = seg.isDimmedBySpotlight;
      final baseColor = seg.foregroundColor ?? _customTextColor ?? Colors.white;
      final effectiveColor = isDimmed ? baseColor.withValues(alpha: 0.35) : baseColor;

      return TextSpan(
        text: seg.text,
        style: TextStyle(
          fontFamily: _fontFamily,
          fontSize: _fontSize,
          fontWeight: isBold ? FontWeight.bold : FontWeight.w400,
          fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
          decoration: TextDecoration.combine([
            if (isUnderlined) TextDecoration.underline,
            if (isStrikethrough) TextDecoration.lineThrough,
          ]),
          color: effectiveColor,
          backgroundColor: seg.isHighlighted
              ? (seg.highlightColor ?? const Color(StudioColors.highlightGoldArgb)).withValues(alpha: 0.4)
              : null,
          height: 1.25,
          shadows: const [
            Shadow(color: Colors.black87, blurRadius: 10, offset: Offset(0, 2)),
          ],
        ),
      );
    }).toList();

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const RadialGradient(
            center: Alignment(0.0, -0.2),
            radius: 0.8,
            colors: [
              StudioColors.stageGradientCenter,
              StudioColors.stageGradientMid,
              StudioColors.stageGradientOuter,
            ],
          ),
          border: Border.all(
            color: const Color(0xFF163624),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Slide Content
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top Row: PREVIEW Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xD90D2216),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: StudioColors.lime.withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.circle, size: 6, color: StudioColors.lime),
                            SizedBox(width: 5),
                            Text(
                              'PREVIEW',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.6,
                                color: StudioColors.lime,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (slide != null && slide.annotations.isNotEmpty)
                        InkWell(
                          onTap: () {
                            final updated = slide.copyWith(annotations: const []);
                            _playlist.updateSlide(_activeItemIndex, _activeSlideIndex, updated);
                            widget.hub.projectSlide(updated);
                            _deselectText();
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: StudioColors.emergencyRed.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: StudioColors.emergencyRed.withValues(alpha: 0.5)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.layers_clear_rounded, size: 11, color: StudioColors.emergencyRed),
                                SizedBox(width: 4),
                                Text(
                                  'Clear Annotations',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: StudioColors.emergencyRed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),

                  // Center Worship Lyrics (Non-selectable Presentation Canvas)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text.rich(
                        TextSpan(children: textSpans),
                        textAlign: _textAlign,
                      ),
                      const SizedBox(height: 12),
                      // Song Caption with Lime Accent Underline
                      Column(
                        children: [
                          Text(
                            (slide?.header ?? 'ZESTAGE WORSHIP').toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 2.5,
                              color: const Color(0xFF6EE7B7).withValues(alpha: 0.8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 24,
                            height: 2,
                            decoration: BoxDecoration(
                              color: StudioColors.lime,
                              borderRadius: BorderRadius.circular(2),
                              boxShadow: [
                                BoxShadow(
                                  color: StudioColors.lime.withValues(alpha: 0.6),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  // Bottom Right: Slide Index (e.g. 1 / 4)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Text(
                      '${_activeSlideIndex + 1} / $totalSlides',
                      style: const TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 11,
                        color: Color(0xB36EE7B7),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Blackout Curtain
            if (isBlanked)
              AnimatedOpacity(
                opacity: isBlanked ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  color: Colors.black,
                  child: const Center(
                    child: Text(
                      'SCREEN BLANKED',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 12,
                        letterSpacing: 2,
                        color: StudioColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // PLAYBACK BAR CONTROLS
  // =========================================================================
  Widget _buildPlaybackControlBar(int totalSlides) {
    final isBlanked = widget.hub.displayState == ScreenDisplayState.blackScreen;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Left: Present & Blank Buttons
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: () {
                final slide = _currentSlide;
                if (slide != null) {
                  widget.hub.projectSlide(slide);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Slide taken LIVE on output'),
                      duration: Duration(milliseconds: 1500),
                      backgroundColor: StudioColors.deepGreen,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 16, color: StudioColors.lime),
              label: const Text('Present', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: StudioColors.lime)),
              style: ElevatedButton.styleFrom(
                backgroundColor: StudioColors.deepGreen,
                side: BorderSide(color: StudioColors.lime.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                widget.hub.setDisplayState(
                  isBlanked ? ScreenDisplayState.displayed : ScreenDisplayState.blackScreen,
                );
              },
              style: OutlinedButton.styleFrom(
                backgroundColor: isBlanked ? StudioColors.emergencyRed.withValues(alpha: 0.2) : StudioColors.card,
                side: BorderSide(color: isBlanked ? StudioColors.emergencyRed : StudioColors.borderLight),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isBlanked ? StudioColors.emergencyRed : StudioColors.textSecondary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Blank',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isBlanked ? StudioColors.emergencyRed : StudioColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Center: Stepper Controls
        Row(
          children: [
            IconButton(
              onPressed: () => _stepSlide(-1),
              icon: const Icon(Icons.chevron_left_rounded, size: 20, color: Colors.white),
              style: IconButton.styleFrom(
                backgroundColor: StudioColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: const BorderSide(color: StudioColors.borderLight),
                ),
                padding: const EdgeInsets.all(4),
              ),
              tooltip: 'Previous Slide (←)',
            ),
            const SizedBox(width: 10),
            Text(
              'Slide ${_activeSlideIndex + 1} of $totalSlides',
              style: const TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: StudioColors.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              onPressed: () => _stepSlide(1),
              icon: const Icon(Icons.chevron_right_rounded, size: 20, color: Colors.white),
              style: IconButton.styleFrom(
                backgroundColor: StudioColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                  side: const BorderSide(color: StudioColors.borderLight),
                ),
                padding: const EdgeInsets.all(4),
              ),
              tooltip: 'Next Slide (→)',
            ),
          ],
        ),

        // Right: 1920 x 1080 Resolution Indicator
        const Row(
          children: [
            Icon(Icons.circle, size: 6, color: StudioColors.lime),
            SizedBox(width: 6),
            Text(
              '1920 × 1080',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
                color: StudioColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // =========================================================================
  // UP NEXT CUE DRAWER
  // =========================================================================
  Widget _buildUpNextDrawer(PlaylistItem? currentItem) {
    final nextSlideIndex = _activeSlideIndex + 1;
    String upNextThumbText = 'End of section';
    String upNextTitle = currentItem?.title ?? 'End of Service';
    String upNextSubtitle = 'Ready for benediction';

    if (currentItem != null && nextSlideIndex < currentItem.slides.length) {
      final nextSlide = currentItem.slides[nextSlideIndex];
      upNextThumbText = nextSlide.body.split('\n').take(2).join('\n');
      upNextTitle = currentItem.title;
      upNextSubtitle = 'Slide ${nextSlideIndex + 1} of ${currentItem.slides.length}';
    } else if (_activeItemIndex + 1 < _playlist.items.length) {
      final nextItem = _playlist.items[_activeItemIndex + 1];
      upNextThumbText = nextItem.slides.isNotEmpty ? nextItem.slides.first.body.split('\n').take(2).join('\n') : '';
      upNextTitle = nextItem.title;
      upNextSubtitle = 'Next Service Item';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF121923),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StudioColors.borderLight),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              // Mini Thumbnail Box
              Container(
                width: 64,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF0A2014),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: StudioColors.bannerGreenBorder),
                ),
                padding: const EdgeInsets.all(4),
                child: Center(
                  child: Text(
                    upNextThumbText,
                    style: const TextStyle(
                      fontFamily: 'Cormorant Garamond',
                      fontSize: 8,
                      color: Color(0xFF6EE7B7),
                      height: 1.1,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'UP NEXT',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    upNextTitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    upNextSubtitle,
                    style: const TextStyle(fontSize: 10.5, color: StudioColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),

          // Next Button
          ElevatedButton(
            onPressed: () => _stepSlide(1),
            style: ElevatedButton.styleFrom(
              backgroundColor: StudioColors.card,
              foregroundColor: Colors.white,
              side: const BorderSide(color: StudioColors.borderLight),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Row(
              children: [
                Text('Next', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                SizedBox(width: 6),
                Text('⌘→', style: TextStyle(fontFamily: 'JetBrains Mono', fontSize: 10, color: StudioColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated equalizer wave bars for active songs in the service plan.
class _AudioEqualizerBar extends StatefulWidget {
  final double height;
  const _AudioEqualizerBar({required this.height});

  @override
  State<_AudioEqualizerBar> createState() => _AudioEqualizerBarState();
}

class _AudioEqualizerBarState extends State<_AudioEqualizerBar> {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 2.5,
      height: widget.height,
      decoration: BoxDecoration(
        color: StudioColors.lime,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
