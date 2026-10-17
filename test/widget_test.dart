import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/config/app_branding.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/database/smart_search_parser.dart';
import 'package:zestage/data/importers/vpc_importer.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/domain/models/verse_annotation.dart';
import 'package:zestage/main.dart';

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
    test('CanonicalBibleBooks resolves abbreviations and aliases correctly', () {
      expect(CanonicalBibleBooks.resolveBookNumber('jn'), equals(43)); // John
      expect(CanonicalBibleBooks.resolveBookNumber('john'), equals(43));
      expect(CanonicalBibleBooks.resolveBookNumber('1 cor'), equals(46)); // 1 Corinthians
      expect(CanonicalBibleBooks.resolveBookNumber('1cor'), equals(46));
      expect(CanonicalBibleBooks.resolveBookNumber('ps'), equals(19)); // Psalms
      expect(CanonicalBibleBooks.resolveBookNumber('psa'), equals(19));
      expect(CanonicalBibleBooks.resolveBookNumber('rev'), equals(66)); // Revelation
      expect(CanonicalBibleBooks.resolveBookNumber('gen'), equals(1)); // Genesis
      expect(CanonicalBibleBooks.getBookName(43), equals('John'));
    });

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

    test('BibleService initializes and loads physical files in isolation', () async {
      final tempDir = Directory.systemTemp.createTempSync('bible_svc_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final service = BibleService();
      await service.initialize(customDirectory: tempDir);

      expect(service.installedVersions.isNotEmpty, isTrue);
      expect(service.activeVersion?.abbreviation, equals('KJV'));

      // Check that a physical .json file was written to disk
      final files = tempDir.listSync().whereType<File>().toList();
      expect(files.any((f) => f.path.endsWith('.json')), isTrue);

      final ps23 = service.getVerse(19, 23, 1);
      expect(ps23, isNotNull);
      expect(ps23!.text, contains('The LORD is my shepherd'));
    });
  });

  group('Milestone 2: SQLite3 FTS5 Instant Search Database', () {
    late AppDatabase db;
    late BibleService bibleSvc;
    late LibraryRepository repo;

    setUp(() async {
      final tempDir = Directory.systemTemp.createTempSync('db_test_');
      bibleSvc = BibleService();
      await bibleSvc.initialize(customDirectory: tempDir);

      db = AppDatabase.inMemory();
      repo = LibraryRepository(database: db, bibleService: bibleSvc);
      expect(repo.database.songCount, greaterThan(0));
    });

    tearDown(() {
      db.close();
    });

    test('Seeds default songs and indexes with FTS5', () {
      expect(db.songCount, greaterThan(0));

      // FTS5 lyric search
      final results = db.searchSongs('wretch');
      expect(results.isNotEmpty, isTrue);
      expect(results.first.title, equals('Amazing Grace'));
    });

    test('Song number query (#1 or 2) jumps directly to song', () {
      final byHash = db.searchSongs('#1');
      expect(byHash.isNotEmpty, isTrue);
      expect(byHash.first.number, equals(1));

      final byDigits = db.searchSongs('2');
      expect(byDigits.isNotEmpty, isTrue);
      expect(byDigits.first.title, equals('Be Thou My Vision'));
    });

    test('Atomic transaction batch-inserts songbook and updates FTS5 index', () {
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
      expect(searchResult.first.title, equals('A Mighty Fortress Is Our God'));
    });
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
      const relaxed = '{Text: "Hymns", Abbreviation: "HYM", Items: [{Title: "Holy Holy", ID: 1}]}';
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

  testWidgets('ZestageStudioApp renders with physical Bible service, FTS5 DB, and service tab',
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
      await bibleSvc.initialize(customDirectory: tempDir);
    });

    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final repo = LibraryRepository(database: db, bibleService: bibleSvc);
    final playlist = ServicePlaylist();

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
    expect(find.text('B'), findsOneWidget);
    expect(find.text('I'), findsOneWidget);
    expect(find.text('S'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('PREVIEW'), findsOneWidget);

    // Verify verse rows have SelectableText for selection in container
    expect(find.byType(SelectableText), findsWidgets);

    // Unmount widget cleanly to dispose controllers and listeners
    await tester.pumpWidget(const SizedBox());
  });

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
    expect(playlist.items[0].slides[0].annotations.first.types.contains(EmphasisType.bold), isTrue);
  });
}
