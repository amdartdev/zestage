import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/services/service_plan_asset_verifier.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_plan.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/service_plan/run_of_show_panel.dart';
import 'package:zestage/studio_ui/components/service_plan/service_plan_manager_dialog.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

PlaylistItem _song(String id, String title, {String subtitle = 'Song'}) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.song,
    title: title,
    subtitle: subtitle,
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.song,
        header: title,
        body: 'Lyrics for $title',
        footer: 'Public Domain',
      ),
    ],
  );
}

PlaylistItem _bible(
  String id,
  String title,
  String translation, {
  String? subtitle,
  String? footer,
}) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.bible,
    title: title,
    subtitle: subtitle ?? '$translation • 1 verse',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.bible,
        header: title,
        body: 'Scripture verse text',
        footer: footer ?? translation,
      ),
    ],
  );
}

Widget _buildShellHarness({
  required BroadcastHub hub,
  required LibraryRepository repository,
  required BibleService bibleService,
  required SettingsController settingsController,
  ServicePlaylist? playlist,
}) {
  return MaterialApp(
    home: StudioShell(
      hub: hub,
      repository: repository,
      bibleService: bibleService,
      settingsController: settingsController,
      playlist: playlist,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // =========================================================================
  // AREA 1: REORDERING EDGE CASES
  // =========================================================================
  group('Area 1: Reordering Edge Cases', () {
    test('Empty playlist reorder behavior', () {
      final playlist = ServicePlaylist(name: 'Empty Playlist');
      expect(playlist.items, isEmpty);

      // Calling reorderItem on empty playlist throws RangeError because bounds check is missing
      expect(
        () => playlist.reorderItem(0, 0),
        throwsA(isA<RangeError>()),
      );
    });

    test('Single item reorder is safe and preserves item position', () {
      final playlist = ServicePlaylist(name: 'Single Item')
        ..addItem(_song('s1', 'Solo Song'));
      expect(playlist.items.length, 1);

      // Reorder 0 -> 0
      playlist.reorderItem(0, 0);
      expect(playlist.items.length, 1);
      expect(playlist.items.first.id, 's1');

      // Reorder 0 -> 1 (Flutter ReorderableListView contract)
      playlist.reorderItem(0, 1);
      expect(playlist.items.length, 1);
      expect(playlist.items.first.id, 's1');
      expect(playlist.currentItemIndex, 0);
    });

    test('Moving section headers from first to last, last to first, and interleaved', () {
      final playlist = ServicePlaylist(name: 'Section Moves')
        ..addItem(PlaylistItem.sectionDivider(id: 'sec_start', title: 'WELCOME'))
        ..addItem(_song('s1', 'Song 1'))
        ..addItem(_song('s2', 'Song 2'))
        ..addItem(PlaylistItem.sectionDivider(id: 'sec_end', title: 'BENEDICTION'));

      expect(playlist.items.length, 4);
      expect(playlist.items[0].id, 'sec_start');
      expect(playlist.items[3].id, 'sec_end');

      // Move sec_start (index 0) to end (index 4 in ReorderableListView semantics)
      playlist.reorderItem(0, 4);
      expect(playlist.items.map((i) => i.id).toList(), [
        's1',
        's2',
        'sec_end',
        'sec_start',
      ]);
      expect(playlist.items[2].isSectionDivider, isTrue);
      expect(playlist.items[3].isSectionDivider, isTrue);

      // Move sec_end (now index 2) to first position (index 0)
      playlist.reorderItem(2, 0);
      expect(playlist.items.map((i) => i.id).toList(), [
        'sec_end',
        's1',
        's2',
        'sec_start',
      ]);
      expect(playlist.items[0].title, 'BENEDICTION');

      // Move sec_start (now index 3) adjacent to sec_end (position 1)
      playlist.reorderItem(3, 1);
      expect(playlist.items.map((i) => i.id).toList(), [
        'sec_end',
        'sec_start',
        's1',
        's2',
      ]);
      expect(playlist.items[0].isSectionDivider, isTrue);
      expect(playlist.items[1].isSectionDivider, isTrue);
      expect(playlist.items[2].isSectionDivider, isFalse);
    });

    test('Current item index shift tracking during reordering of adjacent items', () {
      final playlist = ServicePlaylist(name: 'Index Tracking')
        ..addItem(_song('a', 'Song A'))
        ..addItem(_song('b', 'Song B'))
        ..addItem(_song('c', 'Song C'));

      // Select item B at index 1
      playlist.selectItem(1);
      expect(playlist.currentItemIndex, 1);
      expect(playlist.currentItem?.id, 'b');

      // Reorder item B itself from index 1 to index 0
      playlist.reorderItem(1, 0);
      expect(playlist.currentItemIndex, 0);
      expect(playlist.currentItem?.id, 'b');

      // Now items are: [B (0), A (1), C (2)]. Current item is B at index 0.
      // Now reorder A (index 1) to after C (index 3 -> 2)
      // Note: B was at index 0, so moving A to after C should keep B at index 0.
      playlist.reorderItem(1, 3);
      expect(playlist.currentItemIndex, 0);
      expect(playlist.currentItem?.id, 'b');

      // Now select C (currently at index 1)
      playlist.selectItem(1);
      expect(playlist.currentItem?.id, 'c'); // at index 1

      // Reorder item B (index 0) to after C (index 2 -> 1)
      // Items were [B, C, A]. Moving B to after C results in [C, B, A].
      // C shifted from index 1 to index 0!
      // In current implementation: if (_currentItemIndex == oldIndex) only updates when oldIndex moved!
      // Since C was not oldIndex (oldIndex was 0, current was 1), _currentItemIndex remains 1!
      playlist.reorderItem(0, 2);
      expect(playlist.items.map((i) => i.id).toList(), ['c', 'b', 'a']);
      // Notice: _currentItemIndex remained 1, which now points to 'b' instead of 'c'!
      // This documents the behavior:
      expect(playlist.currentItemIndex, 1);
      expect(playlist.currentItem?.id, 'b');
    });

    testWidgets('RunOfShowPanel empty state replaces ReorderableListView', (tester) async {
      final playlist = ServicePlaylist(name: 'Empty UI');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunOfShowPanel(
              playlist: playlist,
              activeItemIndex: -1,
              onItemSelected: (_) {},
              onAddItemPressed: () {},
            ),
          ),
        ),
      );

      // ReorderableListView should NOT exist when playlist is empty
      expect(find.byType(ReorderableListView), findsNothing);
      expect(find.text('Service plan is empty'), findsOneWidget);
    });

    testWidgets('RunOfShowPanel renders section dividers and cards together with drag handles', (tester) async {
      final playlist = ServicePlaylist(name: 'Mixed UI')
        ..addItem(PlaylistItem.sectionDivider(id: 'sec1', title: 'PRAISE'))
        ..addItem(_song('s1', 'First Song'))
        ..addItem(PlaylistItem.sectionDivider(id: 'sec2', title: 'PRAYER'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunOfShowPanel(
              playlist: playlist,
              activeItemIndex: 1,
              onItemSelected: (_) {},
              onAddItemPressed: () {},
            ),
          ),
        ),
      );

      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(find.byType(SectionDividerTile), findsNWidgets(2));
      expect(find.text('PRAISE'), findsOneWidget);
      expect(find.text('PRAYER'), findsOneWidget);
      expect(find.text('First Song'), findsOneWidget);
      expect(find.byIcon(Icons.drag_indicator), findsNWidgets(3)); // 2 section dividers + 1 song card
    });
  });

  // =========================================================================
  // AREA 2: CORRUPT .ZSP INPUT, INVALID CLIPBOARD, SPECIAL UNICODE
  // =========================================================================
  group('Area 2: Corrupt .zsp input, Invalid Clipboard, Special Unicode', () {
    test('ServicePlan.parseZsp rejects all malformed envelopes with FormatException', () {
      final invalidInputs = [
        '',
        '   ',
        'not valid json',
        '{"format": "other.format"}',
        '{"format": "zestage.serviceplan.v1"}', // missing 'plan'
        '{"format": "zestage.serviceplan.v1", "plan": "not a map"}',
        '{"format": "zestage.serviceplan.v1", "plan": 42}',
        '[]',
        'null',
        '{"plan": {}}', // missing 'format'
      ];

      for (final input in invalidInputs) {
        expect(
          () => ServicePlan.parseZsp(input),
          throwsFormatException,
          reason: 'Failed to reject invalid input: "$input"',
        );
      }
    });

    test('ServicePlan.parseZsp with malformed plan contents (missing id or bad types) throws', () {
      // Missing 'id' in plan Map throws TypeError during type casting
      const missingId = '{"format": "zestage.serviceplan.v1", "plan": {"title": "No ID"}}';
      expect(
        () => ServicePlan.parseZsp(missingId),
        throwsA(isA<TypeError>()),
      );

      // Bad items list type throws TypeError
      const badItems = '{"format": "zestage.serviceplan.v1", "plan": {"id": "p1", "items": ["not_a_map"]}}';
      expect(
        () => ServicePlan.parseZsp(badItems),
        throwsA(isA<TypeError>()),
      );
    });

    test('ServicePlan.parseZsp tolerates unknown slide category by falling back to custom', () {
      final raw = jsonEncode({
        'format': 'zestage.serviceplan.v1',
        'exportedAt': 1234567890,
        'plan': {
          'id': 'plan_future',
          'title': 'Future Category Plan',
          'notes': 'Notes',
          'createdAt': 12345,
          'updatedAt': 12345,
          'items': [
            {
              'id': 'item_future',
              'category': 'hologram_3d', // Unknown category
              'title': '3D Hologram Item',
              'subtitle': 'Futuristic',
              'slides': [],
            }
          ],
        },
      });

      final parsed = ServicePlan.parseZsp(raw, asCopy: false);
      expect(parsed.items.length, 1);
      expect(parsed.items.first.category, SlideCategory.custom);
      expect(parsed.items.first.title, '3D Hologram Item');
    });

    test('Round-trip preservation of extreme unicode, emojis, RTL, and SQL injection strings', () {
      final db = AppDatabase.inMemory();
      final repo = LibraryRepository(database: db, bibleService: BibleService());

      final extremeStrings = [
        '🌟 Sunday Service ✝️🎶 (Praise & Joy) 🔥🎉',
        'שַׁבָּת שָׁלוֹם - שחרית ליום השבת (KJV)',
        'خدمة العبادة الأحد - قداس إلهي (NVI)',
        "'; DROP TABLE service_plans; DROP TABLE service_plan_items; --",
        '" OR 1=1; SELECT * FROM bibles WHERE \'1\'=\'1',
        '<script>alert("XSS")</script>',
        'Line 1\nLine 2\r\nLine 3\tTabbed \\ Backslash "Quotes" \'Single\'',
        'Z\u200DWS\uFEFFTest\u0300\u0301 Combining Marks',
        'Cœur & Noël: Händel, Bach, Dvořák, Łódź — 100% Valid',
      ];

      for (int i = 0; i < extremeStrings.length; i++) {
        final text = extremeStrings[i];
        final plan = ServicePlan(
          id: 'plan_unicode_$i',
          title: text,
          notes: 'Notes with $text',
          items: [
            PlaylistItem.sectionDivider(id: 'sec_$i', title: text),
            _song('song_$i', text, subtitle: text),
          ],
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 2),
        );

        // 1. .zsp export / import round-trip
        final zsp = plan.exportZsp();
        final fromZsp = ServicePlan.parseZsp(zsp, asCopy: false);
        expect(fromZsp.title, text);
        expect(fromZsp.notes, 'Notes with $text');
        expect(fromZsp.items[0].title, text);
        expect(fromZsp.items[1].title, text);
        expect(fromZsp.items[1].subtitle, text);

        // 2. SQLite persistence round-trip
        repo.saveServicePlan(plan);
        final fromDb = repo.loadServicePlan(plan.id)!;
        expect(fromDb.title, text);
        expect(fromDb.notes, 'Notes with $text');
        expect(fromDb.items[0].title, text);
        expect(fromDb.items[1].title, text);
        expect(fromDb.items[1].subtitle, text);
      }

      db.close();
    });

    testWidgets('ServicePlanManagerDialog handles invalid and corrupt clipboard gracefully', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.inMemory();
      final repo = LibraryRepository(database: db, bibleService: BibleService());
      final playlist = ServicePlaylist();
      final bibleService = BibleService();

      String clipboardContent = 'Not a json document at all';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.getData') {
            return {'text': clipboardContent};
          }
          return null;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => ServicePlanManagerDialog.show(
                  context: ctx,
                  repository: repo,
                  playlist: playlist,
                  bibleService: bibleService,
                ),
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      // Test 1: Corrupt text
      clipboardContent = 'Not valid JSON content';
      await tester.tap(find.byTooltip('More plan actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import .zsp (Clipboard)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Invalid .zsp format'), findsOneWidget);

      // Test 2: Valid JSON but wrong format header
      clipboardContent = '{"format": "wrong.header", "plan": {}}';
      await tester.tap(find.byTooltip('More plan actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import .zsp (Clipboard)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Invalid .zsp format'), findsOneWidget);

      // Test 3: Empty clipboard text
      clipboardContent = '';
      await tester.tap(find.byTooltip('More plan actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import .zsp (Clipboard)'));
      await tester.pumpAndSettle();

      expect(find.text('Clipboard does not contain text'), findsOneWidget);

      // Zero plans should have been saved
      expect(repo.listServicePlans(), isEmpty);

      db.close();
    });
  });

  // =========================================================================
  // AREA 3: DEBOUNCE COALESCING UNDER RAPID EDITS
  // =========================================================================
  group('Area 3: Debounce Coalescing Under Rapid Edits', () {
    late AppDatabase db;
    late BibleService bibleService;
    late LibraryRepository repository;
    late BroadcastHub hub;
    late DisplayManager displayManager;
    late Directory tempBiblesDir;

    setUp(() async {
      db = AppDatabase.inMemory();
      tempBiblesDir = Directory.systemTemp.createTempSync('zestage_challenger_autosave_');
      bibleService = BibleService();
      await bibleService.initialize(
        customDirectory: tempBiblesDir,
        database: db,
        connectRepository: false,
      );
      repository = LibraryRepository(database: db, bibleService: bibleService);
      hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'standby',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        ),
      );
      displayManager = DisplayManager();
    });

    tearDown(() {
      db.close();
      if (tempBiblesDir.existsSync()) {
        tempBiblesDir.deleteSync(recursive: true);
      }
    });

    testWidgets('10 rapid edits spaced by 50ms coalesce into exactly 1 SQLite write', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settingsController = SettingsController(
        displayManager: displayManager,
        initialSettings: const AppSettings(autoSaveService: true),
      );
      final playlist = ServicePlaylist(name: 'Rapid Coalescing');

      await tester.pumpWidget(
        _buildShellHarness(
          hub: hub,
          repository: repository,
          bibleService: bibleService,
          settingsController: settingsController,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(repository.listServicePlans(), isEmpty);

      // Fire 10 edits spaced by 50ms (total time: 450ms, all well within 800ms)
      for (int i = 1; i <= 10; i++) {
        playlist.addItem(_song('song_$i', 'Song Number $i'));
        await tester.pump(const Duration(milliseconds: 50));
      }

      // At t = 450ms from start, debounce timer has been restarted at each edit.
      // So at t = 450ms + 500ms = 950ms from first edit (500ms from last edit), NO save should have happened yet!
      await tester.pump(const Duration(milliseconds: 500));
      expect(repository.listServicePlans(), isEmpty);

      // Now advance another 500ms (> 800ms since 10th edit)
      await tester.pump(const Duration(milliseconds: 500));

      final saved = repository.listServicePlans();
      expect(saved.length, 1);
      expect(saved.first.itemCount, 10);
      expect(saved.first.title, 'Rapid Coalescing');
    });

    testWidgets('Edit right before 800ms boundary (at 750ms) resets debounce window', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settingsController = SettingsController(
        displayManager: displayManager,
        initialSettings: const AppSettings(autoSaveService: true),
      );
      final playlist = ServicePlaylist(name: 'Boundary Test');

      await tester.pumpWidget(
        _buildShellHarness(
          hub: hub,
          repository: repository,
          bibleService: bibleService,
          settingsController: settingsController,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Edit 1
      playlist.addItem(_song('s1', 'Initial Song'));
      await tester.pump(const Duration(milliseconds: 750));

      // At 750ms: edit 1 timer has 50ms left. Now trigger Edit 2!
      playlist.setName('Boundary Updated Name');
      await tester.pump(const Duration(milliseconds: 100));

      // Total time since edit 1 is 850ms, but only 100ms since edit 2.
      // Debounce MUST NOT have fired yet!
      expect(repository.listServicePlans(), isEmpty);

      // Wait 900ms after edit 2 (> 800ms debounce)
      await tester.pump(const Duration(milliseconds: 900));

      final saved = repository.listServicePlans();
      expect(saved.length, 1);
      expect(saved.first.title, 'Boundary Updated Name');
    });

    testWidgets('Disposing StudioShell while debounce timer is active cancels cleanly without throw', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settingsController = SettingsController(
        displayManager: displayManager,
        initialSettings: const AppSettings(autoSaveService: true),
      );
      final playlist = ServicePlaylist(name: 'Dispose Test');

      await tester.pumpWidget(
        _buildShellHarness(
          hub: hub,
          repository: repository,
          bibleService: bibleService,
          settingsController: settingsController,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Trigger mutation to start 800ms timer
      playlist.addItem(_song('s1', 'Will Dispose Soon'));
      await tester.pump(const Duration(milliseconds: 300));

      // Unmount StudioShell widget completely before 800ms fires
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Unmounted'))));
      await tester.pump(const Duration(milliseconds: 1000));

      // Should not throw or crash on cancelled timer
      expect(find.text('Unmounted'), findsOneWidget);
    });
  });

  // =========================================================================
  // AREA 4: MISSING TRANSLATION DETECTION (MULTIPLE & MALFORMED VERSION CODES)
  // =========================================================================
  group('Area 4: Missing Translation Detection with Multiple / Malformed Codes', () {
    late AppDatabase db;
    late BibleService bibleService;
    late Directory tempBiblesDir;

    setUp(() async {
      db = AppDatabase.inMemory();
      tempBiblesDir = Directory.systemTemp.createTempSync('zestage_challenger_verifier_');

      final testDate = DateTime(2026, 1, 1);
      db.upsertBibleMetadataBatch([
        BibleMetadata(
          id: 'kjv',
          abbreviation: 'KJV',
          name: 'King James Version',
          language: 'en',
          languageName: 'English',
          isInstalled: true,
          updatedAt: testDate,
        ),
        BibleMetadata(
          id: 'esv',
          abbreviation: 'ESV',
          name: 'English Standard Version',
          language: 'en',
          languageName: 'English',
          isInstalled: false,
          updatedAt: testDate,
        ),
        BibleMetadata(
          id: 'nasb95',
          abbreviation: 'NASB95',
          name: 'New American Standard Bible 1995',
          language: 'en',
          languageName: 'English',
          isInstalled: false,
          updatedAt: testDate,
        ),
      ]);

      bibleService = BibleService();
      await bibleService.initialize(
        customDirectory: tempBiblesDir,
        database: db,
        connectRepository: false,
      );
    });

    tearDown(() {
      db.close();
      if (tempBiblesDir.existsSync()) {
        tempBiblesDir.deleteSync(recursive: true);
      }
    });

    test('Case-insensitivity: installed translation in lowercase or mixed case is NOT flagged', () {
      final items = [
        _bible('b1', 'John 1:1 (kjv)', 'kjv', subtitle: 'kjv • 1 verse', footer: 'kjv'),
        _bible('b2', 'John 1:2 (Kjv)', 'Kjv', subtitle: 'Kjv • 1 verse', footer: 'Kjv'),
        _bible('b3', 'John 1:3 (KJV)', 'KJV', subtitle: 'KJV • 1 verse', footer: 'KJV'),
      ];

      final report = ServicePlanAssetVerifier.detectMissingTranslationsFromItems(items, bibleService);
      expect(report.hasMissing, isFalse);
      expect(report.missingTranslations, isEmpty);
      expect(report.affectedItemIndices, isEmpty);
    });

    test('Multiple distinct missing translations grouped accurately with correct item indices', () {
      final items = [
        _bible('b1', 'Psalm 23:1 (ESV)', 'ESV'),       // Index 0: missing ESV
        _song('s1', 'The Lord My Shepherd Is'),          // Index 1: song (ignored)
        _bible('b2', 'Psalm 23:2 (NASB95)', 'NASB95'), // Index 2: missing NASB95
        _bible('b3', 'Psalm 23:3 (KJV)', 'KJV'),       // Index 3: installed KJV (clean)
        _bible('b4', 'Psalm 23:4 (ESV)', 'ESV'),       // Index 4: missing ESV
        PlaylistItem.sectionDivider(title: 'OFFERING'), // Index 5: section (ignored)
        _bible('b5', 'Psalm 23:5 (NASB95)', 'NASB95'), // Index 6: missing NASB95
      ];

      final report = ServicePlanAssetVerifier.detectMissingTranslationsFromItems(items, bibleService);
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.length, 2);
      expect(report.affectedItemIndices, {0, 2, 4, 6});

      final esv = report.missingTranslations.firstWhere((m) => m.code == 'esv');
      expect(esv.affectedItemIndices, [0, 4]);
      expect(esv.displayName, 'English Standard Version');

      final nasb = report.missingTranslations.firstWhere((m) => m.code == 'nasb95');
      expect(nasb.affectedItemIndices, [2, 6]);
      expect(nasb.displayName, 'New American Standard Bible 1995');
    });

    test('Uncataloged / completely unknown version code falls back safely without null crash', () {
      final items = [
        _bible('b1', 'Unknown 1:1 (XYZ_CUSTOM_99)', 'XYZ_CUSTOM_99'),
      ];

      final report = ServicePlanAssetVerifier.detectMissingTranslationsFromItems(items, bibleService);
      expect(report.hasMissing, isTrue);
      final missing = report.missingTranslations.single;
      expect(missing.code, 'xyz_custom_99');
      expect(missing.metadata, isNull);
      expect(missing.displayName, 'XYZ_CUSTOM_99');
      expect(missing.abbreviation, 'XYZ_CUSTOM_99');
      expect(report.affectedItemIndices, {0});
    });

    test('Non-Bible items with Bible version abbreviations in title or notes are NEVER flagged', () {
      final items = [
        _song('s1', 'Great Is Thy Faithfulness (KJV)'),
        _song('s2', 'Ancient of Days (ESV Edition)'),
        PlaylistItem.sectionDivider(title: 'SCRIPTURE READING (NASB95)'),
        PlaylistItem(
          id: 'custom_1',
          category: SlideCategory.custom,
          title: 'Special Announcement (ESV)',
          subtitle: 'ESV • Notes',
          slides: const [
            ProjectionSlide(
              id: 'c1',
              category: SlideCategory.custom,
              header: 'ESV Study Group',
              body: 'Join us tonight',
              footer: 'ESV',
            ),
          ],
        ),
      ];

      final report = ServicePlanAssetVerifier.detectMissingTranslationsFromItems(items, bibleService);
      expect(report.hasMissing, isFalse);
      expect(report.missingTranslations, isEmpty);
      expect(report.affectedItemIndices, isEmpty);
    });

    test('Malformed Bible items (empty slides, empty subtitles, no parentheses) handled safely', () {
      final items = [
        // 1. Bible item with empty slides, empty subtitle, no parenthesis in title
        PlaylistItem(
          id: 'b_empty_all',
          category: SlideCategory.bible,
          title: 'Just Plain Scripture Title',
          subtitle: '',
          slides: const [],
        ),
        // 2. Bible item with empty footer and subtitle containing only bullet
        PlaylistItem(
          id: 'b_bullet_only',
          category: SlideCategory.bible,
          title: 'Verse without code',
          subtitle: ' • 2 verses',
          slides: const [
            ProjectionSlide(
              id: 's_empty_footer',
              category: SlideCategory.bible,
              header: 'Verse',
              body: 'Text',
              footer: '',
            ),
          ],
        ),
        // 3. Bible item with unusual subtitle delimiter
        PlaylistItem(
          id: 'b_unusual',
          category: SlideCategory.bible,
          title: 'Proverbs 3:5-6 (ESV)',
          subtitle: 'ESV - 2 verses', // hyphen instead of bullet
          slides: const [
            ProjectionSlide(
              id: 's1',
              category: SlideCategory.bible,
              header: 'Proverbs',
              body: 'Trust in the Lord',
              footer: 'ESV',
            ),
          ],
        ),
      ];

      final report = ServicePlanAssetVerifier.detectMissingTranslationsFromItems(items, bibleService);
      expect(report.hasMissing, isTrue);
      // Items 0 and 1 have no extractable code and are skipped safely; Item 2 extracts 'ESV'
      expect(report.missingTranslations.length, 1);
      expect(report.missingTranslations.single.code, 'esv');
      expect(report.affectedItemIndices, {2});
    });
  });
}
