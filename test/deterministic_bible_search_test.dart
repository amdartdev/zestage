import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/database/smart_search_parser.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/studio_ui/components/library/content_library_panel.dart';
import 'package:zestage/studio_ui/components/library/scripture_explorer_panel.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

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
          },
        },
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
            '5': 'Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.',
            '6': 'Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.',
          },
        },
      },
      {
        'bookNumber': 43,
        'name': 'John',
        'abbreviation': 'Jhn',
        'chapters': {
          '3': {
            '1': 'There was a man of the Pharisees, named Nicodemus, a ruler of the Jews:',
            '16': 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
            '17': 'For God sent not his Son into the world to condemn the world; but that the world through him might be saved.',
            '18': 'He that believeth on him is not condemned: but he that believeth not is condemned already.',
          },
        },
      },
    ],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late AppDatabase database;
  late BibleService bibleService;
  late LibraryRepository repository;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('zestage_search_test_');
    database = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(customDirectory: tempDir);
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

  group('Deterministic Canon & Smart Shorthand Search', () {
    test('CanonicalBibleBooks contains exactly 66 books with correct testament distribution', () {
      expect(CanonicalBibleBooks.allBooks.length, equals(66));
      expect(CanonicalBibleBooks.oldTestamentBooks.length, equals(39));
      expect(CanonicalBibleBooks.newTestamentBooks.length, equals(27));

      // Key canonical chapter counts
      expect(CanonicalBibleBooks.getChapterCount(1), equals(50)); // Genesis
      expect(CanonicalBibleBooks.getChapterCount(19), equals(150)); // Psalms
      expect(CanonicalBibleBooks.getChapterCount(43), equals(21)); // John
      expect(CanonicalBibleBooks.getChapterCount(66), equals(22)); // Revelation
    });

    test('Canonical resolver handles abbreviations, aliases, and whitespace variations', () {
      expect(CanonicalBibleBooks.resolveBookNumber('jn'), equals(43));
      expect(CanonicalBibleBooks.resolveBookNumber('john'), equals(43));
      expect(CanonicalBibleBooks.resolveBookNumber('JHN'), equals(43));
      expect(CanonicalBibleBooks.resolveBookNumber('1co'), equals(46));
      expect(CanonicalBibleBooks.resolveBookNumber('1 cor'), equals(46));
      expect(
        CanonicalBibleBooks.resolveBookNumber('1 corinthians'),
        equals(46),
      );
      expect(CanonicalBibleBooks.resolveBookNumber('ps'), equals(19));
      expect(CanonicalBibleBooks.resolveBookNumber('psa'), equals(19));
      expect(CanonicalBibleBooks.resolveBookNumber('psalms'), equals(19));
      expect(CanonicalBibleBooks.resolveBookNumber('gen'), equals(1));
      expect(CanonicalBibleBooks.resolveBookNumber('rev'), equals(66));
      expect(CanonicalBibleBooks.resolveBookNumber('2tim'), equals(55));
      expect(CanonicalBibleBooks.resolveBookNumber('2 tim'), equals(55));
    });

    test('SmartSearchParser parses references, ranges, and spaceless queries deterministically', () {
      // 1. Spaceless reference: ps23 -> Psalms 23
      final ps23 = SmartSearchParser.parse('ps23');
      expect(ps23.type, equals(SearchIntentType.scriptureReference));
      expect(ps23.bookNumber, equals(19));
      expect(ps23.bookName, equals('Psalms'));
      expect(ps23.chapter, equals(23));
      expect(ps23.isFullChapter, isTrue);

      // 2. Shorthand with chapter and verse: jn 3 16 -> John 3:16
      final jn316 = SmartSearchParser.parse('jn 3 16');
      expect(jn316.type, equals(SearchIntentType.scriptureReference));
      expect(jn316.bookNumber, equals(43));
      expect(jn316.bookName, equals('John'));
      expect(jn316.chapter, equals(3));
      expect(jn316.startVerse, equals(16));
      expect(jn316.endVerse, equals(16));
      expect(jn316.isRange, isFalse);

      // 3. Shorthand range with colon and hyphen: 1co 13:4-8 -> 1 Corinthians 13:4-8
      final cor13 = SmartSearchParser.parse('1co 13:4-8');
      expect(cor13.type, equals(SearchIntentType.scriptureReference));
      expect(cor13.bookNumber, equals(46));
      expect(cor13.chapter, equals(13));
      expect(cor13.startVerse, equals(4));
      expect(cor13.endVerse, equals(8));
      expect(cor13.isRange, isTrue);
      expect(cor13.summaryLabel, equals('1 Corinthians 13:4-8'));

      // 4. Standalone book query: Romans -> Book 45
      final rom = SmartSearchParser.parse('Romans');
      expect(rom.type, equals(SearchIntentType.scriptureReference));
      expect(rom.bookNumber, equals(45));
      expect(rom.isBookOnly, isTrue);

      // 5. Song number queries: #42 and 124
      final songHash = SmartSearchParser.parse('#42');
      expect(songHash.type, equals(SearchIntentType.songNumber));
      expect(songHash.songNumber, equals(42));

      // 6. Full-text keyword queries: shepherd
      final fts = SmartSearchParser.parse('shepherd');
      expect(fts.type, equals(SearchIntentType.fullTextSearch));
    });

    test(
      'SmartSearchParser candidate book suggestions for autocomplete chips',
      () {
        final jSuggestions = SmartSearchParser.suggestBooks('j');
        final names = jSuggestions.map((b) => b.name).toList();
        expect(names, contains('John'));
        expect(names, contains('James'));
        expect(names, contains('Joshua'));
        expect(names, contains('Jonah'));

        final corSuggestions = SmartSearchParser.suggestBooks('1co');
        expect(corSuggestions.first.name, equals('1 Corinthians'));
      },
    );

    test('BibleService physical file multi-verse and chapter retrieval', () {
      // Verse lookup
      final verse = bibleService.getVerse(43, 3, 16);
      expect(verse, isNotNull);
      expect(verse!.text, contains('God so loved the world'));
      expect(verse.fullHeader, equals('John 3:16 (KJV)'));

      // Multi-verse range lookup (John 3:16-18)
      final range = bibleService.getVerseRange(43, 3, 16, 18);
      expect(range.length, equals(3));
      expect(range[0].verse, equals(16));
      expect(range[1].verse, equals(17));
      expect(range[2].verse, equals(18));

      // Full chapter lookup (Psalm 23: 6 verses)
      final ps23Verses = bibleService.getChapterVerses(19, 23);
      expect(ps23Verses.length, equals(6));
      expect(ps23Verses.first.text, contains('The LORD is my shepherd'));

      // Full-text search across physical Bible
      final shepherdMatches = bibleService.searchVerses('shepherd');
      expect(
        shepherdMatches.any((v) => v.bookNumber == 19 && v.chapter == 23),
        isTrue,
      );
    });
  });

  group('ScriptureExplorerPanel UI & Multi-Verse Playlist Generation', () {
    testWidgets('Renders empty state when no Bible translation is installed', (
      tester,
    ) async {
      final emptyDir = Directory.systemTemp.createTempSync(
        'zestage_empty_bible_test_',
      );
      addTearDown(() {
        if (emptyDir.existsSync()) emptyDir.deleteSync(recursive: true);
      });

      final emptyBibleSvc = BibleService();
      await tester.runAsync(() async {
        await emptyBibleSvc.initialize(
          customDirectory: emptyDir,
          connectRepository: false,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 700,
              child: ScriptureExplorerPanel(
                bibleService: emptyBibleSvc,
                repository: repository,
                searchQuery: '',
                searchController: TextEditingController(),
                onSearchQueryChanged: (_) {},
                onAddItemToService: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Bible'), findsOneWidget);
      expect(find.text('No Bible translations installed'), findsOneWidget);
      expect(find.text('Install Bible (.json)'), findsOneWidget);
    });

    testWidgets(
      'Renders deterministic navigator with breadcrumbs and translation badge',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final searchController = TextEditingController(text: 'John 3');
        PlaylistItem? addedItem;

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                height: 700,
                child: ScriptureExplorerPanel(
                  bibleService: bibleService,
                  repository: repository,
                  searchQuery: 'John 3',
                  searchController: searchController,
                  onSearchQueryChanged: (_) {},
                  onAddItemToService: (item) => addedItem = item,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Browse'));
        await tester.pumpAndSettle();

        // Breadcrumbs & Translation Pill
        expect(find.text('KJV'), findsWidgets);
        expect(find.text('John'), findsWidgets);
        expect(find.text('Ch. 3'), findsWidgets);
        expect(find.text('Verses'), findsWidgets);

        // Verse 1 and 16 are in the visible list
        expect(find.text('1'), findsWidgets);
        expect(
          find.textContaining('There was a man of the Pharisees'),
          findsOneWidget,
        );

        // Select verse 16 first
        await tester.tap(find.text('16').first);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Add 1 Verse to Service (John 3:16)'),
          findsOneWidget,
        );

        // Tap verse 1 to select multiple verses
        await tester.tap(find.text('1').first);
        await tester.pumpAndSettle();

        // Action bar updates to 2 Verses (John 3:1-16)
        expect(
          find.textContaining('Add 2 Verses to Service (John 3:1-16)'),
          findsOneWidget,
        );

        // Click "Add 2 Verses to Service"
        await tester.tap(find.textContaining('Add 2 Verses to Service'));
        await tester.pumpAndSettle();

        // Verify a single multi-slide PlaylistItem was created
        expect(addedItem, isNotNull);
        expect(addedItem!.category, equals(SlideCategory.bible));
        expect(addedItem!.title, equals('John 3:1-16 (KJV)'));
        expect(addedItem!.slides.length, equals(2));
        expect(addedItem!.slides[0].header, equals('John 3:1 (KJV)'));
        expect(
          addedItem!.slides[0].body,
          contains('There was a man of the Pharisees'),
        );
        expect(addedItem!.slides[1].header, equals('John 3:16 (KJV)'));
        expect(addedItem!.slides[1].body, contains('God so loved the world'));
      },
    );

    testWidgets(
      'ContentLibraryPanel switches tabs and presents smart search results for jn 3 16',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final searchController = TextEditingController(text: 'jn 3 16');
        PlaylistItem? addedItem;

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: ContentLibraryPanel(
                repository: repository,
                bibleService: bibleService,
                selectedTabIndex: 2, // Scripture tab
                searchQuery: 'jn 3 16',
                searchController: searchController,
                onTabSelected: (_) {},
                onSearchQueryChanged: (_) {},
                onClearSearch: () {},
                onAddItemToService: (item) => addedItem = item,
                onImportPressed: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Smart Reference recognition banner
        expect(find.text('John 3:16 (KJV)'), findsWidgets);
        expect(find.textContaining('God so loved the world'), findsOneWidget);

        // Add to service via individual + button
        final addIcon = find.byIcon(Icons.add_circle_outline_rounded);
        expect(addIcon, findsOneWidget);
        await tester.tap(addIcon);
        await tester.pumpAndSettle();

        expect(addedItem, isNotNull);
        expect(addedItem!.title, equals('John 3:16 (KJV)'));
        expect(
          addedItem!.slides.first.body,
          contains('God so loved the world'),
        );
      },
    );

    testWidgets('Bible search survives tab changes until explicitly cleared', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'initial',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        ),
      );
      addTearDown(hub.dispose);
      var session = 0;
      Future<void> mountStudio() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: StudioShell(
              key: ValueKey(session++),
              hub: hub,
              repository: repository,
              bibleService: bibleService,
              playlist: ServicePlaylist(),
            ),
          ),
        );
        await tester.pump();
      }

      final library = find.byType(ContentLibraryPanel);
      final search = find.descendant(
        of: library,
        matching: find.byType(TextField),
      );
      Future<void> selectTab(int index) async {
        tester.widget<ContentLibraryPanel>(library).onTabSelected(index);
        await tester.pump();
      }

      await mountStudio();
      await selectTab(2);
      expect(find.text('All (66)'), findsOneWidget);
      expect(find.text('Ch. 3'), findsNothing);
      await tester.enterText(search, 'ps 23:2-3');
      await tester.pump();
      expect(find.textContaining('He maketh me to lie down'), findsOneWidget);
      await selectTab(0);
      await tester.enterText(search, 'another search');
      await tester.pump();
      await selectTab(2);
      expect(tester.widget<TextField>(search).controller!.text, 'Psalms 23:2-3');
      expect(find.textContaining('He maketh me to lie down'), findsOneWidget);

      final clear = find.descendant(
        of: library,
        matching: find.byIcon(Icons.close),
      );
      await tester.tap(clear.first);
      await tester.pump();
      await selectTab(0);
      expect(
        tester.widget<TextField>(search).controller!.text,
        'another search',
      );
      await selectTab(2);
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('All (66)'), findsOneWidget);
      expect(find.text('Ch. 3'), findsNothing);

      await tester.enterText(search, 'ps 23');
      await tester.pump();
      await mountStudio();
      await selectTab(2);
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('All (66)'), findsOneWidget);
    });

    testWidgets(
      'Hierarchical drill-down: All Books -> Select Genesis -> Select Ch 1 -> Shows verses',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final searchController = TextEditingController();

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                height: 700,
                child: ScriptureExplorerPanel(
                  bibleService: bibleService,
                  repository: repository,
                  searchQuery: '',
                  searchController: searchController,
                  onSearchQueryChanged: (_) {},
                  onAddItemToService: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Filter tabs are visible
        expect(find.text('All (66)'), findsOneWidget);
        expect(find.text('OT (39)'), findsOneWidget);
        expect(find.text('NT (27)'), findsOneWidget);
        expect(find.text('Ch. 3'), findsNothing);

        // Tap 'Genesis'
        await tester.tap(find.text('Genesis'));
        await tester.pumpAndSettle();

        // Now on Chapter Selector for Genesis (50 ch)
        expect(find.text('Genesis (50 ch)'), findsOneWidget);
        expect(find.text('1'), findsWidgets);
        expect(find.text('50'), findsOneWidget);

        // Tap Chapter 1
        await tester.tap(find.text('1').first);
        await tester.pumpAndSettle();

        // Verses for Genesis 1 are displayed
        expect(find.text('Genesis 1'), findsOneWidget);
        expect(
          find.textContaining('In the beginning God created'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Typing in ContentLibraryPanel on Scripture tab immediately auto-fills the search input field when options determine exactly one match',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final searchController = TextEditingController();
        String currentQuery = '';

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                theme: StudioTheme.darkTheme,
                home: Scaffold(
                  body: ContentLibraryPanel(
                    repository: repository,
                    bibleService: bibleService,
                    selectedTabIndex: 2, // Scripture tab
                    searchQuery: currentQuery,
                    searchController: searchController,
                    onTabSelected: (_) {},
                    onSearchQueryChanged: (q) {
                      setState(() {
                        currentQuery = q;
                      });
                    },
                    onClearSearch: () {
                      setState(() {
                        currentQuery = '';
                      });
                    },
                    onAddItemToService: (_) {},
                    onImportPressed: () {},
                  ),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        final searchField = find.byType(TextField);
        expect(searchField, findsOneWidget);

        // 1. User types 'J' -> ambiguous (8 options) -> does NOT auto-fill
        await tester.enterText(searchField, 'J');
        await tester.pumpAndSettle();
        expect(searchController.text, equals('J'));

        // 2. User types 'o' -> 'Jo' -> ambiguous (5 options) -> does NOT auto-fill
        await tester.enterText(searchField, 'Jo');
        await tester.pumpAndSettle();
        expect(searchController.text, equals('Jo'));

        // 3. User types 'h' -> 'Joh' -> undoubtedly John (1 option) -> AUTOMATICALLY FILLS 'John '
        await tester.enterText(searchField, 'Joh');
        await tester.pumpAndSettle();
        expect(searchController.text, equals('John '));
        expect(currentQuery, equals('John '));

        // 4. User types '1ch' -> undoubtedly 1 Chronicles -> AUTOMATICALLY FILLS '1 Chronicles '
        await tester.enterText(searchField, '1ch');
        await tester.pumpAndSettle();
        expect(searchController.text, equals('1 Chronicles '));
        expect(currentQuery, equals('1 Chronicles '));

        // 5. User types 'second cor' -> undoubtedly 2 Corinthians -> AUTOMATICALLY FILLS '2 Corinthians '
        await tester.enterText(searchField, 'second cor');
        await tester.pumpAndSettle();
        expect(searchController.text, equals('2 Corinthians '));
        expect(currentQuery, equals('2 Corinthians '));
      },
    );
  });
}
