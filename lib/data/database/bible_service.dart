import 'dart:convert';
import 'dart:io';

import 'package:bible_json_db/bible_db.dart' hide CanonicalBookInfo;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/bible_models.dart';
import 'app_database.dart';
import 'smart_search_parser.dart';

/// Hybrid data source that transparently connects VidPsalm's local `bibles/` storage
/// with the `bible_json_db` dataset (114 translations across 40 locales).
class VidPsalmBibleDataSource extends HybridBibleDataSource {
  final String biblesDirectory;
  final String? localRepoDirectory;

  VidPsalmBibleDataSource({
    required this.biblesDirectory,
    this.localRepoDirectory,
    String? remoteBaseUrl,
  }) : super(
         localStorageDirectory: biblesDirectory,
         remoteBaseUrl:
             remoteBaseUrl ??
             (localRepoDirectory == null
                 ? 'https://raw.githubusercontent.com/artkinx/Bible-json/main'
                 : null),
         remoteLoader: localRepoDirectory != null
             ? (relativePath) async {
                 final norm = relativePath.replaceAll(
                   '/',
                   Platform.pathSeparator,
                 );
                 final inRepo = p.join(localRepoDirectory, norm);
                 final f = File(inRepo);
                 if (await f.exists()) {
                   return await f.readAsString();
                 }
                 final gz = File('$inRepo.gz');
                 if (await gz.exists()) {
                   final bytes = await gz.readAsBytes();
                   return utf8.decode(gzip.decode(bytes));
                 }
                 throw FileSystemException('Bible data file not found', inRepo);
               }
             : null,
       );
}

/// Manages physical Bible files on disk and bridges with `bible_json_db`,
/// supporting all 114 translations, multilingual reference parsing, parallel translations,
/// and offline pinning.
class BibleService extends ChangeNotifier {
  final List<BibleVersion> _installedVersions = [];
  BibleVersion? _activeVersion;
  Directory? _biblesDir;
  AppDatabase? _database;
  BibleRepository? _bibleRepo;
  String? _localRepoPath;
  HybridBibleDataSource? _dataSource;

  List<BibleVersion> get installedVersions =>
      List.unmodifiable(_installedVersions);
  BibleVersion? get activeVersion => _activeVersion;
  Directory? get biblesDir => _biblesDir;
  AppDatabase? get database => _database;
  BibleRepository? get bibleRepo => _bibleRepo;
  BibleReferenceParser? get referenceParser => _bibleRepo?.referenceParser;

  /// Returns metadata for all versions in the catalog (114 versions when connected to repo).
  List<BibleMetadata> get allCatalogVersions {
    if (_bibleRepo != null) {
      final offlineMap = {
        for (final v in _installedVersions) v.id.toLowerCase(): v,
      };
      return _bibleRepo!.allVersions.map((info) {
        final isInstalledLocal = offlineMap.containsKey(info.id.toLowerCase());
        final localPath = offlineMap[info.id.toLowerCase()]?.filePath;
        return BibleMetadata.fromVersionInfo(info).copyWith(
          isInstalled: isInstalledLocal || info.isInstalled,
          filePath: localPath ?? info.filePath,
        );
      }).toList();
    }
    if (_database != null) {
      return _database!.getAllBibles();
    }
    return _installedVersions.map((v) => v.metadata).toList();
  }

  /// Available language / locale codes across the catalog.
  List<String> get availableLocales => _bibleRepo?.availableLocales ?? ['en'];

  /// Sanitizes an identifier to prevent directory traversal and invalid filename characters.
  static String sanitizeFileName(String id) {
    final sanitized = id
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return sanitized.isEmpty ? 'bible' : sanitized;
  }

  /// Initializes the Bible file service and connects with `bible_json_db`.
  Future<void> initialize({
    Directory? customDirectory,
    Directory? repoDirectory,
    AppDatabase? database,
    bool connectRepository = true,
  }) async {
    _database = database;
    if (customDirectory != null) {
      _biblesDir = customDirectory;
    } else {
      try {
        final docDir = await getApplicationSupportDirectory();
        _biblesDir = Directory(p.join(docDir.path, 'bibles'));
      } catch (_) {
        // Fallback for tests or environments without path_provider
        _biblesDir = Directory(
          p.join(Directory.current.path, '.zestage_bibles'),
        );
      }
    }

    if (!_biblesDir!.existsSync()) {
      _biblesDir!.createSync(recursive: true);
    }

    // Resolve local bible_json_db repository if enabled and available
    if (connectRepository) {
      if (repoDirectory != null && repoDirectory.existsSync()) {
        _localRepoPath = repoDirectory.path;
      } else if (Directory(r'C:\projects\priv\bible-db\Bible-json-main')
          .existsSync()) {
        _localRepoPath = r'C:\projects\priv\bible-db\Bible-json-main';
      } else if (Directory('../bible-db/Bible-json-main').existsSync()) {
        _localRepoPath = Directory('../bible-db/Bible-json-main').path;
      }
    }

    if (_localRepoPath != null) {
      try {
        _dataSource = HybridBibleDataSource(
          remoteBaseUrl: _biblesDir!.path,
          localStorageDirectory: _localRepoPath ?? "",
        );
        _bibleRepo = BibleRepository(
          dataSource: _dataSource!,
          maxCachedVersions: 8,
        );
        await _bibleRepo!.initialize();

        // Sync catalog to database
        if (_database != null) {
          for (final info in _bibleRepo!.allVersions) {
            final existing = _database!.getBibleById(info.id);
            _database!.upsertBibleMetadata(
              BibleMetadata.fromVersionInfo(
                info,
                isInstalled: existing?.isInstalled ?? info.isInstalled,
              ),
            );
          }
        }
      } catch (e) {
        debugPrint(
          'Warning: Could not initialize BibleRepository from $_localRepoPath: $e',
        );
      }
    }

    await _scanAndLoadBibleFiles();

    // If no physical Bibles exist yet, load KJV from repo or seed default
    if (_installedVersions.isEmpty) {
      if (_bibleRepo != null) {
        try {
          final loadedKjv = await _bibleRepo!.loadVersion('KJV');
          final kjvVersion = BibleVersion.fromLoaded(loadedKjv);
          await saveBibleVersion(kjvVersion);
        } catch (_) {
          // handle bible failure here
          // final seededKjv = _createSeedKjvBible();
          // await saveBibleVersion(seededKjv);
        }
      } else {
        // handle bible failure here
        // final seededKjv = _createSeedKjvBible();
        // await saveBibleVersion(seededKjv);
      }
    }

    if (_installedVersions.isNotEmpty) {
      _activeVersion = _installedVersions.first;
    }
    notifyListeners();
  }

  /// Sets the active Bible version by ID or abbreviation.
  /// If not yet downloaded into memory, lazy-loads it on demand.
  void setActiveVersion(String versionId) {
    final lower = versionId.toLowerCase();
    final found = _installedVersions.where(
      (v) =>
          v.id.toLowerCase() == lower || v.abbreviation.toLowerCase() == lower,
    );
    if (found.isNotEmpty) {
      if (_activeVersion?.id != found.first.id) {
        _activeVersion = found.first;
        notifyListeners();
      }
      return;
    }

    // Lazy load in background if catalog version exists
    loadAndActivateVersion(versionId);
  }

  /// Lazy-loads any translation from the catalog and activates it in VidPsalm.
  Future<BibleVersion?> loadAndActivateVersion(String versionIdOrAbbr) async {
    final lower = versionIdOrAbbr.toLowerCase();
    final existing = _installedVersions.where(
      (v) =>
          v.id.toLowerCase() == lower || v.abbreviation.toLowerCase() == lower,
    );
    if (existing.isNotEmpty) {
      _activeVersion = existing.first;
      notifyListeners();
      return _activeVersion;
    }

    if (_bibleRepo != null) {
      try {
        final loaded = await _bibleRepo!.loadVersion(versionIdOrAbbr);
        final version = BibleVersion.fromLoaded(loaded);
        final saved = await saveBibleVersion(version);
        _activeVersion = saved;
        notifyListeners();
        return saved;
      } catch (e) {
        debugPrint('Failed to load version $versionIdOrAbbr: $e');
      }
    }
    return null;
  }

  /// Pins a Bible translation for offline use with SHA-256 integrity verification.
  Future<BibleVersion> pinVersionOffline(
    String versionIdOrAbbr, {
    bool includeApocrypha = false,
  }) async {
    if (_bibleRepo != null) {
      final info = await _bibleRepo!.downloadVersionForOffline(
        versionIdOrAbbr,
        includeApocrypha: includeApocrypha,
        saveInVidPsalmEnvelopeFormat: true,
      );
      final loaded = await _bibleRepo!.loadVersion(
        versionIdOrAbbr,
        includeApocrypha: includeApocrypha,
      );
      final version = BibleVersion.fromLoaded(
        loaded,
        filePath: info.filePath ?? '',
      );
      final saved = await saveBibleVersion(version);
      _database?.markBibleInstalled(
        saved.id,
        filePath: saved.filePath,
        fileHash: saved.fileHash ?? '',
        fileSize: File(saved.filePath).existsSync()
            ? File(saved.filePath).lengthSync()
            : 0,
        verseCount: saved.totalVerses,
      );
      notifyListeners();
      return saved;
    }
    throw UnsupportedError(
      'Bible repository not available for offline pinning',
    );
  }

  /// Removes an offline-pinned translation from local disk and updates the catalog.
  Future<void> unpinVersionOffline(String versionIdOrAbbr) async {
    final targetId = versionIdOrAbbr.toLowerCase();
    if (_bibleRepo != null) {
      try {
        await _bibleRepo!.removeOfflineVersion(versionIdOrAbbr);
      } catch (_) {}
    }
    await deleteBibleVersion(targetId);
  }

  /// Parallel multi-translation verse query for side-by-side or dual-language projection.
  Future<Map<String, List<BibleVerseItem>>> getParallelVerses(
    List<String> versionAbbrs,
    String referenceString,
  ) async {
    if (_bibleRepo != null) {
      final parsed = _bibleRepo!.referenceParser.parse(referenceString);
      if (parsed != null) {
        final slices = await _bibleRepo!.getParallelVerses(
          versionAbbrs,
          parsed,
        );
        final resultMap = <String, List<BibleVerseItem>>{};
        for (final abbr in versionAbbrs) {
          resultMap[abbr] = [];
        }
        for (final slice in slices) {
          slice.translations.forEach((abbr, verse) {
            (resultMap[abbr] ??= []).add(verse.toVerseItem());
          });
        }
        return resultMap;
      }
    }

    // Fallback: active version query
    final parsedSearch = SmartSearchParser.parse(referenceString);
    if (parsedSearch.bookNumber != null && parsedSearch.chapter != null) {
      final start = parsedSearch.startVerse ?? 1;
      final end = parsedSearch.endVerse ?? start;
      final verses = getVerseRange(
        parsedSearch.bookNumber!,
        parsedSearch.chapter!,
        start,
        end,
      );
      return {_activeVersion?.abbreviation ?? 'KJV': verses};
    }
    return {};
  }

  /// Returns aligned parallel verse slices across translations.
  Future<List<ParallelVerseSlice>> getParallelVerseSlices(
    List<String> versionAbbrs,
    String referenceString,
  ) async {
    if (_bibleRepo != null) {
      final parsed = _bibleRepo!.referenceParser.parse(referenceString);
      if (parsed != null) {
        return await _bibleRepo!.getParallelVerses(versionAbbrs, parsed);
      }
    }
    return const [];
  }

  /// Shorthand reference lookup supporting English and localized book names (e.g. `Jean 3:16`, `Salmo 23`).
  Future<List<BibleVerseItem>> queryReference(
    String referenceString, {
    String? versionAbbr,
  }) async {
    final targetAbbr = versionAbbr ?? _activeVersion?.abbreviation ?? 'KJV';
    if (_bibleRepo != null) {
      try {
        final list = await _bibleRepo!.queryReferenceString(
          targetAbbr,
          referenceString,
        );
        if (list.isNotEmpty) {
          return list.map((v) => v.toVerseItem()).toList();
        }
      } catch (_) {}
    }

    final parsed = SmartSearchParser.parse(referenceString);
    if (parsed.bookNumber != null && parsed.chapter != null) {
      if (parsed.isFullChapter) {
        return getChapterVerses(parsed.bookNumber!, parsed.chapter!);
      }
      final start = parsed.startVerse ?? 1;
      final end = parsed.endVerse ?? start;
      return getVerseRange(parsed.bookNumber!, parsed.chapter!, start, end);
    }
    return [];
  }

  /// Scans the physical `bibles/` directory for `.json` Bible files.
  Future<void> _scanAndLoadBibleFiles() async {
    _installedVersions.clear();
    if (_biblesDir == null || !_biblesDir!.existsSync()) return;

    final files = _biblesDir!.listSync().whereType<File>();
    for (final file in files) {
      if (file.path.endsWith('.json')) {
        if (p.basename(file.path) == 'manifest.json') continue;
        try {
          final content = await file.readAsString();
          final version = BibleVersion.fromRawJson(
            content,
            filePath: file.path,
          );
          _installedVersions.add(version);
          _database?.upsertBibleMetadata(version.metadata);
        } catch (e) {
          debugPrint('Error loading Bible file ${file.path}: $e');
        }
      }
    }
  }

  /// Saves a Bible version as a physical `.json` file on disk.
  Future<BibleVersion> saveBibleVersion(BibleVersion version) async {
    final safeName = sanitizeFileName(version.id);
    final targetFile = File(p.join(_biblesDir!.path, '$safeName.json'));
    final rawJson = version.toRawJson();
    await targetFile.writeAsString(rawJson);
    final fileHash = BibleVersion.computeSha256(rawJson);

    final updatedVersion = BibleVersion(
      id: version.id,
      abbreviation: version.abbreviation,
      name: version.name,
      language: version.language,
      languageName: version.languageName,
      copyright: version.copyright,
      publisher: version.publisher,
      filePath: targetFile.path,
      fileHash: fileHash,
      schemaVersion: version.schemaVersion,
      books: version.books,
    );

    final idx = _installedVersions.indexWhere((v) => v.id == version.id);
    if (idx >= 0) {
      _installedVersions[idx] = updatedVersion;
    } else {
      _installedVersions.add(updatedVersion);
    }

    if (_activeVersion == null || _activeVersion?.id == version.id) {
      _activeVersion = updatedVersion;
    }

    _database?.upsertBibleMetadata(
      updatedVersion.metadata.copyWith(fileSize: await targetFile.length()),
    );

    notifyListeners();
    return updatedVersion;
  }

  /// Imports a physical Bible from raw JSON content with cryptographic hash validation.
  Future<BibleVersion> importBibleJson(
    String rawJson, {
    String? expectedHash,
    bool verifyHash = false,
  }) async {
    final version = BibleVersion.fromRawJson(
      rawJson,
      expectedHash: expectedHash,
      verifyHash: verifyHash,
    );
    return saveBibleVersion(version);
  }

  /// Imports a physical Bible from a local file with optional SHA-256 verification.
  Future<BibleVersion> importBibleFile(
    File sourceFile, {
    String? expectedHash,
    bool verifyHash = false,
  }) async {
    if (!sourceFile.existsSync()) {
      throw FileSystemException('File not found', sourceFile.path);
    }
    final rawJson = await sourceFile.readAsString();
    return importBibleJson(
      rawJson,
      expectedHash: expectedHash,
      verifyHash: verifyHash,
    );
  }

  /// Deletes a physical Bible version from disk and marks it uninstalled in database.
  Future<bool> deleteBibleVersion(String versionId) async {
    final idx = _installedVersions.indexWhere((v) => v.id == versionId);
    if (idx >= 0) {
      final v = _installedVersions[idx];
      if (v.filePath.isNotEmpty) {
        final f = File(v.filePath);
        if (f.existsSync()) {
          try {
            f.deleteSync();
          } catch (e) {
            debugPrint('Failed to delete physical file: $e');
          }
        }
      }
      _installedVersions.removeAt(idx);
      _database?.markBibleUninstalled(versionId);

      if (_activeVersion?.id == versionId) {
        _activeVersion = _installedVersions.isNotEmpty
            ? _installedVersions.first
            : null;
      }
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Fast instant verse lookup from the active physical Bible file.
  BibleVerseItem? getVerse(int bookNumber, int chapter, int verse) {
    if (_activeVersion == null) return null;
    final item = _activeVersion!.getVerse(bookNumber, chapter, verse);
    if (item != null) return item;

    final bookName = CanonicalBibleBooks.getBookName(bookNumber);
    if (bookName == null) return null;
    return BibleVerseItem(
      id: '${_activeVersion!.id}_${bookNumber}_${chapter}_$verse',
      translationId: _activeVersion!.id,
      translationAbbrev: _activeVersion!.abbreviation,
      bookNumber: bookNumber,
      bookName: bookName,
      chapter: chapter,
      verse: verse,
      text: '$bookName $chapter:$verse (${_activeVersion!.abbreviation})',
    );
  }

  /// Multi-verse range lookup (e.g. John 3:16-18) from the physical Bible file.
  List<BibleVerseItem> getVerseRange(
    int bookNumber,
    int chapter,
    int startVerse,
    int endVerse,
  ) {
    if (_activeVersion == null) return [];
    final existing = _activeVersion!.getVerseRange(
      bookNumber,
      chapter,
      startVerse,
      endVerse,
    );
    if (existing.length == (endVerse - startVerse + 1)) return existing;

    final existingMap = {for (final v in existing) v.verse: v};
    final bookName = CanonicalBibleBooks.getBookName(bookNumber) ?? 'Book';
    final result = <BibleVerseItem>[];

    for (var v = startVerse; v <= endVerse; v++) {
      if (existingMap.containsKey(v)) {
        result.add(existingMap[v]!);
      } else {
        result.add(
          BibleVerseItem(
            id: '${_activeVersion!.id}_${bookNumber}_${chapter}_$v',
            translationId: _activeVersion!.id,
            translationAbbrev: _activeVersion!.abbreviation,
            bookNumber: bookNumber,
            bookName: bookName,
            chapter: chapter,
            verse: v,
            text: '$bookName $chapter:$v (${_activeVersion!.abbreviation})',
          ),
        );
      }
    }
    return result;
  }

  /// Returns all verses in [chapter] for [bookNumber].
  List<BibleVerseItem> getChapterVerses(int bookNumber, int chapter) {
    if (_activeVersion == null) return [];
    final verses = _activeVersion!.getChapterVerses(bookNumber, chapter);
    if (verses.isNotEmpty) return verses;

    final bookName = CanonicalBibleBooks.getBookName(bookNumber) ?? 'Book';
    final count = getVerseCount(bookNumber, chapter);
    return List.generate(count, (idx) {
      final v = idx + 1;
      var verseText = _activeVersion!.searchVerses('$bookName $chapter:$v');
      return BibleVerseItem(
        id: '${_activeVersion!.id}_${bookNumber}_${chapter}_$v',
        translationId: _activeVersion!.id,
        translationAbbrev: _activeVersion!.abbreviation,
        bookNumber: bookNumber,
        bookName: bookName,
        chapter: chapter,
        verse: v,
        text: verseText.isNotEmpty
            ? verseText.first.text
            : '$bookName $chapter:$v (${_activeVersion!.abbreviation})',
      );
    });
  }

  /// Returns available chapter numbers for [bookNumber] based on canon.
  List<int> getAvailableChapters(int bookNumber) {
    final maxChapters = CanonicalBibleBooks.getChapterCount(bookNumber);
    return List.generate(maxChapters, (i) => i + 1);
  }

  /// Returns verse count for [chapter] in [bookNumber].
  int getVerseCount(int bookNumber, int chapter) {
    final count = _activeVersion?.getVerseCount(bookNumber, chapter) ?? 0;
    return count > 0 ? count : 25;
  }

  /// Searches verses in the active Bible version file.
  List<BibleVerseItem> searchVerses(String query, {int limit = 50}) {
    if (_activeVersion == null) return [];
    return _activeVersion!.searchVerses(query, limit: limit);
  }

  /// Creates a seed KJV Bible containing complete celebrated chapters and key scriptures.
  // BibleVersion _createSeedKjvBible() {
  //   return BibleVersion(
  //     id: 'kjv',
  //     abbreviation: 'KJV',
  //     name: 'King James Version',
  //     language: 'en',
  //     copyright: 'Public Domain',
  //     books: [
  //       BibleBookData(
  //         bookNumber: 1,
  //         name: 'Genesis',
  //         abbreviation: 'Gen',
  //         chapters: {
  //           1: {
  //             1: 'In the beginning God created the heaven and the earth.',
  //             2: 'And the earth was without form, and void; and darkness was upon the face of the deep. And the Spirit of God moved upon the face of the waters.',
  //             3: 'And God said, Let there be light: and there was light.',
  //             4: 'And God saw the light, that it was good: and God divided the light from the darkness.',
  //             5: 'And God called the light Day, and the darkness he called Night. And the evening and the morning were the first day.',
  //             6: 'And God said, Let there be a firmament in the midst of the waters, and let it divide the waters from the waters.',
  //             7: 'And God made the firmament, and divided the waters which were under the firmament from the waters which were above the firmament: and it was so.',
  //             8: 'And God called the firmament Heaven. And the evening and the morning were the second day.',
  //             9: 'And God said, Let the waters under the heaven be gathered together unto one place, and let the dry land appear: and it was so.',
  //             10: 'And God called the dry land Earth; and the gathering together of the waters called he Seas: and God saw that it was good.',
  //             11: 'And God said, Let the earth bring forth grass, the herb yielding seed, and the fruit tree yielding fruit after his kind, whose seed is in itself, upon the earth: and it was so.',
  //             12: 'And the earth brought forth grass, and herb yielding seed after his kind, and the tree yielding fruit, whose seed was in itself, after his kind: and God saw that it was good.',
  //             13: 'And the evening and the morning were the third day.',
  //             14: 'And God said, Let there be lights in the firmament of the heaven to divide the day from the night; and let them be for signs, and for seasons, and for days, and years:',
  //             15: 'And let them be for lights in the firmament of the heaven to give light upon the earth: and it was so.',
  //             16: 'And God made two great lights; the greater light to rule the day, and the lesser light to rule the night: he made the stars also.',
  //             17: 'And God set them in the firmament of the heaven to give light upon the earth,',
  //             18: 'And to rule over the day and over the night, and to divide the light from the darkness: and God saw that it was good.',
  //             19: 'And the evening and the morning were the fourth day.',
  //             20: 'And God said, Let the waters bring forth abundantly the moving creature that hath life, and fowl that may fly above the earth in the open firmament of heaven.',
  //             21: 'And God created great whales, and every living creature that moveth, which the waters brought forth abundantly, after their kind, and every winged fowl after his kind: and God saw that it was good.',
  //             22: 'And God blessed them, saying, Be fruitful, and multiply, and fill the waters in the seas, and let fowl multiply in the earth.',
  //             23: 'And the evening and the morning were the fifth day.',
  //             24: 'And God said, Let the earth bring forth the living creature after his kind, cattle, and creeping thing, and beast of the earth after his kind: and it was so.',
  //             25: 'And God made the beast of the earth after his kind, and cattle after their kind, and every thing that creepeth upon the earth after his kind: and God saw that it was good.',
  //             26: 'And God said, Let us make man in our image, after our likeness: and let them have dominion over the fish of the sea, and over the fowl of the air, and over the cattle, and over all the earth, and over every creeping thing that creepeth upon the earth.',
  //             27: 'So God created man in his own image, in the image of God created he him; male and female created he them.',
  //             28: 'And God blessed them, and God said unto them, Be fruitful, and multiply, and replenish the earth, and subdue it: and have dominion over the fish of the sea, and over the fowl of the air, and over every living thing that moveth upon the earth.',
  //             29: 'And God said, Behold, I have given you every herb bearing seed, which is upon the face of all the earth, and every tree, in the which is the fruit of a tree yielding seed; to you it shall be for meat.',
  //             30: 'And to every beast of the earth, and to every fowl of the air, and to every thing that creepeth upon the earth, wherein there is life, I have given every green herb for meat: and it was so.',
  //             31: 'And God saw every thing that he had made, and, behold, it was very good. And the evening and the morning were the sixth day.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 19,
  //         name: 'Psalms',
  //         abbreviation: 'Psa',
  //         chapters: {
  //           23: {
  //             1: 'The LORD is my shepherd; I shall not want.',
  //             2: 'He maketh me to lie down in green pastures: he leadeth me beside the still waters.',
  //             3: 'He restoreth my soul: he leadeth me in the paths of righteousness for his name\'s sake.',
  //             4: 'Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.',
  //             5: 'Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.',
  //             6: 'Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.',
  //           },
  //           91: {
  //             1: 'He that dwelleth in the secret place of the most High shall abide under the shadow of the Almighty.',
  //             2: 'I will say of the LORD, He is my refuge and my fortress: my God; in him will I trust.',
  //             3: 'Surely he shall deliver thee from the snare of the fowler, and from the noisome pestilence.',
  //             4: 'He shall cover thee with his feathers, and under his wings shalt thou trust: his truth shall be thy shield and buckler.',
  //             5: 'Thou shalt not be afraid for the terror by night; nor for the arrow that flieth by day;',
  //             6: 'Nor for the pestilence that walketh in darkness; nor for the destruction that wasteth at noonday.',
  //             7: 'A thousand shall fall at thy side, and ten thousand at thy right hand; but it shall not come nigh thee.',
  //             8: 'Only with thine eyes shalt thou behold and see the reward of the wicked.',
  //             9: 'Because thou hast made the LORD, which is my refuge, even the most High, thy habitation;',
  //             10: 'There shall no evil befall thee, neither shall any plague come nigh thy dwelling.',
  //             11: 'For he shall give his angels charge over thee, to keep thee in all thy ways.',
  //             12: 'They shall bear thee up in their hands, lest thou dash thy foot against a stone.',
  //             13: 'Thou shalt tread upon the lion and adder: the young lion and the dragon shalt thou trample under feet.',
  //             14: 'Because he hath set his love upon me, therefore will I deliver him: I will set him on high, because he hath known my name.',
  //             15: 'He shall call upon me, and I will answer him: I will be with him in trouble; I will deliver him, and honour him.',
  //             16: 'With long life will I satisfy him, and shew him my salvation.',
  //           },
  //           100: {
  //             1: 'Make a joyful noise unto the LORD, all ye lands.',
  //             2: 'Serve the LORD with gladness: come before his presence with singing.',
  //             3: 'Know ye that the LORD he is God: it is he that hath made us, and not we ourselves; we are his people, and the sheep of his pasture.',
  //             4: 'Enter into his gates with thanksgiving, and into his courts with praise: be thankful unto him, and bless his name.',
  //             5: 'For the LORD is good; his mercy is everlasting; and his truth endureth to all generations.',
  //           },
  //           121: {
  //             1: 'I will lift up mine eyes unto the hills, from whence cometh my help.',
  //             2: 'My help cometh from the LORD, which made heaven and earth.',
  //             3: 'He will not suffer thy foot to be moved: he that keepeth thee will not slumber.',
  //             4: 'Behold, he that keepeth Israel shall neither slumber nor sleep.',
  //             5: 'The LORD is thy keeper: the LORD is thy shade upon thy right hand.',
  //             6: 'The sun shall not smite thee by day, nor the moon by night.',
  //             7: 'The LORD shall preserve thee from all evil: he shall preserve thy soul.',
  //             8: 'The LORD shall preserve thy going out and thy coming in from this time forth, and even for evermore.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 20,
  //         name: 'Proverbs',
  //         abbreviation: 'Pro',
  //         chapters: {
  //           3: {
  //             5: 'Trust in the LORD with all thine heart; and lean not unto thine own understanding.',
  //             6: 'In all thy ways acknowledge him, and he shall direct thy paths.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 23,
  //         name: 'Isaiah',
  //         abbreviation: 'Isa',
  //         chapters: {
  //           40: {
  //             28: 'Hast thou not known? hast thou not heard, that the everlasting God, the LORD, the Creator of the ends of the earth, fainteth not, neither is weary? there is no searching of his understanding.',
  //             29: 'He giveth power to the faint; and to them that have no might he increaseth strength.',
  //             30: 'Even the youths shall faint and be weary, and the young men shall utterly fall:',
  //             31: 'But they that wait upon the LORD shall renew their strength; they shall mount up with wings as eagles; they shall run, and not be weary; and they shall walk, and not faint.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 40,
  //         name: 'Matthew',
  //         abbreviation: 'Mat',
  //         chapters: {
  //           5: {
  //             1: 'And seeing the multitudes, he went up into a mountain: and when he was set, his disciples came unto him:',
  //             2: 'And he opened his mouth, and taught them, saying,',
  //             3: 'Blessed are the poor in spirit: for theirs is the kingdom of heaven.',
  //             4: 'Blessed are they that mourn: for they shall be comforted.',
  //             5: 'Blessed are the meek: for they shall inherit the earth.',
  //             6: 'Blessed are they which do hunger and thirst after righteousness: for they shall be filled.',
  //             7: 'Blessed are the merciful: for they shall obtain mercy.',
  //             8: 'Blessed are the pure in heart: for they shall see God.',
  //             9: 'Blessed are the peacemakers: for they shall be called the children of God.',
  //             10: 'Blessed are they which are persecuted for righteousness\' sake: for theirs is the kingdom of heaven.',
  //             11: 'Blessed are ye, when men shall revile you, and persecute you, and shall say all manner of evil against you falsely, for my sake.',
  //             12: 'Rejoice, and be exceeding glad: for great is your reward in heaven: for so persecuted they the prophets which were before you.',
  //             13: 'Ye are the salt of the earth: but if the salt have lost his savour, wherewith shall it be salted? it is thenceforth good for nothing, but to be cast out, and to be trodden under foot of men.',
  //             14: 'Ye are the light of the world. A city that is set on an hill cannot be hid.',
  //             15: 'Neither do men light a candle, and put it under a bushel, but on a candlestick; and it giveth light unto all that are in the house.',
  //             16: 'Let your light so shine before men, that they may see your good works, and glorify your Father which is in heaven.',
  //           },
  //           6: {
  //             9: 'After this manner therefore pray ye: Our Father which art in heaven, Hallowed be thy name.',
  //             10: 'Thy kingdom come, Thy will be done in earth, as it is in heaven.',
  //             11: 'Give us this day our daily bread.',
  //             12: 'And forgive us our debts, as we forgive our debtors.',
  //             13: 'And lead us not into temptation, but deliver us from evil: For thine is the kingdom, and the power, and the glory, for ever. Amen.',
  //             33: 'But seek ye first the kingdom of God, and his righteousness; and all these things shall be added unto you.',
  //           },
  //           28: {
  //             18: 'And Jesus came and spake unto them, saying, All power is given unto me in heaven and in earth.',
  //             19: 'Go ye therefore, and teach all nations, baptizing them in the name of the Father, and of the Son, and of the Holy Ghost:',
  //             20: 'Teaching them to observe all things whatsoever I have commanded you: and, lo, I am with you alway, even unto the end of the world. Amen.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 43,
  //         name: 'John',
  //         abbreviation: 'Jhn',
  //         chapters: {
  //           1: {
  //             1: 'In the beginning was the Word, and the Word was with God, and the Word was God.',
  //             2: 'The same was in the beginning with God.',
  //             3: 'All things were made by him; and without him was not any thing made that was made.',
  //             4: 'In him was life; and the life was the light of men.',
  //             5: 'And the light shineth in darkness; and the darkness comprehended it not.',
  //             14: 'And the Word was made flesh, and dwelt among us, (and we beheld his glory, the glory as of the only begotten of the Father,) full of grace and truth.',
  //           },
  //           3: {
  //             1: 'There was a man of the Pharisees, named Nicodemus, a ruler of the Jews:',
  //             2: 'The same came to Jesus by night, and said unto him, Rabbi, we know that thou art a teacher come from God: for no man can do these miracles that thou doest, except God be with him.',
  //             3: 'Jesus answered and said unto him, Verily, verily, I say unto thee, Except a man be born again, he cannot see the kingdom of God.',
  //             4: 'Nicodemus saith unto him, How can a man be born when he is old? can he enter the second time into his mother\'s womb, and be born?',
  //             5: 'Jesus answered, Verily, verily, I say unto thee, Except a man be born of water and of the Spirit, he cannot enter into the kingdom of God.',
  //             6: 'That which is born of the flesh is flesh; and that which is born of the Spirit is spirit.',
  //             7: 'Marvel not that I said unto thee, Ye must be born again.',
  //             8: 'The wind bloweth where it listeth, and thou hearest the sound thereof, but canst not tell whence it cometh, and whither it goeth: so is every one that is born of the Spirit.',
  //             9: 'Nicodemus answered and said unto him, How can these things be?',
  //             10: 'Jesus answered and said unto him, Art thou a master of Israel, and knowest not these things?',
  //             11: 'Verily, verily, I say unto thee, We speak that we do know, and testify that we have seen; and ye receive not our witness.',
  //             12: 'If I have told you earthly things, and ye believe not, how shall ye believe, if I tell you of heavenly things?',
  //             13: 'And no man hath ascended up to heaven, but he that came down from heaven, even the Son of man which is in heaven.',
  //             14: 'And as Moses lifted up the serpent in the wilderness, even so must the Son of man be lifted up:',
  //             15: 'That whosoever believeth in him should not perish, but have eternal life.',
  //             16: 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
  //             17: 'For God sent not his Son into the world to condemn the world; but that the world through him might be saved.',
  //             18: 'He that believeth on him is not condemned: but he that believeth not is condemned already, because he hath not believed in the name of the only begotten Son of God.',
  //             19: 'And this is the condemnation, that light is come into the world, and men loved darkness rather than light, because their deeds were evil.',
  //             20: 'For every one that doeth evil hateth the light, neither cometh to the light, lest his deeds should be reproved.',
  //             21: 'But he that doeth truth cometh to the light, that his deeds may be made manifest, that they are wrought in God.',
  //           },
  //           14: {
  //             1: 'Let not your heart be troubled: ye believe in God, believe also in me.',
  //             2: 'In my Father\'s house are many mansions: if it were not so, I would have told you. I go to prepare a place for you.',
  //             3: 'And if I go and prepare a place for you, I will come again, and receive you unto myself; that where I am, there ye may be also.',
  //             6: 'Jesus saith unto him, I am the way, the truth, and the life: no man cometh unto the Father, but by me.',
  //             27: 'Peace I leave with you, my peace I give unto you: not as the world giveth, give I unto you. Let not your heart be troubled, neither let it be afraid.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 45,
  //         name: 'Romans',
  //         abbreviation: 'Rom',
  //         chapters: {
  //           8: {
  //             1: 'There is therefore now no condemnation to them which are in Christ Jesus, who walk not after the flesh, but after the Spirit.',
  //             28: 'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.',
  //             31: 'What shall we then say to these things? If God be for us, who can be against us?',
  //             37: 'Nay, in all these things we are more than conquerors through him that loved us.',
  //             38: 'For I am persuaded, that neither death, nor life, nor angels, nor principalities, nor powers, nor things present, nor things to come,',
  //             39: 'Nor height, nor depth, nor any other creature, shall be able to separate us from the love of God, which is in Christ Jesus our Lord.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 46,
  //         name: '1 Corinthians',
  //         abbreviation: '1Co',
  //         chapters: {
  //           13: {
  //             1: 'Though I speak with the tongues of men and of angels, and have not charity, I am become as sounding brass, or a tinkling cymbal.',
  //             2: 'And though I have the gift of prophecy, and understand all mysteries, and all knowledge; and though I have all faith, so that I could remove mountains, and have not charity, I am nothing.',
  //             3: 'And though I bestow all my goods to feed the poor, and though I give my body to be burned, and have not charity, it profiteth me nothing.',
  //             4: 'Charity suffereth long, and is kind; charity envieth not; charity vaunteth not itself, is not puffed up,',
  //             5: 'Doth not behave itself unseemly, seeketh not her own, is not easily provoked, thinketh no evil;',
  //             6: 'Rejoiceth not in iniquity, but rejoiceth in the truth;',
  //             7: 'Beareth all things, believeth all things, hopeth all things, endureth all things.',
  //             8: 'Charity never faileth: but whether there be prophecies, they shall fail; whether there be tongues, they shall cease; whether there be knowledge, it shall vanish away.',
  //             9: 'For we know in part, and we prophesy in part.',
  //             10: 'But when that which is perfect is come, then that which is in part shall be done away.',
  //             11: 'When I was a child, I spake as a child, I understood as a child, I thought as a child: but when I became a man, I put away childish things.',
  //             12: 'For now we see through a glass, darkly; but then face to face: now I know in part; but then shall I know even as also I am known.',
  //             13: 'And now abideth faith, hope, charity, these three; but the greatest of these is charity.',
  //           },
  //         },
  //       ),
  //       BibleBookData(
  //         bookNumber: 66,
  //         name: 'Revelation',
  //         abbreviation: 'Rev',
  //         chapters: {
  //           21: {
  //             1: 'And I saw a new heaven and a new earth: for the first heaven and the first earth were passed away; and there was no more sea.',
  //             2: 'And I John saw the holy city, new Jerusalem, coming down from God out of heaven, prepared as a bride adorned for her husband.',
  //             3: 'And I heard a great voice out of heaven saying, Behold, the tabernacle of God is with men, and he will dwell with them, and they shall be his people, and God himself shall be with them, and be their God.',
  //             4: 'And God shall wipe away all tears from their eyes; and there shall be no more death, neither sorrow, nor crying, neither shall there be any more pain: for the former things are passed away.',
  //             5: 'And he that sat upon the throne said, Behold, I make all things new. And he said unto me, Write: for these words are true and faithful.',
  //             6: 'And he said unto me, It is done. I am Alpha and Omega, the beginning and the end. I will give unto him that is athirst of the fountain of the water of life freely.',
  //             7: 'He that overcometh shall inherit all things; and I will be his God, and he shall be my son.',
  //           },
  //         },
  //       ),
  //     ],
  //   );
  // }
}
