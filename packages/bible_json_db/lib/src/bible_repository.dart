import 'dart:collection';
import 'dart:convert';

import 'bible_source.dart';
import 'canonical_books.dart';
import 'models.dart';
import 'reference_parser.dart';

/// Pure-Dart hybrid online/offline lazy-loading Bible repository for VideoPsalm modernization.
///
/// ### Online vs. Offline Lazy-Loading Architecture:
/// - **When Online**:
///   - [getAvailableVersions] returns all 114 versions in the catalog.
///   - [loadVersion] checks if the requested version has been downloaded locally; if so, it
///     loads from disk immediately. Otherwise, it lazy-loads the JSON over the network into
///     the in-memory LRU cache without permanently consuming disk space.
/// - **When Offline (No Internet)**:
///   - [getAvailableVersions] automatically filters to **only** the versions that the user
///     has downloaded to their computer file system (`isInstalled == true`).
///   - [loadVersion] lazy-loads from the local file system for installed versions, and throws
///     [OfflineVersionUnavailableException] if an un-installed version is requested.
/// - **Offline Pinning API**:
///   - Users can choose which versions to make accessible offline via [downloadVersionForOffline]
///     (with SHA-256 verification and optional VidPsalm envelope formatting) and remove them
///     via [removeOfflineVersion].
class BibleRepository {
  final BibleDataSource dataSource;
  final int maxCachedVersions;

  final Map<String, BibleVersionInfo> _versionsByAbbr = {};
  final Map<String, List<BibleVersionInfo>> _versionsByLocale = {};
  final LinkedHashMap<String, LoadedBibleVersion> _cache = LinkedHashMap();

  late final BibleReferenceParser referenceParser;
  bool _initialized = false;

  BibleRepository({
    required this.dataSource,
    this.maxCachedVersions = 6,
  });

  bool get isInitialized => _initialized;

  /// Initializes the repository by loading `manifest.json` and syncing local offline installation states.
  Future<void> initialize({String manifestPath = 'manifest.json'}) async {
    if (_initialized) return;
    final manifestJson = await dataSource.loadJsonMap(manifestPath);
    final versionsList = manifestJson['versions'] as List<dynamic>;

    final allLocalizedMaps = <Map<String, String>>[];
    for (final item in versionsList) {
      var info = BibleVersionInfo.fromJson(item as Map<String, dynamic>);
      final isLocal = await dataSource.isAvailableOffline(info.relativePath);
      final localPath = dataSource.getLocalFilePath(info.relativePath);
      info = info.copyWith(
        isInstalled: isLocal,
        filePath: localPath ?? info.relativePath,
      );

      _versionsByAbbr[info.abbreviation.toUpperCase()] = info;
      (_versionsByLocale[info.locale] ??= []).add(info);
      if (info.localizedBookNames.isNotEmpty) {
        allLocalizedMaps.add(info.localizedBookNames);
      }
    }

    referenceParser = BibleReferenceParser(localizedMappings: allLocalizedMaps);
    _initialized = true;
  }

  void _ensureInitialized() {
    if (!_initialized) {
      throw StateError(
        'BibleRepository.initialize() must be called before querying.',
      );
    }
  }

  /// Refreshes the `isInstalled` / `filePath` flags for all versions by checking the local file system.
  Future<void> refreshOfflineStates() async {
    _ensureInitialized();
    for (final key in _versionsByAbbr.keys.toList()) {
      final info = _versionsByAbbr[key]!;
      final isLocal = await dataSource.isAvailableOffline(info.relativePath);
      final localPath = dataSource.getLocalFilePath(info.relativePath);
      _versionsByAbbr[key] = info.copyWith(
        isInstalled: isLocal,
        filePath: localPath ?? info.relativePath,
      );
    }
    _rebuildLocaleIndex();
  }

  void _rebuildLocaleIndex() {
    _versionsByLocale.clear();
    for (final info in _versionsByAbbr.values) {
      (_versionsByLocale[info.locale] ??= []).add(info);
    }
  }

  /// Returns all 114 Bible versions in the catalog (regardless of connectivity).
  List<BibleVersionInfo> get allVersions {
    _ensureInitialized();
    return _versionsByAbbr.values.toList(growable: false);
  }

  /// Returns only the Bible versions that have been downloaded to the user's computer file system (`isInstalled == true`).
  List<BibleVersionInfo> get installedVersions {
    _ensureInitialized();
    return _versionsByAbbr.values
        .where((v) => v.isInstalled)
        .toList(growable: false);
  }

  /// Returns the accessible Bible versions based on current internet connectivity:
  /// - **When Online**: Returns all 114 versions in the catalog.
  /// - **When Offline**: Returns **only** the versions downloaded onto the user's computer file system (`installedVersions`).
  Future<List<BibleVersionInfo>> getAvailableVersions({
    bool? forceOffline,
  }) async {
    _ensureInitialized();
    final offline = forceOffline ?? !(await dataSource.isOnline());
    if (offline) {
      return installedVersions;
    }
    return allVersions;
  }

  /// Returns whether a specific version is downloaded and accessible offline on disk.
  Future<bool> isVersionAvailableOffline(String versionIdOrAbbr) async {
    _ensureInitialized();
    final info = getVersionInfo(versionIdOrAbbr);
    if (info == null) return false;
    return await dataSource.isAvailableOffline(info.relativePath);
  }

  /// Downloads and saves a specific Bible version to the user's local file system for offline access.
  ///
  /// - Verifies the SHA-256 `fileHash` against `manifest.json` when [verifySha256] is true.
  /// - Also downloads the companion Apocrypha file if the version has one and [includeApocrypha] is true.
  /// - If [saveInVidPsalmEnvelopeFormat] is true, writes the file on disk in `vidpsalm`'s
  ///   `BibleVersion.toRawJson()` envelope format (`{ id, abbreviation, books: [...] }`).
  Future<BibleVersionInfo> downloadVersionForOffline(
    String versionIdOrAbbr, {
    bool includeApocrypha = true,
    bool verifySha256 = true,
    bool saveInVidPsalmEnvelopeFormat = false,
  }) async {
    _ensureInitialized();
    final info = getVersionInfo(versionIdOrAbbr);
    if (info == null) {
      throw ArgumentError('Unknown Bible version: "$versionIdOrAbbr"');
    }

    String rawMainContent;
    final hybrid = dataSource is HybridBibleDataSource
        ? dataSource as HybridBibleDataSource
        : null;

    if (hybrid != null) {
      rawMainContent = await hybrid.fetchRemoteString(info.relativePath);
    } else {
      final map = await dataSource.loadJsonMap(info.relativePath);
      rawMainContent = jsonEncode(map);
    }

    if (verifySha256 && info.fileHash != null && info.fileHash!.isNotEmpty) {
      final actualHash = BibleVersionInfo.computeSha256(rawMainContent);
      if (actualHash.toLowerCase() != info.fileHash!.toLowerCase()) {
        throw FormatException(
          'SHA-256 integrity check failed for ${info.abbreviation}: '
          'expected ${info.fileHash}, got $actualHash',
        );
      }
    }

    String contentToSave = rawMainContent;
    if (saveInVidPsalmEnvelopeFormat) {
      final parsedBooks = <String, Map<int, Map<int, String>>>{};
      _parseBookMapInto(
        jsonDecode(rawMainContent) as Map<String, dynamic>,
        info,
        parsedBooks,
      );
      final loaded = LoadedBibleVersion(
        info: info,
        apocryphaIncluded: false,
        books: parsedBooks,
      );
      contentToSave = loaded.toVidPsalmRawJson();
    }

    final savedPath =
        await dataSource.saveOfflineFile(info.relativePath, contentToSave);

    if (includeApocrypha &&
        info.hasApocrypha &&
        info.apocryphaRelativePath != null) {
      String rawApocContent;
      if (hybrid != null) {
        rawApocContent =
            await hybrid.fetchRemoteString(info.apocryphaRelativePath!);
      } else {
        final apocMap =
            await dataSource.loadJsonMap(info.apocryphaRelativePath!);
        rawApocContent = jsonEncode(apocMap);
      }

      if (verifySha256 &&
          info.apocryphaHash != null &&
          info.apocryphaHash!.isNotEmpty) {
        final actualApocHash = BibleVersionInfo.computeSha256(rawApocContent);
        if (actualApocHash.toLowerCase() != info.apocryphaHash!.toLowerCase()) {
          throw FormatException(
            'SHA-256 integrity check failed for ${info.abbreviation} Apocrypha: '
            'expected ${info.apocryphaHash}, got $actualApocHash',
          );
        }
      }

      await dataSource.saveOfflineFile(
        info.apocryphaRelativePath!,
        rawApocContent,
      );
    }

    final updatedInfo = info.copyWith(
      isInstalled: true,
      filePath: savedPath,
      updatedAt: DateTime.now(),
    );
    _versionsByAbbr[info.abbreviation.toUpperCase()] = updatedInfo;
    _rebuildLocaleIndex();
    return updatedInfo;
  }

  /// Removes a downloaded Bible version from the user's local file system and marks `isInstalled = false`.
  Future<BibleVersionInfo> removeOfflineVersion(String versionIdOrAbbr) async {
    _ensureInitialized();
    final info = getVersionInfo(versionIdOrAbbr);
    if (info == null) {
      throw ArgumentError('Unknown Bible version: "$versionIdOrAbbr"');
    }

    await dataSource.removeOfflineFile(info.relativePath);
    if (info.hasApocrypha && info.apocryphaRelativePath != null) {
      await dataSource.removeOfflineFile(info.apocryphaRelativePath!);
    }

    final updatedInfo = info.copyWith(
      isInstalled: false,
      filePath: info.relativePath,
    );
    _versionsByAbbr[info.abbreviation.toUpperCase()] = updatedInfo;
    _rebuildLocaleIndex();
    return updatedInfo;
  }

  /// Returns all available locale codes (e.g., `en`, `es`, `fr`, `tl`, `zh`).
  List<String> get availableLocales {
    _ensureInitialized();
    return _versionsByLocale.keys.toList(growable: false);
  }

  /// Returns all versions for a specific locale (e.g. `'en'` or `'fr'`).
  List<BibleVersionInfo> getVersionsByLocale(
    String locale, {
    bool installedOnly = false,
  }) {
    _ensureInitialized();
    final list = _versionsByLocale[locale] ?? const [];
    if (installedOnly) {
      return list.where((v) => v.isInstalled).toList(growable: false);
    }
    return List.unmodifiable(list);
  }

  /// Looks up metadata for a version by `id` (`'kjv'`), `abbreviation` (`'KJV'`),
  /// or exact version name (`'KING JAMES BIBLE'`).
  BibleVersionInfo? getVersionInfo(String versionIdOrAbbr) {
    _ensureInitialized();
    final upper = versionIdOrAbbr.trim().toUpperCase();
    final byAbbr = _versionsByAbbr[upper];
    if (byAbbr != null) return byAbbr;

    for (final v in _versionsByAbbr.values) {
      if (v.id.toUpperCase() == upper || v.name.toUpperCase() == upper) {
        return v;
      }
    }
    return null;
  }

  /// Lazy-loads a Bible version into the in-memory LRU cache.
  ///
  /// - When online, loads from local disk if already downloaded, or over the network if not.
  /// - When offline, loads **only** if downloaded to the user's local file system; otherwise
  ///   throws [OfflineVersionUnavailableException].
  Future<LoadedBibleVersion> loadVersion(
    String versionIdOrAbbr, {
    bool includeApocrypha = false,
  }) async {
    _ensureInitialized();
    final info = getVersionInfo(versionIdOrAbbr);
    if (info == null) {
      throw ArgumentError('Unknown Bible version: "$versionIdOrAbbr"');
    }

    final wantApocrypha = includeApocrypha && info.hasApocrypha;
    final cacheKey = '${info.abbreviation}::${wantApocrypha ? "apoc" : "std"}';

    // If offline, enforce that only locally installed versions can be accessed
    final online = await dataSource.isOnline();
    if (!online) {
      final availableOffline =
          await dataSource.isAvailableOffline(info.relativePath);
      if (!availableOffline) {
        throw OfflineVersionUnavailableException(info.abbreviation);
      }
    }

    final existing = _cache.remove(cacheKey);
    if (existing != null) {
      _cache[cacheKey] = existing;
      return existing;
    }

    final rawMain = await dataSource.loadJsonMap(info.relativePath);
    final parsedBooks = <String, Map<int, Map<int, String>>>{};

    _parseBookMapInto(rawMain, info, parsedBooks);

    if (wantApocrypha && info.apocryphaRelativePath != null) {
      final canLoadApoc = online ||
          await dataSource.isAvailableOffline(info.apocryphaRelativePath!);
      if (canLoadApoc) {
        final rawApoc =
            await dataSource.loadJsonMap(info.apocryphaRelativePath!);
        _parseBookMapInto(rawApoc, info, parsedBooks);
      }
    }

    final loaded = LoadedBibleVersion(
      info: info,
      apocryphaIncluded: wantApocrypha,
      books: parsedBooks,
    );

    if (_cache.length >= maxCachedVersions) {
      _cache.remove(_cache.keys.first);
    }
    _cache[cacheKey] = loaded;
    return loaded;
  }

  /// Supports both flat `{ "Genesis": { "1": { "1": "..." } } }` JSON files AND
  /// `vidpsalm`'s `{ "id": ..., "books": [ { "bookNumber": 1, "chapters": ... } ] }` envelope format!
  void _parseBookMapInto(
    Map<String, dynamic> rawJson,
    BibleVersionInfo info,
    Map<String, Map<int, Map<int, String>>> target,
  ) {
    if (rawJson.containsKey('books') && rawJson['books'] is List) {
      final booksList = rawJson['books'] as List<dynamic>;
      for (final bItem in booksList) {
        if (bItem is! Map<String, dynamic>) continue;
        final bNum = bItem['bookNumber'] as int?;
        final canonicalName = bNum != null
            ? kCanonicalBookByNumber[bNum]?.name
            : bItem['name'] as String?;
        if (canonicalName == null) continue;
        final chaptersRaw = bItem['chapters'] as Map<String, dynamic>? ?? {};
        target[canonicalName] = _parseChaptersMap(chaptersRaw);
      }
      return;
    }

    final reverseLocalizedMap = <String, String>{};
    if (info.localizedBookNames.isNotEmpty) {
      info.localizedBookNames.forEach((canonical, localized) {
        reverseLocalizedMap[localized.trim().toLowerCase()] = canonical;
      });
    }

    int bookIndex = 0;
    rawJson.forEach((bookName, chaptersRaw) {
      if (chaptersRaw is! Map<String, dynamic>) return;
      bookIndex++;
      String canonicalKey = bookName;
      if (!kCanonicalBookByName.containsKey(canonicalKey)) {
        final mapped = reverseLocalizedMap[bookName.trim().toLowerCase()];
        if (mapped != null) {
          canonicalKey = mapped;
        } else if (bookIndex >= 1 && bookIndex <= 66) {
          canonicalKey = kCanonicalBookByNumber[bookIndex]?.name ?? bookName;
        }
      }
      target[canonicalKey] = _parseChaptersMap(chaptersRaw);
    });
  }

  Map<int, Map<int, String>> _parseChaptersMap(
    Map<String, dynamic> chaptersRaw,
  ) {
    final chapterMap = <int, Map<int, String>>{};
    chaptersRaw.forEach((chStr, versesRaw) {
      final chNum = int.tryParse(chStr);
      if (chNum == null || versesRaw is! Map<String, dynamic>) return;
      final verseMap = <int, String>{};
      versesRaw.forEach((vStr, textRaw) {
        final vNum = int.tryParse(vStr);
        if (vNum != null && textRaw is String) {
          verseMap[vNum] = textRaw;
        }
      });
      chapterMap[chNum] = verseMap;
    });
    return chapterMap;
  }

  /// Evicts a specific version or clears the in-memory cache.
  void clearCache([String? versionIdOrAbbr]) {
    if (versionIdOrAbbr == null) {
      _cache.clear();
      return;
    }
    final info = getVersionInfo(versionIdOrAbbr);
    if (info != null) {
      _cache.remove('${info.abbreviation}::std');
      _cache.remove('${info.abbreviation}::apoc');
    }
  }

  /// Queries verses by a parsed [BibleReference] in a single translation.
  Future<List<BibleVerse>> getVersesByReference(
    String versionIdOrAbbr,
    BibleReference reference, {
    bool includeApocrypha = false,
  }) async {
    final loaded = await loadVersion(
      versionIdOrAbbr,
      includeApocrypha: includeApocrypha ||
          reference.bookInfo?.testament == BookTestament.apocrypha,
    );
    final chapterMap = loaded.books[reference.canonicalBook];
    if (chapterMap == null) return const [];
    final verseMap = chapterMap[reference.chapter];
    if (verseMap == null) return const [];

    final displayBook = loaded.info.displayBookName(reference.canonicalBook);
    final bookNumber = reference.bookNumber;
    final results = <BibleVerse>[];

    if (reference.specificVerses != null &&
        reference.specificVerses!.isNotEmpty) {
      for (final vNum in reference.specificVerses!) {
        final txt = verseMap[vNum];
        if (txt != null) {
          results.add(BibleVerse(
            id: '${loaded.info.id}_${bookNumber}_${reference.chapter}_$vNum',
            translationId: loaded.info.id,
            versionAbbreviation: loaded.info.abbreviation,
            bookNumber: bookNumber,
            canonicalBook: reference.canonicalBook,
            displayBookName: displayBook,
            chapter: reference.chapter,
            verse: vNum,
            text: txt,
          ));
        }
      }
      return results;
    }

    if (reference.startVerse == null) {
      for (final entry in verseMap.entries) {
        results.add(BibleVerse(
          id: '${loaded.info.id}_${bookNumber}_${reference.chapter}_${entry.key}',
          translationId: loaded.info.id,
          versionAbbreviation: loaded.info.abbreviation,
          bookNumber: bookNumber,
          canonicalBook: reference.canonicalBook,
          displayBookName: displayBook,
          chapter: reference.chapter,
          verse: entry.key,
          text: entry.value,
        ));
      }
      return results;
    }

    final start = reference.startVerse!;
    final end = reference.endVerse ?? start;
    for (int vNum = start; vNum <= end; vNum++) {
      final txt = verseMap[vNum];
      if (txt != null) {
        results.add(BibleVerse(
          id: '${loaded.info.id}_${bookNumber}_${reference.chapter}_$vNum',
          translationId: loaded.info.id,
          versionAbbreviation: loaded.info.abbreviation,
          bookNumber: bookNumber,
          canonicalBook: reference.canonicalBook,
          displayBookName: displayBook,
          chapter: reference.chapter,
          verse: vNum,
          text: txt,
        ));
      }
    }
    return results;
  }

  /// Parses a string reference like `"John 3:16-18"` or `"Jean 3:16"` and returns matching verses.
  Future<List<BibleVerse>> queryReferenceString(
    String versionIdOrAbbr,
    String rawReference, {
    bool includeApocrypha = false,
  }) async {
    _ensureInitialized();
    final ref = referenceParser.parse(rawReference);
    if (ref == null) return const [];
    return getVersesByReference(
      versionIdOrAbbr,
      ref,
      includeApocrypha: includeApocrypha,
    );
  }

  /// Fetches verses across multiple translations in parallel for side-by-side VideoPsalm projection.
  Future<List<ParallelVerseSlice>> getParallelVerses(
    List<String> versionAbbreviations,
    BibleReference reference, {
    bool includeApocrypha = false,
  }) async {
    if (versionAbbreviations.isEmpty) return const [];
    final perVersionLists = await Future.wait(
      versionAbbreviations.map(
        (abbr) => getVersesByReference(
          abbr,
          reference,
          includeApocrypha: includeApocrypha,
        ),
      ),
    );

    final verseNumbers = SplayTreeSet<int>();
    final byVersionAndVerse = <String, Map<int, BibleVerse>>{};

    for (int i = 0; i < versionAbbreviations.length; i++) {
      final list = perVersionLists[i];
      if (list.isEmpty) continue;
      final abbr = list.first.versionAbbreviation;
      final vMap = <int, BibleVerse>{};
      for (final v in list) {
        verseNumbers.add(v.verse);
        vMap[v.verse] = v;
      }
      byVersionAndVerse[abbr] = vMap;
    }

    return [
      for (final vNum in verseNumbers)
        ParallelVerseSlice(
          bookNumber: reference.bookNumber,
          canonicalBook: reference.canonicalBook,
          chapter: reference.chapter,
          verse: vNum,
          translations: {
            for (final entry in byVersionAndVerse.entries)
              if (entry.value.containsKey(vNum))
                entry.key: entry.value[vNum]!,
          },
        ),
    ];
  }

  /// Fast in-memory keyword or exact-phrase search across a translation.
  Future<List<BibleVerse>> searchVerses(
    String versionIdOrAbbr,
    String query, {
    bool exactPhrase = false,
    BookTestament? testamentFilter,
    String? bookFilter,
    bool includeApocrypha = false,
    int limit = 100,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final loaded = await loadVersion(
      versionIdOrAbbr,
      includeApocrypha:
          includeApocrypha || testamentFilter == BookTestament.apocrypha,
    );

    final lowerQuery = trimmed.toLowerCase();
    final tokens = lowerQuery
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final results = <BibleVerse>[];

    for (final bookEntry in loaded.books.entries) {
      final canonicalBook = bookEntry.key;
      if (bookFilter != null && canonicalBook != bookFilter) continue;
      final bInfo = kCanonicalBookByName[canonicalBook];
      if (testamentFilter != null && bInfo?.testament != testamentFilter) {
        continue;
      }

      final bookNumber = bInfo?.number ?? 1;
      final displayBook = loaded.info.displayBookName(canonicalBook);
      for (final chEntry in bookEntry.value.entries) {
        final chNum = chEntry.key;
        for (final vEntry in chEntry.value.entries) {
          final text = vEntry.value;
          final lowerText = text.toLowerCase();

          final matched = exactPhrase
              ? lowerText.contains(lowerQuery)
              : tokens.every((tok) => lowerText.contains(tok));

          if (matched) {
            results.add(BibleVerse(
              id: '${loaded.info.id}_${bookNumber}_${chNum}_${vEntry.key}',
              translationId: loaded.info.id,
              versionAbbreviation: loaded.info.abbreviation,
              bookNumber: bookNumber,
              canonicalBook: canonicalBook,
              displayBookName: displayBook,
              chapter: chNum,
              verse: vEntry.key,
              text: text,
            ));
            if (results.length >= limit) return results;
          }
        }
      }
    }

    return results;
  }
}
