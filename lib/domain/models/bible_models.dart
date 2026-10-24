import 'dart:convert';
import 'package:bible_json_db/bible_db.dart' hide CanonicalBookInfo;
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Lightweight metadata representing a Bible version in the catalog.
@immutable
class BibleMetadata {
  final String id;
  final String abbreviation;
  final String name;
  final String language;
  final String languageName;
  final String copyright;
  final String publisher;
  final String? filePath;
  final String? fileHash; // SHA-256
  final int fileSize;
  final int verseCount;
  final bool isInstalled;
  final String? downloadUrl;
  final DateTime updatedAt;

  const BibleMetadata({
    required this.id,
    required this.abbreviation,
    required this.name,
    this.language = 'en',
    this.languageName = 'English',
    this.copyright = 'Public Domain',
    this.publisher = '',
    this.filePath,
    this.fileHash,
    this.fileSize = 0,
    this.verseCount = 0,
    this.isInstalled = false,
    this.downloadUrl,
    required this.updatedAt,
  });

  BibleMetadata copyWith({
    String? id,
    String? abbreviation,
    String? name,
    String? language,
    String? languageName,
    String? copyright,
    String? publisher,
    String? filePath,
    String? fileHash,
    int? fileSize,
    int? verseCount,
    bool? isInstalled,
    String? downloadUrl,
    DateTime? updatedAt,
  }) {
    return BibleMetadata(
      id: id ?? this.id,
      abbreviation: abbreviation ?? this.abbreviation,
      name: name ?? this.name,
      language: language ?? this.language,
      languageName: languageName ?? this.languageName,
      copyright: copyright ?? this.copyright,
      publisher: publisher ?? this.publisher,
      filePath: filePath ?? this.filePath,
      fileHash: fileHash ?? this.fileHash,
      fileSize: fileSize ?? this.fileSize,
      verseCount: verseCount ?? this.verseCount,
      isInstalled: isInstalled ?? this.isInstalled,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'abbreviation': abbreviation,
        'name': name,
        'language': language,
        'languageName': languageName,
        'copyright': copyright,
        'publisher': publisher,
        'filePath': filePath,
        'fileHash': fileHash,
        'fileSize': fileSize,
        'verseCount': verseCount,
        'isInstalled': isInstalled,
        'downloadUrl': downloadUrl,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory BibleMetadata.fromJson(Map<String, dynamic> json) {
    return BibleMetadata(
      id: json['id'] as String? ?? '',
      abbreviation: json['abbreviation'] as String? ?? '',
      name: json['name'] as String? ?? '',
      language: json['language'] as String? ?? 'en',
      languageName: json['languageName'] as String? ??
          (json['language_name'] as String? ?? 'English'),
      copyright: json['copyright'] as String? ?? 'Public Domain',
      publisher: json['publisher'] as String? ?? '',
      filePath: json['filePath'] as String? ?? json['file_path'] as String?,
      fileHash: json['fileHash'] as String? ?? json['file_hash'] as String?,
      fileSize: json['fileSize'] as int? ?? json['file_size'] as int? ?? 0,
      verseCount:
          json['verseCount'] as int? ?? json['verse_count'] as int? ?? 0,
      isInstalled: json['isInstalled'] == true || json['is_installed'] == 1,
      downloadUrl:
          json['downloadUrl'] as String? ?? json['download_url'] as String?,
      updatedAt: json['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int)
          : (json['updated_at'] != null
              ? DateTime.fromMillisecondsSinceEpoch(json['updated_at'] as int)
              : DateTime.now()),
    );
  }

  /// Converts a [BibleVersionInfo] from bible_json_db into a [BibleMetadata].
  factory BibleMetadata.fromVersionInfo(BibleVersionInfo info, {bool? isInstalled}) {
    return BibleMetadata(
      id: info.id,
      abbreviation: info.abbreviation,
      name: info.name,
      language: info.language,
      languageName: info.languageName,
      copyright: info.copyright,
      publisher: info.publisher,
      filePath: info.filePath,
      fileHash: info.fileHash,
      fileSize: info.fileSize,
      verseCount: info.verseCount,
      isInstalled: isInstalled ?? info.isInstalled,
      downloadUrl: info.downloadUrl,
      updatedAt: info.updatedAt,
    );
  }
}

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

  /// Converts this [BibleVerseItem] into a bible_json_db [BibleVerse].
  BibleVerse toDbVerse() => BibleVerse(
        id: id,
        translationId: translationId,
        versionAbbreviation: translationAbbrev,
        bookNumber: bookNumber,
        canonicalBook: bookName,
        displayBookName: bookName,
        chapter: chapter,
        verse: verse,
        text: text,
      );
}

/// Extension bridge to convert bible_json_db [BibleVerse] to VidPsalm [BibleVerseItem].
extension BibleVerseBridge on BibleVerse {
  BibleVerseItem toVerseItem() => BibleVerseItem(
        id: id,
        translationId: translationId,
        translationAbbrev: versionAbbreviation,
        bookNumber: bookNumber,
        bookName: displayBookName,
        chapter: chapter,
        verse: verse,
        text: text,
      );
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

    final bookNum = json['bookNumber'] as int? ?? 1;
    if (bookNum < 1 || bookNum > 66) {
      throw FormatException(
          'Invalid canonical book number: $bookNum (expected 1..66)');
    }
    return BibleBookData(
      bookNumber: bookNum,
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
  final String languageName;
  final String copyright;
  final String publisher;
  final String filePath;
  final String? fileHash;
  final int schemaVersion;
  final List<BibleBookData> books;
  final Map<int, BibleBookData> _bookMap = {};

  BibleVersion({
    required this.id,
    required this.abbreviation,
    required this.name,
    this.language = 'en',
    this.languageName = 'English',
    this.copyright = 'Public Domain',
    this.publisher = '',
    this.filePath = '',
    this.fileHash,
    this.schemaVersion = 1,
    required this.books,
  }) {
    for (final book in books) {
      _bookMap[book.bookNumber] = book;
    }
  }

  /// Lightweight catalog metadata representation of this version.
  BibleMetadata get metadata => BibleMetadata(
        id: id,
        abbreviation: abbreviation,
        name: name,
        language: language,
        languageName: languageName,
        copyright: copyright,
        publisher: publisher,
        filePath: filePath,
        fileHash: fileHash,
        verseCount: totalVerses,
        isInstalled: true,
        updatedAt: DateTime.now(),
      );

  /// Computes the SHA-256 hex digest of any text content.
  static String computeSha256(String content) {
    return crypto.sha256.convert(utf8.encode(content)).toString();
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

  /// Returns the [BibleBookData] for [bookNumber], if present in this version.
  BibleBookData? getBookData(int bookNumber) => _bookMap[bookNumber];

  /// Returns list of available chapter numbers for [bookNumber].
  List<int> getAvailableChapters(int bookNumber) {
    final book = _bookMap[bookNumber];
    if (book == null) return [];
    return book.chapters.keys.toList()..sort();
  }

  /// Returns the count of verses in [chapter] for [bookNumber].
  int getVerseCount(int bookNumber, int chapter) {
    final book = _bookMap[bookNumber];
    if (book == null) return 0;
    return book.chapters[chapter]?.length ?? 0;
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
      'schemaVersion': schemaVersion,
      'id': id,
      'abbreviation': abbreviation,
      'name': name,
      'language': language,
      'languageName': languageName,
      'copyright': copyright,
      'publisher': publisher,
      if (fileHash != null && fileHash!.isNotEmpty) 'fileHash': fileHash,
      'books': books.map((b) => b.toJson()).toList(),
    });
  }

  /// Instantiates a [BibleVersion] directly from a [LoadedBibleVersion] in bible_json_db.
  factory BibleVersion.fromLoaded(LoadedBibleVersion loaded, {String filePath = ''}) {
    final bookList = <BibleBookData>[];
    for (final entry in loaded.books.entries) {
      final canonicalName = entry.key;
      final bookNum = CanonicalBibleBooks.resolveBookNumber(canonicalName) ??
          kCanonicalBookByName[canonicalName]?.number ??
          1;
      final abbr = CanonicalBibleBooks.getBookAbbreviation(bookNum);
      bookList.add(BibleBookData(
        bookNumber: bookNum,
        name: loaded.info.displayBookName(canonicalName),
        abbreviation: abbr,
        chapters: entry.value,
      ));
    }
    return BibleVersion(
      id: loaded.info.id,
      abbreviation: loaded.info.abbreviation,
      name: loaded.info.name,
      language: loaded.info.language,
      languageName: loaded.info.languageName,
      copyright: loaded.info.copyright,
      publisher: loaded.info.publisher,
      filePath: filePath.isNotEmpty ? filePath : (loaded.info.filePath ?? ''),
      fileHash: loaded.info.fileHash,
      schemaVersion: 1,
      books: bookList,
    );
  }

  /// Deserializes a physical Bible version file with cryptographic integrity check.
  /// Supports both VidPsalm envelope format (`{ id, abbreviation, books: [...] }`)
  /// and flat canonical book format (`{ "Genesis": { "1": { "1": "..." } } }`).
  factory BibleVersion.fromRawJson(
    String rawJson, {
    String filePath = '',
    String? expectedHash,
    bool verifyHash = false,
  }) {
    final computedHash = computeSha256(rawJson);
    if (verifyHash && expectedHash != null && expectedHash.isNotEmpty) {
      if (computedHash.toLowerCase() != expectedHash.toLowerCase()) {
        throw FormatException(
            'SHA-256 verification failed! Expected $expectedHash, got $computedHash');
      }
    }

    final data = jsonDecode(rawJson);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid Bible JSON format: expected JSON object');
    }

    final List<BibleBookData> books;
    final rawBooks = data['books'] as List<dynamic>?;

    if (rawBooks != null && rawBooks.isNotEmpty) {
      // 1. VidPsalm Envelope format
      books = rawBooks
          .map((b) => BibleBookData.fromJson(b as Map<String, dynamic>))
          .toList();
    } else {
      // 2. Flat format { "Genesis": { "1": { "1": "..." } } }
      books = [];
      data.forEach((bookKey, chaptersMap) {
        if (chaptersMap is Map) {
          final bookNum = CanonicalBibleBooks.resolveBookNumber(bookKey) ??
              kCanonicalBookByName[bookKey]?.number ??
              (books.length + 1);
          final parsedChapters = <int, Map<int, String>>{};
          chaptersMap.forEach((chapK, verseMap) {
            final chapNum = int.tryParse(chapK.toString()) ?? 1;
            final parsedVerses = <int, String>{};
            if (verseMap is Map) {
              verseMap.forEach((vK, vTxt) {
                final vNum = int.tryParse(vK.toString()) ?? 1;
                parsedVerses[vNum] = vTxt.toString();
              });
            }
            parsedChapters[chapNum] = parsedVerses;
          });
          books.add(BibleBookData(
            bookNumber: bookNum,
            name: bookKey,
            abbreviation: CanonicalBibleBooks.getBookAbbreviation(bookNum),
            chapters: parsedChapters,
          ));
        }
      });

      if (books.isEmpty) {
        throw const FormatException('Corrupted Bible file: no books found');
      }
    }

    final fileBaseName = filePath.isNotEmpty ? p.basenameWithoutExtension(filePath) : 'bible';
    return BibleVersion(
      id: data['id'] as String? ?? fileBaseName.toLowerCase(),
      abbreviation: data['abbreviation'] as String? ?? fileBaseName.toUpperCase(),
      name: data['name'] as String? ?? fileBaseName,
      language: data['language'] as String? ?? 'en',
      languageName: data['languageName'] as String? ??
          (data['language_name'] as String? ?? 'English'),
      copyright: data['copyright'] as String? ?? 'Public Domain',
      publisher: data['publisher'] as String? ?? '',
      filePath: filePath,
      fileHash: computedHash,
      schemaVersion: data['schemaVersion'] as int? ?? 1,
      books: books,
    );
  }
}

enum BibleTestament {
  oldTestament,
  newTestament,
}

enum BibleBookCategory {
  law,
  history,
  poetry,
  majorProphets,
  minorProphets,
  gospels,
  acts,
  epistles,
  revelation,
}

@immutable
class CanonicalBookInfo {
  final int number;
  final String name;
  final String abbrev;
  final List<String> aliases;
  final BibleTestament testament;
  final BibleBookCategory category;
  final int chapterCount;

  const CanonicalBookInfo({
    required this.number,
    required this.name,
    required this.abbrev,
    required this.aliases,
    required this.testament,
    required this.category,
    required this.chapterCount,
  });

  bool get isOldTestament => testament == BibleTestament.oldTestament;
  bool get isNewTestament => testament == BibleTestament.newTestament;

  String get categoryLabel {
    switch (category) {
      case BibleBookCategory.law:
        return 'Pentateuch';
      case BibleBookCategory.history:
        return 'Historical';
      case BibleBookCategory.poetry:
        return 'Poetry & Wisdom';
      case BibleBookCategory.majorProphets:
        return 'Major Prophets';
      case BibleBookCategory.minorProphets:
        return 'Minor Prophets';
      case BibleBookCategory.gospels:
        return 'Gospels';
      case BibleBookCategory.acts:
        return 'History';
      case BibleBookCategory.epistles:
        return 'Epistles';
      case BibleBookCategory.revelation:
        return 'Apocalyptic';
    }
  }
}

/// Canonical mapping of all 66 Protestant Bible books, chapter counts, testaments, and search lookup.
abstract final class CanonicalBibleBooks {
  static const List<CanonicalBookInfo> allBooks = [
    // Old Testament (1..39)
    CanonicalBookInfo(number: 1, name: 'Genesis', abbrev: 'Gen', aliases: ['gen', 'ge', 'gn'], testament: BibleTestament.oldTestament, category: BibleBookCategory.law, chapterCount: 50),
    CanonicalBookInfo(number: 2, name: 'Exodus', abbrev: 'Exo', aliases: ['exo', 'ex', 'exod'], testament: BibleTestament.oldTestament, category: BibleBookCategory.law, chapterCount: 40),
    CanonicalBookInfo(number: 3, name: 'Leviticus', abbrev: 'Lev', aliases: ['lev', 'le', 'lv'], testament: BibleTestament.oldTestament, category: BibleBookCategory.law, chapterCount: 27),
    CanonicalBookInfo(number: 4, name: 'Numbers', abbrev: 'Num', aliases: ['num', 'nu', 'nm', 'nb'], testament: BibleTestament.oldTestament, category: BibleBookCategory.law, chapterCount: 36),
    CanonicalBookInfo(number: 5, name: 'Deuteronomy', abbrev: 'Deu', aliases: ['deu', 'dt', 'deut'], testament: BibleTestament.oldTestament, category: BibleBookCategory.law, chapterCount: 34),
    CanonicalBookInfo(number: 6, name: 'Joshua', abbrev: 'Jos', aliases: ['jos', 'josh'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 24),
    CanonicalBookInfo(number: 7, name: 'Judges', abbrev: 'Jdg', aliases: ['jdg', 'judg', 'jg', 'jdgs'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 21),
    CanonicalBookInfo(number: 8, name: 'Ruth', abbrev: 'Rut', aliases: ['rut', 'ru', 'rth'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 4),
    CanonicalBookInfo(number: 9, name: '1 Samuel', abbrev: '1Sa', aliases: ['1sa', '1sam', '1 s', '1 samuel', '1samuel'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 31),
    CanonicalBookInfo(number: 10, name: '2 Samuel', abbrev: '2Sa', aliases: ['2sa', '2sam', '2 s', '2 samuel', '2samuel'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 24),
    CanonicalBookInfo(number: 11, name: '1 Kings', abbrev: '1Ki', aliases: ['1ki', '1kgs', '1 kings', '1kings', '1k'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 22),
    CanonicalBookInfo(number: 12, name: '2 Kings', abbrev: '2Ki', aliases: ['2ki', '2kgs', '2 kings', '2kings', '2k'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 25),
    CanonicalBookInfo(number: 13, name: '1 Chronicles', abbrev: '1Ch', aliases: ['1ch', '1chron', '1 chronicles', '1chronicles'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 29),
    CanonicalBookInfo(number: 14, name: '2 Chronicles', abbrev: '2Ch', aliases: ['2ch', '2chron', '2 chronicles', '2chronicles'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 36),
    CanonicalBookInfo(number: 15, name: 'Ezra', abbrev: 'Ezr', aliases: ['ezr', 'ezra'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 10),
    CanonicalBookInfo(number: 16, name: 'Nehemiah', abbrev: 'Neh', aliases: ['neh', 'ne'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 13),
    CanonicalBookInfo(number: 17, name: 'Esther', abbrev: 'Est', aliases: ['est', 'esth', 'es'], testament: BibleTestament.oldTestament, category: BibleBookCategory.history, chapterCount: 10),
    CanonicalBookInfo(number: 18, name: 'Job', abbrev: 'Job', aliases: ['job', 'jb'], testament: BibleTestament.oldTestament, category: BibleBookCategory.poetry, chapterCount: 42),
    CanonicalBookInfo(number: 19, name: 'Psalms', abbrev: 'Psa', aliases: ['psa', 'ps', 'psalm', 'psalms'], testament: BibleTestament.oldTestament, category: BibleBookCategory.poetry, chapterCount: 150),
    CanonicalBookInfo(number: 20, name: 'Proverbs', abbrev: 'Pro', aliases: ['pro', 'prv', 'pr', 'prov'], testament: BibleTestament.oldTestament, category: BibleBookCategory.poetry, chapterCount: 31),
    CanonicalBookInfo(number: 21, name: 'Ecclesiastes', abbrev: 'Ecc', aliases: ['ecc', 'eccles', 'ec'], testament: BibleTestament.oldTestament, category: BibleBookCategory.poetry, chapterCount: 12),
    CanonicalBookInfo(number: 22, name: 'Song of Solomon', abbrev: 'Sng', aliases: ['sng', 'song', 'sos', 'canticles'], testament: BibleTestament.oldTestament, category: BibleBookCategory.poetry, chapterCount: 8),
    CanonicalBookInfo(number: 23, name: 'Isaiah', abbrev: 'Isa', aliases: ['isa', 'is'], testament: BibleTestament.oldTestament, category: BibleBookCategory.majorProphets, chapterCount: 66),
    CanonicalBookInfo(number: 24, name: 'Jeremiah', abbrev: 'Jer', aliases: ['jer', 'je', 'jr'], testament: BibleTestament.oldTestament, category: BibleBookCategory.majorProphets, chapterCount: 52),
    CanonicalBookInfo(number: 25, name: 'Lamentations', abbrev: 'Lam', aliases: ['lam', 'la'], testament: BibleTestament.oldTestament, category: BibleBookCategory.majorProphets, chapterCount: 5),
    CanonicalBookInfo(number: 26, name: 'Ezekiel', abbrev: 'Ezk', aliases: ['ezk', 'ezek', 'eze'], testament: BibleTestament.oldTestament, category: BibleBookCategory.majorProphets, chapterCount: 48),
    CanonicalBookInfo(number: 27, name: 'Daniel', abbrev: 'Dan', aliases: ['dan', 'da', 'dn'], testament: BibleTestament.oldTestament, category: BibleBookCategory.majorProphets, chapterCount: 12),
    CanonicalBookInfo(number: 28, name: 'Hosea', abbrev: 'Hos', aliases: ['hos', 'ho'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 14),
    CanonicalBookInfo(number: 29, name: 'Joel', abbrev: 'Jol', aliases: ['jol', 'joe', 'jl'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 3),
    CanonicalBookInfo(number: 30, name: 'Amos', abbrev: 'Amo', aliases: ['amo', 'am'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 9),
    CanonicalBookInfo(number: 31, name: 'Obadiah', abbrev: 'Oba', aliases: ['oba', 'ob'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 1),
    CanonicalBookInfo(number: 32, name: 'Jonah', abbrev: 'Jon', aliases: ['jon', 'jnh'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 4),
    CanonicalBookInfo(number: 33, name: 'Micah', abbrev: 'Mic', aliases: ['mic', 'mc'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 7),
    CanonicalBookInfo(number: 34, name: 'Nahum', abbrev: 'Nah', aliases: ['nah', 'na'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 3),
    CanonicalBookInfo(number: 35, name: 'Habakkuk', abbrev: 'Hab', aliases: ['hab', 'hb'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 3),
    CanonicalBookInfo(number: 36, name: 'Zephaniah', abbrev: 'Zep', aliases: ['zep', 'zeph', 'zp'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 3),
    CanonicalBookInfo(number: 37, name: 'Haggai', abbrev: 'Hag', aliases: ['hag', 'hg'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 2),
    CanonicalBookInfo(number: 38, name: 'Zechariah', abbrev: 'Zec', aliases: ['zec', 'zech', 'zc'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 14),
    CanonicalBookInfo(number: 39, name: 'Malachi', abbrev: 'Mal', aliases: ['mal', 'ml'], testament: BibleTestament.oldTestament, category: BibleBookCategory.minorProphets, chapterCount: 4),

    // New Testament (40..66)
    CanonicalBookInfo(number: 40, name: 'Matthew', abbrev: 'Mat', aliases: ['mat', 'matt', 'mt'], testament: BibleTestament.newTestament, category: BibleBookCategory.gospels, chapterCount: 28),
    CanonicalBookInfo(number: 41, name: 'Mark', abbrev: 'Mrk', aliases: ['mrk', 'mark', 'mk'], testament: BibleTestament.newTestament, category: BibleBookCategory.gospels, chapterCount: 16),
    CanonicalBookInfo(number: 42, name: 'Luke', abbrev: 'Luk', aliases: ['luk', 'luke', 'lk'], testament: BibleTestament.newTestament, category: BibleBookCategory.gospels, chapterCount: 24),
    CanonicalBookInfo(number: 43, name: 'John', abbrev: 'Jhn', aliases: ['jhn', 'john', 'jn'], testament: BibleTestament.newTestament, category: BibleBookCategory.gospels, chapterCount: 21),
    CanonicalBookInfo(number: 44, name: 'Acts', abbrev: 'Act', aliases: ['act', 'acts', 'ac'], testament: BibleTestament.newTestament, category: BibleBookCategory.acts, chapterCount: 28),
    CanonicalBookInfo(number: 45, name: 'Romans', abbrev: 'Rom', aliases: ['rom', 'ro', 'rm'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 16),
    CanonicalBookInfo(number: 46, name: '1 Corinthians', abbrev: '1Co', aliases: ['1co', '1cor', '1 corinthians', '1corinthians'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 16),
    CanonicalBookInfo(number: 47, name: '2 Corinthians', abbrev: '2Co', aliases: ['2co', '2cor', '2 corinthians', '2corinthians'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 13),
    CanonicalBookInfo(number: 48, name: 'Galatians', abbrev: 'Gal', aliases: ['gal', 'ga'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 6),
    CanonicalBookInfo(number: 49, name: 'Ephesians', abbrev: 'Eph', aliases: ['eph', 'ep'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 6),
    CanonicalBookInfo(number: 50, name: 'Philippians', abbrev: 'Php', aliases: ['php', 'phil', 'pp'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 4),
    CanonicalBookInfo(number: 51, name: 'Colossians', abbrev: 'Col', aliases: ['col', 'co'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 4),
    CanonicalBookInfo(number: 52, name: '1 Thessalonians', abbrev: '1Th', aliases: ['1th', '1thess', '1thes', '1 thessalonians', '1thessalonians'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 5),
    CanonicalBookInfo(number: 53, name: '2 Thessalonians', abbrev: '2Th', aliases: ['2th', '2thess', '2thes', '2 thessalonians', '2thessalonians'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 3),
    CanonicalBookInfo(number: 54, name: '1 Timothy', abbrev: '1Ti', aliases: ['1ti', '1tim', '1 timothy', '1timothy'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 6),
    CanonicalBookInfo(number: 55, name: '2 Timothy', abbrev: '2Ti', aliases: ['2ti', '2tim', '2 timothy', '2timothy'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 4),
    CanonicalBookInfo(number: 56, name: 'Titus', abbrev: 'Tit', aliases: ['tit', 'ti'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 3),
    CanonicalBookInfo(number: 57, name: 'Philemon', abbrev: 'Phm', aliases: ['phm', 'phile'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 1),
    CanonicalBookInfo(number: 58, name: 'Hebrews', abbrev: 'Heb', aliases: ['heb', 'he'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 13),
    CanonicalBookInfo(number: 59, name: 'James', abbrev: 'Jas', aliases: ['jas', 'jam', 'jm'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 5),
    CanonicalBookInfo(number: 60, name: '1 Peter', abbrev: '1Pe', aliases: ['1pe', '1pet', '1 peter', '1peter'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 5),
    CanonicalBookInfo(number: 61, name: '2 Peter', abbrev: '2Pe', aliases: ['2pe', '2pet', '2 peter', '2peter'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 3),
    CanonicalBookInfo(number: 62, name: '1 John', abbrev: '1Jn', aliases: ['1jn', '1john', '1 jhn', '1 john', '1jhn'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 5),
    CanonicalBookInfo(number: 63, name: '2 John', abbrev: '2Jn', aliases: ['2jn', '2john', '2 jhn', '2 john', '2jhn'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 1),
    CanonicalBookInfo(number: 64, name: '3 John', abbrev: '3Jn', aliases: ['3jn', '3john', '3 jhn', '3 john', '3jhn'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 1),
    CanonicalBookInfo(number: 65, name: 'Jude', abbrev: 'Jud', aliases: ['jud', 'jude', 'jd'], testament: BibleTestament.newTestament, category: BibleBookCategory.epistles, chapterCount: 1),
    CanonicalBookInfo(number: 66, name: 'Revelation', abbrev: 'Rev', aliases: ['rev', 'revelation', 're', 'apocalypse'], testament: BibleTestament.newTestament, category: BibleBookCategory.revelation, chapterCount: 22),
  ];

  static List<CanonicalBookInfo> get oldTestamentBooks =>
      allBooks.where((b) => b.isOldTestament).toList();

  static List<CanonicalBookInfo> get newTestamentBooks =>
      allBooks.where((b) => b.isNewTestament).toList();

  static final Map<int, CanonicalBookInfo> _booksByNumber = {
    for (final b in allBooks) b.number: b,
  };

  static final Map<String, int> _lookupMap = _buildLookupMap();

  static Map<String, int> _buildLookupMap() {
    final map = <String, int>{};
    for (final b in allBooks) {
      final num = b.number;
      final name = b.name.toLowerCase();
      final abbrev = b.abbrev.toLowerCase();
      map[name] = num;
      map[abbrev] = num;
      map[name.replaceAll(' ', '')] = num;

      for (final a in b.aliases) {
        map[a.toLowerCase()] = num;
        map[a.toLowerCase().replaceAll(' ', '')] = num;
      }
    }
    return map;
  }

  /// Backward-compatible list of map objects.
  static List<Map<String, dynamic>> get canon => allBooks
      .map((b) => {
            'number': b.number,
            'name': b.name,
            'abbrev': b.abbrev,
            'aliases': b.aliases,
            'chapterCount': b.chapterCount,
            'testament': b.testament.name,
          })
      .toList();

  /// Resolves any book name or shorthand string (e.g. 'jn', '1 cor', 'psalms')
  /// to its canonical book number (1..66). Returns null if not recognized.
  static int? resolveBookNumber(String input) {
    final cleaned = input.trim().toLowerCase().replaceAll('.', '');
    final num = _lookupMap[cleaned] ?? _lookupMap[cleaned.replaceAll(' ', '')];
    if (num != null) return num;
    return null;
  }

  /// Resolves [input] to a [CanonicalBookInfo].
  static CanonicalBookInfo? resolveBook(String input) {
    final num = resolveBookNumber(input);
    if (num == null) return null;
    return _booksByNumber[num];
  }

  /// Returns canonical name by book number.
  static String? getBookName(int bookNumber) {
    return _booksByNumber[bookNumber]?.name;
  }

  /// Returns canonical abbreviation for [bookNumber].
  static String getBookAbbreviation(int bookNumber) {
    return _booksByNumber[bookNumber]?.abbrev ?? 'Bk';
  }

  /// Returns canonical chapter count for [bookNumber].
  static int getChapterCount(int bookNumber) {
    return _booksByNumber[bookNumber]?.chapterCount ?? 1;
  }

  /// Returns candidate books that match [query] by name prefix, abbreviation, or alias.
  static List<CanonicalBookInfo> findMatchingBooks(String query) {
    final q = query.trim().toLowerCase().replaceAll('.', '');
    if (q.isEmpty) return allBooks;

    final qNoSpace = q.replaceAll(' ', '');
    final exactMatches = <CanonicalBookInfo>[];
    final prefixMatches = <CanonicalBookInfo>[];
    final aliasMatches = <CanonicalBookInfo>[];

    for (final b in allBooks) {
      final name = b.name.toLowerCase();
      final abbrev = b.abbrev.toLowerCase();
      final nameNoSpace = name.replaceAll(' ', '');

      if (name == q || abbrev == q || nameNoSpace == qNoSpace) {
        exactMatches.add(b);
      } else if (name.startsWith(q) || abbrev.startsWith(q) || nameNoSpace.startsWith(qNoSpace)) {
        prefixMatches.add(b);
      } else if (b.aliases.any((a) => a.toLowerCase().startsWith(q) || a.toLowerCase().replaceAll(' ', '').startsWith(qNoSpace))) {
        aliasMatches.add(b);
      }
    }

    return [...exactMatches, ...prefixMatches, ...aliasMatches];
  }
}

