import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_plan.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/studio_ui/components/service_plan/missing_translations_dialog.dart';
import 'package:zestage/studio_ui/components/service_plan/service_plan_manager_dialog.dart';

PlaylistItem _testSong(String id, String title) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.song,
    title: title,
    subtitle: 'Hymn',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.song,
        header: title,
        body: 'Praise to the Lord, the Almighty',
        footer: 'Public Domain',
      ),
    ],
  );
}

PlaylistItem _testBible(String id, String title, String translation) {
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

Widget _buildHarness({
  required LibraryRepository repository,
  required ServicePlaylist playlist,
  required BibleService bibleService,
  String? activePlanId,
  ValueChanged<ServicePlan>? onPlanLoaded,
  ValueChanged<Set<int>>? onWarningIndicesChanged,
}) {
  return MaterialApp(
    home: Scaffold(
      body: ServicePlanManagerDialog(
        repository: repository,
        playlist: playlist,
        bibleService: bibleService,
        activePlanId: activePlanId,
        onPlanLoaded: onPlanLoaded,
        onWarningIndicesChanged: onWarningIndicesChanged,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BibleService bibleService;
  late LibraryRepository repository;
  late ServicePlaylist playlist;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(database: db, connectRepository: false);
    repository = LibraryRepository(database: db, bibleService: bibleService);
    playlist = ServicePlaylist(name: 'Active Live Service');
  });

  tearDown(() {
    db.close();
  });

  group('Tier 1: Feature Coverage — Browsing, Searching & Empty States', () {
    testWidgets(
      'displays empty placeholder when SQLite has no saved service plans',
      (tester) async {
        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SERVICE PLAN MANAGER'), findsOneWidget);
        expect(find.text('No saved service plans found'), findsOneWidget);
        expect(find.text('New Plan'), findsOneWidget);
      },
    );

    testWidgets(
      'lists all saved service plans with title, item count and date',
      (tester) async {
        repository.saveServicePlan(
          ServicePlan(
            id: 'p_easter',
            title: 'Easter Sunday Worship',
            items: [_testSong('s1', 'Christ Arose'), _testSong('s2', 'Alive')],
            createdAt: DateTime(2026, 4, 5, 9),
            updatedAt: DateTime(2026, 4, 5, 9),
          ),
        );
        repository.saveServicePlan(
          ServicePlan(
            id: 'p_good_friday',
            title: 'Good Friday Tenebrae',
            items: [_testSong('s3', 'Were You There')],
            createdAt: DateTime(2026, 4, 3, 19),
            updatedAt: DateTime(2026, 4, 3, 19),
          ),
        );

        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Easter Sunday Worship'), findsOneWidget);
        expect(find.text('Good Friday Tenebrae'), findsOneWidget);
        expect(find.textContaining('2 items'), findsOneWidget);
        expect(find.textContaining('1 items'), findsOneWidget);
      },
    );

    testWidgets('filters saved plans in real time when typing search query', (
      tester,
    ) async {
      repository.saveServicePlan(
        ServicePlan(
          id: 'p1',
          title: 'Sunday Morning Traditional',
          items: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      repository.saveServicePlan(
        ServicePlan(
          id: 'p2',
          title: 'Wednesday Youth Service',
          items: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sunday Morning Traditional'), findsOneWidget);
      expect(find.text('Wednesday Youth Service'), findsOneWidget);

      // Search for 'youth'
      await tester.enterText(find.byType(TextField).first, 'youth');
      await tester.pumpAndSettle();

      expect(find.text('Sunday Morning Traditional'), findsNothing);
      expect(find.text('Wednesday Youth Service'), findsOneWidget);

      // Clear search
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();

      expect(find.text('Sunday Morning Traditional'), findsOneWidget);
      expect(find.text('Wednesday Youth Service'), findsOneWidget);
    });

    testWidgets('shows ACTIVE badge on plan matching activePlanId', (
      tester,
    ) async {
      repository.saveServicePlan(
        ServicePlan(
          id: 'active_plan',
          title: 'Current Service',
          items: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
          activePlanId: 'active_plan',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACTIVE'), findsOneWidget);
    });
  });

  group(
    'Tier 1: Feature Coverage — Plan Operations (Load, Duplicate, Delete, New)',
    () {
      testWidgets(
        'tapping Load applies plan to playlist and fires onPlanLoaded',
        (tester) async {
          repository.saveServicePlan(
            ServicePlan(
              id: 'p_to_load',
              title: 'Evening Service',
              items: [_testSong('song_a', 'Abide With Me')],
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );

          ServicePlan? loadedPlan;

          await tester.pumpWidget(
            _buildHarness(
              repository: repository,
              playlist: playlist,
              bibleService: bibleService,
              onPlanLoaded: (plan) => loadedPlan = plan,
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Load'));
          await tester.pumpAndSettle();

          expect(playlist.name, 'Evening Service');
          expect(playlist.items.length, 1);
          expect(playlist.items.first.title, 'Abide With Me');
          expect(loadedPlan, isNotNull);
          expect(loadedPlan!.id, 'p_to_load');
        },
      );

      testWidgets('tapping Duplicate Template creates a copy with fresh ID', (
        tester,
      ) async {
        repository.saveServicePlan(
          ServicePlan(
            id: 'p_original',
            title: 'Easter Template',
            items: [_testSong('s1', 'Song 1')],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Duplicate Template'));
        await tester.pumpAndSettle();

        expect(find.text('Easter Template'), findsOneWidget);
        expect(find.text('Easter Template (Copy)'), findsOneWidget);
        expect(repository.listServicePlans().length, 2);
      });

      testWidgets(
        'tapping Delete Plan shows confirmation dialog and removes plan upon confirm',
        (tester) async {
          repository.saveServicePlan(
            ServicePlan(
              id: 'p_to_delete',
              title: 'Obsolete Plan',
              items: const [],
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );

          await tester.pumpWidget(
            _buildHarness(
              repository: repository,
              playlist: playlist,
              bibleService: bibleService,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Obsolete Plan'), findsOneWidget);

          // Tap delete icon
          await tester.tap(find.byTooltip('Delete Plan'));
          await tester.pumpAndSettle();

          expect(find.text('Delete Service Plan?'), findsOneWidget);
          expect(
            find.textContaining('permanently delete "Obsolete Plan"'),
            findsOneWidget,
          );

          // Confirm delete
          await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
          await tester.pumpAndSettle();

          expect(find.text('Obsolete Plan'), findsNothing);
          expect(repository.loadServicePlan('p_to_delete'), isNull);
        },
      );

      testWidgets(
        'tapping New Plan creates and saves a new empty service plan',
        (tester) async {
          await tester.pumpWidget(
            _buildHarness(
              repository: repository,
              playlist: playlist,
              bibleService: bibleService,
            ),
          );
          await tester.pumpAndSettle();

          expect(repository.listServicePlans(), isEmpty);

          await tester.tap(find.text('New Plan'));
          await tester.pumpAndSettle();

          expect(repository.listServicePlans().length, 1);
          expect(find.text('Sunday Worship Service'), findsOneWidget);
        },
      );
    },
  );

  group('Tier 1: Feature Coverage — Clipboard & .zsp Interchange', () {
    testWidgets('copies .zsp JSON envelope to clipboard on export', (
      tester,
    ) async {
      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            clipboardText = (methodCall.arguments as Map)['text'] as String?;
            return null;
          }
          return null;
        },
      );

      repository.saveServicePlan(
        ServicePlan(
          id: 'p_export',
          title: 'Export Target',
          items: [_testSong('s_exp', 'Song To Export')],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      // Open Export .zsp menu
      await tester.tap(find.byTooltip('Export .zsp'));
      await tester.pumpAndSettle();

      expect(find.text('Copy .zsp to Clipboard'), findsOneWidget);
      await tester.tap(find.text('Copy .zsp to Clipboard'));
      await tester.pumpAndSettle();

      expect(clipboardText, isNotNull);
      expect(clipboardText, contains(ServicePlan.zspFormat));
      expect(clipboardText, contains('Export Target'));
      expect(clipboardText, contains('Song To Export'));
    });

    testWidgets('imports plan from clipboard text via Toolbar menu', (
      tester,
    ) async {
      final exportPlan = ServicePlan(
        id: 'plan_external',
        title: 'Imported From Clipboard',
        items: [_testSong('s_imp', 'Imported Song')],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final rawZsp = exportPlan.exportZsp();

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.getData') {
            return {'text': rawZsp};
          }
          return null;
        },
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      expect(repository.listServicePlans(), isEmpty);

      // Open toolbar popup menu
      await tester.tap(find.byTooltip('More plan actions'));
      await tester.pumpAndSettle();

      expect(find.text('Import .zsp (Clipboard)'), findsOneWidget);
      await tester.tap(find.text('Import .zsp (Clipboard)'));
      await tester.pumpAndSettle();

      expect(repository.listServicePlans().length, 1);
      expect(find.text('Imported From Clipboard'), findsOneWidget);
    });
  });

  group('Tier 2: Boundary & Corner Cases', () {
    testWidgets('displays appropriate message when search yields 0 matches', (
      tester,
    ) async {
      repository.saveServicePlan(
        ServicePlan(
          id: 'p1',
          title: 'Christmas Service',
          items: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'NonExistentXYZ');
      await tester.pumpAndSettle();

      expect(find.text('No plans match "NonExistentXYZ"'), findsOneWidget);
    });

    testWidgets(
      'search query with regex characters does not throw exceptions',
      (tester) async {
        repository.saveServicePlan(
          ServicePlan(
            id: 'p1',
            title: 'Service [Special] (2026)',
            items: const [],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, '[Special]');
        await tester.pumpAndSettle();

        expect(find.text('Service [Special] (2026)'), findsOneWidget);
      },
    );

    testWidgets('canceling delete confirmation leaves plan intact', (
      tester,
    ) async {
      repository.saveServicePlan(
        ServicePlan(
          id: 'p_keep',
          title: 'Keep Me',
          items: const [],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete Plan'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Keep Me'), findsOneWidget);
      expect(repository.loadServicePlan('p_keep'), isNotNull);
    });

    testWidgets('importing invalid clipboard content displays error snackbar', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.getData') {
            return {'text': 'not a valid zsp json payload'};
          }
          return null;
        },
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More plan actions'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import .zsp (Clipboard)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Invalid .zsp format'), findsOneWidget);
      expect(repository.listServicePlans(), isEmpty);
    });
  });

  group('Tier 3: Cross-Feature Pairwise (Asset Verification & Dialog Interactions)', () {
    testWidgets(
      'loading plan with missing translation prompts MissingTranslationsDialog',
      (tester) async {
        final testDate = DateTime(2026, 1, 1);
        // Seed KJV as installed, ESV as uninstalled
        db.upsertBibleMetadataBatch([
          BibleMetadata(
            id: 'kjv',
            abbreviation: 'KJV',
            name: 'King James Version',
            language: 'en',
            isInstalled: true,
            updatedAt: testDate,
          ),
          BibleMetadata(
            id: 'esv',
            abbreviation: 'ESV',
            name: 'English Standard Version',
            language: 'en',
            isInstalled: false,
            updatedAt: testDate,
          ),
        ]);

        repository.saveServicePlan(
          ServicePlan(
            id: 'p_with_esv',
            title: 'Scripture Focus',
            items: [_testBible('b_esv', 'Romans 8:1', 'ESV')],
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );

        Set<int>? reportedWarningIndices;

        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
            onWarningIndicesChanged: (indices) =>
                reportedWarningIndices = indices,
          ),
        );
        await tester.pumpAndSettle();

        // Tap Load
        await tester.tap(find.text('Load'));
        await tester.pumpAndSettle();

        // MissingTranslationsDialog should be shown
        expect(find.byType(MissingTranslationsDialog), findsOneWidget);
        expect(find.text('Missing Bible Translations'), findsOneWidget);
        expect(find.text('English Standard Version'), findsOneWidget);

        // Tap 'Load Anyway'
        await tester.tap(find.text('Load Anyway'));
        await tester.pumpAndSettle();

        // Plan should be applied with warning indices {0}
        expect(playlist.name, 'Scripture Focus');
        expect(playlist.items.length, 1);
        expect(reportedWarningIndices, equals({0}));
      },
    );

    testWidgets('canceling missing translation dialog aborts plan loading', (
      tester,
    ) async {
      db.upsertBibleMetadataBatch([
        BibleMetadata(
          id: 'nvi',
          abbreviation: 'NVI',
          name: 'Nueva Version Internacional',
          language: 'es',
          isInstalled: false,
          updatedAt: DateTime(2026, 1, 1),
        ),
      ]);

      repository.saveServicePlan(
        ServicePlan(
          id: 'p_nvi',
          title: 'Spanish Service',
          items: [_testBible('b_nvi', 'Juan 3:16', 'NVI')],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _buildHarness(
          repository: repository,
          playlist: playlist,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Load'));
      await tester.pumpAndSettle();

      expect(find.text('Missing Bible Translations'), findsOneWidget);

      // Tap Cancel
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Active playlist should remain unchanged
      expect(playlist.name, 'Active Live Service');
      expect(playlist.items, isEmpty);
    });
  });

  group('Tier 4: Real-World Workload (Full Lifecycle)', () {
    testWidgets(
      'Template lifecycle: search, duplicate template, load duplicate',
      (tester) async {
        repository.saveServicePlan(
          ServicePlan(
            id: 'easter_master',
            title: 'Easter Sunday Master Template',
            items: [
              PlaylistItem.sectionDivider(title: 'PRE-SERVICE'),
              _testSong('s1', 'Christ the Lord is Risen Today'),
              PlaylistItem.sectionDivider(title: 'BENEDICTION'),
            ],
            createdAt: DateTime(2026, 4, 1),
            updatedAt: DateTime(2026, 4, 1),
          ),
        );

        await tester.pumpWidget(
          _buildHarness(
            repository: repository,
            playlist: playlist,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Search for template
        await tester.enterText(find.byType(TextField).first, 'Easter');
        await tester.pumpAndSettle();
        expect(find.text('Easter Sunday Master Template'), findsOneWidget);

        // 2. Duplicate template
        await tester.tap(find.byTooltip('Duplicate Template'));
        await tester.pumpAndSettle();

        expect(
          find.text('Easter Sunday Master Template (Copy)'),
          findsOneWidget,
        );

        // 3. Load the copy
        final loadButtons = find.widgetWithText(ElevatedButton, 'Load');
        await tester.tap(loadButtons.first);
        await tester.pumpAndSettle();

        expect(playlist.name, 'Easter Sunday Master Template (Copy)');
        expect(playlist.items.length, 3);
        expect(playlist.items[0].isSectionDivider, isTrue);
        expect(playlist.items[0].title, 'PRE-SERVICE');
        expect(playlist.items[1].title, 'Christ the Lord is Risen Today');
        expect(playlist.items[2].isSectionDivider, isTrue);
        expect(playlist.items[2].title, 'BENEDICTION');
      },
    );
  });
}
