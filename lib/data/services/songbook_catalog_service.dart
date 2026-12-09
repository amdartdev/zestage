import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/file_name_sanitizer.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/songbook_catalog.dart';
import '../database/app_database.dart';
import '../database/bible_service.dart';
import '../importers/universal_song_importer.dart';

/// Custom byte loader signature for testing or custom transports.
typedef CatalogByteLoader =
    Future<Uint8List> Function(
      String url, {
      void Function(double progress)? onProgress,
    });

/// Result of publishing a local Songbook collection as a hostable catalog feed.
class PublishedFeedResult {
  final File songbookFile;
  final File manifestFile;
  final String sha256;
  final int sizeBytes;

  const PublishedFeedResult({
    required this.songbookFile,
    required this.manifestFile,
    required this.sha256,
    required this.sizeBytes,
  });
}

class _SingleFeedLoadOutcome {
  final SongbookFeedSource source;
  final List<SongbookCatalogEntry> entries;
  final FeedLoadError? error;
  final bool usedCachedFallback;

  const _SingleFeedLoadOutcome({
    required this.source,
    this.entries = const [],
    this.error,
    this.usedCachedFallback = false,
  });
}

/// Offline-first service for browsing, downloading, verifying, installing,
/// updating, uninstalling, batch-importing, and publishing Zestage Songbook
/// Catalog feeds.
///
/// Mirrors [BibleService]'s bundled-manifest + offline-cache architecture:
/// - Always loads the bundled starter manifest (`asset://assets/songs/manifest.json`)
///   so public-domain starter hymns are installable even with zero internet.
/// - Merges any enabled user-added custom feeds (`https://`, `http://`, `file://`)
///   in parallel, caching remote manifests to disk under
///   `<appSupportDir>/songbook_catalog_cache/` for automatic offline fallback.
/// - Verifies SHA-256 checksums when provided in the manifest, enforces safe
///   URL schemes & sanitized temp paths, and ingests each songbook atomically
///   into SQLite + FTS5 via [UniversalSongImporter] / [AppDatabase.upsertSongsBatch].
class SongbookCatalogService {
  static const String bundledManifestUrl = 'asset://assets/songs/manifest.json';

  /// Default remote community catalog URL (OpenSongBook GitHub Pages feed).
  static const String defaultCommunityCatalogUrl =
      'https://amdartdev.github.io/opensongbook/manifest.json';

  /// Maximum allowed payload size for a catalog `manifest.json` (2 MB).
  static const int maxManifestBytes = 2 * 1024 * 1024;

  /// Maximum allowed payload size for a single songbook download (50 MB).
  static const int maxSongbookBytes = 50 * 1024 * 1024;

  /// Maximum HTTP redirects followed per request.
  static const int maxRedirects = 5;

  /// Default total transfer timeout for HTTP downloads.
  static const Duration defaultTransferTimeout = Duration(seconds: 60);

  static final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');

  final CatalogByteLoader? _customLoader;
  final Directory? _cacheDirectoryOverride;
  final bool includeDefaultCommunityFeed;

  const SongbookCatalogService({
    CatalogByteLoader? loader,
    Directory? cacheDirectory,
    this.includeDefaultCommunityFeed = true,
  }) : _customLoader = loader,
       _cacheDirectoryOverride = cacheDirectory;

  /// Validates that [url] uses a supported feed scheme (`https://`, `http://`,
  /// `file://`, or optionally `asset://` when [allowAsset] is true) and has a
  /// valid host/path.
  static bool isValidFeedUrl(String url, {bool allowAsset = false}) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return false;
    switch (uri.scheme.toLowerCase()) {
      case 'http':
      case 'https':
        return uri.hasAuthority && uri.host.isNotEmpty;
      case 'file':
        return uri.path.isNotEmpty;
      case 'asset':
        return allowAsset && (uri.host.isNotEmpty || uri.path.isNotEmpty);
      default:
        return false;
    }
  }

  /// Loads and merges the bundled starter catalog and all enabled [customFeeds]
  /// in parallel.
  ///
  /// Remote `http(s)://` feeds are cached to disk on success and automatically
  /// fall back to their cached manifest when offline. Errors are captured per
  /// feed ID in [CatalogLoadResult.feedErrors].
  Future<CatalogLoadResult> loadCatalog({
    List<SongbookFeedSource> customFeeds = const [],
    bool includeBundledStarter = true,
    bool? includeCommunityCatalog,
  }) async {
    final useCommunity =
        (includeCommunityCatalog ??
            (includeBundledStarter && includeDefaultCommunityFeed)) &&
        defaultCommunityCatalogUrl.isNotEmpty;
    final sources = <SongbookFeedSource>[
      if (includeBundledStarter)
        const SongbookFeedSource(
          id: 'bundled',
          name: 'Zestage Starter Catalog',
          manifestUrl: bundledManifestUrl,
          enabled: true,
          isBuiltIn: true,
        ),
      if (useCommunity)
        const SongbookFeedSource(
          id: 'community',
          name: 'OpenSongBook Community Catalog',
          manifestUrl: defaultCommunityCatalogUrl,
          enabled: true,
          isBuiltIn: true,
        ),
      ...customFeeds.where((f) => f.enabled),
    ];

    final outcomes = await Future.wait(sources.map(_loadSingleFeed));

    final entriesById = <String, SongbookCatalogEntry>{};
    final feedErrors = <String, FeedLoadError>{};
    final cachedFeedIds = <String>{};

    for (final outcome in outcomes) {
      for (final entry in outcome.entries) {
        entriesById[entry.id] = entry;
      }
      if (outcome.usedCachedFallback) {
        cachedFeedIds.add(outcome.source.id);
      }
      if (outcome.error != null) {
        feedErrors[outcome.source.id] = outcome.error!;
      }
    }

    return CatalogLoadResult(
      entries: entriesById.values.toList(),
      feedErrors: feedErrors,
      cachedFeedIds: cachedFeedIds,
    );
  }

  Future<_SingleFeedLoadOutcome> _loadSingleFeed(
    SongbookFeedSource source,
  ) async {
    final isRemote = _isHttpUrl(source.manifestUrl);
    try {
      final bytes = await _loadBytes(
        source.manifestUrl,
        maxBytes: maxManifestBytes,
      );
      final entries = _parseManifestBytes(bytes, source);
      if (isRemote) {
        await _writeCachedManifest(source.id, bytes);
      }
      return _SingleFeedLoadOutcome(source: source, entries: entries);
    } catch (e) {
      if (isRemote) {
        final cachedBytes = await _readCachedManifest(source.id);
        if (cachedBytes != null) {
          try {
            final cachedEntries = _parseManifestBytes(cachedBytes, source);
            return _SingleFeedLoadOutcome(
              source: source,
              entries: cachedEntries,
              usedCachedFallback: true,
              error: FeedLoadError(
                feedId: source.id,
                feedName: source.name,
                message: e.toString(),
                usedCachedFallback: true,
              ),
            );
          } catch (_) {
            // Corrupt cache file: fall through to hard error
          }
        }
      }
      return _SingleFeedLoadOutcome(
        source: source,
        error: FeedLoadError(
          feedId: source.id,
          feedName: source.name,
          message: e.toString(),
          usedCachedFallback: false,
        ),
      );
    }
  }

  List<SongbookCatalogEntry> _parseManifestBytes(
    Uint8List bytes,
    SongbookFeedSource source,
  ) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Manifest root must be a JSON object.');
    }
    final manifest = SongbookCatalogManifest.fromJson(
      decoded,
      feedId: source.id,
      feedNameOverride: source.name,
    );
    final resolved = <SongbookCatalogEntry>[];
    for (final entry in manifest.songbooks) {
      final resolvedUrl = _resolveDownloadUrl(
        entry.downloadUrl,
        source.manifestUrl,
      );
      resolved.add(entry.copyWith(downloadUrl: resolvedUrl));
    }
    return resolved;
  }

  /// Downloads (or loads from bundled assets/local disk), verifies SHA-256
  /// integrity when present, and installs [entry] atomically into [database].
  Future<UniversalSongImportResult> installEntry({
    required SongbookCatalogEntry entry,
    required AppDatabase database,
    required BibleService bibleService,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
    CatalogBatchCancelToken? cancelToken,
    void Function(double progress)? onProgress,
  }) async {
    if (entry.downloadUrl.isEmpty ||
        !isValidFeedUrl(entry.downloadUrl, allowAsset: true)) {
      return UniversalSongImportResult.failure(
        'Catalog entry "${entry.title}" has an invalid or missing downloadUrl.',
      );
    }

    if (entry.sha256.isNotEmpty &&
        !_sha256HexPattern.hasMatch(entry.sha256.toLowerCase())) {
      return UniversalSongImportResult.failure(
        'Catalog entry "${entry.title}" has a malformed SHA-256 checksum.',
      );
    }

    if (cancelToken?.isCancelled == true) {
      return UniversalSongImportResult.failure('Installation cancelled.');
    }

    Directory? tempDir;
    try {
      final bytes = await _loadBytes(
        entry.downloadUrl,
        maxBytes: maxSongbookBytes,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );

      if (cancelToken?.isCancelled == true) {
        return UniversalSongImportResult.failure('Installation cancelled.');
      }

      // Verify SHA-256 integrity if the manifest specifies a checksum
      if (entry.sha256.isNotEmpty) {
        final actual = crypto.sha256.convert(bytes).toString().toLowerCase();
        if (actual != entry.sha256.toLowerCase()) {
          return UniversalSongImportResult.failure(
            'Integrity check failed for "${entry.title}" (SHA-256 mismatch).',
          );
        }
      }

      final ext = _inferExtension(entry.downloadUrl, bytes);
      tempDir = await Directory.systemTemp.createTemp('zestage_catalog_');
      final safeId = FileNameSanitizer.sanitize(entry.id, fallback: 'songbook');
      final tempFile = File(p.join(tempDir.path, '$safeId$ext'));
      if (!p.isWithin(tempDir.path, tempFile.path)) {
        return UniversalSongImportResult.failure(
          'Unsafe temporary path for "${entry.title}".',
        );
      }
      await tempFile.writeAsBytes(bytes, flush: true);

      if (cancelToken?.isCancelled == true) {
        return UniversalSongImportResult.failure('Installation cancelled.');
      }

      return await UniversalSongImporter.importFiles(
        files: [tempFile],
        database: database,
        bibleService: bibleService,
        targetSongbookId: entry.id,
        newSongbookTitle: entry.title,
        songbookAbbreviation: entry.abbreviation,
        songbookDescription: entry.description.isNotEmpty
            ? entry.description
            : null,
        songbookCopyright: entry.license.isNotEmpty ? entry.license : null,
        duplicatePolicy: duplicatePolicy,
      );
    } catch (e) {
      return UniversalSongImportResult.failure(e.toString());
    } finally {
      if (tempDir != null && tempDir.existsSync()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Installs or updates a batch of [entries] in one action using bounded
  /// parallel downloads and serialized single-transaction SQLite commits.
  ///
  /// Supports cooperative cancellation via [cancelToken], skipping already
  /// up-to-date entries via [skipUpToDate], and partial-failure isolation so
  /// one failing songbook never blocks the rest of the batch.
  Future<CatalogBatchInstallResult> installEntries({
    required List<SongbookCatalogEntry> entries,
    required AppDatabase database,
    required BibleService bibleService,
    Map<String, String> installedVersions = const {},
    bool skipUpToDate = false,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
    int maxDownloadConcurrency = 3,
    CatalogBatchCancelToken? cancelToken,
    void Function(CatalogBatchProgress progress)? onProgress,
  }) async {
    if (entries.isEmpty) {
      return const CatalogBatchInstallResult();
    }

    final toInstall = <SongbookCatalogEntry>[];
    final skippedIds = <String>[];
    for (final entry in entries) {
      final installedVer = installedVersions[entry.id];
      if (skipUpToDate &&
          installedVer != null &&
          !SongbookCatalogEntry.isNewerVersion(entry.version, installedVer)) {
        skippedIds.add(entry.id);
      } else {
        toInstall.add(entry);
      }
    }

    final totalEntries = entries.length;
    final perEntryProgress = <String, double>{
      for (final id in skippedIds) id: 1.0,
    };
    int completedCount = 0;
    int failedCount = 0;
    final installedEntries = <SongbookCatalogEntry>[];
    final importedSongsByEntryId = <String, int>{};
    final failuresByEntryId = <String, String>{};
    int totalSongsImported = 0;

    void emitProgress({
      String? currentId,
      String? currentTitle,
      double currentProg = 0.0,
    }) {
      if (onProgress == null) return;
      double sum = (completedCount + failedCount + skippedIds.length)
          .toDouble();
      for (final entry in toInstall) {
        final done =
            importedSongsByEntryId.containsKey(entry.id) ||
            failuresByEntryId.containsKey(entry.id);
        if (!done) {
          sum += (perEntryProgress[entry.id] ?? 0.0).clamp(0.0, 1.0);
        }
      }
      final overall = totalEntries > 0
          ? (sum / totalEntries).clamp(0.0, 1.0)
          : 1.0;
      onProgress(
        CatalogBatchProgress(
          totalEntries: totalEntries,
          completedEntries: completedCount,
          failedEntries: failedCount,
          skippedEntries: skippedIds.length,
          currentEntryId: currentId,
          currentEntryTitle: currentTitle,
          currentEntryProgress: currentProg,
          perEntryProgress: Map<String, double>.unmodifiable(perEntryProgress),
          overallProgress: overall,
        ),
      );
    }

    if (toInstall.isEmpty) {
      emitProgress();
      return CatalogBatchInstallResult(
        skippedEntryIds: List<String>.unmodifiable(skippedIds),
      );
    }

    emitProgress(
      currentId: toInstall.first.id,
      currentTitle: toInstall.first.title,
    );

    // Serialize SQLite writes so only one book commits at a time.
    Future<void> dbWriteChain = Future.value();
    Future<T> runSerializedDbWrite<T>(Future<T> Function() action) {
      final completer = Completer<T>();
      dbWriteChain = dbWriteChain.then((_) async {
        try {
          completer.complete(await action());
        } catch (e, st) {
          completer.completeError(e, st);
        }
      });
      return completer.future;
    }

    int nextIndex = 0;
    final workerCount = maxDownloadConcurrency.clamp(1, toInstall.length);

    Future<void> worker() async {
      while (true) {
        if (cancelToken?.isCancelled == true) return;
        final idx = nextIndex++;
        if (idx >= toInstall.length) return;
        final entry = toInstall[idx];

        perEntryProgress[entry.id] = 0.02;
        emitProgress(
          currentId: entry.id,
          currentTitle: entry.title,
          currentProg: 0.02,
        );

        Directory? tempDir;
        try {
          if (entry.downloadUrl.isEmpty ||
              !isValidFeedUrl(entry.downloadUrl, allowAsset: true)) {
            throw FormatException(
              'Catalog entry "${entry.title}" has an invalid or missing downloadUrl.',
            );
          }
          if (entry.sha256.isNotEmpty &&
              !_sha256HexPattern.hasMatch(entry.sha256.toLowerCase())) {
            throw FormatException(
              'Catalog entry "${entry.title}" has a malformed SHA-256 checksum.',
            );
          }

          final bytes = await _loadBytes(
            entry.downloadUrl,
            maxBytes: maxSongbookBytes,
            cancelToken: cancelToken,
            onProgress: (pVal) {
              final scaled = (pVal * 0.85).clamp(0.02, 0.85);
              perEntryProgress[entry.id] = scaled;
              emitProgress(
                currentId: entry.id,
                currentTitle: entry.title,
                currentProg: scaled,
              );
            },
          );

          if (cancelToken?.isCancelled == true) return;

          if (entry.sha256.isNotEmpty) {
            final actual = crypto.sha256
                .convert(bytes)
                .toString()
                .toLowerCase();
            if (actual != entry.sha256.toLowerCase()) {
              throw FormatException(
                'Integrity check failed for "${entry.title}" (SHA-256 mismatch).',
              );
            }
          }

          final ext = _inferExtension(entry.downloadUrl, bytes);
          tempDir = await Directory.systemTemp.createTemp('zestage_catalog_');
          final safeId = FileNameSanitizer.sanitize(
            entry.id,
            fallback: 'songbook',
          );
          final tempFile = File(p.join(tempDir.path, '$safeId$ext'));
          if (!p.isWithin(tempDir.path, tempFile.path)) {
            throw FormatException('Unsafe temporary path for "${entry.title}".');
          }
          await tempFile.writeAsBytes(bytes, flush: true);

          if (cancelToken?.isCancelled == true) return;

          final res = await runSerializedDbWrite(() async {
            if (cancelToken?.isCancelled == true) {
              return UniversalSongImportResult.failure(
                'Installation cancelled.',
              );
            }
            return UniversalSongImporter.importFiles(
              files: [tempFile],
              database: database,
              bibleService: bibleService,
              targetSongbookId: entry.id,
              newSongbookTitle: entry.title,
              songbookAbbreviation: entry.abbreviation,
              songbookDescription: entry.description.isNotEmpty
                  ? entry.description
                  : null,
              songbookCopyright: entry.license.isNotEmpty
                  ? entry.license
                  : null,
              duplicatePolicy: duplicatePolicy,
            );
          });

          if (cancelToken?.isCancelled == true && !res.success) return;

          if (!res.success) {
            failedCount++;
            failuresByEntryId[entry.id] =
                res.errorMessage ?? 'Failed to install "${entry.title}".';
          } else {
            completedCount++;
            installedEntries.add(entry);
            importedSongsByEntryId[entry.id] = res.importedCount;
            totalSongsImported += res.importedCount;
          }
          perEntryProgress[entry.id] = 1.0;
          emitProgress(
            currentId: entry.id,
            currentTitle: entry.title,
            currentProg: 1.0,
          );
        } catch (e) {
          if (cancelToken?.isCancelled == true) return;
          failedCount++;
          failuresByEntryId[entry.id] = e.toString();
          perEntryProgress[entry.id] = 1.0;
          emitProgress(
            currentId: entry.id,
            currentTitle: entry.title,
            currentProg: 1.0,
          );
        } finally {
          if (tempDir != null && tempDir.existsSync()) {
            try {
              await tempDir.delete(recursive: true);
            } catch (_) {}
          }
        }
      }
    }

    await Future.wait(List.generate(workerCount, (_) => worker()));
    await dbWriteChain;

    return CatalogBatchInstallResult(
      installedEntries: List<SongbookCatalogEntry>.unmodifiable(
        installedEntries,
      ),
      importedSongsByEntryId: Map<String, int>.unmodifiable(
        importedSongsByEntryId,
      ),
      failuresByEntryId: Map<String, String>.unmodifiable(failuresByEntryId),
      skippedEntryIds: List<String>.unmodifiable(skippedIds),
      cancelled: cancelToken?.isCancelled == true,
      totalSongsImported: totalSongsImported,
    );
  }

  /// Loads [feed] (or uses [prefetchedEntries] if already loaded) and installs
  /// all of its songbooks in one batch action.
  Future<CatalogBatchInstallResult> installFeed({
    required SongbookFeedSource feed,
    required AppDatabase database,
    required BibleService bibleService,
    List<SongbookCatalogEntry>? prefetchedEntries,
    Map<String, String> installedVersions = const {},
    bool skipUpToDate = true,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
    int maxDownloadConcurrency = 3,
    CatalogBatchCancelToken? cancelToken,
    void Function(CatalogBatchProgress progress)? onProgress,
  }) async {
    List<SongbookCatalogEntry> entries;
    if (prefetchedEntries != null) {
      entries = prefetchedEntries
          .where((e) => e.feedId == feed.id)
          .toList(growable: false);
    } else {
      final loaded = await loadCatalog(
        customFeeds: [feed.copyWith(enabled: true)],
        includeBundledStarter: false,
      );
      if (loaded.entries.isEmpty && loaded.feedErrors.isNotEmpty) {
        return CatalogBatchInstallResult(
          failuresByEntryId: {
            feed.id: loaded.feedErrors.values.first.message,
          },
        );
      }
      entries = loaded.entries;
    }

    return installEntries(
      entries: entries,
      database: database,
      bibleService: bibleService,
      installedVersions: installedVersions,
      skipUpToDate: skipUpToDate,
      duplicatePolicy: duplicatePolicy,
      maxDownloadConcurrency: maxDownloadConcurrency,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  /// Removes a catalog-installed songbook from SQLite without affecting other
  /// songbooks or user-created collections.
  bool uninstallEntry({
    required String songbookId,
    required AppDatabase database,
  }) {
    return database.deleteSongBook(songbookId);
  }

  /// Exports a single [collection] as a `.zsongs` archive and generates a
  /// ready-to-host `manifest.json` (`zestage.catalog.v1`) with auto-computed
  /// SHA-256 and file size inside [outputDir].
  Future<PublishedFeedResult> publishCollectionAsFeed({
    required SongBookCollection collection,
    required Directory outputDir,
    required String baseDownloadUrl,
    String language = 'en',
    String license = 'Church / Custom License',
    String version = '1.0.0',
    String description = '',
    String? catalogName,
  }) async {
    final multi = await publishCollectionsAsFeed(
      collections: [collection],
      outputDir: outputDir,
      baseDownloadUrl: baseDownloadUrl,
      language: language,
      license: license,
      version: version,
      descriptionsByCollectionId: description.isNotEmpty
          ? {collection.id: description}
          : const {},
      catalogName: catalogName?.trim().isNotEmpty == true
          ? catalogName!.trim()
          : '${collection.title} Feed',
    );
    return PublishedFeedResult(
      songbookFile: multi.songbookFiles.first,
      manifestFile: multi.manifestFile,
      sha256: multi.sha256ByEntryId[collection.id] ?? '',
      sizeBytes: multi.totalSizeBytes,
    );
  }

  /// Exports one or more [collections] as `.zsongs` archives and generates a
  /// single hostable `manifest.json` (`zestage.catalog.v1`) inside [outputDir].
  ///
  /// When [mergeExistingManifest] is `true` and `manifest.json` already exists
  /// in [outputDir], existing entries with different IDs are preserved.
  Future<PublishedMultiFeedResult> publishCollectionsAsFeed({
    required List<SongBookCollection> collections,
    required Directory outputDir,
    required String baseDownloadUrl,
    String language = 'en',
    String license = 'Church / Custom License',
    String version = '1.0.0',
    Map<String, String> descriptionsByCollectionId = const {},
    String catalogName = 'Custom Songbook Feed',
    bool mergeExistingManifest = false,
  }) async {
    if (collections.isEmpty) {
      throw ArgumentError('At least one SongBookCollection is required.');
    }
    if (!outputDir.existsSync()) {
      await outputDir.create(recursive: true);
    }

    final cleanBase = baseDownloadUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final usedFileNames = <String>{};
    final songbookFiles = <File>[];
    final sha256ByEntryId = <String, String>{};
    final newEntries = <SongbookCatalogEntry>[];
    int totalSizeBytes = 0;

    for (final collection in collections) {
      final baseSlug = FileNameSanitizer.sanitize(
        collection.id,
        fallback: 'songbook',
      );
      var fileName = '$baseSlug.zsongs';
      var suffix = 2;
      while (!usedFileNames.add(fileName)) {
        fileName = '${baseSlug}_$suffix.zsongs';
        suffix++;
      }

      final songbookFile = File(p.join(outputDir.path, fileName));
      await UniversalSongImporter.exportCollectionToFile(
        collection: collection,
        targetFile: songbookFile,
        asZip: true,
      );

      final bytes = await songbookFile.readAsBytes();
      final digest = crypto.sha256.convert(bytes).toString();
      final downloadUrl = cleanBase.isEmpty ? fileName : '$cleanBase/$fileName';
      final desc = descriptionsByCollectionId[collection.id];

      songbookFiles.add(songbookFile);
      sha256ByEntryId[collection.id] = digest;
      totalSizeBytes += bytes.length;

      newEntries.add(
        SongbookCatalogEntry(
          id: collection.id,
          title: collection.title,
          abbreviation: collection.abbreviation,
          language: language,
          description: (desc != null && desc.trim().isNotEmpty)
              ? desc.trim()
              : '${collection.songs.length} songs exported from Zestage.',
          songCount: collection.songs.length,
          license: license,
          version: version,
          sizeBytes: bytes.length,
          sha256: digest,
          downloadUrl: downloadUrl,
        ),
      );
    }

    final manifestFile = File(p.join(outputDir.path, 'manifest.json'));
    final mergedEntriesById = <String, SongbookCatalogEntry>{};
    if (mergeExistingManifest && manifestFile.existsSync()) {
      try {
        final raw = await manifestFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final existing = SongbookCatalogManifest.fromJson(decoded);
          for (final e in existing.songbooks) {
            mergedEntriesById[e.id] = e;
          }
        }
      } catch (_) {
        // Ignore unreadable existing manifest and overwrite cleanly.
      }
    }
    for (final entry in newEntries) {
      mergedEntriesById[entry.id] = entry;
    }

    final manifest = SongbookCatalogManifest(
      catalogName: catalogName.trim().isNotEmpty
          ? catalogName.trim()
          : 'Custom Songbook Feed',
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      songbooks: mergedEntriesById.values.toList(),
    );

    await manifestFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      flush: true,
    );

    return PublishedMultiFeedResult(
      songbookFiles: List<File>.unmodifiable(songbookFiles),
      manifestFile: manifestFile,
      sha256ByEntryId: Map<String, String>.unmodifiable(sha256ByEntryId),
      totalSizeBytes: totalSizeBytes,
    );
  }

  Future<Directory?> _resolveCacheDir() async {
    if (_cacheDirectoryOverride != null) {
      if (!_cacheDirectoryOverride.existsSync()) {
        await _cacheDirectoryOverride.create(recursive: true);
      }
      return _cacheDirectoryOverride;
    }
    try {
      final supportDir = await getApplicationSupportDirectory();
      final cacheDir = Directory(
        p.join(supportDir.path, 'songbook_catalog_cache'),
      );
      if (!cacheDir.existsSync()) {
        await cacheDir.create(recursive: true);
      }
      return cacheDir;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _cacheFileForFeed(String feedId) async {
    final dir = await _resolveCacheDir();
    if (dir == null) return null;
    final safeId = FileNameSanitizer.sanitize(feedId, fallback: 'feed');
    final file = File(p.join(dir.path, '$safeId.json'));
    if (!p.isWithin(dir.path, file.path)) return null;
    return file;
  }

  Future<void> _writeCachedManifest(String feedId, Uint8List bytes) async {
    try {
      final file = await _cacheFileForFeed(feedId);
      if (file != null) {
        await file.writeAsBytes(bytes, flush: true);
      }
    } catch (_) {}
  }

  Future<Uint8List?> _readCachedManifest(String feedId) async {
    try {
      final file = await _cacheFileForFeed(feedId);
      if (file != null && file.existsSync()) {
        return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  Future<Uint8List> _loadBytes(
    String url, {
    int maxBytes = maxSongbookBytes,
    Duration transferTimeout = defaultTransferTimeout,
    CatalogBatchCancelToken? cancelToken,
    void Function(double progress)? onProgress,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw StateError('Download cancelled.');
    }

    if (_customLoader != null) {
      final bytes = await _customLoader(url, onProgress: onProgress);
      if (bytes.length > maxBytes) {
        throw FormatException(
          'Payload exceeds maximum allowed size ($maxBytes bytes).',
        );
      }
      return bytes;
    }

    final trimmed = url.trim();
    if (trimmed.startsWith('asset://')) {
      final assetPath = trimmed.substring('asset://'.length);
      try {
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List();
        if (bytes.length > maxBytes) {
          throw FormatException(
            'Asset exceeds maximum allowed size ($maxBytes bytes).',
          );
        }
        onProgress?.call(1.0);
        return bytes;
      } catch (_) {
        // Fallback to local filesystem path (useful in headless dart/flutter tests)
        final local = File(p.join(Directory.current.path, assetPath));
        if (local.existsSync()) {
          final bytes = await local.readAsBytes();
          if (bytes.length > maxBytes) {
            throw FormatException(
              'Asset exceeds maximum allowed size ($maxBytes bytes).',
            );
          }
          onProgress?.call(1.0);
          return bytes;
        }
        rethrow;
      }
    }

    if (trimmed.startsWith('file://')) {
      final file = File.fromUri(Uri.parse(trimmed));
      final length = await file.length();
      if (length > maxBytes) {
        throw FormatException(
          'File exceeds maximum allowed size ($maxBytes bytes).',
        );
      }
      final bytes = await file.readAsBytes();
      onProgress?.call(1.0);
      return bytes;
    }

    if (_isHttpUrl(trimmed)) {
      return _downloadHttpBytes(
        Uri.parse(trimmed),
        maxBytes: maxBytes,
        transferTimeout: transferTimeout,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    }

    throw FormatException('Unsupported catalog URL scheme: $trimmed');
  }

  Future<Uint8List> _downloadHttpBytes(
    Uri initialUri, {
    required int maxBytes,
    required Duration transferTimeout,
    CatalogBatchCancelToken? cancelToken,
    void Function(double progress)? onProgress,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    void onCancel() => client.close(force: true);
    cancelToken?.addListener(onCancel);

    final deadline = DateTime.now().add(transferTimeout);
    try {
      var currentUri = initialUri;
      late HttpClientResponse response;

      for (var redirects = 0; redirects <= maxRedirects; redirects++) {
        if (cancelToken?.isCancelled == true) {
          throw StateError('Download cancelled.');
        }
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) {
          throw TimeoutException('Download timed out for $currentUri');
        }

        final request = await client
            .getUrl(currentUri)
            .timeout(
              remaining < const Duration(seconds: 15)
                  ? remaining
                  : const Duration(seconds: 15),
            );
        request.followRedirects = false;
        request.headers.set(HttpHeaders.userAgentHeader, 'Zestage/1.0');
        response = await request.close().timeout(
          remaining < const Duration(seconds: 30)
              ? remaining
              : const Duration(seconds: 30),
        );

        final isRedirect =
            response.statusCode == HttpStatus.movedPermanently ||
            response.statusCode == HttpStatus.found ||
            response.statusCode == HttpStatus.seeOther ||
            response.statusCode == HttpStatus.temporaryRedirect ||
            response.statusCode == HttpStatus.permanentRedirect;

        if (!isRedirect) break;

        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          throw HttpException(
            'HTTP ${response.statusCode} redirect missing Location header',
            uri: currentUri,
          );
        }
        if (redirects == maxRedirects) {
          throw HttpException('Too many redirects', uri: currentUri);
        }

        final nextUri = currentUri.resolve(location);
        if (nextUri.scheme != 'http' && nextUri.scheme != 'https') {
          throw FormatException(
            'Blocked redirect to unsupported scheme: ${nextUri.scheme}',
          );
        }
        if (currentUri.scheme == 'https' && nextUri.scheme == 'http') {
          throw FormatException(
            'Blocked insecure HTTPS-to-HTTP redirect to $nextUri',
          );
        }
        currentUri = nextUri;
      }

      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'HTTP ${response.statusCode} while fetching $currentUri',
          uri: currentUri,
        );
      }

      final total = response.contentLength;
      if (total > maxBytes) {
        throw FormatException(
          'Download exceeds maximum allowed size ($maxBytes bytes).',
        );
      }

      final builder = BytesBuilder(copy: false);
      int received = 0;

      final remainingForBody = deadline.difference(DateTime.now());
      if (remainingForBody <= Duration.zero) {
        throw TimeoutException('Download timed out for $currentUri');
      }

      await () async {
        await for (final chunk in response) {
          if (cancelToken?.isCancelled == true) {
            throw StateError('Download cancelled.');
          }
          received += chunk.length;
          if (received > maxBytes) {
            throw FormatException(
              'Download exceeds maximum allowed size ($maxBytes bytes).',
            );
          }
          builder.add(chunk);
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
      }().timeout(remainingForBody);

      onProgress?.call(1.0);
      return builder.takeBytes();
    } finally {
      cancelToken?.removeListener(onCancel);
      client.close(force: true);
    }
  }

  static bool _isHttpUrl(String url) {
    final lower = url.trim().toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  /// Resolves relative `downloadUrl` entries against their parent `manifestUrl`
  /// while blocking unsafe cross-scheme references and directory traversal.
  static String _resolveDownloadUrl(String downloadUrl, String manifestUrl) {
    final trimmed = downloadUrl.trim();
    if (trimmed.isEmpty) return '';

    final manifestUri = Uri.tryParse(manifestUrl.trim());
    final manifestScheme = manifestUri?.scheme.toLowerCase() ?? '';
    final explicitUri = Uri.tryParse(trimmed);
    final hasExplicitScheme =
        explicitUri != null && explicitUri.hasScheme && trimmed.contains('://');

    if (manifestScheme == 'http' || manifestScheme == 'https') {
      if (hasExplicitScheme) {
        final targetScheme = explicitUri.scheme.toLowerCase();
        if (targetScheme != 'http' && targetScheme != 'https') {
          throw FormatException(
            'Remote feed cannot reference "$targetScheme://" downloadUrl.',
          );
        }
        return trimmed;
      }
      final resolved = manifestUri!.resolve(trimmed);
      if (resolved.scheme != 'http' && resolved.scheme != 'https') {
        throw FormatException(
          'Remote feed resolved to disallowed scheme "${resolved.scheme}".',
        );
      }
      return resolved.toString();
    }

    if (manifestScheme == 'asset') {
      if (hasExplicitScheme) {
        final targetScheme = explicitUri.scheme.toLowerCase();
        if (targetScheme != 'asset' &&
            targetScheme != 'http' &&
            targetScheme != 'https') {
          throw FormatException(
            'Bundled feed cannot reference "$targetScheme://" downloadUrl.',
          );
        }
        return trimmed;
      }
      final base = p.posix.dirname(manifestUrl.substring('asset://'.length));
      final normalized = p.posix.normalize(p.posix.join(base, trimmed));
      if (normalized.startsWith('..') || normalized.startsWith('/')) {
        throw FormatException(
          'Asset downloadUrl escapes bundle root: $trimmed',
        );
      }
      return 'asset://$normalized';
    }

    if (manifestScheme == 'file') {
      if (hasExplicitScheme) {
        final targetScheme = explicitUri.scheme.toLowerCase();
        if (targetScheme == 'http' || targetScheme == 'https') {
          return trimmed;
        }
        if (targetScheme != 'file') {
          throw FormatException(
            'Local file feed cannot reference "$targetScheme://" downloadUrl.',
          );
        }
      }
      final manifestFile = File.fromUri(manifestUri!);
      final manifestDir = p.normalize(manifestFile.parent.path);
      final resolvedUri = hasExplicitScheme
          ? explicitUri
          : manifestUri.resolve(trimmed);
      final resolvedPath = p.normalize(File.fromUri(resolvedUri).path);
      if (!p.isWithin(manifestDir, resolvedPath) &&
          !p.equals(manifestDir, resolvedPath)) {
        throw FormatException(
          'Local feed downloadUrl escapes feed directory: $trimmed',
        );
      }
      return resolvedUri.toString();
    }

    return trimmed;
  }

  static String _inferExtension(String url, Uint8List bytes) {
    final cleanPath = url.split('?').first.split('#').first;
    final ext = p.extension(cleanPath).toLowerCase();
    if (ext.isNotEmpty) return ext;
    if (UniversalSongImporter.isZipBytes(bytes)) {
      return '.zsongs';
    }
    return '.json';
  }
}
