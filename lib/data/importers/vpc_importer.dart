import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../../domain/models/bible_models.dart';
import '../../domain/models/song_models.dart';
import '../database/app_database.dart';
import '../database/bible_service.dart';

enum ImportedContentType {
  songBook,
  bible,
  unknown,
}

class ImportResult {
  final bool success;
  final ImportedContentType contentType;
  final String title;
  final String abbreviation;
  final int itemCount;
  final int durationMs;
  final String? errorMessage;

  const ImportResult({
    required this.success,
    required this.contentType,
    required this.title,
    required this.abbreviation,
    required this.itemCount,
    required this.durationMs,
    this.errorMessage,
  });

  factory ImportResult.failure(String message) {
    return ImportResult(
      success: false,
      contentType: ImportedContentType.unknown,
      title: '',
      abbreviation: '',
      itemCount: 0,
      durationMs: 0,
      errorMessage: message,
    );
  }
}

/// DTO passed between isolates during background archive parsing.
class _ParsedArchiveData {
  final ImportedContentType contentType;
  final String id;
  final String abbreviation;
  final String title;
  final String? author;
  final String? copyright;
  final List<SongItem> songs;
  final BibleVersion? bibleVersion;

  _ParsedArchiveData({
    required this.contentType,
    required this.id,
    required this.abbreviation,
    required this.title,
    this.author,
    this.copyright,
    this.songs = const [],
    this.bibleVersion,
  });
}

/// Background Isolate importer for legacy VideoPsalm (`.vpc` / `.json`) archives.
///
/// Converts relaxed `VideoPsalmJSon` into strict RFC 8259 JSON, batch-inserts
/// Songbooks into SQLite3 + FTS5, and saves Bible versions as discrete physical
/// files on disk per VideoPsalm storage architecture.
abstract final class VpcImporter {
  /// Imports a `.vpc` or `.json` file in a background Isolate.
  static Future<ImportResult> importFile({
    required File file,
    required AppDatabase database,
    required BibleService bibleService,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final bytes = await file.readAsBytes();
      final parsed = await Isolate.run(() => _parseArchiveBytes(bytes, file.path));

      stopwatch.stop();

      if (parsed.contentType == ImportedContentType.songBook) {
        database.insertSongBook(
          id: parsed.id,
          abbreviation: parsed.abbreviation,
          title: parsed.title,
          author: parsed.author,
          copyright: parsed.copyright,
          sourceFile: file.path,
          songs: parsed.songs,
        );

        return ImportResult(
          success: true,
          contentType: ImportedContentType.songBook,
          title: parsed.title,
          abbreviation: parsed.abbreviation,
          itemCount: parsed.songs.length,
          durationMs: stopwatch.elapsedMilliseconds,
        );
      } else if (parsed.contentType == ImportedContentType.bible &&
          parsed.bibleVersion != null) {
        // Physical file storage for Bibles (VideoPsalm specification)
        final saved = await bibleService.saveBibleVersion(parsed.bibleVersion!);
        database.registerBibleMetadata(saved);

        return ImportResult(
          success: true,
          contentType: ImportedContentType.bible,
          title: parsed.title,
          abbreviation: parsed.abbreviation,
          itemCount: parsed.bibleVersion!.totalVerses,
          durationMs: stopwatch.elapsedMilliseconds,
        );
      }

      return ImportResult.failure('Unsupported or unparsed content in archive');
    } catch (e, stack) {
      debugPrint('VpcImporter failed: $e\n$stack');
      return ImportResult.failure(e.toString());
    }
  }

  /// Worker method executed inside a background Isolate.
  static _ParsedArchiveData _parseArchiveBytes(Uint8List rawBytes, String sourcePath) {
    String jsonString;

    // 1. Check for ZIP signature (PK\x03\x04)
    if (rawBytes.length >= 4 &&
        rawBytes[0] == 0x50 &&
        rawBytes[1] == 0x4B &&
        rawBytes[2] == 0x03 &&
        rawBytes[3] == 0x04) {
      // Detect password-encrypted ZIP archives (general-purpose bit flag bit 0)
      if (rawBytes.length >= 8 && (rawBytes[6] & 0x01) != 0) {
        throw const FormatException(
          'This .vpc archive is password-protected and cannot be read without decryption. '
          'Try importing ChordPro (.cho), OpenLyrics (.xml), SongSelect (.txt), OpenLP (.sqlite), or Zestage (.zsongs/.json) instead.',
        );
      }
      final archive = ZipDecoder().decodeBytes(rawBytes);
      final jsonArchiveFile = archive.files.firstWhere(
        (f) => f.name.endsWith('.json') || !f.name.contains('.'),
        orElse: () => archive.files.first,
      );
      jsonString = utf8.decode(jsonArchiveFile.content as List<int>, allowMalformed: true);
    } else {
      jsonString = utf8.decode(rawBytes, allowMalformed: true);
    }

    // 2. Normalize VideoPsalmJSon (unquoted keys)
    final strictJson = normalizeVideoPsalmJson(jsonString);
    final dynamic root = jsonDecode(strictJson);

    if (root is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object at archive root');
    }

    // 3. Detect if Bible or SongBook
    final hasBooks = root.containsKey('Books') ||
        root.containsKey('books') ||
        root.containsKey('Testaments') ||
        root.containsKey('testaments');

    if (hasBooks) {
      return _parseBibleData(root, sourcePath);
    } else {
      return _parseSongBookData(root, sourcePath);
    }
  }

  /// Normalizes relaxed `VideoPsalmJSon` syntax (unquoted keys) into strict RFC 8259 JSON.
  static String normalizeVideoPsalmJson(String relaxedJson) {
    // Matches unquoted identifiers preceding a colon: { Guid: "...", Text: 123 }
    final unquotedKeyRegex = RegExp(r'([{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:');
    return relaxedJson.replaceAllMapped(
      unquotedKeyRegex,
      (match) => '${match.group(1)}"${match.group(2)}":',
    );
  }

  static _ParsedArchiveData _parseSongBookData(
    Map<String, dynamic> root,
    String sourcePath,
  ) {
    final title = (root['Text'] ??
            root['Title'] ??
            root['title'] ??
            root['text'] ??
            'Imported Songbook')
        .toString();
    final abbrev = (root['Abbreviation'] ??
            root['abbreviation'] ??
            root['ShortName'] ??
            title.split(' ').first)
        .toString();
    final id = (root['Guid'] ?? root['guid'] ?? root['id'] ?? 'sb_${abbrev.toLowerCase()}')
        .toString();
    final author = (root['Author'] ?? root['author'])?.toString();
    final copyright = (root['Copyright'] ?? root['copyright'])?.toString();

    final rawSongs = (root['Songs'] ??
            root['songs'] ??
            root['Items'] ??
            root['items'] ??
            []) as List<dynamic>;

    final songs = <SongItem>[];
    for (var i = 0; i < rawSongs.length; i++) {
      final s = rawSongs[i];
      if (s is! Map<String, dynamic>) continue;

      final sTitle = (s['Text'] ?? s['Title'] ?? s['title'] ?? 'Song ${i + 1}').toString();
      final sAuthor = (s['Author'] ?? s['author'] ?? author ?? 'Unknown').toString();
      final sCopy = (s['Copyright'] ?? s['copyright'] ?? copyright ?? 'Public Domain').toString();
      final sCcli = (s['CCLI'] ?? s['ccli'])?.toString();
      final sKey = (s['Tonality'] ?? s['tonality'] ?? 'G').toString();
      final sNum = s['ID'] as int? ?? s['Number'] as int? ?? (i + 1);

      final rawVerses = (s['SongSlides'] ??
              s['songSlides'] ??
              s['Verses'] ??
              s['verses'] ??
              s['Items'] ??
              []) as List<dynamic>;

      final verses = <SongVerseItem>[];
      for (var vIdx = 0; vIdx < rawVerses.length; vIdx++) {
        final v = rawVerses[vIdx];
        if (v is! Map<String, dynamic>) continue;

        final rawTag = (v['Tag'] ?? v['tag'] ?? 'V${vIdx + 1}').toString();
        final rawLyrics = (v['Lyrics'] ??
                v['lyrics'] ??
                v['Text'] ??
                v['text'] ??
                '')
            .toString();

        verses.add(
          SongVerseItem(
            id: 'v_${i}_$vIdx',
            tag: rawTag,
            label: rawTag.startsWith('V') ? 'Verse ${rawTag.replaceFirst('V', '')}' : rawTag,
            rawLyrics: rawLyrics,
          ),
        );
      }

      songs.add(
        SongItem(
          id: '${id}_$i',
          number: sNum,
          title: sTitle,
          author: sAuthor,
          copyright: sCopy,
          ccliNumber: sCcli,
          musicalKey: sKey,
          verses: verses,
        ),
      );
    }

    return _ParsedArchiveData(
      contentType: ImportedContentType.songBook,
      id: id,
      abbreviation: abbrev,
      title: title,
      author: author,
      copyright: copyright,
      songs: songs,
    );
  }

  static _ParsedArchiveData _parseBibleData(
    Map<String, dynamic> root,
    String sourcePath,
  ) {
    final title = (root['Text'] ??
            root['Name'] ??
            root['name'] ??
            root['Title'] ??
            'Imported Bible')
        .toString();
    final abbrev = (root['Abbreviation'] ??
            root['abbreviation'] ??
            title.split(' ').first)
        .toString();
    final id = (root['Guid'] ??
            root['guid'] ??
            root['id'] ??
            abbrev.toLowerCase())
        .toString();
    final lang = (root['Language'] ?? root['language'] ?? 'en').toString();
    final copyright =
        (root['Copyright'] ?? root['copyright'] ?? 'Public Domain').toString();

    final books = <BibleBookData>[];

    // VideoPsalm bibles sometimes group books inside Testaments
    final List<dynamic> bookList = [];
    if (root.containsKey('Testaments') || root.containsKey('testaments')) {
      final testaments = (root['Testaments'] ?? root['testaments']) as List<dynamic>;
      for (final t in testaments) {
        if (t is Map<String, dynamic>) {
          final bList = (t['Books'] ?? t['books'] ?? t['Items'] ?? []) as List<dynamic>;
          bookList.addAll(bList);
        }
      }
    } else {
      final bList = (root['Books'] ?? root['books'] ?? root['Items'] ?? []) as List<dynamic>;
      bookList.addAll(bList);
    }

    for (var bIdx = 0; bIdx < bookList.length; bIdx++) {
      final b = bookList[bIdx];
      if (b is! Map<String, dynamic>) continue;

      final bName = (b['Text'] ?? b['Name'] ?? b['name'] ?? 'Book ${bIdx + 1}').toString();
      final resolvedBookNum = CanonicalBibleBooks.resolveBookNumber(bName) ?? (bIdx + 1);
      final bAbbrev = (b['Abbreviation'] ?? b['abbreviation'] ?? bName).toString();

      final chaptersMap = <int, Map<int, String>>{};
      final rawChapters = (b['Chapters'] ?? b['chapters'] ?? b['Items'] ?? []) as List<dynamic>;

      for (var cIdx = 0; cIdx < rawChapters.length; cIdx++) {
        final c = rawChapters[cIdx];
        if (c is! Map<String, dynamic>) continue;

        final chapNum = c['ID'] as int? ?? c['Number'] as int? ?? (cIdx + 1);
        final versesMap = <int, String>{};
        final rawVerses = (c['Verses'] ?? c['verses'] ?? c['Items'] ?? []) as List<dynamic>;

        for (var vIdx = 0; vIdx < rawVerses.length; vIdx++) {
          final v = rawVerses[vIdx];
          if (v is! Map<String, dynamic>) continue;

          final verseNum = v['ID'] as int? ?? v['Number'] as int? ?? (vIdx + 1);
          final verseText = (v['Text'] ?? v['text'] ?? '').toString();
          versesMap[verseNum] = verseText;
        }

        chaptersMap[chapNum] = versesMap;
      }

      books.add(
        BibleBookData(
          bookNumber: resolvedBookNum,
          name: bName,
          abbreviation: bAbbrev,
          chapters: chaptersMap,
        ),
      );
    }

    final bible = BibleVersion(
      id: id,
      abbreviation: abbrev,
      name: title,
      language: lang,
      copyright: copyright,
      filePath: sourcePath,
      books: books,
    );

    return _ParsedArchiveData(
      contentType: ImportedContentType.bible,
      id: id,
      abbreviation: abbrev,
      title: title,
      copyright: copyright,
      bibleVersion: bible,
    );
  }
}
