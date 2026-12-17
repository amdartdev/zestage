import 'dart:convert';
import 'package:crypto/crypto.dart' as crypto;

import 'canonical_books.dart';

/// Metadata for a Bible version, 100% compatible with VidPsalm's `BibleMetadata.fromJson()`.
class BibleVersionInfo {
  final String id;
  final String abbreviation;
  final String name;
  final String language;
  final String languageName;
  final String copyright;
  final String publisher;
  final String? filePath;
  final String? fileHash; // SHA-256 hex digest
  final int fileSize;
  final int verseCount;
  final bool isInstalled;
  final String? downloadUrl;
  final DateTime updatedAt;

  // Extended dataset & Apocrypha fields
  final String relativePath;
  final bool hasApocrypha;
  final String? apocryphaRelativePath;
  final String? apocryphaHash;
  final int apocryphaSize;
  final String scope; // 'Full', 'NT', 'OT'
  final int bookCount;
  final int chapterCount;
  final Map<String, String> localizedBookNames;

  const BibleVersionInfo({
    required this.id,
    required this.abbreviation,
    required this.name,
    required this.language,
    required this.languageName,
    this.copyright = 'Public Domain',
    this.publisher = '',
    this.filePath,
    this.fileHash,
    this.fileSize = 0,
    required this.verseCount,
    this.isInstalled = false,
    this.downloadUrl,
    required this.updatedAt,
    required this.relativePath,
    required this.hasApocrypha,
    this.apocryphaRelativePath,
    this.apocryphaHash,
    this.apocryphaSize = 0,
    required this.scope,
    required this.bookCount,
    required this.chapterCount,
    this.localizedBookNames = const {},
  });

  /// Alias for `language` to preserve backward compatibility.
  String get locale => language;

  String displayBookName(String canonicalBookName) =>
      localizedBookNames[canonicalBookName] ?? canonicalBookName;

  BibleVersionInfo copyWith({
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
    String? relativePath,
    bool? hasApocrypha,
    String? apocryphaRelativePath,
    String? apocryphaHash,
    int? apocryphaSize,
    String? scope,
    int? bookCount,
    int? chapterCount,
    Map<String, String>? localizedBookNames,
  }) {
    return BibleVersionInfo(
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
      relativePath: relativePath ?? this.relativePath,
      hasApocrypha: hasApocrypha ?? this.hasApocrypha,
      apocryphaRelativePath:
          apocryphaRelativePath ?? this.apocryphaRelativePath,
      apocryphaHash: apocryphaHash ?? this.apocryphaHash,
      apocryphaSize: apocryphaSize ?? this.apocryphaSize,
      scope: scope ?? this.scope,
      bookCount: bookCount ?? this.bookCount,
      chapterCount: chapterCount ?? this.chapterCount,
      localizedBookNames: localizedBookNames ?? this.localizedBookNames,
    );
  }

  /// Serializes to JSON matching VidPsalm's `BibleMetadata.fromJson()` contract.
  Map<String, dynamic> toJson() => {
        'id': id,
        'abbreviation': abbreviation,
        'name': name,
        'language': language,
        'locale': language,
        'languageName': languageName,
        'copyright': copyright,
        'publisher': publisher,
        'filePath': filePath ?? relativePath,
        'relativePath': relativePath,
        'fileHash': fileHash,
        'fileSize': fileSize,
        'verseCount': verseCount,
        'isInstalled': isInstalled,
        'downloadUrl': downloadUrl,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'hasApocrypha': hasApocrypha,
        if (apocryphaRelativePath != null)
          'apocryphaRelativePath': apocryphaRelativePath,
        if (apocryphaHash != null) 'apocryphaHash': apocryphaHash,
        if (apocryphaSize > 0) 'apocryphaSize': apocryphaSize,
        'scope': scope,
        'bookCount': bookCount,
        'chapterCount': chapterCount,
        if (localizedBookNames.isNotEmpty)
          'localizedBookNames': localizedBookNames,
      };

  factory BibleVersionInfo.fromJson(Map<String, dynamic> json) {
    final abbr = json['abbreviation'] as String? ?? '';
    final lang =
        json['language'] as String? ?? json['locale'] as String? ?? 'en';
    final relPath = json['relativePath'] as String? ??
        json['filePath'] as String? ??
        'versions/$lang/${json['name']}.json';

    return BibleVersionInfo(
      id: json['id'] as String? ?? abbr.toLowerCase(),
      abbreviation: abbr,
      name: json['name'] as String? ?? '',
      language: lang,
      languageName: json['languageName'] as String? ??
          kLocaleLanguageNames[lang] ??
          lang,
      copyright: json['copyright'] as String? ?? 'Public Domain',
      publisher: json['publisher'] as String? ?? '',
      filePath: json['filePath'] as String? ?? relPath,
      fileHash: json['fileHash'] as String?,
      fileSize: json['fileSize'] as int? ?? 0,
      verseCount: json['verseCount'] as int? ?? 0,
      isInstalled: json['isInstalled'] as bool? ?? false,
      downloadUrl: json['downloadUrl'] as String?,
      updatedAt: json['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int)
          : DateTime.fromMillisecondsSinceEpoch(0),
      relativePath: relPath,
      hasApocrypha: json['hasApocrypha'] as bool? ?? false,
      apocryphaRelativePath: json['apocryphaRelativePath'] as String?,
      apocryphaHash: json['apocryphaHash'] as String?,
      apocryphaSize: json['apocryphaSize'] as int? ?? 0,
      scope: json['scope'] as String? ?? 'Full',
      bookCount: json['bookCount'] as int? ?? 66,
      chapterCount: json['chapterCount'] as int? ?? 1189,
      localizedBookNames: (json['localizedBookNames'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v as String)) ??
          const {},
    );
  }

  static String computeSha256(String content) =>
      crypto.sha256.convert(utf8.encode(content)).toString();
}

class BibleReference {
  final String canonicalBook;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
  final List<int>? specificVerses;

  const BibleReference({
    required this.canonicalBook,
    required this.chapter,
    this.startVerse,
    this.endVerse,
    this.specificVerses,
  });

  CanonicalBookInfo? get bookInfo => kCanonicalBookByName[canonicalBook];

  int get bookNumber => bookInfo?.number ?? 1;

  String format({String? localizedBookName}) {
    final bookTitle = localizedBookName ?? canonicalBook;
    if (specificVerses != null && specificVerses!.isNotEmpty) {
      return '$bookTitle $chapter:${specificVerses!.join(",")}';
    }
    if (startVerse == null) return '$bookTitle $chapter';
    if (endVerse == null || endVerse == startVerse) {
      return '$bookTitle $chapter:$startVerse';
    }
    return '$bookTitle $chapter:$startVerse-$endVerse';
  }

  @override
  String toString() => format();
}

/// Represents a single Bible verse, compatible with VidPsalm's `BibleVerseItem`.
class BibleVerse {
  final String id;
  final String translationId;
  final String versionAbbreviation;
  final int bookNumber;
  final String canonicalBook;
  final String displayBookName;
  final int chapter;
  final int verse;
  final String text;

  const BibleVerse({
    required this.id,
    required this.translationId,
    required this.versionAbbreviation,
    required this.bookNumber,
    required this.canonicalBook,
    required this.displayBookName,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  String get translationAbbrev => versionAbbreviation;
  String get bookName => displayBookName;
  String get reference => '$displayBookName $chapter:$verse';
  String get referenceLabel => reference;
  String get fullHeader =>
      '$displayBookName $chapter:$verse ($versionAbbreviation)';

  Map<String, dynamic> toJson() => {
        'id': id,
        'translationId': translationId,
        'translationAbbrev': versionAbbreviation,
        'bookNumber': bookNumber,
        'bookName': displayBookName,
        'chapter': chapter,
        'verse': verse,
        'text': text,
      };
}

class ParallelVerseSlice {
  final int bookNumber;
  final String canonicalBook;
  final int chapter;
  final int verse;
  final Map<String, BibleVerse> translations; // versionAbbreviation -> BibleVerse

  const ParallelVerseSlice({
    required this.bookNumber,
    required this.canonicalBook,
    required this.chapter,
    required this.verse,
    required this.translations,
  });
}

class LoadedBibleVersion {
  final BibleVersionInfo info;
  final bool apocryphaIncluded;
  /// `Map<CanonicalBookName, Map<ChapterNumber, Map<VerseNumber, Text>>>`
  final Map<String, Map<int, Map<int, String>>> books;
  final Map<int, String> _bookNameByNumber = {};

  LoadedBibleVersion({
    required this.info,
    required this.apocryphaIncluded,
    required this.books,
  }) {
    for (final bName in books.keys) {
      final bInfo = kCanonicalBookByName[bName];
      if (bInfo != null) {
        _bookNameByNumber[bInfo.number] = bName;
      }
    }
  }

  List<String> get availableBooks => books.keys.toList(growable: false);

  int getChapterCount(String canonicalBook) =>
      books[canonicalBook]?.length ?? 0;

  int getVerseCount(String canonicalBook, int chapter) =>
      books[canonicalBook]?[chapter]?.length ?? 0;

  /// Instant <0.01ms verse lookup by bookNumber, chapter, and verse (matches VidPsalm `BibleVersion.getVerse`).
  BibleVerse? getVerse(int bookNumber, int chapter, int verse) {
    final canonicalBook = _bookNameByNumber[bookNumber];
    if (canonicalBook == null) return null;
    final text = books[canonicalBook]?[chapter]?[verse];
    if (text == null) return null;
    return BibleVerse(
      id: '${info.id}_${bookNumber}_${chapter}_$verse',
      translationId: info.id,
      versionAbbreviation: info.abbreviation,
      bookNumber: bookNumber,
      canonicalBook: canonicalBook,
      displayBookName: info.displayBookName(canonicalBook),
      chapter: chapter,
      verse: verse,
      text: text,
    );
  }

  /// Exports this loaded version into the exact JSON envelope format expected by
  /// `vidpsalm`'s `BibleVersion.fromRawJson()`.
  Map<String, dynamic> toVidPsalmJsonMap({bool includeApocryphaBooks = false}) {
    final bookList = <Map<String, dynamic>>[];
    for (final entry in books.entries) {
      final canonicalName = entry.key;
      final bInfo = kCanonicalBookByName[canonicalName];
      if (bInfo == null) continue;
      if (!includeApocryphaBooks && bInfo.number > 66) continue;

      bookList.add({
        'bookNumber': bInfo.number,
        'name': info.displayBookName(canonicalName),
        'abbreviation': bInfo.abbrev,
        'chapters': entry.value.map(
          (chNum, vMap) => MapEntry(
            chNum.toString(),
            vMap.map((vNum, txt) => MapEntry(vNum.toString(), txt)),
          ),
        ),
      });
    }

    return {
      'schemaVersion': 1,
      'id': info.id,
      'abbreviation': info.abbreviation,
      'name': info.name,
      'language': info.language,
      'languageName': info.languageName,
      'copyright': info.copyright,
      'publisher': info.publisher,
      if (info.fileHash != null) 'fileHash': info.fileHash,
      'books': bookList,
    };
  }

  String toVidPsalmRawJson({bool includeApocryphaBooks = false}) =>
      jsonEncode(toVidPsalmJsonMap(includeApocryphaBooks: includeApocryphaBooks));
}
