import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../core/utils/file_name_sanitizer.dart';
import '../../domain/models/song_models.dart';
import '../database/app_database.dart';
import '../database/bible_service.dart';
import 'song_parsers.dart';
import 'vpc_importer.dart';

/// Detected format of imported song file(s).
enum DetectedSongFormat {
  zestageJson,
  zestageBundle,
  chordPro,
  openLyrics,
  songSelectText,
  openLpSqlite,
  videoPsalmVpc,
  zipCollection,
  unknown;

  String get label => switch (this) {
    DetectedSongFormat.zestageJson => 'Zestage Open JSON',
    DetectedSongFormat.zestageBundle => 'Zestage Songbook (.zsongs)',
    DetectedSongFormat.chordPro => 'ChordPro',
    DetectedSongFormat.openLyrics => 'OpenLyrics XML',
    DetectedSongFormat.songSelectText => 'SongSelect / Plain Text',
    DetectedSongFormat.openLpSqlite => 'OpenLP SQLite Database',
    DetectedSongFormat.videoPsalmVpc => 'VideoPsalm Archive (.vpc)',
    DetectedSongFormat.zipCollection => 'ZIP Song Collection',
    DetectedSongFormat.unknown => 'Unknown Format',
  };
}

/// Preview payload parsed before committing to SQLite.
class ParsedSongBatch {
  final DetectedSongFormat format;
  final String suggestedCollectionTitle;
  final List<SongItem> songs;
  final List<String> warnings;

  const ParsedSongBatch({
    required this.format,
    required this.suggestedCollectionTitle,
    required this.songs,
    this.warnings = const [],
  });
}

/// Result of importing one or more songs / collections into SQLite.
class UniversalSongImportResult {
  final bool success;
  final DetectedSongFormat format;
  final String songbookId;
  final String songbookTitle;
  final int importedCount;
  final int skippedCount;
  final List<String> warnings;
  final String? errorMessage;

  const UniversalSongImportResult({
    required this.success,
    required this.format,
    required this.songbookId,
    required this.songbookTitle,
    required this.importedCount,
    this.skippedCount = 0,
    this.warnings = const [],
    this.errorMessage,
  });

  factory UniversalSongImportResult.failure(String message) {
    return UniversalSongImportResult(
      success: false,
      format: DetectedSongFormat.unknown,
      songbookId: '',
      songbookTitle: '',
      importedCount: 0,
      errorMessage: message,
    );
  }
}

/// Universal importer & exporter supporting single songs and collections across
/// open worship formats: `.zsongs`/`.json`, ChordPro (`.cho`/`.pro`/`.chopro`),
/// OpenLyrics (`.xml`), SongSelect/Text (`.txt`/`.usr`), OpenLP (`.sqlite`),
/// `.zip` bundles, and legacy `.vpc`.
abstract final class UniversalSongImporter {
  static const List<String> supportedExtensions = [
    'zsongs',
    'json',
    'cho',
    'pro',
    'chopro',
    'crd',
    'chordpro',
    'xml',
    'txt',
    'usr',
    'sqlite',
    'zip',
    'vpc',
  ];

  /// Parses one or more files into a [ParsedSongBatch] for preview or import.
  static Future<ParsedSongBatch> parseFilesForPreview(List<File> files) async {
    if (files.isEmpty) {
      return const ParsedSongBatch(
        format: DetectedSongFormat.unknown,
        suggestedCollectionTitle: 'My Songs',
        songs: [],
      );
    }

    final songs = <SongItem>[];
    final warnings = <String>[];
    DetectedSongFormat primaryFormat = DetectedSongFormat.unknown;
    String suggestedTitle = p.basenameWithoutExtension(files.first.path);

    for (final file in files) {
      final ext = p.extension(file.path).toLowerCase().replaceFirst('.', '');
      if (ext == 'sqlite') {
        primaryFormat = DetectedSongFormat.openLpSqlite;
        try {
          final parsed = _parseOpenLpSqlite(file);
          songs.addAll(parsed.songs);
          if (parsed.suggestedCollectionTitle.isNotEmpty) {
            suggestedTitle = parsed.suggestedCollectionTitle;
          }
        } catch (e) {
          warnings.add('${p.basename(file.path)}: $e');
        }
        continue;
      }

      final bytes = await file.readAsBytes();
      final batch = await Isolate.run(
        () => _parseSingleFileBytes(bytes, file.path),
      );
      if (primaryFormat == DetectedSongFormat.unknown) {
        primaryFormat = batch.format;
      }
      if (files.length == 1 && batch.suggestedCollectionTitle.isNotEmpty) {
        suggestedTitle = batch.suggestedCollectionTitle;
      }
      songs.addAll(batch.songs);
      warnings.addAll(batch.warnings);
    }

    if (files.length > 1) {
      suggestedTitle = 'Imported Collection (${songs.length} Songs)';
    }

    return ParsedSongBatch(
      format: primaryFormat,
      suggestedCollectionTitle: suggestedTitle,
      songs: songs,
      warnings: warnings,
    );
  }

  /// Imports one or more song files / collections into [database].
  static Future<UniversalSongImportResult> importFiles({
    required List<File> files,
    required AppDatabase database,
    required BibleService bibleService,
    String? targetSongbookId,
    String? newSongbookTitle,
    String? songbookAbbreviation,
    String? songbookDescription,
    String? songbookCopyright,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  }) async {
    if (files.isEmpty) {
      return UniversalSongImportResult.failure('No files selected.');
    }

    // Legacy .vpc single file: delegate directly to VpcImporter (handles both Bibles & Songbooks)
    if (files.length == 1 &&
        p.extension(files.first.path).toLowerCase() == '.vpc') {
      final res = await VpcImporter.importFile(
        file: files.first,
        database: database,
        bibleService: bibleService,
      );
      if (!res.success) {
        return UniversalSongImportResult.failure(
          res.errorMessage ?? 'Failed to import .vpc archive.',
        );
      }
      return UniversalSongImportResult(
        success: true,
        format: DetectedSongFormat.videoPsalmVpc,
        songbookId: 'sb_${res.abbreviation.toLowerCase()}',
        songbookTitle: res.title,
        importedCount: res.itemCount,
      );
    }

    try {
      final batch = await parseFilesForPreview(files);
      if (batch.songs.isEmpty) {
        final detail = batch.warnings.isNotEmpty
            ? batch.warnings.first
            : 'No songs could be parsed from the selected file(s).';
        return UniversalSongImportResult.failure(detail);
      }

      final hasExplicitTarget =
          targetSongbookId != null && targetSongbookId.trim().isNotEmpty;
      final hasExplicitMetadata =
          (newSongbookTitle != null && newSongbookTitle.trim().isNotEmpty) ||
          (songbookAbbreviation != null &&
              songbookAbbreviation.trim().isNotEmpty);

      final sbTitle = (newSongbookTitle != null &&
              newSongbookTitle.trim().isNotEmpty)
          ? newSongbookTitle.trim()
          : (batch.suggestedCollectionTitle.isNotEmpty
                ? batch.suggestedCollectionTitle
                : 'Imported Songs');
      final sbId = hasExplicitTarget
          ? targetSongbookId.trim()
          : _slugId(sbTitle);
      final sbAbbrev = (songbookAbbreviation != null &&
              songbookAbbreviation.trim().isNotEmpty)
          ? songbookAbbreviation.trim()
          : _abbrev(sbTitle);

      final batchResult = database.upsertSongsBatch(
        songbookId: sbId,
        abbreviation: sbAbbrev,
        title: sbTitle,
        description: songbookDescription,
        copyright: songbookCopyright,
        sourceFile: files.first.path,
        songs: batch.songs,
        duplicatePolicy: duplicatePolicy,
        updateExistingSongbookMetadata:
            !hasExplicitTarget || hasExplicitMetadata,
      );

      return UniversalSongImportResult(
        success: true,
        format: batch.format,
        songbookId: sbId,
        songbookTitle: sbTitle,
        importedCount: batchResult.importedCount,
        skippedCount: batchResult.skippedCount,
        warnings: batch.warnings,
      );
    } catch (e) {
      return UniversalSongImportResult.failure(e.toString());
    }
  }

  /// Parses pasted ChordPro, OpenLyrics, JSON, or plain-text lyrics and inserts into [database].
  static SongItem parsePastedText(String rawText, {String? titleOverride}) {
    final trimmed = rawText.trim();
    if (trimmed.startsWith('{') && trimmed.contains('"verses"')) {
      final collection = ZestageSongFormat.parseJson(
        trimmed,
        fallbackTitle: titleOverride,
      );
      final song = collection.songs.first;
      return titleOverride != null && titleOverride.trim().isNotEmpty
          ? song.copyWith(title: titleOverride.trim())
          : song;
    }
    if (OpenLyricsParser.looksLikeOpenLyrics(trimmed)) {
      return OpenLyricsParser.parse(trimmed, fallbackTitle: titleOverride);
    }
    if (ChordProParser.looksLikeChordPro(trimmed)) {
      return ChordProParser.parse(trimmed, fallbackTitle: titleOverride);
    }
    return PlainTextSongParser.parse(trimmed, fallbackTitle: titleOverride);
  }

  static UniversalSongImportResult importPastedText({
    required String rawText,
    required AppDatabase database,
    required String songbookId,
    String? songbookTitle,
    String? titleOverride,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  }) {
    if (rawText.trim().isEmpty) {
      return UniversalSongImportResult.failure('Pasted song text is empty.');
    }
    try {
      final song = parsePastedText(rawText, titleOverride: titleOverride);
      final title = songbookTitle ?? 'My Songs';
      database.upsertSongBook(
        id: songbookId,
        abbreviation: _abbrev(title),
        title: title,
      );
      final rowId = database.upsertSong(
        songbookId: songbookId,
        song: song,
        duplicatePolicy: duplicatePolicy,
      );
      return UniversalSongImportResult(
        success: true,
        format: ChordProParser.looksLikeChordPro(rawText)
            ? DetectedSongFormat.chordPro
            : DetectedSongFormat.songSelectText,
        songbookId: songbookId,
        songbookTitle: title,
        importedCount: rowId == -1 ? 0 : 1,
        skippedCount: rowId == -1 ? 1 : 0,
      );
    } catch (e) {
      return UniversalSongImportResult.failure(e.toString());
    }
  }

  /// Exports a [SongBookCollection] to `.json` or `.zsongs` (unencrypted ZIP).
  static Future<void> exportCollectionToFile({
    required SongBookCollection collection,
    required File targetFile,
    bool? asZip,
  }) async {
    final jsonText = ZestageSongFormat.encodeCollection(collection);
    final useZip =
        asZip ?? p.extension(targetFile.path).toLowerCase() == '.zsongs';
    if (useZip) {
      final archive = Archive();
      final bytes = utf8.encode(jsonText);
      archive.addFile(ArchiveFile('songbook.json', bytes.length, bytes));
      final encoded = ZipEncoder().encode(archive);
      await targetFile.writeAsBytes(encoded, flush: true);
    } else {
      await targetFile.writeAsString(jsonText, flush: true);
    }
  }

  /// Exports a single [SongItem] to a standard ChordPro `.cho` file.
  static Future<void> exportSongToChordPro({
    required SongItem song,
    required File targetFile,
  }) async {
    final content = ZestageSongFormat.encodeChordPro(song);
    await targetFile.writeAsString(content, flush: true);
  }

  static ParsedSongBatch _parseSingleFileBytes(
    List<int> rawBytes,
    String filePath,
  ) {
    final ext = p.extension(filePath).toLowerCase().replaceFirst('.', '');
    final baseName = p.basenameWithoutExtension(filePath);

    // ZIP-based bundles (.zsongs, .zip)
    if (isZipBytes(rawBytes) && (ext == 'zsongs' || ext == 'zip')) {
      if (_isZipEncrypted(rawBytes)) {
        return ParsedSongBatch(
          format: DetectedSongFormat.zipCollection,
          suggestedCollectionTitle: baseName,
          songs: const [],
          warnings: [
            '${p.basename(filePath)} is password-encrypted and cannot be read.',
          ],
        );
      }
      final archive = ZipDecoder().decodeBytes(rawBytes);
      final songs = <SongItem>[];
      final warnings = <String>[];
      String collectionTitle = baseName;

      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final entryExt = p
            .extension(entry.name)
            .toLowerCase()
            .replaceFirst('.', '');
        if (!const {
          'json',
          'cho',
          'pro',
          'chopro',
          'crd',
          'chordpro',
          'xml',
          'txt',
          'usr',
        }.contains(entryExt)) {
          continue;
        }
        try {
          final text = utf8.decode(
            entry.content as List<int>,
            allowMalformed: true,
          );
          final parsed = _parseTextByExt(
            text,
            entryExt,
            p.basenameWithoutExtension(entry.name),
          );
          songs.addAll(parsed.songs);
          if (entry.name.toLowerCase() == 'songbook.json' &&
              parsed.suggestedCollectionTitle.isNotEmpty) {
            collectionTitle = parsed.suggestedCollectionTitle;
          }
        } catch (e) {
          warnings.add('${entry.name}: $e');
        }
      }

      return ParsedSongBatch(
        format: ext == 'zsongs'
            ? DetectedSongFormat.zestageBundle
            : DetectedSongFormat.zipCollection,
        suggestedCollectionTitle: collectionTitle,
        songs: songs,
        warnings: warnings,
      );
    }

    final text = utf8.decode(rawBytes, allowMalformed: true);
    return _parseTextByExt(text, ext, baseName);
  }

  static ParsedSongBatch _parseTextByExt(
    String text,
    String ext,
    String fallbackTitle,
  ) {
    switch (ext) {
      case 'json':
        final trimmed = text.trim();
        // Support both strict Zestage JSON and relaxed VideoPsalm JSON
        try {
          final col = ZestageSongFormat.parseJson(
            trimmed,
            fallbackTitle: fallbackTitle,
          );
          return ParsedSongBatch(
            format: DetectedSongFormat.zestageJson,
            suggestedCollectionTitle: col.title,
            songs: col.songs,
          );
        } catch (_) {
          final normalized = VpcImporter.normalizeVideoPsalmJson(trimmed);
          final col = ZestageSongFormat.parseJson(
            normalized,
            fallbackTitle: fallbackTitle,
          );
          return ParsedSongBatch(
            format: DetectedSongFormat.zestageJson,
            suggestedCollectionTitle: col.title,
            songs: col.songs,
          );
        }
      case 'cho':
      case 'pro':
      case 'chopro':
      case 'crd':
      case 'chordpro':
        return ParsedSongBatch(
          format: DetectedSongFormat.chordPro,
          suggestedCollectionTitle: 'ChordPro Songs',
          songs: [ChordProParser.parse(text, fallbackTitle: fallbackTitle)],
        );
      case 'xml':
        return ParsedSongBatch(
          format: DetectedSongFormat.openLyrics,
          suggestedCollectionTitle: 'OpenLyrics Songs',
          songs: [OpenLyricsParser.parse(text, fallbackTitle: fallbackTitle)],
        );
      case 'txt':
      case 'usr':
        if (ChordProParser.looksLikeChordPro(text)) {
          return ParsedSongBatch(
            format: DetectedSongFormat.chordPro,
            suggestedCollectionTitle: 'ChordPro Songs',
            songs: [ChordProParser.parse(text, fallbackTitle: fallbackTitle)],
          );
        }
        return ParsedSongBatch(
          format: DetectedSongFormat.songSelectText,
          suggestedCollectionTitle: 'Imported Lyrics',
          songs: [
            PlainTextSongParser.parse(text, fallbackTitle: fallbackTitle),
          ],
        );
      default:
        // Auto-detect by content
        if (OpenLyricsParser.looksLikeOpenLyrics(text)) {
          return ParsedSongBatch(
            format: DetectedSongFormat.openLyrics,
            suggestedCollectionTitle: 'OpenLyrics Songs',
            songs: [OpenLyricsParser.parse(text, fallbackTitle: fallbackTitle)],
          );
        }
        if (ChordProParser.looksLikeChordPro(text)) {
          return ParsedSongBatch(
            format: DetectedSongFormat.chordPro,
            suggestedCollectionTitle: 'ChordPro Songs',
            songs: [ChordProParser.parse(text, fallbackTitle: fallbackTitle)],
          );
        }
        return ParsedSongBatch(
          format: DetectedSongFormat.songSelectText,
          suggestedCollectionTitle: 'Imported Lyrics',
          songs: [
            PlainTextSongParser.parse(text, fallbackTitle: fallbackTitle),
          ],
        );
    }
  }

  /// Reads an OpenLP SQLite database (`.sqlite`) directly via `sqlite3`.
  static ParsedSongBatch _parseOpenLpSqlite(File file) {
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select(
        'SELECT id, title, lyrics, copyright, ccli_number FROM songs ORDER BY title COLLATE NOCASE ASC;',
      );
      final songs = <SongItem>[];
      for (final row in rows) {
        final title = (row['title'] as String? ?? 'Untitled').trim();
        final lyricsXml = (row['lyrics'] as String? ?? '').trim();
        final copyright = (row['copyright'] as String? ?? 'Public Domain')
            .trim();
        final ccli = (row['ccli_number'] as String?)?.trim();

        SongItem parsed;
        if (lyricsXml.contains('<lyrics')) {
          parsed = OpenLyricsParser.parse(
            '<song><properties><titles><title>$title</title></titles></properties>$lyricsXml</song>',
            fallbackTitle: title,
          );
        } else {
          parsed = PlainTextSongParser.parse(lyricsXml, fallbackTitle: title);
        }

        songs.add(
          parsed.copyWith(
            id: 'olp_${row['id']}',
            title: title,
            copyright: copyright.isEmpty ? 'Public Domain' : copyright,
            ccliNumber: (ccli != null && ccli.isNotEmpty) ? ccli : null,
          ),
        );
      }

      return ParsedSongBatch(
        format: DetectedSongFormat.openLpSqlite,
        suggestedCollectionTitle:
            'OpenLP (${p.basenameWithoutExtension(file.path)})',
        songs: songs,
      );
    } finally {
      db.close();
    }
  }

  /// Returns `true` if [bytes] begins with the standard ZIP local-file magic
  /// header (`PK\x03\x04`).
  static bool isZipBytes(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;

  static bool _isZipEncrypted(List<int> bytes) =>
      bytes.length >= 8 && (bytes[6] & 0x01) != 0;

  static String _slugId(String title) {
    final slug = FileNameSanitizer.sanitize(title, fallback: '');
    return 'sb_${slug.isEmpty ? DateTime.now().microsecondsSinceEpoch : slug}';
  }

  static String _abbrev(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'SB';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length.clamp(1, 4))
          .toUpperCase();
    }
    return parts.take(4).map((p) => p[0].toUpperCase()).join();
  }
}
