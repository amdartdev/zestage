import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/studio_ui/components/library/song_editor_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BibleService bibleService;
  late LibraryRepository repository;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(database: db, connectRepository: false);
    repository = LibraryRepository(database: db, bibleService: bibleService);
  });

  tearDown(() {
    db.close();
  });

  testWidgets(
    'SongEditorDialog creates a song via Quick Paste and saves it to SQLite',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool? savedResult;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  savedResult = await SongEditorDialog.show(
                    context: ctx,
                    repository: repository,
                  );
                },
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      expect(find.text('New Song'), findsOneWidget);

      // Switch to Quick Paste tab
      await tester.tap(find.text('Quick Paste (Text / ChordPro)'));
      await tester.pumpAndSettle();

      const pasted = '''
{title: Goodness of God}
{artist: Bethel Music}
{key: A}

{start_of_verse: Verse 1}
[A]I love You Lord, oh Your [D]mercy never fails me
{end_of_verse}

{start_of_chorus}
All my life You have been faithful
{end_of_chorus}
''';

      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Verse 1\nAmazing grace how sweet the sound\nThat saved a wretch like me\n\nChorus\nMy chains are gone, I have been set free',
        ),
        pasted,
      );
      await tester.tap(find.text('Parse into Stanzas'));
      await tester.pumpAndSettle();

      expect(find.text('2 stanzas'), findsOneWidget);

      // Save song
      await tester.tap(find.text('Save Song'));
      await tester.pumpAndSettle();

      expect(savedResult, isTrue);
      final found = repository.searchSongs('Goodness of God');
      expect(found.length, equals(1));
      expect(found.first.author, equals('Bethel Music'));
      expect(found.first.musicalKey, equals('A'));
      expect(found.first.verses.length, equals(2));
    },
  );
}
