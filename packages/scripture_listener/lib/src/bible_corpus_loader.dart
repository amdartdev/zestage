import 'dart:convert';
import 'dart:io';

import 'quote_matcher.dart';

/// Metadata + parsed verses loaded from a Zestage Bible JSON file.
class LoadedBibleCorpus {
  final String translationId;
  final String translationName;
  final String sourcePath;
  final List<IndexedBibleVerse> verses;

  const LoadedBibleCorpus({
    required this.translationId,
    required this.translationName,
    required this.sourcePath,
    required this.verses,
  });
}

/// Loads Zestage / `bible_json_db` JSON translations into [IndexedBibleVerse]
/// lists for full-Bible indirect quote matching and exact-reference previews.
class BibleCorpusLoader {
  static const List<String> _preferredTranslationOrder = [
    'nkjv',
    'esv',
    'kjv',
    'niv',
    'nlt',
    'nasb',
    'asv',
    'web',
    'amp',
  ];

  /// Loads a Bible JSON file from [filePath].
  ///
  /// Supports both Zestage schema v1 (`{"books": [{"name": ..., "chapters": {"1": {"1": "..."}}}]}`)
  /// and flat book-map JSON (`{"Genesis": {"1": {"1": "..."}}}`).
  static LoadedBibleCorpus loadFromFile(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw FileSystemException('Bible JSON file not found', filePath);
    }
    final raw = file.readAsStringSync();
    return loadFromJsonString(raw, sourcePath: file.absolute.path);
  }

  /// Parses a Bible JSON string into a [LoadedBibleCorpus].
  static LoadedBibleCorpus loadFromJsonString(
    String jsonText, {
    String sourcePath = '<memory>',
  }) {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object at Bible root.');
    }

    final id = (decoded['id'] ?? decoded['abbreviation'] ?? 'bible')
        .toString()
        .trim();
    final name = (decoded['name'] ?? decoded['abbreviation'] ?? id)
        .toString()
        .trim();

    final verses = <IndexedBibleVerse>[];

    final booksField = decoded['books'];
    if (booksField is List) {
      for (final rawBook in booksField) {
        if (rawBook is! Map<String, dynamic>) continue;
        final bookName = _canonicalBookName(
          (rawBook['name'] ?? rawBook['book'] ?? '').toString().trim(),
        );
        if (bookName.isEmpty) continue;
        final chapters = rawBook['chapters'];
        _extractChapters(bookName, chapters, verses);
      }
    } else {
      // Fallback: flat map { "Genesis": { "1": { "1": "In the beginning..." } } }
      for (final entry in decoded.entries) {
        if (entry.value is! Map<String, dynamic>) continue;
        final bookName = _canonicalBookName(entry.key.trim());
        if (bookName.isEmpty) continue;
        _extractChapters(bookName, entry.value, verses);
      }
    }

    return LoadedBibleCorpus(
      translationId: id,
      translationName: name,
      sourcePath: sourcePath,
      verses: verses,
    );
  }

  /// Automatically discovers installed full Zestage Bible JSON files on this
  /// machine (e.g. `%APPDATA%\Zestage Open Source Project\Zestage\bibles`).
  ///
  /// Excludes `manifest.json` and tiny stub files (< 100 KB), sorting preferred
  /// English translations (NKJV, ESV, KJV, NIV, etc.) first.
  static List<File> discoverInstalledBibleFiles() {
    final candidateDirs = <Directory>[];

    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        candidateDirs.addAll([
          Directory('$appData\\Zestage Open Source Project\\Zestage\\bibles'),
          Directory('$appData\\com.example\\Zestage\\bibles'),
          Directory('$appData\\Zestage\\bibles'),
        ]);
      }
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        candidateDirs.addAll([
          Directory(
            '$home/Library/Application Support/Zestage Open Source Project/Zestage/bibles',
          ),
          Directory(
            '$home/Library/Application Support/com.example.zestage/bibles',
          ),
        ]);
      }
    } else {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        candidateDirs.add(Directory('$home/.local/share/zestage/bibles'));
      }
    }

    // Also check local workspace fallbacks
    candidateDirs.addAll([
      Directory('.zestage_bibles'),
      Directory('../../.zestage_bibles'),
    ]);

    final found = <File>[];
    final seenPaths = <String>{};
    for (final dir in candidateDirs) {
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final lowerName = entity.uri.pathSegments.last.toLowerCase();
        if (!lowerName.endsWith('.json') || lowerName == 'manifest.json') {
          continue;
        }
        // Skip partial/stub files (a full Bible JSON is typically 3-6 MB)
        if (entity.lengthSync() < 100 * 1024) continue;
        final abs = entity.absolute.path;
        if (seenPaths.add(abs.toLowerCase())) {
          found.add(entity);
        }
      }
    }

    int preferenceRank(File f) {
      final base = f.uri.pathSegments.last
          .toLowerCase()
          .replaceAll('.json', '');
      final idx = _preferredTranslationOrder.indexOf(base);
      return idx >= 0 ? idx : _preferredTranslationOrder.length + 1;
    }

    found.sort((a, b) {
      final cmp = preferenceRank(a).compareTo(preferenceRank(b));
      if (cmp != 0) return cmp;
      return b.lengthSync().compareTo(a.lengthSync());
    });
    return found;
  }

  static void _extractChapters(
    String bookName,
    Object? chaptersObj,
    List<IndexedBibleVerse> out,
  ) {
    if (chaptersObj is Map) {
      for (final chEntry in chaptersObj.entries) {
        final chapter = int.tryParse(chEntry.key.toString());
        if (chapter == null || chapter <= 0) continue;
        final versesObj = chEntry.value;
        if (versesObj is Map) {
          for (final vEntry in versesObj.entries) {
            final verse = int.tryParse(vEntry.key.toString());
            if (verse == null || verse <= 0) continue;
            final text = vEntry.value?.toString().trim() ?? '';
            if (text.isEmpty) continue;
            out.add(IndexedBibleVerse(
              book: bookName,
              chapter: chapter,
              verse: verse,
              text: text,
            ));
          }
        }
      }
    }
  }

  static String _canonicalBookName(String raw) {
    switch (raw.toLowerCase()) {
      case 'psalm':
        return 'Psalms';
      case 'song of songs':
      case 'canticles':
        return 'Song of Solomon';
      case 'revelations':
        return 'Revelation';
      default:
        return raw;
    }
  }
}
