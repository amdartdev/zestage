import 'dart:convert';
import 'dart:io';

import 'package:bible_json_db/bible_db.dart' hide CanonicalBookInfo;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/bible_models.dart';
import 'app_database.dart';
import 'smart_search_parser.dart';

/// Hybrid data source that transparently connects VidPsalm's local `bibles/` storage
/// with the `bible_json_db` dataset (114 translations across 40 locales).
class VidPsalmBibleDataSource extends HybridBibleDataSource {
  static const List<String> _defaultRemoteMirrors = [
    'https://raw.githubusercontent.com/Amosamevor/Bible-json/main',
    'https://raw.githubusercontent.com/artkinx/Bible-json/main',
  ];

  final String biblesDirectory;
  final String? localRepoDirectory;

  VidPsalmBibleDataSource({
    required this.biblesDirectory,
    this.localRepoDirectory,
    String? remoteBaseUrl,
  }) : super(
         localStorageDirectory: biblesDirectory,
         remoteBaseUrl: remoteBaseUrl ?? _defaultRemoteMirrors.first,
         remoteLoader: (relativePath) async {
           // 1. Check local repository directory if available (dev / bundled repo)
           if (localRepoDirectory != null) {
             final norm = relativePath.replaceAll('/', Platform.pathSeparator);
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
           }

           // 2. If manifest.json is requested and not yet on disk, load from bundled Flutter asset
           if (relativePath == 'manifest.json') {
             final assetManifest = await _loadBundledManifestString();
             if (assetManifest != null) {
               return assetManifest;
             }
           }

           // 3. Download over HTTPS from remote Bible-json repository mirrors
           final mirrors = remoteBaseUrl != null
               ? <String>[remoteBaseUrl, ..._defaultRemoteMirrors]
               : _defaultRemoteMirrors;

           Object? lastError;
           for (final base in mirrors) {
             final cleanBase = base.endsWith('/')
                 ? base.substring(0, base.length - 1)
                 : base;
             final encodedSegments = relativePath
                 .split('/')
                 .map(Uri.encodeComponent)
                 .join('/');
             final uri = Uri.parse('$cleanBase/$encodedSegments');

             final client = HttpClient()
               ..connectionTimeout = const Duration(seconds: 12);
             try {
               final request = await client.getUrl(uri);
               final response = await request.close();
               if (response.statusCode == HttpStatus.ok) {
                 return await utf8.decoder.bind(response).join();
               }
               lastError = HttpException(
                 'HTTP ${response.statusCode} when fetching $relativePath',
                 uri: uri,
               );
             } catch (e) {
               lastError = e;
             } finally {
               client.close(force: false);
             }
           }

           throw lastError ??
               FileSystemException(
                 'Unable to fetch Bible data file from remote mirrors',
                 relativePath,
               );
         },
       );

  /// Loads the pre-bundled `assets/bible/manifest.json` from the application's Flutter asset bundle
  /// (or local workspace fallback during CLI tests).
  static Future<String?> _loadBundledManifestString() async {
    try {
      final raw = await rootBundle.loadString('assets/bible/manifest.json');
      if (raw.isNotEmpty) return raw;
    } catch (_) {}

    final candidates = [
      p.join(Directory.current.path, 'assets', 'bible', 'manifest.json'),
      p.join(
        File(Platform.resolvedExecutable).parent.path,
        'data',
        'flutter_assets',
        'assets',
        'bible',
        'manifest.json',
      ),
    ];
    for (final candidate in candidates) {
      final file = File(candidate);
      if (file.existsSync()) {
        try {
          return await file.readAsString();
        } catch (_) {}
      }
    }
    return null;
  }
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
    if (_bibleRepo != null && _bibleRepo!.isInitialized) {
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
  List<String> get availableLocales {
    if (_bibleRepo != null && _bibleRepo!.isInitialized) {
      return _bibleRepo!.availableLocales;
    }
    if (_database != null) {
      final dbBibles = _database!.getAllBibles();
      if (dbBibles.isNotEmpty) {
        final codes = dbBibles.map((b) => b.language).toSet().toList()..sort();
        if (codes.isNotEmpty) return codes;
      }
    }
    return ['en'];
  }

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
    bool allowLocalDevRepo = true,
  }) async {
    _database = database;
    _localRepoPath = null;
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
      } else if (allowLocalDevRepo &&
          Directory(r'C:\projects\priv\bible-db\Bible-json-main')
              .existsSync()) {
        _localRepoPath = r'C:\projects\priv\bible-db\Bible-json-main';
      } else if (allowLocalDevRepo &&
          Directory('../bible-db/Bible-json-main').existsSync()) {
        _localRepoPath = Directory('../bible-db/Bible-json-main').path;
      }

      // Ensure manifest.json is seeded in _biblesDir on clean installations
      final localManifestFile = File(p.join(_biblesDir!.path, 'manifest.json'));
      if (!localManifestFile.existsSync()) {
        try {
          final bundledManifest =
              await VidPsalmBibleDataSource._loadBundledManifestString();
          if (bundledManifest != null && bundledManifest.isNotEmpty) {
            await localManifestFile.writeAsString(bundledManifest, flush: true);
          }
        } catch (e) {
          debugPrint('Warning: Failed to seed bundled manifest.json: $e');
        }
      }

      try {
        _dataSource = VidPsalmBibleDataSource(
          biblesDirectory: _biblesDir!.path,
          localRepoDirectory: _localRepoPath,
        );
        final repo = BibleRepository(
          dataSource: _dataSource!,
          maxCachedVersions: 8,
        );
        await repo.initialize();
        _bibleRepo = repo;

        // Sync catalog metadata to database in a single fast transaction
        if (_database != null) {
          final batch = <BibleMetadata>[];
          for (final info in _bibleRepo!.allVersions) {
            final existing = _database!.getBibleById(info.id);
            batch.add(
              BibleMetadata.fromVersionInfo(
                info,
                isInstalled: existing?.isInstalled ?? false,
              ),
            );
          }
          _database!.upsertBibleMetadataBatch(batch);
        }
      } catch (e) {
        _bibleRepo = null;
        debugPrint(
          'Warning: Could not initialize BibleRepository: $e',
        );
      }
    }

    await _scanAndLoadBibleFiles();

    _activeVersion = _installedVersions.isNotEmpty
        ? _installedVersions.first
        : null;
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
        verifySha256: _localRepoPath != null,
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
    final manifestFiles = <File>[];

    for (final file in files) {
      if (!file.path.endsWith('.json')) continue;

      final baseName = p.basename(file.path).toLowerCase();
      // Keep manifest and catalog index files separate from actual verse files
      if (baseName == 'manifest.json' ||
          baseName == 'catalog.json' ||
          baseName == 'index.json') {
        manifestFiles.add(file);
        continue;
      }

      try {
        final content = await file.readAsString();
        final decoded = jsonDecode(content);
        if (decoded is Map<String, dynamic> &&
            (decoded.containsKey('versions') ||
                decoded.containsKey('bibles')) &&
            !decoded.containsKey('books')) {
          manifestFiles.add(file);
          continue;
        }

        final version = BibleVersion.fromRawJson(content, filePath: file.path);

        // Clean up legacy auto-seeded dummy KJV (8 partial books / 116 verses)
        if (version.id == 'kjv' &&
            version.books.length == 8 &&
            version.totalVerses <= 200) {
          try {
            file.deleteSync();
          } catch (_) {}
          _database?.deleteBible('kjv');
          continue;
        }

        _installedVersions.add(version);
        _database?.upsertBibleMetadata(version.metadata);
      } catch (e) {
        debugPrint('Error loading Bible file ${file.path}: $e');
      }
    }

    // Ingest catalog entries from manifest files into the local database catalog
    for (final mFile in manifestFiles) {
      try {
        final content = await mFile.readAsString();
        final decoded = jsonDecode(content);
        if (decoded is Map<String, dynamic>) {
          importCatalogManifest(decoded);
        }
      } catch (e) {
        debugPrint('Error reading manifest file ${mFile.path}: $e');
      }
    }
  }

  /// Ingests a catalog manifest (e.g. from `manifest.json`) into the SQLite database.
  void importCatalogManifest(Map<String, dynamic> data) {
    if (_database == null) return;
    final versionsList = data['versions'] ?? data['bibles'];
    if (versionsList is List) {
      for (final item in versionsList) {
        if (item is Map<String, dynamic>) {
          try {
            final meta = BibleMetadata.fromJson(item);
            final isInstalled = _installedVersions.any((v) => v.id == meta.id);
            _database?.upsertBibleMetadata(
              meta.copyWith(isInstalled: isInstalled || meta.isInstalled),
            );
          } catch (_) {}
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
    return _activeVersion!.getVerse(bookNumber, chapter, verse);
  }

  /// Multi-verse range lookup (e.g. John 3:16-18) from the physical Bible file.
  List<BibleVerseItem> getVerseRange(
    int bookNumber,
    int chapter,
    int startVerse,
    int endVerse,
  ) {
    if (_activeVersion == null) return [];
    return _activeVersion!.getVerseRange(
      bookNumber,
      chapter,
      startVerse,
      endVerse,
    );
  }

  /// Returns all verses in [chapter] for [bookNumber].
  List<BibleVerseItem> getChapterVerses(int bookNumber, int chapter) {
    if (_activeVersion == null) return [];
    return _activeVersion!.getChapterVerses(bookNumber, chapter);
  }

  /// Returns available chapter numbers for [bookNumber] based on canon.
  List<int> getAvailableChapters(int bookNumber) {
    final maxChapters = CanonicalBibleBooks.getChapterCount(bookNumber);
    return List.generate(maxChapters, (i) => i + 1);
  }

  /// Returns verse count for [chapter] in [bookNumber].
  int getVerseCount(int bookNumber, int chapter) {
    return _activeVersion?.getVerseCount(bookNumber, chapter) ?? 0;
  }

  /// Searches verses in the active Bible version file.
  List<BibleVerseItem> searchVerses(String query, {int limit = 50}) {
    if (_activeVersion == null) return [];
    return _activeVersion!.searchVerses(query, limit: limit);
  }
}
