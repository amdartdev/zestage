import 'dart:io';

import 'package:cue_editor/cue_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/config/app_branding.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/database/smart_search_parser.dart';
import 'package:zestage/data/importers/vpc_importer.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/custom_shader_spec.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/domain/models/verse_annotation.dart';
import 'package:zestage/main.dart';
import 'package:zestage/rendering/shaders/procedural_shader_manager.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/canvas/sanctuary_preview_canvas.dart';
import 'package:zestage/studio_ui/components/library/shader_preview_card.dart';
import 'package:zestage/studio_ui/components/navigation/left_navigation_rail.dart';
import 'package:zestage/studio_ui/components/sequence/verse_slide_card.dart';
import 'package:zestage/studio_ui/components/toolbar/slide_formatting_toolbar.dart';
import 'package:zestage/studio_ui/controllers/slide_formatting_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppBranding configures official Zestage identity', () {
    expect(AppBranding.isPlaceholderName, isFalse);
    expect(AppBranding.displayName, equals('Zestage'));
    expect(AppBranding.studioWindowTitle, equals('Zestage Studio'));
    expect(AppBranding.ndiSourceName, equals('Zestage (Live Output)'));
  });

  test('sliceTextWithAnnotations slices spans and applies Pastor Spotlight dimming', () {
    const raw = 'For God so loved the world';
    final annotations = [
      VerseAnnotation(
        id: 'test_1',
        startOffset: 4,
        endOffset: 16, // "God so loved"
        types: const {
          EmphasisType.markerHighlight,
          EmphasisType.bold,
          EmphasisType.spotlightDim,
        },
        createdAt: DateTime(2026),
      ),
    ];

    final segments = sliceTextWithAnnotations(raw, annotations);
    expect(segments.length, equals(3));

    // Unselected prefix ("For ") is dimmed by spotlight
    expect(segments[0].text, equals('For '));
    expect(segments[0].isDimmedBySpotlight, isTrue);

    // Selected phrase ("God so loved") is highlighted & bold, not dimmed
    expect(segments[1].text, equals('God so loved'));
    expect(segments[1].isHighlighted, isTrue);
    expect(segments[1].isBold, isTrue);
    expect(segments[1].isDimmedBySpotlight, isFalse);

    // Unselected suffix (" the world") is dimmed by spotlight
    expect(segments[2].text, equals(' the world'));
    expect(segments[2].isDimmedBySpotlight, isTrue);
  });

  test('ChordParser strips and transposes inline chords accurately', () {
    const line = '[G]Amazing [D/F#]grace';
    expect(ChordParser.stripChords(line), equals('Amazing grace'));

    final transposedUp2 = ChordParser.parseLine(line, transposeSemitones: 2);
    expect(transposedUp2.length, equals(2));
    expect(transposedUp2[0].chord, equals('A'));
    expect(transposedUp2[0].text, equals('Amazing '));
    expect(transposedUp2[1].chord, equals('E/G#'));
    expect(transposedUp2[1].text, equals('grace'));
  });

  group('Milestone 2: Physical Bible File Engine & Canonical Resolver', () {
    test(
      'CanonicalBibleBooks resolves abbreviations and aliases correctly',
      () {
        expect(CanonicalBibleBooks.resolveBookNumber('jn'), equals(43)); // John
        expect(CanonicalBibleBooks.resolveBookNumber('john'), equals(43));
        expect(
          CanonicalBibleBooks.resolveBookNumber('1 cor'),
          equals(46),
        ); // 1 Corinthians
        expect(CanonicalBibleBooks.resolveBookNumber('1cor'), equals(46));
        expect(
          CanonicalBibleBooks.resolveBookNumber('ps'),
          equals(19),
        ); // Psalms
        expect(CanonicalBibleBooks.resolveBookNumber('psa'), equals(19));
        expect(
          CanonicalBibleBooks.resolveBookNumber('rev'),
          equals(66),
        ); // Revelation
        expect(
          CanonicalBibleBooks.resolveBookNumber('gen'),
          equals(1),
        ); // Genesis
        expect(CanonicalBibleBooks.getBookName(43), equals('John'));
      },
    );

    test('BibleVersion physical file serialization & verse lookup', () {
      final sampleBible = BibleVersion(
        id: 'kjv_test',
        abbreviation: 'KJV',
        name: 'King James Version Test',
        books: [
          const BibleBookData(
            bookNumber: 43,
            name: 'John',
            abbreviation: 'Jhn',
            chapters: {
              3: {
                16: 'For God so loved the world...',
                17: 'For God sent not his Son...',
                18: 'He that believeth on him is not condemned...',
              },
            },
          ),
        ],
      );

      // Verify instant lookup
      final verse = sampleBible.getVerse(43, 3, 16);
      expect(verse, isNotNull);
      expect(verse!.bookName, equals('John'));
      expect(verse.verse, equals(16));
      expect(verse.text, contains('For God so loved'));

      // Verify range lookup
      final range = sampleBible.getVerseRange(43, 3, 16, 18);
      expect(range.length, equals(3));
      expect(range.first.verse, equals(16));
      expect(range.last.verse, equals(18));

      // Verify fast in-memory text search
      final searchRes = sampleBible.searchVerses('world');
      expect(searchRes.length, equals(1));
      expect(searchRes.first.reference, equals('John 3:16'));

      // Verify physical JSON serialization and deserialization
      final rawJson = sampleBible.toRawJson();
      final reloaded = BibleVersion.fromRawJson(rawJson);
      expect(reloaded.id, equals('kjv_test'));
      expect(reloaded.totalVerses, equals(3));
      expect(reloaded.getVerse(43, 3, 17)?.text, contains('For God sent not'));
    });

    test(
      'BibleService initializes clean and imports physical files in isolation',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_svc_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final service = BibleService();
        await service.initialize(customDirectory: tempDir);

        // Clean first-run state: 0 Bibles installed initially
        expect(service.installedVersions, isEmpty);
        expect(service.activeVersion, isNull);

        final sampleBible = BibleVersion(
          id: 'kjv',
          abbreviation: 'KJV',
          name: 'King James Version',
          books: const [
            BibleBookData(
              bookNumber: 19,
              name: 'Psalms',
              abbreviation: 'Psa',
              chapters: {
                23: {1: 'The LORD is my shepherd; I shall not want.'},
              },
            ),
          ],
        );

        await service.importBibleJson(sampleBible.toRawJson());

        expect(service.installedVersions.isNotEmpty, isTrue);
        expect(service.activeVersion?.abbreviation, equals('KJV'));

        // Check that a physical .json file was written to disk
        final files = tempDir.listSync().whereType<File>().toList();
        expect(files.any((f) => f.path.endsWith('.json')), isTrue);

        final ps23 = service.getVerse(19, 23, 1);
        expect(ps23, isNotNull);
        expect(ps23!.text, contains('The LORD is my shepherd'));
      },
    );
  });

  group('Milestone 2: SQLite3 FTS5 Instant Search Database', () {
    late AppDatabase db;
    late BibleService bibleSvc;
    late LibraryRepository repo;

    setUp(() async {
      final tempDir = Directory.systemTemp.createTempSync('db_test_');
      bibleSvc = BibleService();
      await bibleSvc.initialize(
        customDirectory: tempDir,
        connectRepository: false,
      );

      db = AppDatabase.inMemory();
      repo = LibraryRepository(database: db, bibleService: bibleSvc);
    });

    tearDown(() {
      db.close();
    });

    test('Starts with zero songs on clean initialization', () {
      expect(repo.database.songCount, equals(0));
      expect(db.searchSongs(''), isEmpty);
    });

    test('Indexes imported songs with FTS5 and supports song number lookup (#1 or 2)', () {
      db.insertSongBook(
        id: 'sb_hymns',
        abbreviation: 'HYM',
        title: 'Classic Hymns',
        songs: const [
          SongItem(
            id: 'song_1',
            number: 1,
            title: 'Amazing Grace',
            author: 'John Newton',
            copyright: "",
            verses: [
              SongVerseItem(
                id: 'ag_v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: 'Amazing grace! How sweet the sound\nThat saved a wretch like me!',
              ),
            ],
          ),
          SongItem(
            id: 'song_2',
            number: 2,
            title: 'Be Thou My Vision',
            author: 'Ancient Irish Hymn',
            copyright: "",
            verses: [
              SongVerseItem(
                id: 'bt_v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: 'Be Thou my Vision, O Lord of my heart;',
              ),
            ],
          ),
        ],
      );

      expect(db.songCount, equals(2));

      // FTS5 lyric search
      final results = db.searchSongs('wretch');
      expect(results.isNotEmpty, isTrue);
      expect(results.first.title, equals('Amazing Grace'));

      final byHash = db.searchSongs('#1');
      expect(byHash.isNotEmpty, isTrue);
      expect(byHash.first.number, equals(1));

      final byDigits = db.searchSongs('2');
      expect(byDigits.isNotEmpty, isTrue);
      expect(byDigits.first.title, equals('Be Thou My Vision'));
    });

    test(
      'Atomic transaction batch-inserts songbook and updates FTS5 index',
      () {
        final customSongs = [
          const SongItem(
            id: 'test_1',
            number: 101,
            title: 'A Mighty Fortress Is Our God',
            author: 'Martin Luther',
            copyright: 'Public Domain',
            musicalKey: 'C',
            verses: [
              SongVerseItem(
                id: 'mf_v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: '[C]A mighty [G]fortress is our [C]God,\na [F]bulwark never [C]failing;',
              ),
            ],
          ),
        ];

        db.insertSongBook(
          id: 'sb_reformation',
          abbreviation: 'REF',
          title: 'Reformation Hymnal',
          songs: customSongs,
        );

        // Search via FTS5
        final searchResult = db.searchSongs('bulwark failing');
        expect(searchResult.isNotEmpty, isTrue);
        expect(
          searchResult.first.title,
          equals('A Mighty Fortress Is Our God'),
        );
      },
    );
  });

  group('Milestone 2: Smart Search Bar Parser', () {
    test('Parses shorthand scripture references correctly', () {
      final q1 = SmartSearchParser.parse('jn 3 16');
      expect(q1.type, equals(SearchIntentType.scriptureReference));
      expect(q1.bookNumber, equals(43));
      expect(q1.chapter, equals(3));
      expect(q1.startVerse, equals(16));
      expect(q1.endVerse, equals(16));

      final q2 = SmartSearchParser.parse('1 cor 13:4-8');
      expect(q2.type, equals(SearchIntentType.scriptureReference));
      expect(q2.bookNumber, equals(46));
      expect(q2.chapter, equals(13));
      expect(q2.startVerse, equals(4));
      expect(q2.endVerse, equals(8));
      expect(q2.isRange, isTrue);

      final q3 = SmartSearchParser.parse('ps 23');
      expect(q3.type, equals(SearchIntentType.scriptureReference));
      expect(q3.bookNumber, equals(19));
      expect(q3.chapter, equals(23));
      expect(q3.isFullChapter, isTrue);
    });

    test('Parses song numbers and keywords', () {
      final qNum = SmartSearchParser.parse('#42');
      expect(qNum.type, equals(SearchIntentType.songNumber));
      expect(qNum.songNumber, equals(42));

      final qFts = SmartSearchParser.parse('amazing grace');
      expect(qFts.type, equals(SearchIntentType.fullTextSearch));
      expect(qFts.rawQuery, equals('amazing grace'));
    });
  });

  group('Milestone 2: Legacy VideoPsalm (.vpc / .json) Importer', () {
    test('Normalizes relaxed VideoPsalmJSon (unquoted keys) to RFC 8259', () {
      const relaxed =
          '{Text: "Hymns", Abbreviation: "HYM", Items: [{Title: "Holy Holy", ID: 1}]}';
      final strict = VpcImporter.normalizeVideoPsalmJson(relaxed);
      expect(strict, contains('"Text": "Hymns"'));
      expect(strict, contains('"Abbreviation": "HYM"'));
      expect(strict, contains('"Items": ['));
      expect(strict, contains('"Title": "Holy Holy"'));
      expect(strict, contains('"ID": 1'));
    });
  });

  group('Milestone 2: Live Service Playlist Queue', () {
    test('Manages service items, reordering, and advance cueing', () {
      final playlist = ServicePlaylist(name: 'Sunday Morning');

      playlist.addItem(
        PlaylistItem(
          id: 'item_1',
          category: SlideCategory.bible,
          title: 'Opening Scripture',
          subtitle: 'Psalms 23:1',
          slides: [
            const ProjectionSlide(
              id: 's_1',
              category: SlideCategory.bible,
              header: 'Psalms 23:1',
              body: 'The LORD is my shepherd',
              footer: 'KJV',
            ),
          ],
        ),
      );

      playlist.addItem(
        PlaylistItem(
          id: 'item_2',
          category: SlideCategory.song,
          title: 'Amazing Grace',
          subtitle: 'Verse 1-2',
          slides: [
            const ProjectionSlide(
              id: 's_2a',
              category: SlideCategory.song,
              header: 'Amazing Grace - V1',
              body: 'Amazing grace how sweet the sound',
              footer: 'John Newton',
            ),
            const ProjectionSlide(
              id: 's_2b',
              category: SlideCategory.song,
              header: 'Amazing Grace - V2',
              body: 'Twas grace that taught my heart to fear',
              footer: 'John Newton',
            ),
          ],
        ),
      );

      expect(playlist.items.length, equals(2));
      expect(playlist.currentItem?.title, equals('Opening Scripture'));

      // Advance next slide in item 2
      playlist.selectItem(1);
      expect(playlist.currentSlide?.id, equals('s_2a'));

      final nextSlide = playlist.advanceNext();
      expect(nextSlide?.id, equals('s_2b'));

      final prevSlide = playlist.advancePrevious();
      expect(prevSlide?.id, equals('s_2a'));

      // Reorder items
      playlist.reorderItem(0, 2);
      expect(playlist.items.first.title, equals('Amazing Grace'));
      expect(playlist.items.last.title, equals('Opening Scripture'));
    });
  });

  testWidgets(
    'ZestageStudioApp renders with physical Bible service, FTS5 DB, and service tab',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempDir = Directory.systemTemp.createTempSync('widget_test_bible_');
      addTearDown(() {
        try {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final bibleSvc = BibleService();
      await tester.runAsync(() async {
        await bibleSvc.initialize(
          customDirectory: tempDir,
          connectRepository: false,
        );
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final repo = LibraryRepository(database: db, bibleService: bibleSvc);
      final playlist = ServicePlaylist();
      playlist.addItem(
        PlaylistItem(
          id: 'pl_ps23',
          category: SlideCategory.bible,
          title: 'Psalm 23:1',
          subtitle: 'KJV',
          slides: const [
            ProjectionSlide(
              id: 'ps23_1',
              category: SlideCategory.bible,
              header: 'Psalm 23:1',
              body: 'The LORD is my shepherd; I shall not want.',
              footer: 'KJV',
            ),
          ],
        ),
      );

      final initialVerses = repo.searchVerses('Psalm');
      final firstVerse = initialVerses.isNotEmpty
          ? initialVerses.first
          : (bibleSvc.getVerse(19, 23, 1) ??
                const BibleVerseItem(
                  id: 'ps23_1',
                  translationId: 'kjv',
                  translationAbbrev: 'KJV',
                  bookNumber: 19,
                  chapter: 23,
                  verse: 1,
                  bookName: 'Psalm',
                  text: 'The LORD is my shepherd; I shall not want.',
                ));
      final hub = BroadcastHub(
        initialSlide: ProjectionSlide(
          id: firstVerse.id,
          category: SlideCategory.bible,
          header: firstVerse.fullHeader,
          body: firstVerse.text,
          footer: 'KJV',
        ),
      );

      await tester.pumpWidget(
        ZestageStudioApp(
          hub: hub,
          repository: repo,
          bibleService: bibleSvc,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text(AppBranding.displayName), findsAtLeastNWidgets(1));
      expect(find.text('Cue Selected Live'), findsOneWidget);
      expect(find.text('Program'), findsOneWidget);
      expect(find.text('Secondary Feed'), findsOneWidget);

      // Verify cue editor blocks are rendered in the Cue Deck
      expect(find.byType(CueEditorView), findsOneWidget);

      // Unmount widget cleanly to dispose controllers and listeners
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('sliceTextWithAnnotations applies strikethrough, underline, and color to selections', () {
    const raw = 'Holy, Holy, Holy is the Lord';
    final annotations = [
      VerseAnnotation(
        id: 'ann_strikethrough',
        startOffset: 0,
        endOffset: 4, // "Holy"
        types: const {EmphasisType.strikethrough},
        createdAt: DateTime(2026),
      ),
      VerseAnnotation(
        id: 'ann_underline_color',
        startOffset: 17,
        endOffset: 28, // "is the Lord"
        types: const {EmphasisType.underline, EmphasisType.textColor},
        customTextColorArgb: 0xFF4BE277,
        createdAt: DateTime(2026),
      ),
    ];

    final segments = sliceTextWithAnnotations(raw, annotations);
    expect(segments.length, equals(3));

    // First "Holy" has strikethrough
    expect(segments[0].text, equals('Holy'));
    expect(segments[0].isStrikethrough, isTrue);
    expect(segments[0].isUnderlined, isFalse);

    // Middle ", Holy, Holy " is unformatted
    expect(segments[1].text, equals(', Holy, Holy '));
    expect(segments[1].isStrikethrough, isFalse);
    expect(segments[1].isUnderlined, isFalse);

    // Last "is the Lord" has underline and text color
    expect(segments[2].text, equals('is the Lord'));
    expect(segments[2].isUnderlined, isTrue);
    expect(segments[2].foregroundColor, equals(const Color(0xFF4BE277)));
  });

  test('ServicePlaylist updates slides and playlist items dynamically', () {
    final playlist = ServicePlaylist();
    final item = PlaylistItem(
      id: 'item_1',
      category: SlideCategory.song,
      title: 'Amazing Grace',
      subtitle: 'Newton',
      slides: const [
        ProjectionSlide(
          id: 'slide_1',
          category: SlideCategory.song,
          header: 'Amazing Grace',
          body: 'Amazing grace how sweet the sound',
          footer: 'Verse 1',
        ),
      ],
    );
    playlist.addItem(item);

    final updatedSlide = item.slides[0].copyWith(
      annotations: [
        VerseAnnotation(
          id: 'ann_1',
          startOffset: 0,
          endOffset: 7,
          types: const {EmphasisType.bold},
          createdAt: DateTime(2026),
        ),
      ],
    );

    playlist.updateSlide(0, 0, updatedSlide);
    expect(playlist.items[0].slides[0].annotations.length, equals(1));
    expect(
      playlist.items[0].slides[0].annotations.first.types.contains(
        EmphasisType.bold,
      ),
      isTrue,
    );
  });

  group('SlideFormattingController tests', () {
    test('initial state and selection updates', () {
      final controller = SlideFormattingController();
      expect(controller.hasActiveSelection, isFalse);
      expect(controller.selectionSlideId, isNull);

      controller.setSelection(
        selection: const TextSelection(baseOffset: 0, extentOffset: 5),
        slideId: 'slide_1',
        slideIndex: 0,
        rawSlideBody: 'Hello world lyrics',
      );
      expect(controller.hasActiveSelection, isTrue);
      expect(controller.selectionSlideId, equals('slide_1'));
      expect(controller.selectionSlideIndex, equals(0));

      final ann = controller.createAnnotationForSelection(
        types: const {EmphasisType.bold},
      );
      expect(ann, isNotNull);
      expect(ann!.startOffset, equals(0));
      expect(ann.endOffset, equals(5));
      expect(ann.types.contains(EmphasisType.bold), isTrue);

      controller.clearSelection();
      expect(controller.hasActiveSelection, isFalse);
      expect(controller.selectionSlideId, isNull);
    });

    test('typography updates fire notifications', () {
      final controller = SlideFormattingController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.setFontFamily('Inter');
      expect(controller.fontFamily, equals('Inter'));

      controller.setFontSize(28.0);
      expect(controller.fontSize, equals(28.0));

      controller.setTextAlign(TextAlign.left);
      expect(controller.textAlign, equals(TextAlign.left));

      controller.setCustomTextColor(const Color(0xFFFF0000));
      expect(controller.customTextColor, equals(const Color(0xFFFF0000)));

      expect(notifications, equals(4));
    });
  });

  group('Modular Component Rendering', () {
    testWidgets('LeftNavigationRail renders destinations and branding', (
      tester,
    ) async {
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LeftNavigationRail(
              selectedIndex: selected,
              onDestinationSelected: (idx) => selected = idx,
            ),
          ),
        ),
      );

      expect(find.text(AppBranding.displayName), findsOneWidget);
      expect(find.text('Service'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Media'), findsOneWidget);
      expect(find.text('Team'), findsOneWidget);
    });

    testWidgets('SlideFormattingToolbar renders formatting actions', (
      tester,
    ) async {
      final controller = SlideFormattingController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SlideFormattingToolbar(controller: controller)),
        ),
      );

      expect(find.text('B'), findsOneWidget);
      expect(find.text('I'), findsOneWidget);
      expect(find.text('S'), findsOneWidget);
      expect(find.text('Reset'), findsOneWidget);
    });

    testWidgets('VerseSlideCard renders stanza tag and lyrics', (tester) async {
      final controller = SlideFormattingController();
      const slide = ProjectionSlide(
        id: 'test_slide_1',
        category: SlideCategory.song,
        header: 'Amazing Grace',
        body: 'Amazing grace how sweet the sound',
        footer: 'Verse 1',
        stanzaTag: 'VERSE 1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VerseSlideCard(
              slide: slide,
              slideIndex: 0,
              isSelectedInPreview: true,
              controller: controller,
              onCue: () {},
            ),
          ),
        ),
      );

      expect(find.text('VERSE 1'), findsOneWidget);
      expect(find.text('Amazing grace how sweet the sound'), findsOneWidget);
    });

    testWidgets(
      'VerseSlideCard shows lyric section type instead of song title for song slides',
      (tester) async {
        final controller = SlideFormattingController();
        const song = SongItem(
          id: 'song_grace',
          title: 'Amazing Grace',
          author: 'John Newton',
          copyright: 'Public Domain',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: 'Amazing grace how sweet the sound',
            ),
            SongVerseItem(
              id: 'c1',
              tag: 'C',
              label: 'Chorus',
              rawLyrics: 'My chains are gone',
            ),
          ],
        );
        final item = PlaylistItem.fromSong(song);
        // Also simulate a legacy saved slide without stanzaTag
        const legacyBridge = ProjectionSlide(
          id: 'legacy_bridge',
          category: SlideCategory.song,
          header: 'Amazing Grace - Bridge',
          body: 'The earth shall soon dissolve',
          footer: 'John Newton',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  VerseSlideCard(
                    slide: item.slides[0],
                    slideIndex: 0,
                    isSelectedInPreview: true,
                    controller: controller,
                    onCue: () {},
                  ),
                  VerseSlideCard(
                    slide: item.slides[1],
                    slideIndex: 1,
                    isSelectedInPreview: false,
                    controller: controller,
                    onCue: () {},
                  ),
                  VerseSlideCard(
                    slide: legacyBridge,
                    slideIndex: 2,
                    isSelectedInPreview: false,
                    controller: controller,
                    onCue: () {},
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('VERSE 1'), findsOneWidget);
        expect(find.text('CHORUS'), findsOneWidget);
        expect(find.text('BRIDGE'), findsOneWidget);
        expect(find.text('AMAZING GRACE - VERSE 1'), findsNothing);
        expect(find.text('AMAZING GRACE - CHORUS'), findsNothing);
        expect(find.text('AMAZING GRACE - BRIDGE'), findsNothing);
      },
    );
  });

  group('Content Text Formatting Threading Feature', () {
    test('threadFormattingOnRange threads multiple formatting types together on a selection', () {
      var annotations = <VerseAnnotation>[];

      // 1. Thread bold
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        toggleType: EmphasisType.bold,
      );
      expect(annotations.length, equals(1));
      expect(annotations.first.types, equals({EmphasisType.bold}));

      // 2. Thread italic onto the same selection
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        toggleType: EmphasisType.italic,
      );
      expect(annotations.length, equals(1));
      expect(
        annotations.first.types,
        equals({EmphasisType.bold, EmphasisType.italic}),
      );

      // 3. Thread underline onto the same selection
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        toggleType: EmphasisType.underline,
      );
      expect(annotations.length, equals(1));
      expect(
        annotations.first.types,
        equals({
          EmphasisType.bold,
          EmphasisType.italic,
          EmphasisType.underline,
        }),
      );

      // 4. Thread gold marker highlight
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        setHighlightColorArgb: 0xFFF59E0B,
      );
      expect(annotations.length, equals(1));
      expect(
        annotations.first.types,
        equals({
          EmphasisType.bold,
          EmphasisType.italic,
          EmphasisType.underline,
          EmphasisType.markerHighlight,
        }),
      );
      expect(annotations.first.customHighlightColorArgb, equals(0xFFF59E0B));

      // 5. Thread cyan text color
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        setTextColorArgb: 0xFF38BDF8,
      );
      expect(annotations.length, equals(1));
      expect(
        annotations.first.types,
        equals({
          EmphasisType.bold,
          EmphasisType.italic,
          EmphasisType.underline,
          EmphasisType.markerHighlight,
          EmphasisType.textColor,
        }),
      );
      expect(annotations.first.customTextColorArgb, equals(0xFF38BDF8));

      // 6. Toggle bold OFF - remaining formatting should be preserved
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        toggleType: EmphasisType.bold,
      );
      expect(annotations.length, equals(1));
      expect(
        annotations.first.types,
        equals({
          EmphasisType.italic,
          EmphasisType.underline,
          EmphasisType.markerHighlight,
          EmphasisType.textColor,
        }),
      );
      expect(annotations.first.customHighlightColorArgb, equals(0xFFF59E0B));
      expect(annotations.first.customTextColorArgb, equals(0xFF38BDF8));

      // 7. Clear selection formatting
      annotations = threadFormattingOnRange(
        annotations: annotations,
        startOffset: 8,
        endOffset: 13,
        clearAll: true,
      );
      expect(annotations.isEmpty, isTrue);
    });

    test(
      'threadFormattingOnRange handles overlapping and sub-range splits',
      () {
        // Create initial bold range spanning 0..20
        var annotations = [
          VerseAnnotation(
            id: 'ann_bold',
            startOffset: 0,
            endOffset: 20,
            types: const {EmphasisType.bold},
            createdAt: DateTime(2026),
          ),
        ];

        // Thread italic onto sub-range 5..10
        annotations = threadFormattingOnRange(
          annotations: annotations,
          startOffset: 5,
          endOffset: 10,
          toggleType: EmphasisType.italic,
        );

        // Should split into: 0..5 (bold), 5..10 (bold+italic), 10..20 (bold)
        expect(annotations.length, equals(3));
        expect(annotations[0].startOffset, equals(0));
        expect(annotations[0].endOffset, equals(5));
        expect(annotations[0].types, equals({EmphasisType.bold}));

        expect(annotations[1].startOffset, equals(5));
        expect(annotations[1].endOffset, equals(10));
        expect(
          annotations[1].types,
          equals({EmphasisType.bold, EmphasisType.italic}),
        );

        expect(annotations[2].startOffset, equals(10));
        expect(annotations[2].endOffset, equals(20));
        expect(annotations[2].types, equals({EmphasisType.bold}));

        // Clear formatting only on 5..10
        annotations = threadFormattingOnRange(
          annotations: annotations,
          startOffset: 5,
          endOffset: 10,
          clearAll: true,
        );
        expect(annotations.length, equals(2));
        expect(annotations[0].startOffset, equals(0));
        expect(annotations[0].endOffset, equals(5));
        expect(annotations[1].startOffset, equals(10));
        expect(annotations[1].endOffset, equals(20));
      },
    );

    test('SlideFormattingController threads formatting and reflects state in getters', () {
      final controller = SlideFormattingController();
      controller.setSelection(
        selection: const TextSelection(baseOffset: 4, extentOffset: 16),
        slideId: 'test_slide',
        slideIndex: 0,
        rawSlideBody: 'For God so loved the world',
      );

      expect(controller.isSelectionBold, isFalse);
      expect(controller.isSelectionItalic, isFalse);
      expect(controller.isSelectionUnderline, isFalse);

      // Thread bold
      controller.toggleEmphasisForSelection(EmphasisType.bold);
      expect(controller.isSelectionBold, isTrue);
      expect(controller.isSelectionItalic, isFalse);

      // Thread italic
      controller.toggleEmphasisForSelection(EmphasisType.italic);
      expect(controller.isSelectionBold, isTrue);
      expect(controller.isSelectionItalic, isTrue);

      // Thread underline
      controller.toggleEmphasisForSelection(EmphasisType.underline);
      expect(controller.isSelectionUnderline, isTrue);

      // Thread highlight
      controller.setHighlightColorForSelection(0xFFF59E0B);
      expect(controller.selectionHighlightColorArgb, equals(0xFFF59E0B));

      // Thread text color
      controller.setTextColorForSelection(0xFF38BDF8);
      expect(controller.selectionTextColorArgb, equals(0xFF38BDF8));

      expect(
        controller.activeSelectionEmphasisTypes,
        containsAll([
          EmphasisType.bold,
          EmphasisType.italic,
          EmphasisType.underline,
          EmphasisType.markerHighlight,
          EmphasisType.textColor,
        ]),
      );

      // Toggle bold off
      controller.toggleEmphasisForSelection(EmphasisType.bold);
      expect(controller.isSelectionBold, isFalse);
      expect(controller.isSelectionItalic, isTrue);
      expect(controller.isSelectionUnderline, isTrue);

      // Clear selection formatting
      controller.clearSelectionFormatting();
      expect(controller.activeSelectionEmphasisTypes.isEmpty, isTrue);
      expect(controller.isSelectionBold, isFalse);
      expect(controller.isSelectionItalic, isFalse);
      expect(controller.isSelectionUnderline, isFalse);
    });

    testWidgets('SlideFormattingToolbar threads selection formatting on tap', (
      tester,
    ) async {
      final controller = SlideFormattingController();
      controller.setSelection(
        selection: const TextSelection(baseOffset: 0, extentOffset: 5),
        slideId: 's1',
        slideIndex: 0,
        rawSlideBody: 'Hello world',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SlideFormattingToolbar(controller: controller)),
        ),
      );

      // Tap 'B' for selection
      await tester.tap(find.text('B'));
      await tester.pump();
      expect(controller.isSelectionBold, isTrue);
      expect(controller.isSelectionItalic, isFalse);

      // Tap 'I' for selection -> threads italic with bold
      await tester.tap(find.text('I'));
      await tester.pump();
      expect(controller.isSelectionBold, isTrue);
      expect(controller.isSelectionItalic, isTrue);

      // Tap 'U' for selection -> threads underline
      await tester.tap(find.text('U'));
      await tester.pump();
      expect(controller.isSelectionUnderline, isTrue);
      expect(
        controller.activeSelectionEmphasisTypes,
        equals({
          EmphasisType.bold,
          EmphasisType.italic,
          EmphasisType.underline,
        }),
      );

      // Tap 'B' again -> un-bolds, keeps italic and underline
      await tester.tap(find.text('B'));
      await tester.pump();
      expect(controller.isSelectionBold, isFalse);
      expect(controller.isSelectionItalic, isTrue);
      expect(controller.isSelectionUnderline, isTrue);

      // Tap 'Clear Sel'
      await tester.tap(find.text('Clear Sel'));
      await tester.pump();
      expect(controller.activeSelectionEmphasisTypes.isEmpty, isTrue);
    });

    testWidgets(
      'SanctuaryPreviewCanvas renders without layout overflow on constrained 16:9 canvas',
      (tester) async {
        tester.view.physicalSize = const Size(800, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SlideFormattingController();
        const longVerseSlide = ProjectionSlide(
          id: 'psalm_long',
          category: SlideCategory.bible,
          header: 'Psalm 119:1-5',
          body:
              'Blessed are the undefiled in the way, who walk in the law of the LORD.\n'
              'Blessed are they that keep his testimonies, and that seek him with the whole heart.\n'
              'They also do no iniquity: they walk in his ways.\n'
              'Thou hast commanded us to keep thy precepts diligently.\n'
              'O that my ways were directed to keep thy statutes!',
          footer: 'King James Version',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 480,
                child: SanctuaryPreviewCanvas(
                  slide: longVerseSlide,
                  currentSlideIndex: 0,
                  totalSlideCount: 1,
                  controller: controller,
                ),
              ),
            ),
          ),
        );

        expect(find.text('LIVE VIEW'), findsOneWidget);
        expect(find.text('1 / 1'), findsOneWidget);
        expect(find.text('PSALM 119:1-5'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'First-time launch renders clean empty states across library, service plan, preview monitor, and workspace setup',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempDir = Directory.systemTemp.createTempSync(
        'widget_test_first_run_',
      );
      addTearDown(() {
        try {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final bibleSvc = BibleService();
      await tester.runAsync(() async {
        await bibleSvc.initialize(
          customDirectory: tempDir,
          connectRepository: false,
        );
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final repo = LibraryRepository(database: db, bibleService: bibleSvc);
      final playlist = ServicePlaylist();
      final hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'standby',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        ),
      );

      await tester.pumpWidget(
        ZestageStudioApp(
          hub: hub,
          repository: repo,
          bibleService: bibleSvc,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Verify 0 songs, 0 Bibles, and 0 playlist items
      expect(repo.database.songCount, equals(0));
      expect(bibleSvc.installedVersions, isEmpty);
      expect(playlist.items, isEmpty);

      // Library empty state & honest status footer
      expect(find.text('No songbooks installed'), findsOneWidget);
      expect(find.text('0 songs • 0 Bibles installed'), findsOneWidget);

      // Service plan empty state & honest header
      expect(find.text('Service plan is empty'), findsOneWidget);
      expect(find.text('0 items • 0 slides'), findsOneWidget);

      // Preview canvas & transport controls standby state
      expect(find.text('Standby'), findsWidgets);
      expect(find.text('NO SLIDE CUED'), findsWidgets);
      expect(find.text('Cue Deck'), findsOneWidget);
      expect(find.textContaining('End of current cue list'), findsWidgets);

      // Central workspace First-Time Studio Setup state
      expect(find.text('FIRST-TIME STUDIO SETUP'), findsOneWidget);
      expect(find.text('Set up your projection library'), findsOneWidget);
      expect(find.text('Import Songbook'), findsOneWidget);
      expect(find.text('Manage Bibles'), findsOneWidget);
      expect(find.text('New Custom Slide'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Library direct preview flow: tap library item previews without adding to service plan, tap slide card takes it live, and add button adds to service plan',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempDir = Directory.systemTemp.createTempSync(
        'widget_test_preview_flow_',
      );
      addTearDown(() {
        try {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final bibleSvc = BibleService();
      await tester.runAsync(() async {
        await bibleSvc.initialize(
          customDirectory: tempDir,
          connectRepository: false,
        );
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // Insert a test songbook so we can test library preview -> live -> service plan
      db.insertSongBook(
        id: 'sb_test',
        abbreviation: 'TST',
        title: 'Test Songbook',
        songs: const [
          SongItem(
            id: 'song_amazing_grace',
            number: 1,
            title: 'Amazing Grace',
            author: 'John Newton',
            copyright: "",
            verses: [
              SongVerseItem(
                id: 'ag_v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: '[G]Amazing grace! [C]How sweet the [G]sound\nThat saved a [D]wretch like [G]me!',
              ),
            ],
          ),
        ],
      );

      final repo = LibraryRepository(database: db, bibleService: bibleSvc);
      final playlist = ServicePlaylist();

      final hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'initial',
          category: SlideCategory.custom,
          header: 'Welcome',
          body: 'Welcome to church',
          footer: '',
        ),
      );

      await tester.pumpWidget(
        ZestageStudioApp(
          hub: hub,
          repository: repo,
          bibleService: bibleSvc,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final initialPlaylistCount = playlist.items.length;
      expect(initialPlaylistCount, equals(0));

      // Find and tap a song in the library (e.g. "Amazing Grace" in songs list)
      final songTile = find.text('Amazing Grace');
      expect(songTile, findsOneWidget);

      // Tap the song tile directly
      await tester.tap(songTile);
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Verify item did NOT get added to the service plan
      expect(playlist.items.length, equals(initialPlaylistCount));

      // The cue deck shows the preview and offers to add it to the plan.
      expect(find.text('Cue Deck · Amazing Grace'), findsOneWidget);
      final addToServiceBtn = find.text('Add to Plan');
      expect(addToServiceBtn, findsOneWidget);

      // 3. Output display (hub.liveSlide) has NOT changed yet (still initial or previous slide)
      expect(hub.liveSlide.id, isNot(contains('amazing_grace')));

      // 4. Now tap a verse slide card in the sequence list to take it live
      final firstVerseFinder = find.textContaining('How sweet the sound');
      expect(firstVerseFinder, findsWidgets);
      await tester.tap(find.text('01').first);
      await tester.pump(const Duration(milliseconds: 100));

      // Verify the slide is now taken LIVE on the output screen
      expect(
        ChordParser.stripChords(hub.liveSlide.body),
        contains('How sweet the sound'),
      );

      // 5. Click add-to-service button in the WorkspaceHeader
      await tester.tap(addToServiceBtn);
      await tester.pump(const Duration(milliseconds: 100));

      // Verify it was added to the Service Plan
      expect(playlist.items.length, equals(initialPlaylistCount + 1));
      expect(playlist.items.last.title, equals('Amazing Grace'));
      // And badge is no longer in standalone preview
      expect(find.text('Add to Plan'), findsNothing);

      // Clean unmount
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Shaders tab previews built-in and saved shaders in a two-column grid and applies the selected backdrop',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempDir = Directory.systemTemp.createTempSync(
        'widget_test_shaders_',
      );
      addTearDown(() {
        try {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        } catch (_) {}
      });

      final bibleSvc = BibleService();
      await tester.runAsync(() async {
        await bibleSvc.initialize(
          customDirectory: tempDir,
          connectRepository: false,
        );
      });

      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      final repo = LibraryRepository(database: db, bibleService: bibleSvc);
      final savedShader = CustomShaderSpec.sundaySunrise;
      repo.saveCustomShader(savedShader);
      final playlist = ServicePlaylist();
      final settings = SettingsController();
      addTearDown(settings.dispose);
      final hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'standby',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        ),
      );
      addTearDown(hub.dispose);

      await tester.pumpWidget(
        ZestageStudioApp(
          hub: hub,
          repository: repo,
          bibleService: bibleSvc,
          playlist: playlist,
          settingsController: settings,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Default shader preset is Northern Lights Aurora ('aurora')
      expect(hub.activeBackground.presetIdOrPath, equals('aurora'));

      await tester.tap(find.text('Shaders').first);
      await tester.pump(const Duration(milliseconds: 100));

      final cards = find.byType(ShaderPreviewCard);
      final grid = find.byType(SliverGrid);
      expect(tester.widget<SliverGrid>(grid).delegate.estimatedChildCount, 10);
      final firstCard = tester.getTopLeft(cards.at(0));
      final secondCard = tester.getTopLeft(cards.at(1));
      final thirdCard = tester.getTopLeft(cards.at(2));
      expect(secondCard.dy, firstCard.dy);
      expect(secondCard.dx, greaterThan(firstCard.dx));
      expect(thirdCard.dx, firstCard.dx);
      expect(thirdCard.dy, greaterThan(firstCard.dy));

      final previews = find.descendant(
        of: cards,
        matching: find.byType(ProceduralShaderBackground),
      );
      expect(previews, findsNWidgets(cards.evaluate().length));

      expect(find.text('Northern Lights Aurora'), findsOneWidget);
      expect(find.text('Warm Floating Bokeh'), findsOneWidget);
      expect(find.text('Heavenly God Rays'), findsOneWidget);
      expect(find.text('Deep Ocean Waves'), findsOneWidget);

      // Select 'Heavenly God Rays' shader
      await tester.ensureVisible(find.text('Heavenly God Rays'));
      await tester.pump();
      await tester.tap(find.text('Heavenly God Rays'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(hub.activeBackground.presetIdOrPath, equals('light_rays'));
      expect(hub.liveSlide.background.presetIdOrPath, equals('light_rays'));

      // Select 'Starlight Particles' shader
      final shaderScroll = find.ancestor(
        of: grid,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Starlight Particles'),
        80,
        scrollable: shaderScroll,
      );
      await tester.pump();
      await tester.tap(find.text('Starlight Particles'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(hub.activeBackground.presetIdOrPath, equals('particles'));
      expect(hub.liveSlide.background.presetIdOrPath, equals('particles'));

      final savedTitle = find.text(savedShader.name);
      final savedCard = find.ancestor(of: savedTitle, matching: cards);
      final savedPreviewFinder = find.descendant(
        of: savedCard,
        matching: find.byType(ProceduralShaderBackground),
      );
      final savedPreview = tester.widget<ProceduralShaderBackground>(
        savedPreviewFinder,
      );
      expect(savedPreview.preset, savedShader.basePreset);
      expect(savedPreview.primaryColor, savedShader.primaryColor);
      expect(savedPreview.speed, savedShader.speed);
      expect(savedPreview.isEcoMode, isTrue);
      expect(
        TickerMode.valuesOf(tester.element(savedPreviewFinder)).enabled,
        isTrue,
      );

      await tester.ensureVisible(savedTitle);
      await tester.pump();
      await tester.tap(savedTitle);
      await tester.pump(const Duration(milliseconds: 100));
      expect(hub.activeBackground.primaryColor, savedShader.primaryColor);
      expect(hub.activeBackground.speed, savedShader.speed);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
