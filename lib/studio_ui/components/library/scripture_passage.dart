import '../../../data/database/bible_service.dart';
import '../../../data/database/smart_search_parser.dart';
import '../../../domain/models/bible_models.dart';

/// The last resolved Bible passage in the operator's current session.
class ScripturePassage {
  const ScripturePassage._(
    this.book,
    this.chapter,
    this.verses,
    this.isChapter,
  );

  final CanonicalBookInfo book;
  final int chapter;
  final List<BibleVerseItem> verses;
  final bool isChapter;
  List<int> get verseNumbers =>
      isChapter ? const [] : verses.map((verse) => verse.verse).toList();

  static ScripturePassage? fromQuery(String query, BibleService? service) {
    final reference = query.trim();
    if (service == null ||
        reference.isEmpty ||
        RegExp(r'[:.,–—-]$').hasMatch(reference)) {
      return null;
    }
    final parsed = SmartSearchParser.parse(
      reference,
      referenceParser: service.referenceParser,
    );
    final chapter = parsed.chapter;
    if (parsed.type != SearchIntentType.scriptureReference || chapter == null) {
      return null;
    }
    final book = _book(parsed.bookNumber);
    if (book == null || chapter < 1 || chapter > book.chapterCount) return null;
    final verses = service.getChapterVerses(book.number, chapter).toList()
      ..sort((a, b) => a.verse.compareTo(b.verse));
    if (verses.isEmpty) return null;
    final start = parsed.startVerse;
    if (start == null) {
      return ScripturePassage._(book, chapter, List.unmodifiable(verses), true);
    }
    final end = parsed.endVerse ?? start;
    final selected = [
      for (final verse in verses)
        if (verse.verse >= start && verse.verse <= end) verse,
    ];
    if (selected.isEmpty ||
        selected.first.verse != start ||
        selected.last.verse != end) {
      return null;
    }
    return ScripturePassage._(
      book,
      chapter,
      List.unmodifiable(selected),
      false,
    );
  }

  static CanonicalBookInfo? bookForQuery(String query, BibleService? service) {
    final parsed = SmartSearchParser.parse(
      query,
      referenceParser: service?.referenceParser,
    );
    return _book(parsed.bookNumber);
  }

  static CanonicalBookInfo? _book(int? number) => CanonicalBibleBooks.allBooks
      .where((book) => book.number == number)
      .firstOrNull;
}
