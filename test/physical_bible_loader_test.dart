import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/database/smart_search_parser.dart';
import 'package:zestage/domain/models/bible_models.dart';

String _buildTestKjvJson() {
  return jsonEncode({
    'schemaVersion': 1,
    'id': 'kjv',
    'abbreviation': 'KJV',
    'name': 'King James Version',
    'language': 'en',
    'languageName': 'English',
    'copyright': 'Public Domain',
    'books': [
      {
        'bookNumber': 1,
        'name': 'Genesis',
        'abbreviation': 'Gen',
        'chapters': {
          '1': {
            '1': 'In the beginning God created the heaven and the earth.',
            '2': 'And the earth was without form, and void; and darkness was upon the face of the deep.',
          }
        }
      },
      {
        'bookNumber': 19,
        'name': 'Psalms',
        'abbreviation': 'Psa',
        'chapters': {
          '23': {
            '1': 'The LORD is my shepherd; I shall not want.',
            '2': 'He maketh me to lie down in green pastures: he leadeth me beside the still waters.',
            '3': 'He restoreth my soul: he leadeth me in the paths of righteousness for his name\'s sake.',
            '4': 'Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.',
          }
        }
      },
      {
        'bookNumber': 43,
        'name': 'John',
        'abbreviation': 'Jhn',
        'chapters': {
          '3': {
            '16': 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
          }
        }
      }
    ]
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late AppDatabase database;
  late BibleService bibleService;
  late LibraryRepository repository;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('zestage_bible_loader_test_');
    database = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(
      customDirectory: tempDir,
      database: database,
      connectRepository: false,
    );
    await bibleService.importBibleJson(_buildTestKjvJson());
    repository = LibraryRepository(
      database: database,
      bibleService: bibleService,
    );
  });

  tearDown(() {
    database.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Physical Bible File Engine & Secure JSON Hybrid', () {
    test('Imported KJV physical Bible file is persisted in bibles directory', () {
      expect(bibleService.installedVersions.isNotEmpty, isTrue);
      final active = bibleService.activeVersion;
      expect(active, isNotNull);
      expect(active!.abbreviation, equals('KJV'));
      expect(active.id, equals('kjv'));

      final physicalFile = File(active.filePath);
      expect(physicalFile.existsSync(), isTrue);

      final fileContent = physicalFile.readAsStringSync();
      expect(fileContent, contains('"abbreviation":"KJV"'));
      expect(fileContent, contains('"Genesis"'));
    });

    test('Passage retrieval from physical file returns exact scripture text', () {
      // Genesis 1:1
      final gen1v1 = bibleService.getVerse(1, 1, 1);
      expect(gen1v1, isNotNull);
      expect(gen1v1!.text, equals('In the beginning God created the heaven and the earth.'));
      expect(gen1v1.reference, equals('Genesis 1:1'));
      expect(gen1v1.fullHeader, equals('Genesis 1:1 (KJV)'));

      // Psalm 23:1
      final ps23v1 = bibleService.getVerse(19, 23, 1);
      expect(ps23v1, isNotNull);
      expect(ps23v1!.text, equals('The LORD is my shepherd; I shall not want.'));

      // Range lookup: Psalm 23:1-3
      final ps23Range = bibleService.getVerseRange(19, 23, 1, 3);
      expect(ps23Range.length, equals(3));
      expect(ps23Range[0].verse, equals(1));
      expect(ps23Range[1].verse, equals(2));
      expect(ps23Range[2].verse, equals(3));
      expect(ps23Range[1].text, contains('green pastures'));
    });

    test('SmartSearchParser executes scripture lookup against physical Bible file', () {
      // John 3:16 shorthand
      final result = SmartSearchParser.executeSearch(
        rawQuery: 'jn 3:16',
        bibleService: bibleService,
        repository: repository,
      );

      expect(result.parsedQuery.type, equals(SearchIntentType.scriptureReference));
      expect(result.bibleVerses.length, equals(1));
      expect(result.bibleVerses.first.reference, equals('John 3:16'));
      expect(result.bibleVerses.first.text, contains('God so loved the world'));

      // Range shorthand: 'ps 23:1-4'
      final rangeRes = SmartSearchParser.executeSearch(
        rawQuery: 'ps 23:1-4',
        bibleService: bibleService,
        repository: repository,
      );
      expect(rangeRes.bibleVerses.length, equals(4));
      expect(rangeRes.bibleVerses.first.text, contains('my shepherd'));
      expect(rangeRes.bibleVerses.last.text, contains('valley of the shadow of death'));
    });

    test('Imports a secondary physical Bible translation file and verifies SHA-256 integrity', () async {
      final sampleAsvJson = jsonEncode({
        'schemaVersion': 1,
        'id': 'asv',
        'abbreviation': 'ASV',
        'name': 'American Standard Version',
        'language': 'en',
        'languageName': 'English',
        'copyright': 'Public Domain',
        'books': [
          {
            'bookNumber': 1,
            'name': 'Genesis',
            'abbreviation': 'Gen',
            'chapters': {
              '1': {
                '1': 'In the beginning God created the heavens and the earth.',
                '2': 'And the earth was waste and void; and darkness was upon the face of the deep.',
              }
            }
          },
          {
            'bookNumber': 19,
            'name': 'Psalms',
            'abbreviation': 'Psa',
            'chapters': {
              '23': {
                '1': 'Jehovah is my shepherd; I shall not want.',
                '2': 'He maketh me to lie down in green pastures; He leadeth me beside still waters.',
              }
            }
          }
        ]
      });

      final validSha256 = BibleVersion.computeSha256(sampleAsvJson);

      // Verify import with correct hash succeeds
      final imported = await bibleService.importBibleJson(
        sampleAsvJson,
        expectedHash: validSha256,
        verifyHash: true,
      );

      expect(imported.id, equals('asv'));
      expect(imported.abbreviation, equals('ASV'));
      expect(bibleService.installedVersions.length, equals(2));

      // Check physical file was created on disk
      final fileOnDisk = File(imported.filePath);
      expect(fileOnDisk.existsSync(), isTrue);

      // Verify tampering detection (tampered hash must throw FormatException)
      expect(
        () => bibleService.importBibleJson(
          sampleAsvJson,
          expectedHash: '0000000000000000000000000000000000000000000000000000000000000000',
          verifyHash: true,
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('Switching active Bible translation dynamically alters fetched passages', () async {
      // 1. Initially KJV
      expect(bibleService.activeVersion?.abbreviation, equals('KJV'));
      final kjvPs23 = bibleService.getVerse(19, 23, 1);
      expect(kjvPs23!.text, equals('The LORD is my shepherd; I shall not want.'));
      expect(kjvPs23.fullHeader, equals('Psalms 23:1 (KJV)'));

      // 2. Add French LSG
      final lsgJson = jsonEncode({
        'schemaVersion': 1,
        'id': 'lsg',
        'abbreviation': 'LSG',
        'name': 'Louis Segond 1910',
        'language': 'fr',
        'languageName': 'Français',
        'copyright': 'Public Domain',
        'books': [
          {
            'bookNumber': 19,
            'name': 'Psaumes',
            'abbreviation': 'Psa',
            'chapters': {
              '23': {
                '1': 'L\'Éternel est mon berger: je ne manquerai de rien.',
              }
            }
          }
        ]
      });

      await bibleService.importBibleJson(lsgJson);
      expect(bibleService.installedVersions.length, equals(2));

      // 3. Switch active translation to French LSG
      bibleService.setActiveVersion('lsg');
      expect(bibleService.activeVersion?.abbreviation, equals('LSG'));

      final lsgPs23 = bibleService.getVerse(19, 23, 1);
      expect(lsgPs23!.text, equals('L\'Éternel est mon berger: je ne manquerai de rien.'));
      expect(lsgPs23.fullHeader, equals('Psaumes 23:1 (LSG)'));

      // 4. Smart search reflects active translation
      final searchResult = SmartSearchParser.executeSearch(
        rawQuery: 'ps 23:1',
        bibleService: bibleService,
        repository: repository,
      );
      expect(searchResult.bibleVerses.first.text, equals('L\'Éternel est mon berger: je ne manquerai de rien.'));
    });

    test('Path sanitization protects against directory traversal attempts', () {
      expect(BibleService.sanitizeFileName('asv'), equals('asv'));
      expect(BibleService.sanitizeFileName('../../etc/passwd'), equals('etc_passwd'));
      expect(BibleService.sanitizeFileName('..\\..\\windows\\system32'), equals('windows_system32'));
      expect(BibleService.sanitizeFileName('version 1.0 @!#'), equals('version_1_0'));
    });

    test('Deleting an installed translation removes physical file and updates state', () async {
      final customJson = jsonEncode({
        'id': 'temp_version',
        'abbreviation': 'TMP',
        'name': 'Temporary Version',
        'books': [
          {
            'bookNumber': 1,
            'name': 'Genesis',
            'abbreviation': 'Gen',
            'chapters': {
              '1': {'1': 'Verse 1'}
            }
          }
        ]
      });

      final imported = await bibleService.importBibleJson(customJson);
      final filePath = imported.filePath;
      expect(File(filePath).existsSync(), isTrue);
      expect(bibleService.installedVersions.any((v) => v.id == 'temp_version'), isTrue);

      final deleted = await bibleService.deleteBibleVersion('temp_version');
      expect(deleted, isTrue);
      expect(File(filePath).existsSync(), isFalse);
      expect(bibleService.installedVersions.any((v) => v.id == 'temp_version'), isFalse);
    });

    test('Gracefully ignores manifest.json in bibles directory and ingests catalog entries', () async {
      final manifestFile = File('${tempDir.path}/manifest.json');
      await manifestFile.writeAsString(jsonEncode({
        'schemaVersion': 2,
        'totalVersions': 2,
        'versions': [
          {
            'id': 'afrpwl',
            'abbreviation': 'AFRPWL',
            'name': 'AFRIKAANS PWL',
            'language': 'af',
            'languageName': 'Afrikaans',
            'verseCount': 31099,
            'isInstalled': false,
          },
          {
            'id': 'esv_remote',
            'abbreviation': 'ESV',
            'name': 'English Standard Version',
            'language': 'en',
            'languageName': 'English',
            'verseCount': 31086,
            'isInstalled': false,
          }
        ]
      }));

      // Re-initialize BibleService on same directory
      final service2 = BibleService();
      await service2.initialize(
        customDirectory: tempDir,
        database: database,
        connectRepository: false,
      );

      // Verify that manifest.json was not treated as a corrupted Bible version
      expect(service2.installedVersions.any((v) => v.id == 'manifest'), isFalse);

      // Verify that catalog entries from manifest were ingested into the SQLite catalog
      final allBibles = database.getAllBibles();
      expect(allBibles.any((b) => b.id == 'afrpwl'), isTrue);
      expect(allBibles.any((b) => b.id == 'esv_remote'), isTrue);
    });
  });
}
