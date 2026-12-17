import 'package:material_ui/material_ui.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/database/deterministic_bible_autocomplete.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../domain/models/bible_models.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import 'bible_translations_dialog.dart';
import 'library_item_tile.dart';
import 'scripture_passage.dart';

enum ScriptureNavLevel {
  books,
  chapters,
  verses,
}

/// Rich, deterministic Bible Search & Explorer matching and exceeding VideoPsalm's design.
///
/// Features:
/// 1. Shorthand smart search (`jn 3 16`, `1co 13:4-8`, `ps23`, `rom 8`).
/// 2. Autocomplete candidate book suggestion chips (`[John] [James] [Joshua]...`).
/// 3. Deterministic hierarchical drill-down (66 Books -> Chapters -> Verses).
/// 4. Multi-verse batch selection with single multi-slide playlist item generation.
/// 5. Translation switcher supporting multiple physical Bible versions.
class ScriptureExplorerPanel extends StatefulWidget {
  final BibleService? bibleService;
  final LibraryRepository repository;
  final String searchQuery;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchQueryChanged;
  final bool previewSearch;
  final VoidCallback? onTranslationChanged;
  final ValueChanged<PlaylistItem> onAddItemToService;
  final ValueChanged<PlaylistItem>? onPreviewItem;
  final VoidCallback? onImportPressed;
  final VoidCallback? onManageBiblesPressed;

  const ScriptureExplorerPanel({
    super.key,
    required this.bibleService,
    required this.repository,
    required this.searchQuery,
    required this.searchController,
    required this.onSearchQueryChanged,
    this.previewSearch = false,
    this.onTranslationChanged,
    required this.onAddItemToService,
    this.onPreviewItem,
    this.onImportPressed,
    this.onManageBiblesPressed,
  });

  @override
  State<ScriptureExplorerPanel> createState() => _ScriptureExplorerPanelState();
}

class _ScriptureExplorerPanelState extends State<ScriptureExplorerPanel> {
  ScriptureNavLevel _navLevel = ScriptureNavLevel.books;
  CanonicalBookInfo? _selectedBook;
  int? _selectedChapter;
  final Set<int> _selectedVerseNumbers = {};
  BibleTestament? _testamentFilter;
  bool _forceBrowseMode = false;

  @override
  void initState() {
    super.initState();
    _autoSyncSearchReference(widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant ScriptureExplorerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery) {
      if (widget.searchQuery.trim().isEmpty) {
        _navLevel = ScriptureNavLevel.books;
        _selectedBook = null;
        _selectedChapter = null;
        _selectedVerseNumbers.clear();
        _testamentFilter = null;
        _forceBrowseMode = false;
      } else {
        _forceBrowseMode = false;
        _autoSyncSearchReference(widget.searchQuery);

        if (widget.previewSearch) return;
        // Deterministic auto-fill: the moment candidate options yield exactly 1 match,
        // automatically fill the search input field with that completed option!
        final completed = DeterministicBibleAutocomplete.tryAutocomplete(
          widget.searchQuery,
          previousInput: oldWidget.searchQuery,
        );
        if (completed != null && widget.searchController.text != completed) {
          widget.searchController.value = TextEditingValue(
            text: completed,
            selection: TextSelection.collapsed(offset: completed.length),
          );
          widget.onSearchQueryChanged(completed);
        }
      }
    }
  }

  void _autoSyncSearchReference(String query) {
    final passage = ScripturePassage.fromQuery(query, widget.bibleService);
    if (widget.previewSearch) {
      _selectedBook =
          passage?.book ??
          ScripturePassage.bookForQuery(query, widget.bibleService);
      _selectedChapter = passage?.chapter;
      _navLevel = _selectedBook == null
          ? ScriptureNavLevel.books
          : ScriptureNavLevel.chapters;
      return;
    }
    if (passage == null) return;
    _selectedBook = passage.book;
    _selectedChapter = passage.chapter;
    _navLevel = ScriptureNavLevel.verses;
    _selectedVerseNumbers
      ..clear()
      ..addAll(passage.verseNumbers);
  }

  void _selectBook(CanonicalBookInfo book) {
    if (widget.previewSearch) _updateSearchField('${book.name} ');
    setState(() {
      _selectedBook = book;
      _selectedChapter = null;
      _selectedVerseNumbers.clear();
      _navLevel = ScriptureNavLevel.chapters;
    });
  }

  void _selectChapter(int chapter) {
    if (widget.previewSearch) {
      _updateSearchField('${_selectedBook!.name} $chapter');
      return;
    }
    setState(() {
      _selectedChapter = chapter;
      _selectedVerseNumbers.clear();
      _navLevel = ScriptureNavLevel.verses;
    });
  }

  void _updateSearchField(String query) {
    widget.searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    widget.onSearchQueryChanged(query);
  }

  void _toggleVerseSelection(int verseNumber) {
    setState(() {
      if (_selectedVerseNumbers.contains(verseNumber)) {
        _selectedVerseNumbers.remove(verseNumber);
      } else {
        _selectedVerseNumbers.add(verseNumber);
      }
    });
  }

  void _selectAllVersesInChapter(List<BibleVerseItem> verses) {
    setState(() {
      for (final v in verses) {
        _selectedVerseNumbers.add(v.verse);
      }
    });
  }

  void _clearVerseSelection() {
    setState(() {
      _selectedVerseNumbers.clear();
    });
  }

  PlaylistItem _buildSingleVersePlaylistItem(BibleVerseItem verse) {
    return PlaylistItem(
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
  }

  void _addSingleVerseToService(BibleVerseItem verse) {
    final playlistItem = _buildSingleVersePlaylistItem(verse);
    widget.onAddItemToService(playlistItem);
  }

  void _previewSingleVerse(BibleVerseItem verse) {
    final playlistItem = _buildSingleVersePlaylistItem(verse);
    if (widget.onPreviewItem != null) {
      widget.onPreviewItem!(playlistItem);
    } else {
      widget.onAddItemToService(playlistItem);
    }
  }

  PlaylistItem? _createPlaylistItemFromVerses(List<BibleVerseItem> verses) {
    if (verses.isEmpty) return null;

    final sorted = List<BibleVerseItem>.from(verses)
      ..sort((a, b) {
        if (a.bookNumber != b.bookNumber) return a.bookNumber.compareTo(b.bookNumber);
        if (a.chapter != b.chapter) return a.chapter.compareTo(b.chapter);
        return a.verse.compareTo(b.verse);
      });

    return PlaylistItem.fromVerses(sorted);
  }

  void _addBatchVersesToService(List<BibleVerseItem> verses) {
    final playlistItem = _createPlaylistItemFromVerses(verses);
    if (playlistItem != null) {
      widget.onAddItemToService(playlistItem);
    }
  }

  void _previewBatchVerses(List<BibleVerseItem> verses) {
    final playlistItem = _createPlaylistItemFromVerses(verses);
    if (playlistItem != null) {
      if (widget.onPreviewItem != null) {
        widget.onPreviewItem!(playlistItem);
      } else {
        widget.onAddItemToService(playlistItem);
      }
    }
  }

  void _openManageBibles(BuildContext context) {
    if (widget.onManageBiblesPressed != null) {
      widget.onManageBiblesPressed!();
      return;
    }
    final bibleService = widget.bibleService;
    if (bibleService != null) {
      BibleTranslationsDialog.show(
        context: context,
        bibleService: bibleService,
        repository: widget.repository,
      ).then((_) {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.searchQuery.trim();
    final hasSearchQuery = query.isNotEmpty;
    final showSearchResults =
        !widget.previewSearch && hasSearchQuery && !_forceBrowseMode;
    final hasInstalledBibles =
        (widget.bibleService?.installedVersions.isNotEmpty ?? false);

    return Column(
      children: [
        // Top Toolbar: Translation Picker & Explorer Mode Switcher
        _buildTopToolbar(context),

        // Autocomplete Suggestion Chips (when user is typing and a Bible is installed)
        if (hasInstalledBibles && hasSearchQuery && !_forceBrowseMode)
          _buildSuggestionChips(context),

        // Main Content Area: Empty State OR Search Results OR Hierarchical Explorer
        Expanded(
          child: !hasInstalledBibles
              ? _buildNoBiblesInstalledState(context)
              : showSearchResults
                  ? _buildSearchResultsView(context)
                  : _buildHierarchicalExplorerView(context),
        ),

        // Pinned Bottom Action Bar for Multi-Verse Selection
        if (hasInstalledBibles &&
            _navLevel == ScriptureNavLevel.verses &&
            _selectedVerseNumbers.isNotEmpty &&
            !showSearchResults)
          _buildMultiVerseActionBar(context),
      ],
    );
  }

  Widget _buildNoBiblesInstalledState(BuildContext context) {
    final colors = context.studioColors;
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
                Icons.menu_book_rounded,
                size: 22,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No Bible translations installed',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Install a local Bible translation (.json) or import a VideoPsalm (.vpc) archive to search and project scripture.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _openManageBibles(context),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Install Bible (.json)'),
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
            if (widget.onImportPressed != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: widget.onImportPressed,
                icon: const Icon(Icons.file_upload_outlined, size: 14),
                label: const Text('Import .vpc Archive'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTopToolbar(BuildContext context) {
    final colors = context.studioColors;
    final bibleService = widget.bibleService;
    final versions = bibleService?.installedVersions ?? [];
    final activeVersion = bibleService?.activeVersion;
    final activeAbbrev = versions.isNotEmpty
        ? (activeVersion?.abbreviation ?? versions.first.abbreviation)
        : 'No Bible';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(bottom: BorderSide(color: colors.borderLight)),
      ),
      child: Row(
        children: [
          // Translation Switcher Pill
          if (versions.length > 1)
            PopupMenuButton<String>(
              initialValue: activeVersion?.id,
              tooltip: 'Switch Bible Translation',
              onSelected: (versionId) {
                bibleService?.setActiveVersion(versionId);
                setState(() {
                  if (widget.previewSearch) {
                    _autoSyncSearchReference(widget.searchQuery);
                  }
                });
                widget.onTranslationChanged?.call();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.borderActive),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_stories_rounded, size: 13, color: colors.lime),
                    const SizedBox(width: 4),
                    Text(
                      activeAbbrev,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.arrow_drop_down, size: 14, color: colors.textSecondary),
                  ],
                ),
              ),
              itemBuilder: (context) {
                return versions.map((v) {
                  return PopupMenuItem<String>(
                    value: v.id,
                    height: 36,
                    child: Text(
                      '${v.abbreviation} - ${v.name}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  );
                }).toList();
              },
            )
          else
            InkWell(
              onTap: () => _openManageBibles(context),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colors.borderLight),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      size: 13,
                      color: versions.isNotEmpty ? colors.lime : colors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      activeAbbrev,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: versions.isNotEmpty
                            ? colors.textPrimary
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(width: 4),
          IconButton(
            onPressed: () => _openManageBibles(context),
            icon: Icon(Icons.tune_rounded, size: 14, color: colors.textSecondary),
            style: IconButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(24, 24),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            tooltip: 'Manage Bible Translations',
          ),

          const SizedBox(width: 8),

          // Breadcrumb Trail (when in explorer mode and a Bible is installed)
          Expanded(
            child: versions.isEmpty
                ? Text(
                    '0 translations installed',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  )
                : !widget.previewSearch &&
                      widget.searchQuery.trim().isNotEmpty &&
                      !_forceBrowseMode
                ? Text(
                    'Search: "${widget.searchQuery.trim()}"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  )
                : _buildBreadcrumbs(context),
          ),

          // Toggle Browse / Search
          if (!widget.previewSearch &&
              versions.isNotEmpty &&
              widget.searchQuery.trim().isNotEmpty)
            InkWell(
              onTap: () {
                setState(() => _forceBrowseMode = !_forceBrowseMode);
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: _forceBrowseMode ? colors.lime.withValues(alpha: 0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _forceBrowseMode ? colors.lime : colors.borderLight,
                  ),
                ),
                child: Text(
                  _forceBrowseMode ? 'Results' : 'Browse',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _forceBrowseMode ? colors.lime : colors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBreadcrumbs(BuildContext context) {
    final colors = context.studioColors;

    final book = _selectedBook;
    final chapter = _selectedChapter;
    if (book == null || _navLevel == ScriptureNavLevel.books) {
      return Text('Books', style: TextStyle(fontSize: 11, color: colors.textPrimary));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Book Chip
          InkWell(
            onTap: () => setState(() => _navLevel = ScriptureNavLevel.books),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                book.name,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
          if (chapter != null) ...[
            Icon(Icons.chevron_right, size: 14, color: colors.textMuted),

            // Chapter Chip
            InkWell(
              onTap: () => setState(() => _navLevel = ScriptureNavLevel.chapters),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Ch. $chapter',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: _navLevel == ScriptureNavLevel.chapters
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: _navLevel == ScriptureNavLevel.chapters
                        ? colors.lime
                        : colors.textPrimary,
                  ),
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 14, color: colors.textMuted),

            // Verses Chip
            InkWell(
              onTap: () => setState(() => _navLevel = ScriptureNavLevel.verses),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Verses',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: _navLevel == ScriptureNavLevel.verses
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: _navLevel == ScriptureNavLevel.verses
                        ? colors.lime
                        : colors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSuggestionChips(BuildContext context) {
    final colors = context.studioColors;
    final suggestions = SmartSearchParser.suggestBooks(widget.searchQuery);
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.borderLight)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length.clamp(0, 8),
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, idx) {
          final book = suggestions[idx];
          return ActionChip(
            label: Text(
              book.name,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            backgroundColor: colors.card,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.borderLight),
            ),
            onPressed: () {
              if (widget.previewSearch) {
                _selectBook(book);
                return;
              }
              widget.onSearchQueryChanged('${book.name} ');
              widget.searchController.text = '${book.name} ';
              widget.searchController.selection = TextSelection.fromPosition(
                TextPosition(offset: widget.searchController.text.length),
              );
              _selectBook(book);
            },
          );
        },
      ),
    );
  }

  Widget _buildSearchResultsView(BuildContext context) {
    final colors = context.studioColors;
    final bibleService = widget.bibleService;
    if (bibleService == null) {
      return Center(
        child: Text(
          'Bible service unavailable',
          style: TextStyle(color: colors.textMuted, fontSize: 12),
        ),
      );
    }

    final searchResult = SmartSearchParser.executeSearch(
      rawQuery: widget.searchQuery,
      bibleService: bibleService,
      repository: widget.repository,
    );

    final verses = searchResult.bibleVerses;
    final parsed = searchResult.parsedQuery;

    if (verses.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 32, color: colors.textMuted),
            const SizedBox(height: 8),
            Text(
              'No verses match "${widget.searchQuery}"',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              'Try shorthand: "jn 3 16", "ps 23", "1co 13:4-8"',
              style: TextStyle(color: colors.textSecondary, fontSize: 10.5),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Reference Recognition Banner
        if (parsed.type == SearchIntentType.scriptureReference)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.card,
              border: Border(bottom: BorderSide(color: colors.borderLight)),
            ),
            child: Row(
              children: [
                Icon(Icons.bookmark_added_rounded, size: 14, color: colors.lime),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${parsed.summaryLabel} (${bibleService.activeVersion?.abbreviation ?? "KJV"})',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (verses.length > 1)
                  ElevatedButton.icon(
                    onPressed: () => _addBatchVersesToService(verses),
                    icon: const Icon(Icons.playlist_add_rounded, size: 14),
                    label: Text('Add All (${verses.length})'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.lime,
                      foregroundColor: const Color(0xFF0F172A),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      minimumSize: const Size(0, 26),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
              ],
            ),
          ),

        // Verses List
        Expanded(
          child: ListView.builder(
            itemCount: verses.length,
            itemBuilder: (context, idx) {
              final verse = verses[idx];
              return LibraryItemTile(
                title: verse.fullHeader,
                subtitle: verse.text,
                badgeText: '${verse.chapter}:${verse.verse}',
                onTap: () => _previewSingleVerse(verse),
                onAddPressed: () => _addSingleVerseToService(verse),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHierarchicalExplorerView(BuildContext context) {
    switch (_navLevel) {
      case ScriptureNavLevel.books:
        return _buildBookSelector(context);
      case ScriptureNavLevel.chapters:
        return _buildChapterSelector(context);
      case ScriptureNavLevel.verses:
        return _buildVerseSelector(context);
    }
  }

  Widget _buildBookSelector(BuildContext context) {
    final colors = context.studioColors;
    final books = CanonicalBibleBooks.allBooks.where((b) {
      if (_testamentFilter == null) return true;
      return b.testament == _testamentFilter;
    }).toList();

    return Column(
      children: [
        // Testament Filter Tabs
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.panel,
            border: Border(bottom: BorderSide(color: colors.borderLight)),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildFilterPill('All (66)', _testamentFilter == null, () {
                setState(() => _testamentFilter = null);
              }),
              _buildFilterPill('OT (39)', _testamentFilter == BibleTestament.oldTestament, () {
                setState(() => _testamentFilter = BibleTestament.oldTestament);
              }),
              _buildFilterPill('NT (27)', _testamentFilter == BibleTestament.newTestament, () {
                setState(() => _testamentFilter = BibleTestament.newTestament);
              }),
            ],
          ),
        ),

        // Books List
        Expanded(
          child: ListView.builder(
            itemCount: books.length,
            itemBuilder: (context, idx) {
              final book = books[idx];
              final isSelected = book.number == _selectedBook?.number;

              return InkWell(
                onTap: () => _selectBook(book),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? colors.lime.withValues(alpha: 0.12) : Colors.transparent,
                    border: Border(bottom: BorderSide(color: colors.borderLight.withValues(alpha: 0.5))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? colors.lime : colors.card,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: isSelected ? colors.lime : colors.borderLight,
                          ),
                        ),
                        child: Text(
                          book.abbrev.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: isSelected ? const Color(0xFF0F172A) : colors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.name,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                color: isSelected ? colors.lime : colors.textPrimary,
                              ),
                            ),
                            Text(
                              '${book.categoryLabel} • ${book.chapterCount} ch',
                              style: TextStyle(fontSize: 10, color: colors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 16, color: colors.textMuted),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterPill(String title, bool active, VoidCallback onTap) {
    final colors = context.studioColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? colors.lime.withValues(alpha: 0.15) : colors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? colors.lime : colors.borderLight,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 10,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? colors.lime : colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildChapterSelector(BuildContext context) {
    final colors = context.studioColors;
    final book = _selectedBook!;
    final totalChapters = book.chapterCount;

    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.card,
            border: Border(bottom: BorderSide(color: colors.borderLight)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _navLevel = ScriptureNavLevel.books),
                icon: const Icon(Icons.arrow_back_rounded, size: 14),
                label: const Text('All Books'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.lime,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 24),
                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${book.name} ($totalChapters ch)',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Grid of Chapters
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.2,
            ),
            itemCount: totalChapters,
            itemBuilder: (context, idx) {
              final chapter = idx + 1;
              final isSelected = chapter == _selectedChapter;

              return InkWell(
                onTap: () => _selectChapter(chapter),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? colors.lime : colors.card,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected ? colors.lime : colors.borderLight,
                    ),
                  ),
                  child: Text(
                    chapter.toString(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? const Color(0xFF0F172A) : colors.textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVerseSelector(BuildContext context) {
    final colors = context.studioColors;
    final book = _selectedBook!;
    final chapter = _selectedChapter!;
    final bibleService = widget.bibleService;
    final verses = bibleService != null
        ? bibleService.getChapterVerses(book.number, chapter)
        : <BibleVerseItem>[];

    return Column(
      children: [
        // Sub-Header with Back Button and Quick Actions
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.card,
            border: Border(bottom: BorderSide(color: colors.borderLight)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _navLevel = ScriptureNavLevel.chapters),
                    icon: const Icon(Icons.arrow_back_rounded, size: 14),
                    label: Text(
                      '${book.name} $chapter',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.lime,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 24),
                      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => _selectAllVersesInChapter(verses),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'Select All',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: colors.lime),
                  ),
                ),
              ),
              if (_selectedVerseNumbers.isNotEmpty) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: _clearVerseSelection,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      'Clear',
                      style: TextStyle(fontSize: 10.5, color: colors.textSecondary),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Verse List with Multi-Select
        Expanded(
          child: verses.isEmpty
              ? Center(
                  child: Text(
                    'No verses found in chapter',
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
                )
              : ListView.builder(
                  itemCount: verses.length,
                  itemBuilder: (context, idx) {
                    final verse = verses[idx];
                    final isChecked = _selectedVerseNumbers.contains(verse.verse);

                    return Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: colors.borderLight.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                      child: Material(
                        color: isChecked ? colors.lime.withValues(alpha: 0.08) : Colors.transparent,
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        leading: InkWell(
                          onTap: () => _toggleVerseSelection(verse.verse),
                          child: Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isChecked ? colors.lime : colors.card,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: isChecked ? colors.lime : colors.borderLight,
                              ),
                            ),
                            child: Text(
                              verse.verse.toString(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: isChecked ? const Color(0xFF0F172A) : colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          verse.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.3,
                            color: isChecked ? colors.textPrimary : colors.textSecondary,
                            fontWeight: isChecked ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            Icons.add_circle_outline_rounded,
                            size: 18,
                            color: colors.lime,
                          ),
                          tooltip: 'Add this verse to service',
                          onPressed: () => _addSingleVerseToService(verse),
                        ),
                        onTap: () {
                          _toggleVerseSelection(verse.verse);
                          _previewSingleVerse(verse);
                        },
                      ),
                    ),
                  );
                },
                ),
        ),
      ],
    );
  }

  Widget _buildMultiVerseActionBar(BuildContext context) {
    final colors = context.studioColors;
    final book = _selectedBook!;
    final chapter = _selectedChapter!;
    final bibleService = widget.bibleService;
    final count = _selectedVerseNumbers.length;
    final sortedVerses = _selectedVerseNumbers.toList()..sort();
    final firstVerse = sortedVerses.first;
    final lastVerse = sortedVerses.last;

    final String label;
    if (count == 1) {
      label = '${book.name} $chapter:$firstVerse';
    } else {
      label = '${book.name} $chapter:$firstVerse-$lastVerse';
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.borderLight)),
      ),
      child: Row(
        children: [
          if (widget.onPreviewItem != null) ...[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  if (bibleService == null) return;
                  final allChapterVerses = bibleService.getChapterVerses(
                    book.number,
                    chapter,
                  );
                  final selectedItems = allChapterVerses
                      .where((v) => _selectedVerseNumbers.contains(v.verse))
                      .toList();
                  _previewBatchVerses(selectedItems);
                },
                icon: const Icon(Icons.visibility_rounded, size: 16),
                label: Text('Preview ($count)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.lime,
                  side: BorderSide(color: colors.lime),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            flex: widget.onPreviewItem != null ? 2 : 1,
            child: ElevatedButton.icon(
              onPressed: () {
                if (bibleService == null) return;
                final allChapterVerses = bibleService.getChapterVerses(
                  book.number,
                  chapter,
                );
                final selectedItems = allChapterVerses
                    .where((v) => _selectedVerseNumbers.contains(v.verse))
                    .toList();
                _addBatchVersesToService(selectedItems);
              },
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: Text('Add $count ${count == 1 ? "Verse" : "Verses"} to Service ($label)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: const Color(0xFF0F172A),
                minimumSize: const Size.fromHeight(36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
