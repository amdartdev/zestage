import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/bible_models.dart';
import 'app_database.dart';

/// Manages physical Bible files on disk, following the VideoPsalm design
/// where verse contents reside in dedicated files rather than the database.
class BibleService extends ChangeNotifier {
  final List<BibleVersion> _installedVersions = [];
  BibleVersion? _activeVersion;
  Directory? _biblesDir;
  AppDatabase? _database;

  List<BibleVersion> get installedVersions =>
      List.unmodifiable(_installedVersions);
  BibleVersion? get activeVersion => _activeVersion;
  Directory? get biblesDir => _biblesDir;
  AppDatabase? get database => _database;

  /// Sanitizes an identifier to prevent directory traversal and invalid filename characters.
  static String sanitizeFileName(String id) {
    final sanitized = id
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return sanitized.isEmpty ? 'bible' : sanitized;
  }

  /// Initializes the Bible file service and loads all available physical Bible files.
  Future<void> initialize({
    Directory? customDirectory,
    AppDatabase? database,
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

    await _scanAndLoadBibleFiles();

    _activeVersion = _installedVersions.isNotEmpty
        ? _installedVersions.first
        : null;
    notifyListeners();
  }

  void setActiveVersion(String versionId) {
    if (_installedVersions.isEmpty) return;
    final found = _installedVersions.firstWhere(
      (v) => v.id == versionId,
      orElse: () => _installedVersions.first,
    );
    if (_activeVersion?.id != found.id) {
      _activeVersion = found;
      notifyListeners();
    }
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
