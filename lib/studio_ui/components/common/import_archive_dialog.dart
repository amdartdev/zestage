import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/importers/universal_song_importer.dart';
import '../../../domain/models/song_models.dart';
import 'studio_button.dart';
import 'studio_primitives.dart';

/// Universal Song & Collection Import Dialog.
///
/// Supports importing single songs or full collections from:
/// - Zestage Open Songbooks (`.zsongs`, `.json`)
/// - ChordPro (`.cho`, `.pro`, `.chopro`, `.crd`)
/// - OpenLyrics XML (`.xml`)
/// - CCLI SongSelect & Plain Text (`.txt`, `.usr`)
/// - OpenLP SQLite Databases (`.sqlite`)
/// - Batch `.zip` archives or multi-selected files
/// - Legacy VideoPsalm `.vpc` archives
/// - Direct clipboard Quick Paste
class ImportArchiveDialog extends StatefulWidget {
  final LibraryRepository repository;
  final BibleService bibleService;
  final VoidCallback onImportSuccess;

  const ImportArchiveDialog({
    super.key,
    required this.repository,
    required this.bibleService,
    required this.onImportSuccess,
  });

  static Future<void> show({
    required BuildContext context,
    required LibraryRepository repository,
    required BibleService bibleService,
    required VoidCallback onImportSuccess,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => ImportArchiveDialog(
        repository: repository,
        bibleService: bibleService,
        onImportSuccess: onImportSuccess,
      ),
    );
  }

  @override
  State<ImportArchiveDialog> createState() => _ImportArchiveDialogState();
}

class _ImportArchiveDialogState extends State<ImportArchiveDialog> {
  int _activeTab = 0; // 0 = Files / Collections, 1 = Quick Paste Song
  final TextEditingController _pathController = TextEditingController();
  final TextEditingController _newCollectionController =
      TextEditingController();
  final TextEditingController _pasteTitleController = TextEditingController();
  final TextEditingController _pasteLyricsController = TextEditingController();

  List<File> _selectedFiles = [];
  ParsedSongBatch? _previewBatch;
  DuplicateSongPolicy _duplicatePolicy = DuplicateSongPolicy.update;
  String? _targetSongbookId; // null = Auto / New Collection
  bool _isImporting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _pathController.dispose();
    _newCollectionController.dispose();
    _pasteTitleController.dispose();
    _pasteLyricsController.dispose();
    super.dispose();
  }

  Future<void> _handleBrowseFiles() async {
    try {
      const group = XTypeGroup(
        label: 'Worship Songs & Collections',
        extensions: UniversalSongImporter.supportedExtensions,
      );
      final picked = await openFiles(acceptedTypeGroups: [group]);
      if (picked.isEmpty || !mounted) return;
      final files = picked.map((xf) => File(xf.path)).toList();
      setState(() {
        _selectedFiles = files;
        _pathController.text = files.length == 1
            ? files.first.path
            : '${files.length} files selected (${files.map((f) => p.basename(f.path)).take(3).join(', ')}${files.length > 3 ? '...' : ''})';
        _errorMessage = null;
      });
      await _loadPreview(files);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'File picker failed: $e');
      }
    }
  }

  Future<void> _loadPreview(List<File> files) async {
    if (files.isEmpty) return;
    // Skip preview for legacy .vpc (handled directly by VpcImporter)
    if (files.length == 1 &&
        p.extension(files.first.path).toLowerCase() == '.vpc') {
      setState(() {
        _previewBatch = ParsedSongBatch(
          format: DetectedSongFormat.videoPsalmVpc,
          suggestedCollectionTitle: p.basenameWithoutExtension(
            files.first.path,
          ),
          songs: const [],
        );
      });
      return;
    }
    try {
      final batch = await UniversalSongImporter.parseFilesForPreview(files);
      if (!mounted) return;
      setState(() {
        _previewBatch = batch;
        if (_newCollectionController.text.trim().isEmpty &&
            batch.suggestedCollectionTitle.isNotEmpty) {
          _newCollectionController.text = batch.suggestedCollectionTitle;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Preview error: $e');
    }
  }

  Future<void> _handleImportFiles() async {
    List<File> files = _selectedFiles;
    if (files.isEmpty) {
      final rawPath = _pathController.text.trim();
      if (rawPath.isEmpty) {
        setState(() => _errorMessage = 'Select one or more files to import.');
        return;
      }
      final file = File(rawPath);
      if (!file.existsSync()) {
        setState(() => _errorMessage = 'File not found: $rawPath');
        return;
      }
      files = [file];
    }

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    final result = await UniversalSongImporter.importFiles(
      files: files,
      database: widget.repository.database,
      bibleService: widget.bibleService,
      targetSongbookId: _targetSongbookId,
      newSongbookTitle: _targetSongbookId == null
          ? _newCollectionController.text.trim()
          : null,
      duplicatePolicy: _duplicatePolicy,
    );

    if (!mounted) return;
    if (!result.success) {
      setState(() {
        _isImporting = false;
        _errorMessage = result.errorMessage ?? 'Import failed.';
      });
      return;
    }

    Navigator.of(context).pop();
    widget.onImportSuccess();
    final skippedNote = result.skippedCount > 0
        ? ' (${result.skippedCount} skipped)'
        : '';
    StudioToastOverlay.show(
      context,
      'Imported ${result.importedCount} into "${result.songbookTitle}"$skippedNote',
    );
  }

  void _handleImportPasted() {
    final raw = _pasteLyricsController.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMessage = 'Paste song lyrics or ChordPro text first.');
      return;
    }

    final existingBooks = widget.repository.listSongBooks();
    final sbId = _targetSongbookId ??
        (existingBooks.isNotEmpty ? existingBooks.first.id : 'sb_my_songs');
    final sbTitle = _targetSongbookId != null
        ? existingBooks
            .firstWhere(
              (b) => b.id == _targetSongbookId,
              orElse: () => existingBooks.first,
            )
            .title
        : (_newCollectionController.text.trim().isNotEmpty
              ? _newCollectionController.text.trim()
              : 'My Songs');

    final result = UniversalSongImporter.importPastedText(
      rawText: raw,
      database: widget.repository.database,
      songbookId: sbId,
      songbookTitle: sbTitle,
      titleOverride: _pasteTitleController.text.trim().isNotEmpty
          ? _pasteTitleController.text.trim()
          : null,
      duplicatePolicy: _duplicatePolicy,
    );

    if (!result.success) {
      setState(() => _errorMessage = result.errorMessage ?? 'Import failed.');
      return;
    }

    Navigator.of(context).pop();
    widget.onImportSuccess();
    StudioToastOverlay.show(
      context,
      'Imported song into "${result.songbookTitle}"',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final existingBooks = widget.repository.listSongBooks();

    return StudioDialogFrame(
      title: 'Import Songs & Collections',
      maxWidth: 680,
      maxHeight: 620,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StudioButton(
            label: 'Cancel',
            dense: true,
            onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 8),
          StudioButton(
            label: _isImporting
                ? 'Importing...'
                : (_activeTab == 0 ? 'Import Now' : 'Import Pasted Song'),
            dense: true,
            variant: StudioButtonVariant.primary,
            onPressed: _isImporting
                ? null
                : (_activeTab == 0 ? _handleImportFiles : _handleImportPasted),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioSegmentedControl<int>(
            labels: const {
              0: 'Files & Collections',
              1: 'Quick Paste Song',
            },
            value: _activeTab,
            onChanged: (tab) => setState(() {
              _activeTab = tab;
              _errorMessage = null;
            }),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _activeTab == 0
                ? _buildFilesTab(colors, existingBooks)
                : _buildPasteTab(colors, existingBooks),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.emergencyRed.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: colors.emergencyRed.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                _errorMessage!,
                style: TextStyle(fontSize: 11.5, color: colors.emergencyRed),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilesTab(
    StudioThemeColors colors,
    List<SongBookSummary> existingBooks,
  ) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Supports open formats: Zestage (.zsongs / .json), ChordPro (.cho / .pro / .chopro), OpenLyrics (.xml), SongSelect / Text (.txt / .usr), OpenLP (.sqlite), batch .zip collections, and unencrypted .vpc.',
            style: TextStyle(
              fontSize: 11.5,
              color: colors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _pathController,
                  enabled: !_isImporting,
                  style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Choose files or paste a path...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
                    isDense: true,
                    filled: true,
                    fillColor: colors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: colors.borderLight),
                    ),
                  ),
                  onSubmitted: (path) {
                    final f = File(path.trim());
                    if (f.existsSync()) {
                      _selectedFiles = [f];
                      _loadPreview(_selectedFiles);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Browse Files...',
                dense: true,
                icon: Icons.folder_open_rounded,
                onPressed: _isImporting ? null : _handleBrowseFiles,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Target Collection + Duplicate Policy
          Row(
            children: [
              Expanded(
                child: StudioDropdown<String?>(
                  value: _targetSongbookId,
                  hint: const Text('Create New Collection'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('+ New Collection (from file)'),
                    ),
                    for (final sb in existingBooks)
                      DropdownMenuItem<String?>(
                        value: sb.id,
                        child: Text(
                          'Add to: ${sb.title} (${sb.songCount})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) => setState(() => _targetSongbookId = val),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StudioDropdown<DuplicateSongPolicy>(
                  value: _duplicatePolicy,
                  items: [
                    for (final pol in DuplicateSongPolicy.values)
                      DropdownMenuItem(value: pol, child: Text(pol.label)),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _duplicatePolicy = val);
                  },
                ),
              ),
            ],
          ),
          if (_targetSongbookId == null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _newCollectionController,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
              decoration: InputDecoration(
                hintText: 'New Collection Name (optional — auto-detected)',
                hintStyle: TextStyle(color: colors.textMuted, fontSize: 11.5),
                isDense: true,
                filled: true,
                fillColor: colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
              ),
            ),
          ],
          if (_previewBatch != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 15,
                        color: colors.lime,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_previewBatch!.format.label} • ${_previewBatch!.songs.length} ${_previewBatch!.songs.length == 1 ? 'song' : 'songs'} detected',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (_previewBatch!.songs.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    for (final song in _previewBatch!.songs.take(5))
                      Text(
                        '• ${song.title} (${song.verses.length} stanzas, Key: ${song.musicalKey})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                    if (_previewBatch!.songs.length > 5)
                      Text(
                        '…and ${_previewBatch!.songs.length - 5} more songs',
                        style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                  for (final warn in _previewBatch!.warnings.take(3))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Warning: $warn',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.accentAmber,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPasteTab(
    StudioThemeColors colors,
    List<SongBookSummary> existingBooks,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pasteTitleController,
                style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Song Title (auto-detected if blank)',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
                  isDense: true,
                  filled: true,
                  fillColor: colors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 210,
              child: StudioDropdown<String?>(
                value: _targetSongbookId,
                hint: const Text('My Songs'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Default Collection'),
                  ),
                  for (final sb in existingBooks)
                    DropdownMenuItem<String?>(
                      value: sb.id,
                      child: Text(sb.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (val) => setState(() => _targetSongbookId = val),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TextField(
            controller: _pasteLyricsController,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(
              fontFamily: 'Consolas, monospace',
              fontSize: 12.5,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText:
                  'Paste ChordPro ({title: ...}, [G]lyrics), OpenLyrics XML, or plain lyrics with Verse 1 / Chorus headers...',
              hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
              filled: true,
              fillColor: colors.card,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: colors.borderLight),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
