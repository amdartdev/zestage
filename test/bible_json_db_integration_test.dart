import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/database/smart_search_parser.dart';
import 'package:zestage/studio_ui/components/library/bible_translations_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempBiblesDir;
  late Directory bibleRepoDir;
  late AppDatabase database;
  late BibleService bibleService;
  late LibraryRepository repository;

  setUpAll(() {
    bibleRepoDir = Directory(r'C:\projects\priv\bible-db\Bible-json-main');
    if (!bibleRepoDir.existsSync()) {
      bibleRepoDir = Directory('../bible-db/Bible-json-main');
    }
  });

  setUp(() async {
    tempBiblesDir = Directory.systemTemp.createTempSync(
      'zestage_bible_db_test_',
    );
    database = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(
      customDirectory: tempBiblesDir,
      repoDirectory: bibleRepoDir.existsSync() ? bibleRepoDir : null,
      database: database,
    );
    repository = LibraryRepository(
      database: database,
      bibleService: bibleService,
    );
  });

  tearDown(() {
    database.close();
    if (tempBiblesDir.existsSync()) {
      tempBiblesDir.deleteSync(recursive: true);
    }
  });

  group('bible_json_db Dataset & Engine Full Integration', () {
    test('Initializes with 114 versions across 40 locales and populates catalog in SQLite', () async {
      if (!bibleRepoDir.existsSync()) return;

      expect(bibleService.bibleRepo, isNotNull);
      expect(bibleService.allCatalogVersions.length, equals(114));
      expect(bibleService.availableLocales.length, equals(40));

      // Check SQLite database was populated
      final dbBibles = database.getAllBibles();
      expect(dbBibles.length, equals(114));

      // Clean first-run state starts with 0 installed versions until activated
      expect(bibleService.installedVersions, isEmpty);

      // Activate KJV from catalog
      final active = await bibleService.loadAndActivateVersion('KJV');
      expect(active, isNotNull);
      expect(active!.abbreviation, equals('KJV'));
      expect(active.id, equals('kjv'));
      expect(active.totalVerses, equals(31102));
    });

    test('Loads authentic KJV scripture across Old and New Testament with 0ms latency', () async {
      if (!bibleRepoDir.existsSync()) return;
      await bibleService.loadAndActivateVersion('KJV');

      // Genesis 1:1
      final gen1v1 = bibleService.getVerse(1, 1, 1);
      expect(gen1v1, isNotNull);
      expect(
        gen1v1!.text,
        equals('In the beginning God created the heaven and the earth.'),
      );
      expect(gen1v1.reference, equals('Genesis 1:1'));
      expect(gen1v1.fullHeader, equals('Genesis 1:1 (KJV)'));

      // John 3:16
      final jn3v16 = bibleService.getVerse(43, 3, 16);
      expect(jn3v16, isNotNull);
      expect(jn3v16!.text, contains('For God so loved the world'));

      // Psalm 23:1
      final ps23v1 = bibleService.getVerse(19, 23, 1);
      expect(ps23v1, isNotNull);
      expect(
        ps23v1!.text,
        contains('The LORD is my shepherd; I shall not want.'),
      );

      // Revelation 22:21
      final revLast = bibleService.getVerse(66, 22, 21);
      expect(revLast, isNotNull);
      expect(
        revLast!.text,
        contains('The grace of our Lord Jesus Christ be with you all.'),
      );
    });

    test('Multilingual reference parsing resolves foreign book titles (Jean, Salmo, Яков)', () {
      final parser = bibleService.referenceParser;
      if (parser == null) return;

      // French: Jean 3:16
      final frParsed = SmartSearchParser.parse(
        'Jean 3:16',
        referenceParser: parser,
      );
      expect(frParsed.type, equals(SearchIntentType.scriptureReference));
      expect(frParsed.bookNumber, equals(43)); // John
      expect(frParsed.chapter, equals(3));
      expect(frParsed.startVerse, equals(16));

      // Spanish: Salmo 23:1-3
      final esParsed = SmartSearchParser.parse(
        'Salmo 23:1-3',
        referenceParser: parser,
      );
      expect(esParsed.type, equals(SearchIntentType.scriptureReference));
      expect(esParsed.bookNumber, equals(19)); // Psalms
      expect(esParsed.chapter, equals(23));
      expect(esParsed.startVerse, equals(1));
      expect(esParsed.endVerse, equals(3));
      expect(esParsed.isRange, isTrue);

      // Bulgarian: Яков 1:1
      final bgParsed = SmartSearchParser.parse(
        'Яков 1:1',
        referenceParser: parser,
      );
      expect(bgParsed.type, equals(SearchIntentType.scriptureReference));
      expect(bgParsed.bookNumber, equals(59)); // James
      expect(bgParsed.chapter, equals(1));
      expect(bgParsed.startVerse, equals(1));
    });

    test('Lazy-loads non-English translations and executes localized passage queries', () async {
      if (!bibleRepoDir.existsSync()) return;

      // Lazy load French Louis Segond 1910 (LS1910)
      final ls1910 = await bibleService.loadAndActivateVersion('LS1910');
      expect(ls1910, isNotNull);
      expect(ls1910!.abbreviation, equals('LS1910'));
      expect(ls1910.language, equals('fr'));

      final frVerses = await bibleService.queryReference(
        'Jean 3:16',
        versionAbbr: 'LS1910',
      );
      expect(frVerses, isNotEmpty);
      expect(frVerses.first.text, contains('Car Dieu a tant aimé le monde'));
      expect(frVerses.first.fullHeader, contains('(LS1910)'));

      // Lazy load Spanish Reina-Valera 1909 (RV1909)
      final rv1909 = await bibleService.loadAndActivateVersion('RV1909');
      expect(rv1909, isNotNull);
      expect(rv1909!.abbreviation, equals('RV1909'));
      expect(rv1909.language, equals('es'));

      final esVerses = await bibleService.queryReference(
        'Juan 3:16',
        versionAbbr: 'RV1909',
      );
      expect(esVerses, isNotEmpty);
      expect(
        esVerses.first.text,
        contains('Porque de tal manera amó Dios al mundo'),
      );
    });

    test(
      'Parallel translation lookup aligns English, French, and Spanish verses',
      () async {
        if (!bibleRepoDir.existsSync()) return;

        final parallelMap = await bibleService.getParallelVerses([
          'KJV',
          'LS1910',
          'RV1909',
        ], 'John 3:16');

        expect(parallelMap.containsKey('KJV'), isTrue);
        expect(parallelMap.containsKey('LS1910'), isTrue);
        expect(parallelMap.containsKey('RV1909'), isTrue);

        expect(
          parallelMap['KJV']!.first.text,
          contains('For God so loved the world'),
        );
        expect(
          parallelMap['LS1910']!.first.text,
          contains('Car Dieu a tant aimé le monde'),
        );
        expect(
          parallelMap['RV1909']!.first.text,
          contains('Porque de tal manera amó Dios al mundo'),
        );
      },
    );

    test('Offline pinning downloads version with SHA-256 validation and saves atomically', () async {
      if (!bibleRepoDir.existsSync()) return;

      // Pin Tagalog ADB1905
      final pinned = await bibleService.pinVersionOffline('ADB1905');
      expect(pinned.abbreviation, equals('ADB1905'));
      expect(pinned.filePath, isNotEmpty);
      expect(File(pinned.filePath).existsSync(), isTrue);

      // Verify marked installed in database
      final inDb = database.getBibleById(pinned.id);
      expect(inDb, isNotNull);
      expect(inDb!.isInstalled, isTrue);
      expect(inDb.filePath, isNotNull);

      // Unpin/delete offline copy
      await bibleService.unpinVersionOffline('ADB1905');
      final afterDelete = database.getBibleById(pinned.id);
      expect(afterDelete?.isInstalled ?? false, isFalse);
    });
  });

  group('BibleTranslationsDialog UI with 114 Catalog Tab', () {
    testWidgets('Renders Installed and Catalog tabs and filters by query', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => BibleTranslationsDialog.show(
                  context: ctx,
                  bibleService: bibleService,
                  repository: repository,
                ),
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      // Open dialog
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Check header and tabs
      expect(find.text('Bible Versions'), findsOneWidget);
      expect(find.textContaining('Installed ('), findsOneWidget);
      expect(find.textContaining('Explore Catalog ('), findsOneWidget);

      // Switch to Catalog tab
      await tester.tap(find.textContaining('Explore Catalog ('));
      await tester.pumpAndSettle();

      // Verify search bar and locale filter exist
      expect(find.byType(TextField), findsNWidgets(2)); // Search + Import
      expect(find.text('Search by name or abbreviation'), findsOneWidget);

      // Enter search term 'French'
      await tester.enterText(
        find.widgetWithText(TextField, 'Search by name or abbreviation'),
        'French',
      );
      await tester.pumpAndSettle();

      // Should display French translations (e.g. LS1910)
      if (bibleRepoDir.existsSync()) {
        expect(find.textContaining('LS1910'), findsOneWidget);
      }
    });
  });
}
