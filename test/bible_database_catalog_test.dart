import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_catalog_client.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late AppDatabase database;
  late BibleService bibleService;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('zestage_db_catalog_test_');
    database = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(
      customDirectory: tempDir,
      database: database,
      connectRepository: false,
    );
  });

  tearDown(() {
    database.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('SQLite Database Bible Catalog & Repository Sync', () {
    test(
      'Starts clean with 0 Bibles installed when bibles directory is empty',
      () {
        expect(bibleService.installedVersions, isEmpty);
        expect(database.getInstalledBibles(), isEmpty);
      },
    );

    test('Importing a physical Bible registers it in database catalog as installed', () async {
      final kjvJson = jsonEncode({
        'id': 'kjv_custom',
        'abbreviation': 'KJV',
        'name': 'King James Version',
        'language': 'en',
        'books': [
          {
            'bookNumber': 43,
            'name': 'John',
            'abbreviation': 'Jhn',
            'chapters': {
              '3': {
                '16': 'For God so loved the world, that he gave his only begotten Son.',
              },
            },
          },
        ],
      });

      await bibleService.importBibleJson(kjvJson);

      final installed = database.getInstalledBibles();
      expect(installed.length, equals(1));
      expect(installed.first.id, equals('kjv_custom'));
      expect(installed.first.abbreviation, equals('KJV'));
      expect(installed.first.isInstalled, isTrue);
      expect(installed.first.filePath, isNotNull);
      expect(File(installed.first.filePath!).existsSync(), isTrue);
    });

    test('Upserts remote Bible metadata into catalog as uninstalled', () {
      final remoteSpanish = BibleMetadata(
        id: 'rvr1960',
        abbreviation: 'RVR',
        name: 'Reina-Valera 1960',
        language: 'es',
        languageName: 'Español',
        copyright: 'Sociedades Bíblicas Unidas',
        publisher: 'SBU',
        downloadUrl: 'https://raw.githubusercontent.com/org/bibles/es/rvr1960/rvr1960.json',
        fileHash:
            'abcdef1234567890abcdef1234567890abcdef1234567890abcdef1234567890',
        fileSize: 4600000,
        verseCount: 31102,
        isInstalled: false,
        updatedAt: DateTime.now(),
      );

      database.upsertBibleMetadata(remoteSpanish);

      final all = database.getAllBibles();
      expect(all.any((b) => b.id == 'rvr1960'), isTrue);

      final installedOnly = database.getInstalledBibles();
      expect(installedOnly, isEmpty);

      final fetched = database.getBibleById('rvr1960');
      expect(fetched, isNotNull);
      expect(fetched!.name, equals('Reina-Valera 1960'));
      expect(fetched.language, equals('es'));
      expect(fetched.isInstalled, isFalse);
    });

    test('Marks Bible installed and uninstalled accurately', () {
      final meta = BibleMetadata(
        id: 'web',
        abbreviation: 'WEB',
        name: 'World English Bible',
        language: 'en',
        updatedAt: DateTime.now(),
      );
      database.upsertBibleMetadata(meta);

      expect(database.getBibleById('web')?.isInstalled, isFalse);

      database.markBibleInstalled(
        'web',
        filePath: 'C:/mock/web.json',
        fileHash: 'mock_hash',
        fileSize: 4200000,
        verseCount: 31102,
      );

      final installedWeb = database.getBibleById('web');
      expect(installedWeb?.isInstalled, isTrue);
      expect(installedWeb?.filePath, equals('C:/mock/web.json'));
      expect(installedWeb?.verseCount, equals(31102));

      // Mark uninstalled
      database.markBibleUninstalled('web');
      final uninstalledWeb = database.getBibleById('web');
      expect(uninstalledWeb?.isInstalled, isFalse);
      expect(uninstalledWeb?.filePath, isNull);
    });

    test('BibleCatalogClient parses remote index.json manifest format', () async {
      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = null;

      final manifestJson = jsonEncode({
        'version': 1,
        'bibles': [
          {
            'id': 'asv',
            'abbreviation': 'ASV',
            'name': 'American Standard Version',
            'language': 'en',
            'languageName': 'English',
            'copyright': 'Public Domain',
            'fileHash': '123456',
            'fileSize': 4400000,
            'verseCount': 31102,
            'downloadUrl':
                'https://raw.githubusercontent.com/org/bibles/en/asv/asv.json',
          },
          {
            'id': 'lsg',
            'abbreviation': 'LSG',
            'name': 'Louis Segond 1910',
            'language': 'fr',
            'languageName': 'Français',
            'copyright': 'Public Domain',
            'fileHash': '789012',
            'fileSize': 4500000,
            'verseCount': 31102,
            'downloadUrl':
                'https://raw.githubusercontent.com/org/bibles/fr/lsg/lsg.json',
          },
        ],
      });

      // Create a local mock HTTP server
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest request) {
        request.response
          ..headers.contentType = ContentType.json
          ..write(manifestJson)
          ..close();
      });

      try {
        final client = BibleCatalogClient(
          database: database,
          bibleService: bibleService,
        );
        final catalogUrl =
            'http://${server.address.host}:${server.port}/index.json';
        final catalog = await client.fetchRemoteCatalog(catalogUrl);

        expect(catalog.length, equals(2));
        expect(catalog[0].id, equals('asv'));
        expect(catalog[1].id, equals('lsg'));

        // Check that database was populated with catalog entries
        final allInDb = database.getAllBibles();
        expect(allInDb.any((b) => b.id == 'asv'), isTrue);
        expect(allInDb.any((b) => b.id == 'lsg'), isTrue);
      } finally {
        HttpOverrides.global = prevOverrides;
        await server.close();
      }
    });

    test(
      'Clean PC installation (no local repo on disk) seeds bundled manifest and loads 114 catalog versions across 40 locales',
      () async {
        final cleanPcDir = Directory.systemTemp.createTempSync(
          'zestage_clean_pc_test_',
        );
        final cleanDb = AppDatabase.inMemory();
        final cleanBibleService = BibleService();

        try {
          await cleanBibleService.initialize(
            customDirectory: cleanPcDir,
            database: cleanDb,
            connectRepository: true,
            allowLocalDevRepo: false,
          );

          expect(cleanBibleService.installedVersions, isEmpty);
          expect(cleanBibleService.allCatalogVersions.length, equals(114));
          expect(cleanBibleService.availableLocales.length, equals(40));
          expect(cleanDb.getAllBibles().length, equals(114));
          expect(
            File('${cleanPcDir.path}${Platform.pathSeparator}manifest.json')
                .existsSync(),
            isTrue,
          );
        } finally {
          cleanDb.close();
          if (cleanPcDir.existsSync()) {
            cleanPcDir.deleteSync(recursive: true);
          }
        }
      },
    );
  });
}
