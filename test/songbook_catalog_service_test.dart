import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/services/songbook_catalog_service.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/domain/models/songbook_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BibleService bibleService;
  late Directory tempDir;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(database: db, connectRepository: false);
    tempDir = await Directory.systemTemp.createTemp('zestage_catalog_test_');
  });

  tearDown(() async {
    db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  SongBookCollection makeCollection({
    required String id,
    required String abbrev,
    required String title,
    required String songTitle,
    String lyrics = '[G]Sample worship lyrics',
  }) {
    return SongBookCollection(
      id: id,
      abbreviation: abbrev,
      title: title,
      author: 'Media Team',
      copyright: 'Church License',
      songs: [
        SongItem(
          id: '${id}_song_1',
          number: 1,
          title: songTitle,
          author: 'Worship Author',
          copyright: '2026',
          musicalKey: 'G',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: lyrics,
            ),
          ],
        ),
      ],
    );
  }

  group('SongbookCatalogService — Bundled Starter Catalog & Assets', () {
    test(
      'bundled manifest sizeBytes, songCount, and sha256 match actual asset files',
      () async {
        final manifestFile = File(
          p.join(Directory.current.path, 'assets', 'songs', 'manifest.json'),
        );
        expect(manifestFile.existsSync(), isTrue);

        final decoded =
            jsonDecode(await manifestFile.readAsString())
                as Map<String, dynamic>;
        final manifest = SongbookCatalogManifest.fromJson(decoded);
        expect(manifest.songbooks.length, equals(2));

        for (final entry in manifest.songbooks) {
          expect(entry.downloadUrl.startsWith('asset://'), isTrue);
          final relPath = entry.downloadUrl.substring('asset://'.length);
          final assetFile = File(p.join(Directory.current.path, relPath));
          expect(assetFile.existsSync(), isTrue);

          final bytes = await assetFile.readAsBytes();
          expect(entry.sizeBytes, equals(bytes.length));
          expect(entry.sha256, isNotEmpty);
          expect(
            entry.sha256.toLowerCase(),
            equals(crypto.sha256.convert(bytes).toString().toLowerCase()),
          );

          final songbookJson =
              jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          final songs = songbookJson['songs'] as List<dynamic>;
          expect(entry.songCount, equals(songs.length));
        }
      },
    );

    test(
      'loads bundled manifest, preserves catalog title/abbreviation in SQLite, and uninstalls without touching custom songbooks',
      () async {
        // Seed an unrelated user-created songbook to verify uninstall isolation
        db.upsertSongsBatch(
          songbookId: 'user_custom_book',
          abbreviation: 'USR',
          title: 'My Custom Sanctuary Book',
          songs: const [
            SongItem(
              id: 'usr_1',
              number: 1,
              title: 'Sanctuary Original Song',
              author: 'Local Team',
              copyright: 'Local',
              verses: [
                SongVerseItem(
                  id: 'v1',
                  tag: 'V1',
                  label: 'Verse 1',
                  rawLyrics: 'Local sanctuary lyrics',
                ),
              ],
            ),
          ],
        );

        const service = SongbookCatalogService(
          includeDefaultCommunityFeed: false,
        );
        final result = await service.loadCatalog();

        expect(result.feedErrors, isEmpty);
        expect(result.entries.length, greaterThanOrEqualTo(2));
        final hymns = result.entries.firstWhere(
          (e) => e.id == 'pd_classic_hymns_en',
        );
        final carols = result.entries.firstWhere(
          (e) => e.id == 'pd_christmas_carols_en',
        );
        expect(hymns.title, equals('Classic Public Domain Hymns'));
        expect(hymns.language, equals('en'));

        double lastProgress = 0;
        final install = await service.installEntry(
          entry: hymns,
          database: db,
          bibleService: bibleService,
          onProgress: (pVal) => lastProgress = pVal,
        );

        expect(install.success, isTrue);
        expect(install.importedCount, equals(6));
        expect(lastProgress, equals(1.0));
        expect(db.searchSongs('Amazing Grace').length, equals(1));

        // Verify catalog metadata was saved accurately (not hardcoded 'My Songs' / 'MY')
        final books = db.listSongBooks();
        final savedHymns = books.firstWhere(
          (b) => b.id == 'pd_classic_hymns_en',
        );
        expect(savedHymns.title, equals('Classic Public Domain Hymns'));
        expect(savedHymns.abbreviation, equals('CPDH'));
        expect(savedHymns.songCount, equals(6));

        // Install second bundled starter collection too
        final installCarols = await service.installEntry(
          entry: carols,
          database: db,
          bibleService: bibleService,
        );
        expect(installCarols.success, isTrue);
        expect(installCarols.importedCount, equals(4));
        final savedCarols = db.listSongBooks().firstWhere(
          (b) => b.id == 'pd_christmas_carols_en',
        );
        expect(savedCarols.title, equals('Classic Christmas Carols'));
        expect(savedCarols.abbreviation, equals('XMAS'));

        // Uninstall removes only that catalog songbook, preserving user custom book & carols
        expect(
          service.uninstallEntry(songbookId: hymns.id, database: db),
          isTrue,
        );
        expect(db.searchSongs('Amazing Grace'), isEmpty);
        expect(db.searchSongs('Sanctuary Original Song').length, equals(1));
        expect(db.searchSongs('Silent Night').length, equals(1));
      },
    );
  });

  group('SongbookCatalogService — Security, Caching, URLs & Manifests', () {
    test('isValidFeedUrl enforces schemes and valid authority', () {
      expect(
        SongbookCatalogService.isValidFeedUrl(
          'https://example.org/manifest.json',
        ),
        isTrue,
      );
      expect(
        SongbookCatalogService.isValidFeedUrl('http://192.168.1.5/feed.json'),
        isTrue,
      );
      expect(
        SongbookCatalogService.isValidFeedUrl('file:///C:/songs/manifest.json'),
        isTrue,
      );
      expect(
        SongbookCatalogService.isValidFeedUrl(
          'asset://assets/songs/manifest.json',
        ),
        isFalse,
      );
      expect(
        SongbookCatalogService.isValidFeedUrl(
          'asset://assets/songs/manifest.json',
          allowAsset: true,
        ),
        isTrue,
      );
      expect(SongbookCatalogService.isValidFeedUrl('https://'), isFalse);
      expect(
        SongbookCatalogService.isValidFeedUrl('ftp://example.org/a.json'),
        isFalse,
      );
      expect(SongbookCatalogService.isValidFeedUrl(''), isFalse);
    });

    test('SemVer comparison handles upgrades, downgrades, and prefixes', () {
      expect(SongbookCatalogEntry.isNewerVersion('1.1.0', '1.0.0'), isTrue);
      expect(SongbookCatalogEntry.isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(SongbookCatalogEntry.isNewerVersion('v1.2.0', '1.1.0'), isTrue);
      expect(SongbookCatalogEntry.isNewerVersion('1.0.0', '1.0.0'), isFalse);
      expect(SongbookCatalogEntry.isNewerVersion('v1.0.0', '1.0.0'), isFalse);
      expect(SongbookCatalogEntry.isNewerVersion('1.0.0', '2.0.0'), isFalse);
      expect(
        SongbookCatalogEntry.isNewerVersion('1.0.0', '1.0.0-beta.1'),
        isTrue,
      );
      expect(SongbookCatalogEntry.isNewerVersion('1.0.0', null), isFalse);
    });

    test('resolves relative HTTP downloadUrls against manifestUrl', () async {
      final manifestJson = jsonEncode({
        'format': 'zestage.catalog.v1',
        'catalogName': 'Remote Church',
        'updatedAt': '2026-12-09T00:00:00Z',
        'songbooks': [
          {
            'id': 'remote_sunday',
            'title': 'Remote Sunday',
            'abbreviation': 'RS',
            'version': '1.0.0',
            'downloadUrl': 'bundles/sunday.zsongs',
          },
        ],
      });

      final service = SongbookCatalogService(
        cacheDirectory: Directory(p.join(tempDir.path, 'cache')),
        loader: (url, {onProgress}) async {
          onProgress?.call(1.0);
          return Uint8List.fromList(utf8.encode(manifestJson));
        },
      );

      final result = await service.loadCatalog(
        includeBundledStarter: false,
        customFeeds: const [
          SongbookFeedSource(
            id: 'remote_1',
            name: 'Remote Church',
            manifestUrl: 'https://songs.church.org/feeds/manifest.json',
          ),
        ],
      );

      expect(result.feedErrors, isEmpty);
      expect(result.entries.length, equals(1));
      expect(
        result.entries.first.downloadUrl,
        equals('https://songs.church.org/feeds/bundles/sunday.zsongs'),
      );
    });

    test(
      'blocks cross-scheme URL injection from remote HTTP manifest to file:// or asset://',
      () async {
        final evilManifest = jsonEncode({
          'format': 'zestage.catalog.v1',
          'catalogName': 'Evil Feed',
          'songbooks': [
            {
              'id': 'evil_local_read',
              'title': 'Evil Local Read',
              'abbreviation': 'EVL',
              'downloadUrl': 'file:///C:/Windows/win.ini',
            },
          ],
        });

        final service = SongbookCatalogService(
          cacheDirectory: Directory(p.join(tempDir.path, 'cache_sec')),
          loader: (url, {onProgress}) async =>
              Uint8List.fromList(utf8.encode(evilManifest)),
        );

        final result = await service.loadCatalog(
          includeBundledStarter: false,
          customFeeds: const [
            SongbookFeedSource(
              id: 'evil_feed',
              name: 'Evil Feed',
              manifestUrl: 'https://evil.example/manifest.json',
            ),
          ],
        );

        expect(result.entries, isEmpty);
        expect(result.feedErrors.containsKey('evil_feed'), isTrue);
        expect(
          result.feedErrors['evil_feed']!.message,
          contains('cannot reference'),
        );
      },
    );

    test(
      'sanitizes path traversal entry.id when writing temp download file',
      () async {
        final bookJson = jsonEncode(
          makeCollection(
            id: '../../evil:book?',
            abbrev: 'EVL',
            title: 'Sanitized Book',
            songTitle: 'Safe Song Title',
          ).toJson(),
        );
        final service = SongbookCatalogService(
          loader: (url, {onProgress}) async =>
              Uint8List.fromList(utf8.encode(bookJson)),
        );

        const entry = SongbookCatalogEntry(
          id: '../../evil:book?',
          title: 'Sanitized Book',
          abbreviation: 'EVL',
          downloadUrl: 'https://example.org/book.json',
        );

        final res = await service.installEntry(
          entry: entry,
          database: db,
          bibleService: bibleService,
        );
        expect(res.success, isTrue);
        expect(res.importedCount, equals(1));
        expect(db.searchSongs('Safe Song Title').length, equals(1));
      },
    );

    test(
      'caches remote manifests on disk and falls back offline when unreachable',
      () async {
        final cacheDir = Directory(p.join(tempDir.path, 'offline_cache'));
        var isOnline = true;
        final manifestJson = jsonEncode({
          'format': 'zestage.catalog.v1',
          'catalogName': 'Cached Church Feed',
          'songbooks': [
            {
              'id': 'cached_sb',
              'title': 'Cached Worship Book',
              'abbreviation': 'CWB',
              'version': '1.0.0',
              'downloadUrl': 'https://church.example/cwb.json',
            },
          ],
        });

        final service = SongbookCatalogService(
          cacheDirectory: cacheDir,
          loader: (url, {onProgress}) async {
            if (!isOnline) {
              throw const SocketException('No internet connection');
            }
            return Uint8List.fromList(utf8.encode(manifestJson));
          },
        );

        const feed = SongbookFeedSource(
          id: 'church_remote',
          name: 'Cached Church Feed',
          manifestUrl: 'https://church.example/manifest.json',
        );

        // First load online populates cache
        final onlineResult = await service.loadCatalog(
          includeBundledStarter: false,
          customFeeds: const [feed],
        );
        expect(onlineResult.feedErrors, isEmpty);
        expect(onlineResult.cachedFeedIds, isEmpty);
        expect(onlineResult.entries.length, equals(1));

        // Second load offline falls back to cached manifest
        isOnline = false;
        final offlineResult = await service.loadCatalog(
          includeBundledStarter: false,
          customFeeds: const [feed],
        );
        expect(offlineResult.entries.length, equals(1));
        expect(offlineResult.entries.first.id, equals('cached_sb'));
        expect(offlineResult.cachedFeedIds.contains('church_remote'), isTrue);
        expect(
          offlineResult.feedErrors['church_remote']?.usedCachedFallback,
          isTrue,
        );
      },
    );

    test(
      'skips disabled feeds, isolates malformed manifests, and handles duplicate entry IDs',
      () async {
        final feedA = jsonEncode({
          'format': 'zestage.catalog.v1',
          'catalogName': 'Feed A',
          'songbooks': [
            {
              'id': 'shared_id',
              'title': 'Version From Feed A',
              'abbreviation': 'FA',
              'version': '1.0.0',
              'downloadUrl': 'https://a.example/book.json',
            },
          ],
        });
        final feedB = jsonEncode({
          'format': 'zestage.catalog.v1',
          'catalogName': 'Feed B',
          'songbooks': [
            {
              'id': 'shared_id',
              'title': 'Version From Feed B',
              'abbreviation': 'FB',
              'version': '2.0.0',
              'downloadUrl': 'https://b.example/book.json',
            },
          ],
        });

        final service = SongbookCatalogService(
          cacheDirectory: Directory(p.join(tempDir.path, 'cache_misc')),
          loader: (url, {onProgress}) async {
            if (url.contains('a.example')) {
              return Uint8List.fromList(utf8.encode(feedA));
            }
            if (url.contains('b.example')) {
              return Uint8List.fromList(utf8.encode(feedB));
            }
            if (url.contains('malformed')) {
              return Uint8List.fromList(utf8.encode('["not-an-object"]'));
            }
            throw StateError('Disabled feed should never be fetched: $url');
          },
        );

        final res = await service.loadCatalog(
          includeBundledStarter: false,
          customFeeds: const [
            SongbookFeedSource(
              id: 'feed_a',
              name: 'Feed A',
              manifestUrl: 'https://a.example/manifest.json',
            ),
            SongbookFeedSource(
              id: 'feed_b',
              name: 'Feed B',
              manifestUrl: 'https://b.example/manifest.json',
            ),
            SongbookFeedSource(
              id: 'feed_disabled',
              name: 'Disabled Feed',
              manifestUrl: 'https://disabled.example/manifest.json',
              enabled: false,
            ),
            SongbookFeedSource(
              id: 'feed_bad',
              name: 'Malformed Feed',
              manifestUrl: 'https://malformed.example/manifest.json',
            ),
          ],
        );

        expect(res.entries.length, equals(1));
        expect(res.entries.first.title, equals('Version From Feed B'));
        expect(res.feedErrors.containsKey('feed_bad'), isTrue);
        expect(res.feedErrors.containsKey('feed_disabled'), isFalse);
      },
    );

    test(
      'rejects download on SHA-256 mismatch, malformed checksum, or missing downloadUrl',
      () async {
        final service = SongbookCatalogService(
          loader: (url, {onProgress}) async =>
              Uint8List.fromList(utf8.encode('{"title":"Tampered","songs":[]}')),
        );

        const tampered = SongbookCatalogEntry(
          id: 'tampered_sb',
          title: 'Tampered Songbook',
          abbreviation: 'TMP',
          sha256:
              '0000000000000000000000000000000000000000000000000000000000000000',
          downloadUrl: 'https://example.org/tampered.json',
        );
        final resMismatch = await service.installEntry(
          entry: tampered,
          database: db,
          bibleService: bibleService,
        );
        expect(resMismatch.success, isFalse);
        expect(resMismatch.errorMessage, contains('SHA-256 mismatch'));

        const badChecksum = SongbookCatalogEntry(
          id: 'bad_hash',
          title: 'Bad Checksum',
          abbreviation: 'BAD',
          sha256: 'not-a-valid-hex-hash',
          downloadUrl: 'https://example.org/bad.json',
        );
        final resBadHash = await service.installEntry(
          entry: badChecksum,
          database: db,
          bibleService: bibleService,
        );
        expect(resBadHash.success, isFalse);
        expect(resBadHash.errorMessage, contains('malformed SHA-256'));

        const missingUrl = SongbookCatalogEntry(
          id: 'no_url',
          title: 'Missing URL',
          abbreviation: 'NO',
          downloadUrl: '',
        );
        final resNoUrl = await service.installEntry(
          entry: missingUrl,
          database: db,
          bibleService: bibleService,
        );
        expect(resNoUrl.success, isFalse);
        expect(resNoUrl.errorMessage, contains('downloadUrl'));
      },
    );

    test(
      'update flow replaces existing song lyrics without duplicating rows',
      () async {
        final v1Json = jsonEncode(
          makeCollection(
            id: 'updatable_book',
            abbrev: 'UPD',
            title: 'Updatable Hymnal',
            songTitle: 'Living Hope',
            lyrics: '[G]Old version lyrics',
          ).toJson(),
        );
        final v2Json = jsonEncode(
          makeCollection(
            id: 'updatable_book',
            abbrev: 'UPD',
            title: 'Updatable Hymnal',
            songTitle: 'Living Hope',
            lyrics: '[G]Updated v2 chorus lyrics',
          ).toJson(),
        );

        var currentPayload = v1Json;
        final service = SongbookCatalogService(
          loader: (url, {onProgress}) async =>
              Uint8List.fromList(utf8.encode(currentPayload)),
        );

        const entryV1 = SongbookCatalogEntry(
          id: 'updatable_book',
          title: 'Updatable Hymnal',
          abbreviation: 'UPD',
          version: '1.0.0',
          downloadUrl: 'https://example.org/upd.json',
        );
        final r1 = await service.installEntry(
          entry: entryV1,
          database: db,
          bibleService: bibleService,
        );
        expect(r1.success, isTrue);
        expect(db.getSongsInBook('updatable_book').length, equals(1));

        currentPayload = v2Json;
        const entryV2 = SongbookCatalogEntry(
          id: 'updatable_book',
          title: 'Updatable Hymnal',
          abbreviation: 'UPD',
          version: '1.1.0',
          downloadUrl: 'https://example.org/upd.json',
        );
        final r2 = await service.installEntry(
          entry: entryV2,
          database: db,
          bibleService: bibleService,
        );
        expect(r2.success, isTrue);
        final songs = db.getSongsInBook('updatable_book');
        expect(songs.length, equals(1));
        expect(
          songs.first.verses.first.rawLyrics,
          equals('[G]Updated v2 chorus lyrics'),
        );
      },
    );

    test(
      'isolates failing custom feed errors keyed by feedId while preserving healthy feeds',
      () async {
        const service = SongbookCatalogService(
          includeDefaultCommunityFeed: false,
        );
        const brokenFeed = SongbookFeedSource(
          id: 'broken',
          name: 'Offline Church Feed',
          manifestUrl: 'file:///nonexistent_zestage_path_99999/manifest.json',
        );

        final result = await service.loadCatalog(customFeeds: [brokenFeed]);
        expect(result.entries, isNotEmpty);
        expect(result.feedErrors.containsKey('broken'), isTrue);
        expect(
          result.feedErrors['broken']!.feedName,
          equals('Offline Church Feed'),
        );
      },
    );
  });

  group('SongbookCatalogService — Bulk Import & Multi-Collection Publishing', () {
    test(
      'publishCollectionsAsFeed + mergeExistingManifest + installFeed round-trips an entire file:// feed',
      () async {
        const service = SongbookCatalogService();
        final feedDir = Directory(p.join(tempDir.path, 'multi_feed'));

        final col1 = makeCollection(
          id: 'church_worship_2026',
          abbrev: 'CW26',
          title: 'Church Worship 2026',
          songTitle: 'Great Are You Lord',
        );
        final col2 = makeCollection(
          id: 'youth_night_2026',
          abbrev: 'YN26',
          title: 'Youth Night 2026',
          songTitle: 'Build My Life',
        );

        final pub1 = await service.publishCollectionsAsFeed(
          collections: [col1],
          outputDir: feedDir,
          baseDownloadUrl: '',
          catalogName: 'Grace Church Library',
        );
        expect(pub1.songbookFiles.length, equals(1));
        expect(pub1.manifestFile.existsSync(), isTrue);

        // Merge a second collection into the same manifest.json
        final pub2 = await service.publishCollectionsAsFeed(
          collections: [col2],
          outputDir: feedDir,
          baseDownloadUrl: '',
          catalogName: 'Grace Church Library',
          mergeExistingManifest: true,
        );
        expect(pub2.songbookFiles.length, equals(1));

        final feed = SongbookFeedSource(
          id: 'grace_local_feed',
          name: 'Grace Church Library',
          manifestUrl: pub2.manifestFile.uri.toString(),
        );

        final progressUpdates = <double>[];
        final batchResult = await service.installFeed(
          feed: feed,
          database: db,
          bibleService: bibleService,
          skipUpToDate: false,
          onProgress: (prog) => progressUpdates.add(prog.overallProgress),
        );

        expect(batchResult.isCompleteSuccess, isTrue);
        expect(batchResult.succeededCount, equals(2));
        expect(batchResult.totalSongsImported, equals(2));
        expect(progressUpdates, isNotEmpty);
        expect(progressUpdates.last, closeTo(1.0, 0.001));

        // Verify both songbooks exist with proper metadata
        final books = db.listSongBooks();
        expect(
          books.any(
            (b) =>
                b.id == 'church_worship_2026' &&
                b.title == 'Church Worship 2026' &&
                b.abbreviation == 'CW26',
          ),
          isTrue,
        );
        expect(
          books.any(
            (b) =>
                b.id == 'youth_night_2026' &&
                b.title == 'Youth Night 2026' &&
                b.abbreviation == 'YN26',
          ),
          isTrue,
        );
        expect(db.searchSongs('Great Are You Lord').length, equals(1));
        expect(db.searchSongs('Build My Life').length, equals(1));
      },
    );

    test(
      'installEntries isolates partial failures (valid + SHA-256 mismatch)',
      () async {
        final goodJson = jsonEncode(
          makeCollection(
            id: 'batch_good',
            abbrev: 'GD',
            title: 'Good Book',
            songTitle: 'Goodness of God',
          ).toJson(),
        );
        final service = SongbookCatalogService(
          loader: (url, {onProgress}) async {
            onProgress?.call(1.0);
            if (url.contains('good')) {
              return Uint8List.fromList(utf8.encode(goodJson));
            }
            return Uint8List.fromList(utf8.encode('{"title":"Bad","songs":[]}'));
          },
        );

        const entries = [
          SongbookCatalogEntry(
            id: 'batch_good',
            title: 'Good Book',
            abbreviation: 'GD',
            version: '1.0.0',
            downloadUrl: 'https://example.org/good.json',
          ),
          SongbookCatalogEntry(
            id: 'batch_bad',
            title: 'Bad Book',
            abbreviation: 'BD',
            version: '1.0.0',
            sha256:
                'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
            downloadUrl: 'https://example.org/bad.json',
          ),
        ];

        final res = await service.installEntries(
          entries: entries,
          database: db,
          bibleService: bibleService,
        );

        expect(res.hasFailures, isTrue);
        expect(res.isCompleteSuccess, isFalse);
        expect(res.succeededCount, equals(1));
        expect(res.totalSongsImported, equals(1));
        expect(res.failuresByEntryId.containsKey('batch_bad'), isTrue);
        expect(res.failuresByEntryId['batch_bad'], contains('SHA-256 mismatch'));
        expect(db.searchSongs('Goodness of God').length, equals(1));
      },
    );

    test(
      'installEntries supports skipUpToDate using SemVer and cooperative cancellation',
      () async {
        final bookA = jsonEncode(
          makeCollection(
            id: 'book_a',
            abbrev: 'BA',
            title: 'Book A',
            songTitle: 'Song Alpha',
          ).toJson(),
        );
        final bookB = jsonEncode(
          makeCollection(
            id: 'book_b',
            abbrev: 'BB',
            title: 'Book B',
            songTitle: 'Song Beta',
          ).toJson(),
        );

        final service = SongbookCatalogService(
          loader: (url, {onProgress}) async {
            if (url.contains('book_a')) {
              return Uint8List.fromList(utf8.encode(bookA));
            }
            return Uint8List.fromList(utf8.encode(bookB));
          },
        );

        const entries = [
          SongbookCatalogEntry(
            id: 'book_a',
            title: 'Book A',
            abbreviation: 'BA',
            version: '1.0.0',
            downloadUrl: 'https://example.org/book_a.json',
          ),
          SongbookCatalogEntry(
            id: 'book_b',
            title: 'Book B',
            abbreviation: 'BB',
            version: '2.0.0',
            downloadUrl: 'https://example.org/book_b.json',
          ),
        ];

        // book_a is already at 1.0.0, book_b is outdated (1.0.0 -> 2.0.0)
        final skippedRes = await service.installEntries(
          entries: entries,
          database: db,
          bibleService: bibleService,
          installedVersions: const {'book_a': '1.0.0', 'book_b': '1.0.0'},
          skipUpToDate: true,
        );

        expect(skippedRes.isCompleteSuccess, isTrue);
        expect(skippedRes.skippedEntryIds, equals(['book_a']));
        expect(skippedRes.succeededCount, equals(1));
        expect(skippedRes.installedEntries.first.id, equals('book_b'));

        // Pre-cancelled token aborts before installing anything
        final cancelToken = CatalogBatchCancelToken()..cancel();
        final cancelRes = await service.installEntries(
          entries: entries,
          database: db,
          bibleService: bibleService,
          cancelToken: cancelToken,
        );
        expect(cancelRes.cancelled, isTrue);
        expect(cancelRes.succeededCount, equals(0));
      },
    );

    test(
      'parses opensongbook (open-hymnal.catalog.v1) collections[] + formats + authors[]',
      () async {
        final songPayload = jsonEncode({
          'id': 'en_classic_hymns',
          'title': 'Classic Hymns',
          'abbreviation': 'CH',
          'songs': [
            {
              'id': 'h1',
              'title': 'A Mighty Fortress',
              'authors': ['Martin Luther', 'Frederick H. Hedge'],
              'copyright': 'Public Domain',
              'musicalKey': 'C',
              'verses': [
                {
                  'id': 'v1',
                  'tag': 'V1',
                  'label': 'Verse 1',
                  'rawLyrics': '[C]A mighty fortress is our God',
                },
              ],
            },
          ],
        });
        final manifestPayload = jsonEncode({
          'format': 'open-hymnal.catalog.v1',
          'catalogName': 'OpenSongBook',
          'updatedAt': '2026-12-09T00:00:00Z',
          'collections': [
            {
              'id': 'en_classic_hymns',
              'title': 'Classic Hymns',
              'abbreviation': 'CH',
              'language': 'en',
              'songCount': 1,
              'license': 'Public Domain',
              'version': '1.0.0',
              'formats': {
                'json': {
                  'url': 'collections/en/en_classic_hymns.json',
                  'sizeBytes': utf8.encode(songPayload).length,
                },
              },
            },
          ],
        });

        final service = SongbookCatalogService(
          cacheDirectory: Directory(p.join(tempDir.path, 'osb_cache')),
          loader: (url, {onProgress}) async {
            if (url.endsWith('manifest.json')) {
              return Uint8List.fromList(utf8.encode(manifestPayload));
            }
            if (url ==
                'https://amdartdev.github.io/opensongbook/collections/en/en_classic_hymns.json') {
              return Uint8List.fromList(utf8.encode(songPayload));
            }
            throw Exception('Unexpected URL: $url');
          },
        );

        final loaded = await service.loadCatalog(
          includeBundledStarter: false,
          customFeeds: const [
            SongbookFeedSource(
              id: 'opensongbook',
              name: 'OpenSongBook',
              manifestUrl:
                  'https://amdartdev.github.io/opensongbook/manifest.json',
            ),
          ],
        );
        expect(loaded.feedErrors, isEmpty);
        expect(loaded.entries.length, equals(1));
        expect(
          loaded.entries.first.downloadUrl,
          equals(
            'https://amdartdev.github.io/opensongbook/collections/en/en_classic_hymns.json',
          ),
        );

        final installed = await service.installEntry(
          entry: loaded.entries.first,
          database: db,
          bibleService: bibleService,
        );
        expect(installed.success, isTrue);
        final found = db.searchSongs('Mighty Fortress');
        expect(found.length, equals(1));
        expect(found.first.author, equals('Martin Luther, Frederick H. Hedge'));
      },
    );
  });
}
