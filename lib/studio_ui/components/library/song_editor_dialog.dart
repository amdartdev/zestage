import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/shortcuts/contextual_save_scope.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/importers/universal_song_importer.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';

/// Built-in Song Editor modal for creating and editing single songs directly
/// inside Zestage, with stanza reordering, inline `[G]` chord support, live
/// 16:9 preview, Quick Paste (ChordPro / Plain Text), and `.cho` export.
class SongEditorDialog extends StatefulWidget {
  final LibraryRepository repository;
  final SongItem? initialSong;
  final String? defaultSongbookId;
  final ValueChanged<SongItem>? onSaved;

  const SongEditorDialog({
    super.key,
    required this.repository,
    this.initialSong,
    this.defaultSongbookId,
    this.onSaved,
  });

  static Future<bool?> show({
    required BuildContext context,
    required LibraryRepository repository,
    SongItem? initialSong,
    String? defaultSongbookId,
    ValueChanged<SongItem>? onSaved,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SongEditorDialog(
        repository: repository,
        initialSong: initialSong,
        defaultSongbookId: defaultSongbookId,
        onSaved: onSaved,
      ),
    );
  }

  @override
  State<SongEditorDialog> createState() => _SongEditorDialogState();
}

class _SongEditorDialogState extends State<SongEditorDialog> {
  static const _keys = [
    'C', 'C#', 'Db', 'D', 'D#', 'Eb', 'E', 'F', 'F#', 'Gb', 'G', 'G#', 'Ab',
    'A', 'A#', 'Bb', 'B', 'Cm', 'Dm', 'Em', 'Fm', 'Gm', 'Am', 'Bm',
  ];

  static const _stanzaTemplates = <(String tag, String label)>[
    ('V1', 'Verse 1'),
    ('V2', 'Verse 2'),
    ('V3', 'Verse 3'),
    ('C', 'Chorus'),
    ('P', 'Pre-Chorus'),
    ('B', 'Bridge'),
    ('T', 'Tag'),
    ('O', 'Outro'),
  ];

  int _mode = 0; // 0 = Stanza Editor, 1 = Quick Paste
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late final TextEditingController _numberController;
  late final TextEditingController _ccliController;
  late final TextEditingController _copyrightController;
  late final TextEditingController _stanzaLyricsController;
  late final TextEditingController _stanzaTagController;
  late final TextEditingController _pasteController;

  late String _musicalKey;
  late String _selectedSongbookId;
  late List<SongBookSummary> _songbooks;
  late List<SongVerseItem> _verses;
  int _activeVerseIndex = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSong;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _authorController = TextEditingController(
      text: (initial?.author != null && initial!.author != 'Unknown')
          ? initial.author
          : '',
    );
    _numberController = TextEditingController(
      text: initial?.number?.toString() ?? '',
    );
    _ccliController = TextEditingController(text: initial?.ccliNumber ?? '');
    _copyrightController = TextEditingController(
      text: initial?.copyright ?? 'Public Domain',
    );
    _musicalKey = _keys.contains(initial?.musicalKey)
        ? initial!.musicalKey
        : 'G';

    _songbooks = widget.repository.listSongBooks();
    if (_songbooks.isEmpty) {
      widget.repository.upsertSongBook(
        id: 'sb_my_songs',
        abbreviation: 'MY',
        title: 'My Songs',
      );
      _songbooks = widget.repository.listSongBooks();
    }

    final preferredBook = initial?.songbookId ?? widget.defaultSongbookId;
    if (preferredBook != null &&
        _songbooks.any((sb) => sb.id == preferredBook)) {
      _selectedSongbookId = preferredBook;
    } else {
      _selectedSongbookId = _songbooks.first.id;
    }

    _verses = (initial != null && initial.verses.isNotEmpty)
        ? List<SongVerseItem>.from(initial.verses)
        : [
            const SongVerseItem(
              id: 'v_0',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: '',
            ),
          ];

    _stanzaLyricsController = TextEditingController();
    _stanzaTagController = TextEditingController();
    _pasteController = TextEditingController();
    _syncStanzaControllers();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _numberController.dispose();
    _ccliController.dispose();
    _copyrightController.dispose();
    _stanzaLyricsController.dispose();
    _stanzaTagController.dispose();
    _pasteController.dispose();
    super.dispose();
  }

  SongVerseItem get _activeVerse =>
      _verses[_activeVerseIndex.clamp(0, _verses.length - 1)];

  void _syncStanzaControllers() {
    final v = _activeVerse;
    _stanzaLyricsController.text = v.rawLyrics;
    _stanzaTagController.text = v.tag;
  }

  void _selectVerse(int index) {
    setState(() {
      _activeVerseIndex = index.clamp(0, _verses.length - 1);
    });
    _syncStanzaControllers();
  }

  void _addStanza(String tag, String label) {
    setState(() {
      _verses.add(
        SongVerseItem(
          id: 'v_${DateTime.now().microsecondsSinceEpoch}',
          tag: tag,
          label: label,
          rawLyrics: '',
        ),
      );
      _activeVerseIndex = _verses.length - 1;
    });
    _syncStanzaControllers();
  }

  void _deleteStanza(int index) {
    if (_verses.length <= 1) return;
    setState(() {
      _verses.removeAt(index);
      _activeVerseIndex = _activeVerseIndex.clamp(0, _verses.length - 1);
    });
    _syncStanzaControllers();
  }

  void _reorderStanzas(int oldIndex, int newIndex) {
    final activeId = _activeVerse.id;
    setState(() {
      final item = _verses.removeAt(oldIndex);
      _verses.insert(newIndex, item);
      final nextIdx = _verses.indexWhere((v) => v.id == activeId);
      if (nextIdx >= 0) _activeVerseIndex = nextIdx;
    });
  }

  Future<void> _handleCreateCollection() async {
    final name = await StudioTextInputDialog.show(
      context,
      title: 'New Song Collection',
      prompt: 'Enter a name for the new songbook collection:',
      hintText: 'e.g. Sunday Worship 2026',
      confirmLabel: 'Create',
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final clean = name.trim();
    final id =
        'sb_${clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch % 10000}';
    final abbrev = clean
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(3)
        .map((w) => w[0].toUpperCase())
        .join();
    widget.repository.upsertSongBook(
      id: id,
      abbreviation: abbrev.isEmpty ? 'SB' : abbrev,
      title: clean,
    );
    setState(() {
      _songbooks = widget.repository.listSongBooks();
      _selectedSongbookId = id;
    });
  }

  void _handleParseQuickPaste() {
    final raw = _pasteController.text.trim();
    if (raw.isEmpty) return;
    final parsed = UniversalSongImporter.parsePastedText(
      raw,
      titleOverride: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : null,
    );
    setState(() {
      if (_titleController.text.trim().isEmpty &&
          parsed.title != 'Untitled Song') {
        _titleController.text = parsed.title;
      }
      if (_authorController.text.trim().isEmpty && parsed.author != 'Unknown') {
        _authorController.text = parsed.author;
      }
      if (_ccliController.text.trim().isEmpty &&
          (parsed.ccliNumber?.isNotEmpty ?? false)) {
        _ccliController.text = parsed.ccliNumber!;
      }
      if (parsed.copyright.isNotEmpty && parsed.copyright != 'Public Domain') {
        _copyrightController.text = parsed.copyright;
      }
      if (_keys.contains(parsed.musicalKey)) {
        _musicalKey = parsed.musicalKey;
      }
      _verses = List<SongVerseItem>.from(parsed.verses);
      _activeVerseIndex = 0;
      _mode = 0;
    });
    _syncStanzaControllers();
    StudioToastOverlay.show(
      context,
      'Parsed ${_verses.length} ${_verses.length == 1 ? 'stanza' : 'stanzas'}',
    );
  }

  SongItem _buildSongModel() {
    final title = _titleController.text.trim().isNotEmpty
        ? _titleController.text.trim()
        : 'Untitled Song';
    return SongItem(
      id: widget.initialSong?.id ?? 'song_${DateTime.now().microsecondsSinceEpoch}',
      dbId: widget.initialSong?.dbId,
      songbookId: _selectedSongbookId,
      number: int.tryParse(_numberController.text.trim()),
      title: title,
      author: _authorController.text.trim().isNotEmpty
          ? _authorController.text.trim()
          : 'Unknown',
      copyright: _copyrightController.text.trim().isNotEmpty
          ? _copyrightController.text.trim()
          : 'Public Domain',
      ccliNumber: _ccliController.text.trim().isNotEmpty
          ? _ccliController.text.trim()
          : null,
      musicalKey: _musicalKey,
      verses: _verses
          .where((v) => v.rawLyrics.trim().isNotEmpty || _verses.length == 1)
          .toList(),
    );
  }

  void _handleSave() {
    if (_titleController.text.trim().isEmpty) {
      StudioToastOverlay.show(context, 'Please enter a song title.');
      return;
    }
    final song = _buildSongModel();
    final savedDbId = widget.repository.saveSong(
      songbookId: _selectedSongbookId,
      song: song,
      duplicatePolicy: DuplicateSongPolicy.update,
    );
    final persisted = savedDbId > 0
        ? (widget.repository.getSongById(savedDbId) ??
              song.copyWith(dbId: savedDbId))
        : song;
    widget.onSaved?.call(persisted);
    Navigator.of(context).pop(true);
  }

  Future<void> _handleExportChordPro() async {
    try {
      final song = _buildSongModel();
      final safeName = song.title
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim();
      final loc = await getSaveLocation(
        suggestedName: '${safeName.isEmpty ? 'song' : safeName}.cho',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'ChordPro Song', extensions: ['cho', 'chopro']),
        ],
      );
      if (loc == null || !mounted) return;
      await UniversalSongImporter.exportSongToChordPro(
        song: song,
        targetFile: File(loc.path),
      );
      if (mounted) {
        StudioToastOverlay.show(context, 'Exported ChordPro to ${loc.path}');
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Export failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final previewSlide = ProjectionSlide(
      id: 'song_preview',
      category: SlideCategory.song,
      header: _activeVerse.label,
      body: _activeVerse.rawLyrics,
      footer: _titleController.text.trim(),
      stanzaTag: _activeVerse.label,
      showChords: false,
      background: BackgroundSpec.shaderAurora,
    );

    return ContextualSaveScope(
      onSave: _handleSave,
      bindLocalShortcut: true,
      child: StudioDialogFrame(
      title: widget.initialSong == null ? 'New Song' : 'Edit Song',
      maxWidth: 1080,
      maxHeight: 760,
      footer: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_verses.length} ${_verses.length == 1 ? 'stanza' : 'stanzas'}',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(width: 12),
              StudioButton(
                label: 'Export .cho',
                dense: true,
                icon: Icons.download_outlined,
                onPressed: _handleExportChordPro,
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StudioButton(
                label: 'Cancel',
                dense: true,
                onPressed: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Save Song',
                dense: true,
                variant: StudioButtonVariant.primary,
                onPressed: _handleSave,
              ),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Metadata Row 1: Title + Collection + Mode Switcher
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _titleController,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                  decoration: _dec(colors, 'Song Title *'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 190,
                child: StudioDropdown<String>(
                  value: _selectedSongbookId,
                  hint: const Text('Collection'),
                  items: [
                    for (final sb in _songbooks)
                      DropdownMenuItem(
                        value: sb.id,
                        child: Text(
                          sb.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedSongbookId = val);
                    }
                  },
                ),
              ),
              StudioButton(
                label: '+ Collection',
                dense: true,
                onPressed: _handleCreateCollection,
              ),
              StudioSegmentedControl<int>(
                labels: const {
                  0: 'Stanza Editor',
                  1: 'Quick Paste (Text / ChordPro)',
                },
                value: _mode,
                onChanged: (m) => setState(() => _mode = m),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Metadata Row 2: Author, Key, Number, CCLI, Copyright
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 190,
                child: TextField(
                  controller: _authorController,
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  decoration: _dec(colors, 'Author / Artist'),
                ),
              ),
              SizedBox(
                width: 136,
                child: StudioDropdown<String>(
                  value: _musicalKey,
                  items: [
                    for (final k in _keys)
                      DropdownMenuItem(value: k, child: Text('Key: $k')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _musicalKey = val);
                  },
                ),
              ),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: _numberController,
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  keyboardType: TextInputType.number,
                  decoration: _dec(colors, 'Song #'),
                ),
              ),
              SizedBox(
                width: 112,
                child: TextField(
                  controller: _ccliController,
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  decoration: _dec(colors, 'CCLI #'),
                ),
              ),
              SizedBox(
                width: 210,
                child: TextField(
                  controller: _copyrightController,
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  decoration: _dec(colors, 'Copyright'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          // Main body
          Expanded(
            child: _mode == 0
                ? _buildStanzaEditor(colors, previewSlide)
                : _buildQuickPaste(colors),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildStanzaEditor(
    StudioThemeColors colors,
    ProjectionSlide previewSlide,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;
        final isMedium = constraints.maxWidth >= 560;

        if (!isMedium) {
          return ListView(
            children: [
              SizedBox(height: 150, child: _buildStanzaList(colors)),
              const SizedBox(height: 10),
              SizedBox(height: 220, child: _buildLyricsPane(colors)),
              const SizedBox(height: 10),
              _buildPreviewPane(colors, previewSlide),
            ],
          );
        }

        if (!isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 175, child: _buildStanzaList(colors)),
              const SizedBox(width: 10),
              VerticalDivider(width: 1, color: colors.borderLight),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildLyricsPane(colors)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 150,
                      child: _buildPreviewPane(colors, previewSlide),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 190, child: _buildStanzaList(colors)),
            const SizedBox(width: 12),
            VerticalDivider(width: 1, color: colors.borderLight),
            const SizedBox(width: 12),
            Expanded(child: _buildLyricsPane(colors)),
            const SizedBox(width: 12),
            SizedBox(
              width: 260,
              child: SingleChildScrollView(
                child: _buildPreviewPane(colors, previewSlide),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStanzaList(StudioThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'STANZAS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: colors.textMuted,
              ),
            ),
            const Spacer(),
            PopupMenuButton<(String, String)>(
              tooltip: 'Add Stanza',
              icon: Icon(Icons.add_rounded, size: 18, color: colors.lime),
              padding: EdgeInsets.zero,
              onSelected: (tpl) => _addStanza(tpl.$1, tpl.$2),
              itemBuilder: (_) => [
                for (final tpl in _stanzaTemplates)
                  PopupMenuItem(
                    value: tpl,
                    child: Text(
                      '${tpl.$2} (${tpl.$1})',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: _verses.length,
            onReorderItem: _reorderStanzas,
            itemBuilder: (context, index) {
              final v = _verses[index];
              final selected = index == _activeVerseIndex;
              return ReorderableDragStartListener(
                key: ValueKey(v.id),
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: () => _selectVerse(index),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? colors.deepGreen : colors.card,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: selected ? colors.lime : colors.borderLight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  v.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? colors.lime
                                        : colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  v.cleanLyrics.isEmpty
                                      ? '(empty)'
                                      : v.cleanLyrics.split('\n').first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_verses.length > 1)
                            InkWell(
                              onTap: () => _deleteStanza(index),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: Colors.redAccent,
                              ),
                            ),
                        ],
                      ),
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

  Widget _buildLyricsPane(StudioThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _stanzaTagController,
                style: TextStyle(fontSize: 12, color: colors.textPrimary),
                decoration: _dec(colors, 'Tag (V1, C, B)'),
                onChanged: (val) {
                  final clean = val.trim().isEmpty ? 'V1' : val.trim();
                  setState(() {
                    _verses[_activeVerseIndex] = _activeVerse.copyWith(
                      tag: clean,
                      label: SongVerseItem.labelForTag(clean),
                    );
                  });
                },
              ),
            ),
            Text(
              'Tip: Use inline [G] [D/F#] brackets for stage chords.',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TextField(
            controller: _stanzaLyricsController,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(
              fontFamily: 'Consolas, monospace',
              fontSize: 13,
              color: colors.textPrimary,
            ),
            decoration: _dec(
              colors,
              'Enter stanza lyrics...\ne.g. [G]Amazing grace, how [C]sweet the sound',
            ),
            onChanged: (val) {
              setState(() {
                _verses[_activeVerseIndex] = _activeVerse.copyWith(
                  rawLyrics: val,
                );
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewPane(
    StudioThemeColors colors,
    ProjectionSlide previewSlide,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'LIVE PREVIEW',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: colors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        DarkCalibratedMonitorScope(
          child: MonitorFrame16x9(
            child: VirtualSlideCanvas(
              slide: previewSlide,
              isEcoMode: true,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickPaste(StudioThemeColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Paste plain lyrics (with Verse 1 / Chorus / Bridge headers or blank lines) or ChordPro ({title: ...}, [G]lyrics):',
          style: TextStyle(fontSize: 12, color: colors.textSecondary),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TextField(
            controller: _pasteController,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(
              fontFamily: 'Consolas, monospace',
              fontSize: 13,
              color: colors.textPrimary,
            ),
            decoration: _dec(
              colors,
              'Verse 1\nAmazing grace how sweet the sound\nThat saved a wretch like me\n\nChorus\nMy chains are gone, I have been set free',
            ),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: StudioButton(
            label: 'Parse into Stanzas',
            variant: StudioButtonVariant.primary,
            onPressed: _handleParseQuickPaste,
          ),
        ),
      ],
    );
  }

  InputDecoration _dec(StudioThemeColors colors, String hint) =>
      InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
        isDense: true,
        filled: true,
        fillColor: colors.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 9,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: colors.borderLight),
        ),
      );
}
