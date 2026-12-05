import '../../../data/database/bible_service.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../domain/models/bible_models.dart';

/// The last resolved Bible passage in the operator's current session.
class ScripturePassage {
  const ScripturePassage(this.book, this.chapter, this.verseNumbers);

  final CanonicalBookInfo book;
  final int chapter;
  final List<int> verseNumbers;

  static ScripturePassage? fromQuery(String query, BibleService? service) {
    if (service == null || query.trim().isEmpty) return null;
    final parsed = SmartSearchParser.parse(
      query,
      referenceParser: service.referenceParser,
    );
    final chapter = parsed.chapter;
    if (parsed.type != SearchIntentType.scriptureReference || chapter == null) {
      return null;
    }
    final book = _book(parsed.bookNumber);
    if (book == null || chapter < 1 || chapter > book.chapterCount) return null;
    final verses = service.getChapterVerses(book.number, chapter);
    if (verses.isEmpty) return null;
    final start = parsed.startVerse;
    if (start == null) return ScripturePassage(book, chapter, const []);
    final end = parsed.endVerse ?? start;
    final selected = [
      for (final verse in verses)
        if (verse.verse >= start && verse.verse <= end) verse.verse,
    ];
    if (!selected.contains(start) || !selected.contains(end)) return null;
    return ScripturePassage(book, chapter, List.unmodifiable(selected));
  }

  static CanonicalBookInfo? _book(int? number) => CanonicalBibleBooks.allBooks
      .where((book) => book.number == number)
      .firstOrNull;
}
