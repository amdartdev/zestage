import 'dart:convert';
import 'package:flutter/foundation.dart';

/// Represents a single Bible verse.
@immutable
class BibleVerseItem {
  final String id;
  final String translationId;
  final String translationAbbrev;
  final int bookNumber;
  final String bookName;
  final int chapter;
  final int verse;
  final String text;

  const BibleVerseItem({
    required this.id,
    required this.translationId,
    required this.translationAbbrev,
    required this.bookNumber,
    required this.bookName,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  String get reference => '$bookName $chapter:$verse';
  String get fullHeader => '$bookName $chapter:$verse ($translationAbbrev)';

  Map<String, dynamic> toJson() => {
        'id': id,
        'translationId': translationId,
        'translationAbbrev': translationAbbrev,
        'bookNumber': bookNumber,
        'bookName': bookName,
        'chapter': chapter,
        'verse': verse,
        'text': text,
      };

  factory BibleVerseItem.fromJson(Map<String, dynamic> json) {
    return BibleVerseItem(
      id: json['id'] as String,
      translationId: json['translationId'] as String,
      translationAbbrev: json['translationAbbrev'] as String,
      bookNumber: json['bookNumber'] as int,
      bookName: json['bookName'] as String,
      chapter: json['chapter'] as int,
      verse: json['verse'] as int,
      text: json['text'] as String,
    );
  }
}

/// Represents a single book in a physical Bible version file.
@immutable
class BibleBookData {
  final int bookNumber;
  final String name;
  final String abbreviation;
  final Map<int, Map<int, String>> chapters; // chapter -> (verse -> text)

  const BibleBookData({
    required this.bookNumber,
    required this.name,
    required this.abbreviation,
    required this.chapters,
  });

  Map<String, dynamic> toJson() => {
        'bookNumber': bookNumber,
        'name': name,
        'abbreviation': abbreviation,
        'chapters': chapters.map(
          (chapNum, verses) => MapEntry(
            chapNum.toString(),
            verses.map((vNum, text) => MapEntry(vNum.toString(), text)),
          ),
        ),
      };

  factory BibleBookData.fromJson(Map<String, dynamic> json) {
    final rawChapters = json['chapters'] as Map<String, dynamic>? ?? {};
    final chapters = <int, Map<int, String>>{};

    rawChapters.forEach((chapKey, versesMap) {
      final chapNum = int.tryParse(chapKey) ?? 1;
      final vMap = <int, String>{};
      if (versesMap is Map) {
        versesMap.forEach((vKey, textVal) {
          final vNum = int.tryParse(vKey.toString()) ?? 1;
          vMap[vNum] = textVal.toString();
        });
      }
      chapters[chapNum] = vMap;
    });

    return BibleBookData(
      bookNumber: json['bookNumber'] as int? ?? 1,
      name: json['name'] as String? ?? 'Book',
      abbreviation: json['abbreviation'] as String? ?? '',
      chapters: chapters,
    );
  }
}

/// Represents a physical Bible version file stored on disk (e.g. `bibles/kjv.json`).
///
/// Verse contents reside exclusively inside this physical file rather than in
/// the SQLite database, exactly matching the VideoPsalm storage architecture.
class BibleVersion {
  final String id;
  final String abbreviation;
  final String name;
  final String language;
  final String copyright;
  final String filePath;
  final List<BibleBookData> books;
  final Map<int, BibleBookData> _bookMap = {};

  BibleVersion({
    required this.id,
    required this.abbreviation,
    required this.name,
    this.language = 'en',
    this.copyright = 'Public Domain',
    this.filePath = '',
    required this.books,
  }) {
    for (final book in books) {
      _bookMap[book.bookNumber] = book;
    }
  }

  int get totalVerses {
    var count = 0;
    for (final book in books) {
      for (final chapter in book.chapters.values) {
        count += chapter.length;
      }
    }
    return count;
  }

  /// Instant <0.01ms verse lookup by book number, chapter, and verse.
  BibleVerseItem? getVerse(int bookNumber, int chapter, int verse) {
    final book = _bookMap[bookNumber];
    if (book == null) return null;
    final chap = book.chapters[chapter];
    if (chap == null) return null;
    final text = chap[verse];
    if (text == null) return null;

    return BibleVerseItem(
      id: '${id}_${bookNumber}_${chapter}_$verse',
      translationId: id,
      translationAbbrev: abbreviation,
      bookNumber: bookNumber,
      bookName: book.name,
      chapter: chapter,
      verse: verse,
      text: text,
    );
  }

  /// Instant <0.05ms range lookup for multi-verse passages (e.g. John 3:16-18).
  List<BibleVerseItem> getVerseRange(
    int bookNumber,
    int chapter,
    int startVerse,
    int endVerse,
  ) {
    final book = _bookMap[bookNumber];
    if (book == null) return [];
    final chap = book.chapters[chapter];
    if (chap == null) return [];

    final result = <BibleVerseItem>[];
    for (var v = startVerse; v <= endVerse; v++) {
      final text = chap[v];
      if (text != null) {
        result.add(
          BibleVerseItem(
            id: '${id}_${bookNumber}_${chapter}_$v',
            translationId: id,
            translationAbbrev: abbreviation,
            bookNumber: bookNumber,
            bookName: book.name,
            chapter: chapter,
            verse: v,
            text: text,
          ),
        );
      }
    }
    return result;
  }

  /// Returns all verses in an entire chapter.
  List<BibleVerseItem> getChapterVerses(int bookNumber, int chapter) {
    final book = _bookMap[bookNumber];
    if (book == null) return [];
    final chap = book.chapters[chapter];
    if (chap == null) return [];

    final sortedVerseNums = chap.keys.toList()..sort();
    return sortedVerseNums.map((v) {
      return BibleVerseItem(
        id: '${id}_${bookNumber}_${chapter}_$v',
        translationId: id,
        translationAbbrev: abbreviation,
        bookNumber: bookNumber,
        bookName: book.name,
        chapter: chapter,
        verse: v,
        text: chap[v]!,
      );
    }).toList();
  }

  /// Fast in-memory text search across the Bible version without DB queries.
  List<BibleVerseItem> searchVerses(String query, {int limit = 50}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];

    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final results = <BibleVerseItem>[];

    for (final book in books) {
      for (final chapEntry in book.chapters.entries) {
        final chapNum = chapEntry.key;
        for (final verseEntry in chapEntry.value.entries) {
          final verseNum = verseEntry.key;
          final text = verseEntry.value;
          final lowerText = text.toLowerCase();

          final allMatch = words.every((word) => lowerText.contains(word));
          if (allMatch) {
            results.add(
              BibleVerseItem(
                id: '${id}_${book.bookNumber}_${chapNum}_$verseNum',
                translationId: id,
                translationAbbrev: abbreviation,
                bookNumber: book.bookNumber,
                bookName: book.name,
                chapter: chapNum,
                verse: verseNum,
                text: text,
              ),
            );
            if (results.length >= limit) return results;
          }
        }
      }
    }
    return results;
  }

  /// Serializes the entire Bible version into a physical JSON string.
  String toRawJson() {
    return jsonEncode({
      'id': id,
      'abbreviation': abbreviation,
      'name': name,
      'language': language,
      'copyright': copyright,
      'books': books.map((b) => b.toJson()).toList(),
    });
  }

  /// Deserializes a physical Bible version file.
  factory BibleVersion.fromRawJson(String rawJson, {String filePath = ''}) {
    final data = jsonDecode(rawJson) as Map<String, dynamic>;
    final rawBooks = (data['books'] as List<dynamic>?) ?? [];
    final books = rawBooks
        .map((b) => BibleBookData.fromJson(b as Map<String, dynamic>))
        .toList();

    return BibleVersion(
      id: data['id'] as String? ?? 'bible',
      abbreviation: data['abbreviation'] as String? ?? 'BBL',
      name: data['name'] as String? ?? 'Bible',
      language: data['language'] as String? ?? 'en',
      copyright: data['copyright'] as String? ?? 'Public Domain',
      filePath: filePath,
      books: books,
    );
  }
}

/// Canonical mapping of all 66 Protestant Bible books and common abbreviations.
abstract final class CanonicalBibleBooks {
  static const List<Map<String, dynamic>> canon = [
    {'number': 1, 'name': 'Genesis', 'abbrev': 'Gen', 'aliases': ['gen', 'ge', 'gn']},
    {'number': 2, 'name': 'Exodus', 'abbrev': 'Exo', 'aliases': ['exo', 'ex', 'exod']},
    {'number': 3, 'name': 'Leviticus', 'abbrev': 'Lev', 'aliases': ['lev', 'le', 'lv']},
    {'number': 4, 'name': 'Numbers', 'abbrev': 'Num', 'aliases': ['num', 'nu', 'nm', 'nb']},
    {'number': 5, 'name': 'Deuteronomy', 'abbrev': 'Deu', 'aliases': ['deu', 'dt', 'deut']},
    {'number': 6, 'name': 'Joshua', 'abbrev': 'Jos', 'aliases': ['jos', 'josh']},
    {'number': 7, 'name': 'Judges', 'abbrev': 'Jdg', 'aliases': ['jdg', 'judg', 'jg', 'jdgs']},
    {'number': 8, 'name': 'Ruth', 'abbrev': 'Rut', 'aliases': ['rut', 'ru', 'rth']},
    {'number': 9, 'name': '1 Samuel', 'abbrev': '1Sa', 'aliases': ['1sa', '1sam', '1 s', '1 samuel', '1samuel']},
    {'number': 10, 'name': '2 Samuel', 'abbrev': '2Sa', 'aliases': ['2sa', '2sam', '2 s', '2 samuel', '2samuel']},
    {'number': 11, 'name': '1 Kings', 'abbrev': '1Ki', 'aliases': ['1ki', '1kgs', '1 kings', '1kings', '1k']},
    {'number': 12, 'name': '2 Kings', 'abbrev': '2Ki', 'aliases': ['2ki', '2kgs', '2 kings', '2kings', '2k']},
    {'number': 13, 'name': '1 Chronicles', 'abbrev': '1Ch', 'aliases': ['1ch', '1chron', '1 chronicles', '1chronicles']},
    {'number': 14, 'name': '2 Chronicles', 'abbrev': '2Ch', 'aliases': ['2ch', '2chron', '2 chronicles', '2chronicles']},
    {'number': 15, 'name': 'Ezra', 'abbrev': 'Ezr', 'aliases': ['ezr', 'ezra']},
    {'number': 16, 'name': 'Nehemiah', 'abbrev': 'Neh', 'aliases': ['neh', 'ne']},
    {'number': 17, 'name': 'Esther', 'abbrev': 'Est', 'aliases': ['est', 'esth', 'es']},
    {'number': 18, 'name': 'Job', 'abbrev': 'Job', 'aliases': ['job', 'jb']},
    {'number': 19, 'name': 'Psalms', 'abbrev': 'Psa', 'aliases': ['psa', 'ps', 'psalm', 'psalms']},
    {'number': 20, 'name': 'Proverbs', 'abbrev': 'Pro', 'aliases': ['pro', 'prv', 'pr', 'prov']},
    {'number': 21, 'name': 'Ecclesiastes', 'abbrev': 'Ecc', 'aliases': ['ecc', 'eccles', 'ec']},
    {'number': 22, 'name': 'Song of Solomon', 'abbrev': 'Sng', 'aliases': ['sng', 'song', 'sos', 'canticles']},
    {'number': 23, 'name': 'Isaiah', 'abbrev': 'Isa', 'aliases': ['isa', 'is']},
    {'number': 24, 'name': 'Jeremiah', 'abbrev': 'Jer', 'aliases': ['jer', 'je', 'jr']},
    {'number': 25, 'name': 'Lamentations', 'abbrev': 'Lam', 'aliases': ['lam', 'la']},
    {'number': 26, 'name': 'Ezekiel', 'abbrev': 'Ezk', 'aliases': ['ezk', 'ezek', 'eze']},
    {'number': 27, 'name': 'Daniel', 'abbrev': 'Dan', 'aliases': ['dan', 'da', 'dn']},
    {'number': 28, 'name': 'Hosea', 'abbrev': 'Hos', 'aliases': ['hos', 'ho']},
    {'number': 29, 'name': 'Joel', 'abbrev': 'Jol', 'aliases': ['jol', 'joe', 'jl']},
    {'number': 30, 'name': 'Amos', 'abbrev': 'Amo', 'aliases': ['amo', 'am']},
    {'number': 31, 'name': 'Obadiah', 'abbrev': 'Oba', 'aliases': ['oba', 'ob']},
    {'number': 32, 'name': 'Jonah', 'abbrev': 'Jon', 'aliases': ['jon', 'jnh']},
    {'number': 33, 'name': 'Micah', 'abbrev': 'Mic', 'aliases': ['mic', 'mc']},
    {'number': 34, 'name': 'Nahum', 'abbrev': 'Nah', 'aliases': ['nah', 'na']},
    {'number': 35, 'name': 'Habakkuk', 'abbrev': 'Hab', 'aliases': ['hab', 'hb']},
    {'number': 36, 'name': 'Zephaniah', 'abbrev': 'Zep', 'aliases': ['zep', 'zeph', 'zp']},
    {'number': 37, 'name': 'Haggai', 'abbrev': 'Hag', 'aliases': ['hag', 'hg']},
    {'number': 38, 'name': 'Zechariah', 'abbrev': 'Zec', 'aliases': ['zec', 'zech', 'zc']},
    {'number': 39, 'name': 'Malachi', 'abbrev': 'Mal', 'aliases': ['mal', 'ml']},
    {'number': 40, 'name': 'Matthew', 'abbrev': 'Mat', 'aliases': ['mat', 'matt', 'mt']},
    {'number': 41, 'name': 'Mark', 'abbrev': 'Mrk', 'aliases': ['mrk', 'mark', 'mk']},
    {'number': 42, 'name': 'Luke', 'abbrev': 'Luk', 'aliases': ['luk', 'luke', 'lk']},
    {'number': 43, 'name': 'John', 'abbrev': 'Jhn', 'aliases': ['jhn', 'john', 'jn']},
    {'number': 44, 'name': 'Acts', 'abbrev': 'Act', 'aliases': ['act', 'acts', 'ac']},
    {'number': 45, 'name': 'Romans', 'abbrev': 'Rom', 'aliases': ['rom', 'ro', 'rm']},
    {'number': 46, 'name': '1 Corinthians', 'abbrev': '1Co', 'aliases': ['1co', '1cor', '1 corinthians', '1corinthians']},
    {'number': 47, 'name': '2 Corinthians', 'abbrev': '2Co', 'aliases': ['2co', '2cor', '2 corinthians', '2corinthians']},
    {'number': 48, 'name': 'Galatians', 'abbrev': 'Gal', 'aliases': ['gal', 'ga']},
    {'number': 49, 'name': 'Ephesians', 'abbrev': 'Eph', 'aliases': ['eph', 'ep']},
    {'number': 50, 'name': 'Philippians', 'abbrev': 'Php', 'aliases': ['php', 'phil', 'pp']},
    {'number': 51, 'name': 'Colossians', 'abbrev': 'Col', 'aliases': ['col', 'co']},
    {'number': 52, 'name': '1 Thessalonians', 'abbrev': '1Th', 'aliases': ['1th', '1thess', '1thes', '1 thessalonians', '1thessalonians']},
    {'number': 53, 'name': '2 Thessalonians', 'abbrev': '2Th', 'aliases': ['2th', '2thess', '2thes', '2 thessalonians', '2thessalonians']},
    {'number': 54, 'name': '1 Timothy', 'abbrev': '1Ti', 'aliases': ['1ti', '1tim', '1 timothy', '1timothy']},
    {'number': 55, 'name': '2 Timothy', 'abbrev': '2Ti', 'aliases': ['2ti', '2tim', '2 timothy', '2timothy']},
    {'number': 56, 'name': 'Titus', 'abbrev': 'Tit', 'aliases': ['tit', 'ti']},
    {'number': 57, 'name': 'Philemon', 'abbrev': 'Phm', 'aliases': ['phm', 'phile']},
    {'number': 58, 'name': 'Hebrews', 'abbrev': 'Heb', 'aliases': ['heb', 'he']},
    {'number': 59, 'name': 'James', 'abbrev': 'Jas', 'aliases': ['jas', 'jam', 'jm']},
    {'number': 60, 'name': '1 Peter', 'abbrev': '1Pe', 'aliases': ['1pe', '1pet', '1 peter', '1peter']},
    {'number': 61, 'name': '2 Peter', 'abbrev': '2Pe', 'aliases': ['2pe', '2pet', '2 peter', '2peter']},
    {'number': 62, 'name': '1 John', 'abbrev': '1Jn', 'aliases': ['1jn', '1john', '1 jhn', '1 john', '1jhn']},
    {'number': 63, 'name': '2 John', 'abbrev': '2Jn', 'aliases': ['2jn', '2john', '2 jhn', '2 john', '2jhn']},
    {'number': 64, 'name': '3 John', 'abbrev': '3Jn', 'aliases': ['3jn', '3john', '3 jhn', '3 john', '3jhn']},
    {'number': 65, 'name': 'Jude', 'abbrev': 'Jud', 'aliases': ['jud', 'jude', 'jd']},
    {'number': 66, 'name': 'Revelation', 'abbrev': 'Rev', 'aliases': ['rev', 'revelation', 're', 'apocalypse']},
  ];

  static final Map<String, int> _lookupMap = _buildLookupMap();

  static Map<String, int> _buildLookupMap() {
    final map = <String, int>{};
    for (final b in canon) {
      final num = b['number'] as int;
      final name = (b['name'] as String).toLowerCase();
      final abbrev = (b['abbrev'] as String).toLowerCase();
      map[name] = num;
      map[abbrev] = num;
      map[name.replaceAll(' ', '')] = num;

      final aliases = b['aliases'] as List<String>;
      for (final a in aliases) {
        map[a.toLowerCase()] = num;
        map[a.toLowerCase().replaceAll(' ', '')] = num;
      }
    }
    return map;
  }

  /// Resolves any book name or shorthand string (e.g. 'jn', '1 cor', 'psalms')
  /// to its canonical book number (1..66). Returns null if not recognized.
  static int? resolveBookNumber(String input) {
    final cleaned = input.trim().toLowerCase().replaceAll('.', '');
    final num = _lookupMap[cleaned] ?? _lookupMap[cleaned.replaceAll(' ', '')];
    if (num != null) return num;

    return null;
  }

  /// Returns canonical name by book number.
  static String? getBookName(int bookNumber) {
    if (bookNumber < 1 || bookNumber > canon.length) return null;
    return canon[bookNumber - 1]['name'] as String;
  }
}

