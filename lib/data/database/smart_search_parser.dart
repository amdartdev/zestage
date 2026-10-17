import '../../domain/models/bible_models.dart';
import '../../domain/models/song_models.dart';
import 'bible_service.dart';
import 'app_database.dart';

enum SearchIntentType {
  scriptureReference,
  songNumber,
  fullTextSearch,
}

/// Represents the analyzed intent and structured parameters of a user's search query.
class ParsedSearchQuery {
  final SearchIntentType type;
  final String rawQuery;
  final int? bookNumber;
  final String? bookName;
  final int? chapter;
  final int? startVerse;
  final int? endVerse;
  final int? songNumber;
  final String? ftsQuery;

  const ParsedSearchQuery._({
    required this.type,
    required this.rawQuery,
    this.bookNumber,
    this.bookName,
    this.chapter,
    this.startVerse,
    this.endVerse,
    this.songNumber,
    this.ftsQuery,
  });

  bool get isRange =>
      startVerse != null && endVerse != null && endVerse! > startVerse!;

  bool get isFullChapter => chapter != null && startVerse == null;

  String get summaryLabel {
    switch (type) {
      case SearchIntentType.scriptureReference:
        if (isFullChapter) return '$bookName $chapter';
        if (isRange) return '$bookName $chapter:$startVerse-$endVerse';
        return '$bookName $chapter:$startVerse';
      case SearchIntentType.songNumber:
        return 'Song #$songNumber';
      case SearchIntentType.fullTextSearch:
        return 'Search "$rawQuery"';
    }
  }
}

/// Fast shorthand parser that detects scripture references (`jn 3 16`, `1 cor 13:4-8`),
/// song numbers (`#12`, `14`), and full-text keyword queries in `<0.1ms`.
abstract final class SmartSearchParser {
  // Matches:
  // (Optional 1|2|3 + optional space + Book letters) +
  // (space) + (Chapter digits) +
  // (optional [: ] + Verse digits + optional [-] + EndVerse digits)
  static final RegExp _scriptureRegex = RegExp(
    r'^([1-3]?\s*[A-Za-z]+)\s+(\d+)(?:[:\s](\d+)(?:[–\-](\d+))?)?$',
  );

  static final RegExp _songNumberRegex = RegExp(r'^#?(\d+)$');

  /// Parses [rawInput] into a structured [ParsedSearchQuery].
  static ParsedSearchQuery parse(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return ParsedSearchQuery._(
        type: SearchIntentType.fullTextSearch,
        rawQuery: '',
        ftsQuery: '',
      );
    }

    // 1. Try Scripture reference
    final refMatch = _scriptureRegex.firstMatch(trimmed);
    if (refMatch != null) {
      final bookString = refMatch.group(1)!;
      final bookNum = CanonicalBibleBooks.resolveBookNumber(bookString);
      if (bookNum != null) {
        final chapter = int.parse(refMatch.group(2)!);
        final startVerse =
            refMatch.group(3) != null ? int.parse(refMatch.group(3)!) : null;
        final endVerse = refMatch.group(4) != null
            ? int.parse(refMatch.group(4)!)
            : startVerse;

        return ParsedSearchQuery._(
          type: SearchIntentType.scriptureReference,
          rawQuery: trimmed,
          bookNumber: bookNum,
          bookName: CanonicalBibleBooks.getBookName(bookNum),
          chapter: chapter,
          startVerse: startVerse,
          endVerse: endVerse,
        );
      }
    }

    // 2. Try Song Number
    final numMatch = _songNumberRegex.firstMatch(trimmed);
    if (numMatch != null) {
      final songNum = int.tryParse(numMatch.group(1)!);
      if (songNum != null) {
        return ParsedSearchQuery._(
          type: SearchIntentType.songNumber,
          rawQuery: trimmed,
          songNumber: songNum,
        );
      }
    }

    // 3. Fallback to Full-Text Search
    return ParsedSearchQuery._(
      type: SearchIntentType.fullTextSearch,
      rawQuery: trimmed,
      ftsQuery: trimmed,
    );
  }

  /// Executes smart unified search across the physical Bible file and SQLite FTS5 songs.
  static SmartSearchResult executeSearch({
    required String rawQuery,
    required BibleService bibleService,
    required LibraryRepository repository,
  }) {
    final parsed = parse(rawQuery);

    switch (parsed.type) {
      case SearchIntentType.scriptureReference:
        List<BibleVerseItem> verses = [];
        if (parsed.isFullChapter) {
          verses = bibleService.activeVersion?.getChapterVerses(
                parsed.bookNumber!,
                parsed.chapter!,
              ) ??
              [];
        } else if (parsed.isRange) {
          verses = bibleService.getVerseRange(
            parsed.bookNumber!,
            parsed.chapter!,
            parsed.startVerse!,
            parsed.endVerse!,
          );
        } else if (parsed.startVerse != null) {
          final single = bibleService.getVerse(
            parsed.bookNumber!,
            parsed.chapter!,
            parsed.startVerse!,
          );
          if (single != null) verses = [single];
        }

        return SmartSearchResult(
          parsedQuery: parsed,
          bibleVerses: verses,
          songs: const [],
        );

      case SearchIntentType.songNumber:
        final songs = repository.searchSongs(parsed.rawQuery);
        return SmartSearchResult(
          parsedQuery: parsed,
          bibleVerses: const [],
          songs: songs,
        );

      case SearchIntentType.fullTextSearch:
        final verses = bibleService.searchVerses(parsed.rawQuery);
        final songs = repository.searchSongs(parsed.rawQuery);
        return SmartSearchResult(
          parsedQuery: parsed,
          bibleVerses: verses,
          songs: songs,
        );
    }
  }
}

/// Unified search result holding retrieved verses and songs along with parsed intent.
class SmartSearchResult {
  final ParsedSearchQuery parsedQuery;
  final List<BibleVerseItem> bibleVerses;
  final List<SongItem> songs;

  const SmartSearchResult({
    required this.parsedQuery,
    required this.bibleVerses,
    required this.songs,
  });
}
