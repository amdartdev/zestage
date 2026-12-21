import 'package:cue_editor/cue_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/broadcast/projector_output_window.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/domain/models/presentation_deck.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/rendering/layers/background_layer.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

import 'helpers/studio_test_harness.dart';

void main() {
  Widget buildShell({
    required StudioTestHarness harness,
    required LibraryRepository repository,
    required ServicePlaylist playlist,
  }) {
    return Sizer(
      builder: (context, orientation, screenType) => MaterialApp(
        theme: StudioTheme.lightTheme,
        darkTheme: StudioTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: StudioShell(
          hub: harness.hub,
          repository: repository,
          bibleService: harness.bibles,
          playlist: playlist,
        ),
      ),
    );
  }

  test('PlaylistItem preserves songDbId through JSON round-trip', () {
    const song = SongItem(
      id: '42',
      dbId: 42,
      songbookId: 'sb_1',
      title: 'Grace Alone',
      author: 'Test Author',
      copyright: 'Public Domain',
      verses: [
        SongVerseItem(
          id: 'v1',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics: 'Grace alone',
        ),
      ],
    );
    final item = PlaylistItem.fromSong(song);
    expect(item.songDbId, 42);

    final restored = PlaylistItem.fromJson(item.toJson());
    expect(restored.songDbId, 42);
    expect(restored.title, 'Grace Alone');
  });

  testWidgets(
    'Editing a Song in Cue Deck updates live output and syncs back to Library DB',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final dbId = repository.saveSong(
        songbookId: 'sb_test',
        song: const SongItem(
          id: 'song_1',
          songbookId: 'sb_test',
          title: 'Amazing Grace',
          author: 'John Newton',
          copyright: 'Public Domain',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: 'Amazing grace how swet the sound',
            ),
            SongVerseItem(
              id: 'v2',
              tag: 'V2',
              label: 'Verse 2',
              rawLyrics: 'Second stanza lyrics',
            ),
          ],
        ),
      );
      final savedSong = repository.getSongById(dbId)!;
      final playlist = ServicePlaylist()
        ..addItem(PlaylistItem.fromSong(savedSong));

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      // CueEditorToolbar and CueEditorView are mounted.
      expect(find.byType(CueEditorToolbar), findsOneWidget);
      expect(find.byType(CueEditorView), findsOneWidget);
      expect(find.text('Edit Song'), findsOneWidget);

      // Edit typo directly in Verse 1 TextField inside CueEditorView.
      final cueFields = find.descendant(
        of: find.byType(CueEditorView),
        matching: find.byType(TextField),
      );
      expect(cueFields, findsNWidgets(2));

      await tester.tap(cueFields.first);
      await tester.pump();
      await tester.enterText(
        cueFields.first,
        'Amazing grace how sweet the sound',
      );
      await tester.pump();

      // Live broadcast output updates immediately.
      expect(harness.hub.liveSlide.body, 'Amazing grace how sweet the sound');

      // Wait for debounced Library DB sync (~400ms).
      await tester.pump(const Duration(milliseconds: 500));
      final reloaded = repository.getSongById(dbId)!;
      expect(reloaded.verses.first.rawLyrics, 'Amazing grace how sweet the sound');

      // Single-click Verse 2 header sends Verse 2 On Air immediately.
      await tester.tap(
        find.descendant(
          of: find.byType(CueEditorView),
          matching: find.text('Verse 2'),
        ),
      );
      await tester.pump();
      expect(harness.hub.liveSlide.body, 'Second stanza lyrics');
    },
  );

  testWidgets(
    'Bible cue shows reusable StudioOperationAlertDialog before unlocking edits',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final verse = const BibleVerseItem(
        id: 'kjv_43_3_16',
        translationId: 'kjv',
        translationAbbrev: 'KJV',
        bookNumber: 43,
        bookName: 'John',
        chapter: 3,
        verse: 16,
        text: 'For God so loved the world.',
      );
      final playlist = ServicePlaylist()
        ..addItem(PlaylistItem.fromVerse(verse));

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      // Bible block starts locked with Unlock action.
      expect(find.text('Unlock'), findsOneWidget);
      expect(find.text('Add Stanza'), findsNothing);
      expect(find.text('Add Slide · Choose Layout'), findsNothing);

      // Click Unlock -> reusable StudioOperationAlertDialog appears.
      await tester.tap(find.text('Unlock'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Edit Scripture in Cue?'), findsOneWidget);
      expect(find.text('CUE ONLY'), findsOneWidget);

      // Cancel -> remains locked.
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Unlock'), findsOneWidget);
      expect(find.text('Add Stanza'), findsNothing);
      expect(find.text('Add Slide · Choose Layout'), findsNothing);

      // Click Unlock again and confirm -> unlocks for cue-only edit.
      await tester.tap(find.text('Unlock'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Edit Cue'));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Unlock'), findsNothing);
      expect(find.text('Cue Edited'), findsOneWidget);

      final cueField = find.descendant(
        of: find.byType(CueEditorView),
        matching: find.byType(TextField),
      );
      await tester.enterText(cueField, 'For God so loved the world!');
      await tester.pump();

      expect(harness.hub.liveSlide.body, 'For God so loved the world!');
    },
  );

  testWidgets(
    'Presentation Deck slide inline edit updates live output and Library deck',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final now = DateTime(2026, 12, 20);
      final deck = PresentationDeck(
        id: 'deck_1',
        title: 'Sunday Sermon',
        speaker: 'Pastor',
        slides: const [
          ProjectionSlide(
            id: 'deck_slide_1',
            category: SlideCategory.presentation,
            header: 'Point 1',
            body: 'Walk in faith',
            footer: 'Sunday Sermon',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      repository.savePresentation(deck);

      final playlist = ServicePlaylist()..addItem(deck.toPlaylistItem());

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      expect(find.text('Edit in Studio'), findsOneWidget);
      expect(find.byType(CueEditorView), findsNothing);

      // Click inline Edit button on the deck slide card.
      await tester.tap(find.text('Edit'));
      await tester.pump();

      final bodyField = find.widgetWithText(TextField, 'Walk in faith');
      await tester.enterText(bodyField, 'Walk in bold faith');
      await tester.tap(find.text('Save'));
      await tester.pump();

      expect(harness.hub.liveSlide.body, 'Walk in bold faith');
      final reloadedDeck = repository.loadPresentation('deck_1')!;
      expect(reloadedDeck.slides.first.body, 'Walk in bold faith');
    },
  );

  testWidgets(
    'Adding a new Song stanza in Cue Deck appends, focuses, and persists to Library DB',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final dbId = repository.saveSong(
        songbookId: 'sb_test',
        song: const SongItem(
          id: 'song_add_test',
          songbookId: 'sb_test',
          title: 'How Great Thou Art',
          author: 'Carl Boberg',
          copyright: 'Public Domain',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: 'O Lord my God',
            ),
            SongVerseItem(
              id: 'v2',
              tag: 'V2',
              label: 'Verse 2',
              rawLyrics: 'When through the woods',
            ),
          ],
        ),
      );
      final savedSong = repository.getSongById(dbId)!;
      final playlist = ServicePlaylist()
        ..addItem(PlaylistItem.fromSong(savedSong));

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      expect(find.text('Add Stanza'), findsOneWidget);
      await tester.tap(find.text('+ Verse'));
      await tester.pump();

      expect(find.text('Verse 3'), findsOneWidget);
      final cueFields = find.descendant(
        of: find.byType(CueEditorView),
        matching: find.byType(TextField),
      );
      expect(cueFields, findsNWidgets(3));

      await tester.enterText(cueFields.last, 'And when I think that God');
      await tester.pump(const Duration(milliseconds: 500));

      final reloaded = repository.getSongById(dbId)!;
      expect(reloaded.verses, hasLength(3));
      expect(reloaded.verses.last.label, 'Verse 3');
      expect(reloaded.verses.last.rawLyrics, 'And when I think that God');
    },
  );

  testWidgets(
    'Adding a Deck slide with Two-Column layout enters inline edit and syncs to Library & Service Plan',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final now = DateTime(2026, 12, 21);
      final deck = PresentationDeck(
        id: 'deck_add_layout',
        title: 'Faith & Works',
        speaker: 'Pastor',
        slides: const [
          ProjectionSlide(
            id: 'deck_s1',
            category: SlideCategory.presentation,
            template: SlideTemplate.titleSubtitle,
            header: 'Intro',
            body: 'Opening slide',
            footer: 'Faith & Works',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      repository.savePresentation(deck);

      final playlist = ServicePlaylist()..addItem(deck.toPlaylistItem());

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      expect(find.text('Add Slide · Choose Layout'), findsOneWidget);
      await tester.tap(find.text('Two-Column Comparison'));
      await tester.pump();

      // Newly created slide opens directly in layout-specific inline edit mode.
      final leftField = find.widgetWithText(TextField, '');
      expect(leftField, findsWidgets);
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Left Column',
        ),
        'Old Covenant',
      );
      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Right Column',
        ),
        'New Covenant',
      );
      await tester.tap(find.text('Save'));
      await tester.pump();

      final reloadedDeck = repository.loadPresentation('deck_add_layout')!;
      expect(reloadedDeck.slides, hasLength(2));
      expect(reloadedDeck.slides.last.template, SlideTemplate.twoColumn);
      expect(reloadedDeck.slides.last.body, 'Old Covenant');
      expect(reloadedDeck.slides.last.secondaryBody, 'New Covenant');

      // Live reference resolution: updating deck in Library is reflected when
      // selecting the Service Plan item again.
      repository.savePresentation(
        reloadedDeck.copyWith(
          slides: [
            reloadedDeck.slides.first.copyWith(body: 'Updated from Library'),
            reloadedDeck.slides.last,
          ],
          updatedAt: DateTime(2026, 12, 21, 1),
        ),
      );

      // Tap the deck item in RunOfShowPanel to re-select it from Service Plan.
      await tester.tap(find.text('Faith & Works').first);
      await tester.pump();

      expect(playlist.items.first.slides.first.body, 'Updated from Library');
      expect(harness.hub.liveSlide.body, 'Updated from Library');
    },
  );

  testWidgets(
    'Deck slides render with their own background and layout design on Program and Projector outputs',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      // Configure global library outputs with a song-style hidden-title layout
      // and a distinct global background.
      harness.hub.setBackground(BackgroundSpec.deepOcean);
      harness.hub.setBroadcastLayout(OutputLayoutConfig.lyricsCentered);

      final now = DateTime(2026, 12, 21);
      final deck = PresentationDeck(
        id: 'deck_output_design',
        title: 'Sunday Sermon',
        defaultBackground: BackgroundSpec.warmGoldGlow,
        slides: const [
          ProjectionSlide(
            id: 'deck_slide_design_1',
            category: SlideCategory.custom,
            template: SlideTemplate.twoColumn,
            header: 'Covenant Comparison',
            body: 'Law of Moses',
            secondaryBody: 'Grace of Christ',
            footer: 'Romans 8',
            background: BackgroundSpec.warmGoldGlow,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      repository.savePresentation(deck);

      final playlist = ServicePlaylist()..addItem(deck.toPlaylistItem());

      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      // Main Program output uses the deck's own background and standard layout
      // (so the header is visible even though broadcastLayout is lyricsCentered).
      expect(
        harness.hub.projectedSlide.background,
        equals(BackgroundSpec.warmGoldGlow),
      );
      expect(
        harness.hub.projectedBroadcastLayout,
        equals(OutputLayoutConfig.standard),
      );

      final programCanvas = tester.widget<VirtualSlideCanvas>(
        find.byType(VirtualSlideCanvas).first,
      );
      expect(programCanvas.slide?.background, equals(BackgroundSpec.warmGoldGlow));
      expect(programCanvas.layout, equals(OutputLayoutConfig.standard));
      expect(
        find.descendant(
          of: find.byType(VirtualSlideCanvas).first,
          matching: find.text('COVENANT COMPARISON'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(VirtualSlideCanvas).first,
          matching: find.text('Grace of Christ'),
        ),
        findsOneWidget,
      );

      // Verify ProjectorOutputView renders the same deck background & layout.
      final displayManager = DisplayManager();
      addTearDown(displayManager.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: ProjectorOutputView(
              hub: harness.hub,
              displayManager: displayManager,
            ),
          ),
        ),
      );
      await tester.pump();

      final bgLayer = tester.widget<BackgroundLayer>(
        find.byType(BackgroundLayer).first,
      );
      expect(bgLayer.background, equals(BackgroundSpec.warmGoldGlow));
      expect(find.text('COVENANT COMPARISON'), findsOneWidget);
      expect(find.text('Law of Moses'), findsOneWidget);
      expect(find.text('Grace of Christ'), findsOneWidget);
    },
  );

  testWidgets(
    'Deck bullet slides in Cue Deck show template badge and do not duplicate bullet text',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      final repository = LibraryRepository(
        database: harness.database,
        bibleService: harness.bibles,
      );

      final now = DateTime(2026, 12, 21);
      final deck = PresentationDeck(
        id: 'deck_bullets_dedup',
        title: 'Sunday Sermon Notes',
        slides: const [
          ProjectionSlide(
            id: 'b_slide_1',
            category: SlideCategory.custom,
            template: SlideTemplate.headingBullets,
            header: 'Key Foundations',
            body: 'Trust in God\nObey His Word',
            bullets: ['Trust in God', 'Obey His Word'],
            totalSteps: 2,
            visibleStep: 1,
            isProgressiveReveal: true,
            footer: '',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      repository.savePresentation(deck);

      final playlist = ServicePlaylist()..addItem(deck.toPlaylistItem());
      await tester.pumpWidget(
        buildShell(harness: harness, repository: repository, playlist: playlist),
      );
      await tester.pump();

      // Template badge is shown even when slide.category is SlideCategory.custom.
      expect(find.text('HEADING + BULLET LIST'), findsOneWidget);
      // Bullets appear once (as bullet items), not duplicated as raw body text.
      expect(find.text('• Trust in God'), findsOneWidget);
      expect(find.text('• Obey His Word'), findsOneWidget);
      expect(find.textContaining('Trust in God\nObey His Word'), findsNothing);
    },
  );
}
