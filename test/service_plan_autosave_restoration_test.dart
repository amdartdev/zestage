import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_plan.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/service_plan/playlist_item_card.dart';
import 'package:zestage/studio_ui/components/service_plan/run_of_show_panel.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

PlaylistItem _testItem(String id, String title) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.song,
    title: title,
    subtitle: 'Worship',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.song,
        header: title,
        body: 'Sing to the Lord a new song',
        footer: 'Public Domain',
      ),
    ],
  );
}

PlaylistItem _testBibleItem(String id, String title, String translation) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.bible,
    title: title,
    subtitle: '$translation • 1 verse',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.bible,
        header: title,
        body: 'The Lord is my shepherd; I shall not want.',
        footer: translation,
      ),
    ],
  );
}

Widget _buildStudioShellHarness({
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

  late AppDatabase db;
  late BibleService bibleService;
  late LibraryRepository repository;
  late BroadcastHub hub;
  late DisplayManager displayManager;
  late Directory tempBiblesDir;

  setUp(() async {
    db = AppDatabase.inMemory();
    tempBiblesDir = Directory.systemTemp.createTempSync(
      'zestage_autosave_test_',
    );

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

  group('Tier 1: Feature Coverage — AppSettings Model & Serialization', () {
    test('AppSettings defaults lastActiveServicePlanId to null', () {
      const settings = AppSettings();
      expect(settings.lastActiveServicePlanId, isNull);
      expect(settings.autoSaveService, isTrue);
    });

    test(
      'AppSettings serializes and deserializes lastActiveServicePlanId cleanly',
      () {
        const settings = AppSettings(
          lastActiveServicePlanId: 'plan_easter_2026',
          autoSaveService: true,
        );
        final json = settings.toJson();
        expect(json['lastActiveServicePlanId'], 'plan_easter_2026');
        expect(json['autoSaveService'], isTrue);

        final restored = AppSettings.fromJson(json);
        expect(restored.lastActiveServicePlanId, 'plan_easter_2026');
        expect(restored.autoSaveService, isTrue);
      },
    );

    test('AppSettings copyWith can set or clear lastActiveServicePlanId', () {
      const initial = AppSettings(lastActiveServicePlanId: 'initial_plan');
      final updated = initial.copyWith(lastActiveServicePlanId: 'updated_plan');
      expect(updated.lastActiveServicePlanId, 'updated_plan');

      final cleared = updated.copyWith(clearLastActiveServicePlanId: true);
      expect(cleared.lastActiveServicePlanId, isNull);
    });
  });

  group('Tier 1: Feature Coverage — Debounced Autosave (Enabled vs Disabled)', () {
    testWidgets(
      'autosave enabled persists changes to SQLite after 800ms debounce',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(autoSaveService: true),
        );

        final playlist = ServicePlaylist(name: 'Live Autosave Test');

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: playlist,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(repository.listServicePlans(), isEmpty);

        // Modify playlist
        playlist.addItem(_testItem('s1', 'Song One'));

        // Before 800ms debounce fires -> should NOT be persisted in SQLite yet
        await tester.pump(const Duration(milliseconds: 400));
        expect(repository.listServicePlans(), isEmpty);

        // After 800ms debounce fires (additional 500ms > 800ms total)
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 100));

        final saved = repository.listServicePlans();
        expect(saved.length, 1);
        expect(saved.first.title, 'Live Autosave Test');
        expect(saved.first.itemCount, 1);

        // Verify settings updated with active plan ID
        expect(settingsController.settings.lastActiveServicePlanId, isNotNull);
        expect(
          settingsController.settings.lastActiveServicePlanId,
          equals(saved.first.id),
        );
      },
    );

    testWidgets('autosave disabled does NOT persist changes to SQLite', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final settingsController = SettingsController(
        displayManager: displayManager,
        initialSettings: const AppSettings(autoSaveService: false),
      );

      final playlist = ServicePlaylist(name: 'Manual Save Only');

      await tester.pumpWidget(
        _buildStudioShellHarness(
          hub: hub,
          repository: repository,
          bibleService: bibleService,
          settingsController: settingsController,
          playlist: playlist,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Modify playlist
      playlist.addItem(_testItem('s1', 'Do Not Autosave'));

      // Wait beyond the 800ms debounce window
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 100));

      // SQLite repository should remain completely empty
      expect(repository.listServicePlans(), isEmpty);
      expect(settingsController.settings.lastActiveServicePlanId, isNull);
    });
  });

  group('Tier 1: Feature Coverage — Studio Startup Session Restoration', () {
    testWidgets(
      'studio boot restores active plan referenced by lastActiveServicePlanId',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // 1. Pre-populate database with a saved plan
        final savedPlan = ServicePlan(
          id: 'plan_saved_session',
          title: 'Restored Sunday Morning',
          items: [
            _testItem('item_a', 'Opening Hymn'),
            _testItem('item_b', 'Closing Song'),
          ],
          createdAt: DateTime(2026, 3, 1),
          updatedAt: DateTime(2026, 3, 1),
        );
        repository.saveServicePlan(savedPlan);

        // 2. Set lastActiveServicePlanId in settings
        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(
            autoSaveService: true,
            lastActiveServicePlanId: 'plan_saved_session',
          ),
        );

        // 3. Boot StudioShell without an explicit playlist (triggers boot restoration)
        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: null, // triggers boot restoration
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        // Verify the restored plan is loaded into the studio UI
        expect(find.text('Restored Sunday Morning'), findsOneWidget);
        expect(
          find.widgetWithText(PlaylistItemCard, 'Opening Hymn'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(PlaylistItemCard, 'Closing Song'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'studio boot falls back to most recent plan when lastActiveServicePlanId is null',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // Pre-populate with recent plan
        repository.saveServicePlan(
          ServicePlan(
            id: 'plan_recent',
            title: 'Most Recent Service',
            items: [_testItem('item_1', 'Recent Song')],
            createdAt: DateTime(2026, 3, 1),
            updatedAt: DateTime(2026, 3, 2),
          ),
        );

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(
            autoSaveService: true,
            lastActiveServicePlanId: null, // null ID
          ),
        );

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: null,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Most Recent Service'), findsOneWidget);
        expect(
          find.widgetWithText(PlaylistItemCard, 'Recent Song'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'studio boot starts with clean blank playlist when SQLite has 0 plans',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(autoSaveService: true),
        );

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: null,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Service plan is empty'), findsOneWidget);
      },
    );
  });

  group(
    'Tier 2: Boundary & Corner Cases (Debounce Coalescing & Error Handling)',
    () {
      testWidgets(
        'rapid consecutive edits coalesce into a single autosave write',
        (tester) async {
          tester.view.physicalSize = const Size(1400, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final settingsController = SettingsController(
            displayManager: displayManager,
            initialSettings: const AppSettings(autoSaveService: true),
          );

          final playlist = ServicePlaylist(name: 'Rapid Edits Service');

          await tester.pumpWidget(
            _buildStudioShellHarness(
              hub: hub,
              repository: repository,
              bibleService: bibleService,
              settingsController: settingsController,
              playlist: playlist,
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));

          // 4 rapid edits within 100ms each (before 800ms timer fires)
          playlist.addItem(_testItem('s1', 'Song 1'));
          await tester.pump(const Duration(milliseconds: 100));

          playlist.addItem(_testItem('s2', 'Song 2'));
          await tester.pump(const Duration(milliseconds: 100));

          playlist.addItem(_testItem('s3', 'Song 3'));
          await tester.pump(const Duration(milliseconds: 100));

          playlist.setName('Final Service Name');
          await tester.pump(const Duration(milliseconds: 100));

          // Wait for debounce window to elapse from the final edit
          await tester.pump(const Duration(milliseconds: 900));
          await tester.pump(const Duration(milliseconds: 100));

          final plans = repository.listServicePlans();
          expect(plans.length, 1);
          expect(plans.first.title, 'Final Service Name');
          expect(plans.first.itemCount, 3);
        },
      );

      testWidgets(
        'boot restoration handles non-existent lastActiveServicePlanId gracefully',
        (tester) async {
          tester.view.physicalSize = const Size(1400, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          // ID that does not exist in SQLite
          final settingsController = SettingsController(
            displayManager: displayManager,
            initialSettings: const AppSettings(
              autoSaveService: true,
              lastActiveServicePlanId: 'non_existent_id_9999',
            ),
          );

          await tester.pumpWidget(
            _buildStudioShellHarness(
              hub: hub,
              repository: repository,
              bibleService: bibleService,
              settingsController: settingsController,
              playlist: null,
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));

          // Should not crash and should show empty service state
          expect(find.text('Service plan is empty'), findsOneWidget);
        },
      );

      testWidgets(
        'toggling autoSaveService at runtime enables autosave on next edit',
        (tester) async {
          tester.view.physicalSize = const Size(1400, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          // Start disabled
          final settingsController = SettingsController(
            displayManager: displayManager,
            initialSettings: const AppSettings(autoSaveService: false),
          );

          final playlist = ServicePlaylist(name: 'Toggle Test');

          await tester.pumpWidget(
            _buildStudioShellHarness(
              hub: hub,
              repository: repository,
              bibleService: bibleService,
              settingsController: settingsController,
              playlist: playlist,
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));

          playlist.addItem(_testItem('s1', 'Before Toggle'));
          await tester.pump(const Duration(milliseconds: 1000));
          expect(repository.listServicePlans(), isEmpty);

          // Enable autosave at runtime
          settingsController.updateSettings(
            settingsController.settings.copyWith(autoSaveService: true),
          );
          await tester.pump(const Duration(milliseconds: 100));

          // Make another edit
          playlist.addItem(_testItem('s2', 'After Toggle'));
          await tester.pump(const Duration(milliseconds: 900));
          await tester.pump(const Duration(milliseconds: 100));

          expect(repository.listServicePlans().length, 1);
          expect(repository.listServicePlans().first.itemCount, 2);
        },
      );
    },
  );

  group('Tier 3: Cross-Feature Pairwise (Sections + Missing Assets on Restoration)', () {
    testWidgets(
      'autosave and restoration preserves section dividers in exact positions',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(autoSaveService: true),
        );

        final playlist = ServicePlaylist(name: 'Sectioned Autosave')
          ..addItem(PlaylistItem.sectionDivider(title: 'PRE-SERVICE'))
          ..addItem(_testItem('s1', 'Song 1'))
          ..addItem(PlaylistItem.sectionDivider(title: 'SERMON'))
          ..addItem(_testItem('s2', 'Song 2'));

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: playlist,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // Trigger autosave via item modification
        playlist.setName('Sectioned Autosave v2');
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump(const Duration(milliseconds: 100));

        final saved = repository.listServicePlans().single;
        final loaded = repository.loadServicePlan(saved.id)!;
        expect(loaded.items.length, 4);
        expect(loaded.items[0].isSectionDivider, isTrue);
        expect(loaded.items[0].title, 'PRE-SERVICE');
        expect(loaded.items[1].isSectionDivider, isFalse);
        expect(loaded.items[2].isSectionDivider, isTrue);
        expect(loaded.items[2].title, 'SERMON');
        expect(loaded.items[3].isSectionDivider, isFalse);
      },
    );

    testWidgets(
      'session restoration detects missing Bible translations and flags items',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // Seed ESV as uninstalled in SQLite catalog
        db.upsertBibleMetadataBatch([
          BibleMetadata(
            id: 'esv',
            abbreviation: 'ESV',
            name: 'English Standard Version',
            language: 'en',
            isInstalled: false,
            updatedAt: DateTime(2026, 1, 1),
          ),
        ]);

        final plan = ServicePlan(
          id: 'plan_with_missing_asset',
          title: 'Restored Scripture Service',
          items: [
            _testItem('song_1', 'Opening'),
            _testBibleItem('bible_esv', 'Romans 8:28', 'ESV'),
          ],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        repository.saveServicePlan(plan);

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(
            autoSaveService: true,
            lastActiveServicePlanId: 'plan_with_missing_asset',
          ),
        );

        // Boot studio without playlist (restores saved plan)
        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: null,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        // Verify restored plan and missing asset warning badge is shown
        expect(find.text('Restored Scripture Service'), findsOneWidget);
        expect(find.text('MISSING'), findsOneWidget);
      },
    );
  });

  group('Tier 4: Real-World Workload (Crash Recovery Simulation)', () {
    testWidgets(
      'Crash recovery: create service, simulate abrupt restart, restore all data',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final settingsController = SettingsController(
          displayManager: displayManager,
          initialSettings: const AppSettings(autoSaveService: true),
        );

        // Session 1: Operator creates service plan
        final livePlaylist = ServicePlaylist(name: 'Crash Recovery Sunday');

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: hub,
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            playlist: livePlaylist,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        livePlaylist.addItem(PlaylistItem.sectionDivider(title: 'PRE-SERVICE'));
        livePlaylist.addItem(_testItem('hymn_1', 'Come Thou Fount'));
        livePlaylist.addItem(_testItem('hymn_2', 'Be Thou My Vision'));
        livePlaylist.addItem(PlaylistItem.sectionDivider(title: 'BENEDICTION'));

        // Wait for autosave to commit to SQLite
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump(const Duration(milliseconds: 100));

        final savedPlanId = settingsController.settings.lastActiveServicePlanId;
        expect(savedPlanId, isNotNull);

        // Simulate unexpected application shutdown: unmount widget completely
        await tester.pumpWidget(const SizedBox());
        await tester.pump();

        // Session 2: Launch fresh studio session with restored settings
        final session2Settings = SettingsController(
          displayManager: displayManager,
          initialSettings: AppSettings(
            autoSaveService: true,
            lastActiveServicePlanId: savedPlanId,
          ),
        );

        await tester.pumpWidget(
          _buildStudioShellHarness(
            hub: BroadcastHub(
              initialSlide: const ProjectionSlide(
                id: 'standby',
                category: SlideCategory.custom,
                header: '',
                body: '',
                footer: '',
              ),
            ),
            repository: repository,
            bibleService: bibleService,
            settingsController: session2Settings,
            playlist: null, // Fresh boot -> triggers session restoration
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        // Verify complete restoration without data loss
        expect(find.text('Crash Recovery Sunday'), findsOneWidget);
        expect(
          find.widgetWithText(SectionDividerTile, 'PRE-SERVICE'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(PlaylistItemCard, 'Come Thou Fount'),
          findsOneWidget,
        );
        final planList = find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.widgetWithText(PlaylistItemCard, 'Be Thou My Vision'),
          60,
          scrollable: planList,
        );
        expect(
          find.widgetWithText(PlaylistItemCard, 'Be Thou My Vision'),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.widgetWithText(SectionDividerTile, 'BENEDICTION'),
          60,
          scrollable: planList,
        );
        expect(
          find.widgetWithText(SectionDividerTile, 'BENEDICTION'),
          findsOneWidget,
        );
      },
    );
  });
}
