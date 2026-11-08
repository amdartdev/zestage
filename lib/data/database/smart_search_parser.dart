import 'package:bible_json_db/bible_db.dart' hide CanonicalBookInfo;
import '../../domain/models/bible_models.dart';
import '../../domain/models/song_models.dart';
import 'bible_service.dart';
import 'app_database.dart';
import 'deterministic_bible_autocomplete.dart';

enum SearchIntentType { scriptureReference, songNumber, fullTextSearch }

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

  bool get isBookOnly => bookNumber != null && chapter == null;

  String get summaryLabel {
    switch (type) {
      case SearchIntentType.scriptureReference:
        if (isBookOnly) return bookName ?? rawQuery;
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

/// Fast shorthand parser that detects scripture references (`jn 3 16`, `1 cor 13:4-8`, `ps23`),
/// song numbers (`#12`, `14`), candidate book suggestions, and full-text keyword queries in `<0.1ms`.
abstract final class SmartSearchParser {
  // Matches:
  // (Optional 1|2|3 + optional space + Book letters or "Song of Solomon") +
  // (optional space) + (Chapter digits) +
  // (optional [: ,.\s] + optional "v" + StartVerse digits + optional [–\-\s] + EndVerse digits)
  static final RegExp _scriptureWithChapterRegex = RegExp(
    r'^([1-3]?\s*[A-Za-z]+(?:\s+of\s+[A-Za-z]+)?)\s*(\d+)(?:[:\s,.](?:v(?:erse)?)?\s*(\d+)(?:[–\-\s]\s*(\d+))?)?$',
    caseSensitive: false,
  );

  static final RegExp _songNumberRegex = RegExp(r'^#?(\d+)$');

  /// Parses [rawInput] into a structured [ParsedSearchQuery].
  /// Optionally accepts [referenceParser] from `bible_json_db` for multilingual parsing.
  static ParsedSearchQuery parse(
    String rawInput, {
    BibleReferenceParser? referenceParser,
  }) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const ParsedSearchQuery._(
        type: SearchIntentType.fullTextSearch,
        rawQuery: '',
        ftsQuery: '',
      );
    }

    // 0. If multilingual reference parser is provided, attempt multilingual parse first
    if (referenceParser != null) {
      final ref = referenceParser.parse(trimmed);
      if (ref != null) {
        return ParsedSearchQuery._(
          type: SearchIntentType.scriptureReference,
          rawQuery: trimmed,
          bookNumber: ref.bookNumber,
          bookName: CanonicalBibleBooks.getBookName(ref.bookNumber) ??
              ref.canonicalBook,
          chapter: ref.chapter,
          startVerse: ref.startVerse,
          endVerse: ref.endVerse,
        );
      }
    }

    // 1. Try Scripture reference with chapter digits (e.g. 'jn 3 16', '1co13:4-8', 'ps 23', 'ps23')
    final refMatch = _scriptureWithChapterRegex.firstMatch(trimmed);
    if (refMatch != null) {
      final bookString = refMatch.group(1)!;
      final bookNum = CanonicalBibleBooks.resolveBookNumber(bookString);
      if (bookNum != null) {
        final chapter = int.parse(refMatch.group(2)!);
        final startVerse = refMatch.group(3) != null
            ? int.tryParse(refMatch.group(3)!)
            : null;
        final endVerse = refMatch.group(4) != null
            ? int.tryParse(refMatch.group(4)!)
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

    // 2. Try Scripture reference by Book only (e.g. 'john', 'romans', '1co', 'psalms', 'gen')
    final standaloneBookNum = CanonicalBibleBooks.resolveBookNumber(trimmed);
    if (standaloneBookNum != null) {
      return ParsedSearchQuery._(
        type: SearchIntentType.scriptureReference,
        rawQuery: trimmed,
        bookNumber: standaloneBookNum,
        bookName: CanonicalBibleBooks.getBookName(standaloneBookNum),
      );
    }

    // 3. Try Song Number (e.g. '#42', '124')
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

    // 4. Fallback to Full-Text Search
    return ParsedSearchQuery._(
      type: SearchIntentType.fullTextSearch,
      rawQuery: trimmed,
      ftsQuery: trimmed,
    );
  }

  /// Returns candidate books that match [query] for autocomplete chips and suggestions.
  static List<CanonicalBookInfo> suggestBooks(String query) {
    final norm = DeterministicBibleAutocomplete.normalizePrefix(query);
    final deterministicMatches = DeterministicBibleAutocomplete.findMatches(norm);
    if (deterministicMatches.isNotEmpty) {
      return deterministicMatches;
    }
    return CanonicalBibleBooks.findMatchingBooks(query);
  }

  /// Attempts to deterministically auto-complete [input] if exactly one canonical book matches.
  static String? tryDeterministicAutocomplete(String input, {String? previousInput}) {
    return DeterministicBibleAutocomplete.tryAutocomplete(input, previousInput: previousInput);
  }

  /// Executes smart unified search across the physical Bible file and SQLite FTS5 songs.
  static SmartSearchResult executeSearch({
    required String rawQuery,
    required BibleService bibleService,
    required LibraryRepository repository,
  }) {
    final parsed = parse(rawQuery, referenceParser: bibleService.referenceParser);

    switch (parsed.type) {
      case SearchIntentType.scriptureReference:
        List<BibleVerseItem> verses = [];
        if (parsed.isBookOnly) {
          verses = bibleService.getChapterVerses(parsed.bookNumber!, 1);
        } else if (parsed.isFullChapter) {
          verses = bibleService.getChapterVerses(
            parsed.bookNumber!,
            parsed.chapter!,
          );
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
          if (single != null) {
            verses = [single];
          } else {
            final chapVerses = bibleService.getChapterVerses(
              parsed.bookNumber!,
              parsed.chapter!,
            );
            verses = chapVerses
                .where((v) => v.verse == parsed.startVerse)
                .toList();
            if (verses.isEmpty && chapVerses.isNotEmpty) {
              verses = [chapVerses.first];
            }
          }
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
