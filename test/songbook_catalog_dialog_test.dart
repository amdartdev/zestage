import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/services/songbook_catalog_service.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/domain/models/songbook_catalog.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/library/songbook_catalog_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BibleService bibleService;
  late LibraryRepository repository;
  late SettingsController settingsController;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(database: db, connectRepository: false);
    repository = LibraryRepository(database: db, bibleService: bibleService);
    settingsController = SettingsController();
  });

  tearDown(() {
    db.close();
  });

  Future<void> pumpDialog(
    WidgetTester tester, {
    VoidCallback? onLibraryChanged,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: SongbookCatalogDialog(
            repository: repository,
            bibleService: bibleService,
            settingsController: settingsController,
            catalogService: const SongbookCatalogService(
              includeDefaultCommunityFeed: false,
            ),
            onLibraryChanged: onLibraryChanged,
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapInstall(
    WidgetTester tester,
    Finder button,
    Completer<void> completed,
  ) async {
    // Catalog installation uses real file I/O and Isolate.run alongside widget
    // frames/rootBundle loads; alternate real async yields with widget pumps.
    await tester.tap(button);
    await tester.pump();
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!completed.isCompleted && DateTime.now().isBefore(deadline)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(
      completed.isCompleted,
      isTrue,
      reason: 'Timed out waiting for catalog installation to complete',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'browses starter collections, installs one, and confirms uninstall dialog',
    (tester) async {
      var libraryChangeCount = 0;
      final installed = Completer<void>();
      await pumpDialog(
        tester,
        onLibraryChanged: () {
          libraryChangeCount++;
          if (!installed.isCompleted) installed.complete();
        },
      );

      expect(find.text('Songbook Catalog & Custom Feeds'), findsOneWidget);
      expect(find.text('Classic Public Domain Hymns'), findsOneWidget);
      expect(find.text('Classic Christmas Carols'), findsOneWidget);

      // Install the first collection
      await tapInstall(tester, find.text('Install').first, installed);

      expect(libraryChangeCount, equals(1));
      expect(find.text('INSTALLED'), findsOneWidget);
      expect(repository.searchSongs('Amazing Grace'), isNotEmpty);

      // Tap Remove -> Cancel keeps the songbook installed
      await tester.tap(find.text('Remove').first);
      await tester.pumpAndSettle();
      expect(find.text('Remove Catalog Songbook?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repository.searchSongs('Amazing Grace'), isNotEmpty);

      // Tap Remove -> Confirm deletes the songbook and clears version tracking
      await tester.tap(find.text('Remove').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();

      expect(libraryChangeCount, equals(2));
      expect(repository.searchSongs('Amazing Grace'), isEmpty);
      expect(
        settingsController.settings.installedSongbookCatalogVersions
            .containsKey('pd_classic_hymns_en'),
        isFalse,
      );
    },
  );

  testWidgets(
    'shows Update button and Update All when installed version is older than catalog',
    (tester) async {
      db.upsertSongsBatch(
        songbookId: 'pd_classic_hymns_en',
        abbreviation: 'CPDH',
        title: 'Classic Public Domain Hymns',
        songs: const [
          SongItem(
            id: 'old_1',
            number: 1,
            title: 'Amazing Grace',
            author: 'John Newton',
            copyright: 'Public Domain',
            verses: [
              SongVerseItem(
                id: 'v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: 'Old lyrics',
              ),
            ],
          ),
        ],
      );
      await settingsController.recordInstalledSongbookVersion(
        'pd_classic_hymns_en',
        '0.9.0',
      );

      final updated = Completer<void>();
      await pumpDialog(tester, onLibraryChanged: updated.complete);

      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Update All (1)'), findsOneWidget);

      await tapInstall(tester, find.text('Update'), updated);

      expect(
        settingsController
            .settings
            .installedSongbookCatalogVersions['pd_classic_hymns_en'],
        equals('1.0.0'),
      );
      expect(find.text('INSTALLED'), findsOneWidget);
      expect(find.text('Update'), findsNothing);
    },
  );

  testWidgets('supports multi-select batch bar and Install All in one action', (
    tester,
  ) async {
    final installed = Completer<void>();
    await pumpDialog(tester, onLibraryChanged: installed.complete);

    expect(find.text('Select All (2)'), findsOneWidget);
    expect(find.text('Install All (2)'), findsOneWidget);

    // Select all via batch bar checkbox -> shows Install Selected (2) and Clear
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Install Selected (2)'), findsOneWidget);

    // Clear selection restores Install All (2)
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Install All (2)'), findsOneWidget);

    // Tap Install All (2) to install both starter collections at once
    await tapInstall(tester, find.text('Install All (2)'), installed);
    expect(repository.searchSongs('Amazing Grace'), isNotEmpty);
    expect(repository.searchSongs('Silent Night'), isNotEmpty);
    expect(
      settingsController.settings.installedSongbookCatalogVersions.keys,
      containsAll(['pd_classic_hymns_en', 'pd_christmas_carols_en']),
    );
  });

  testWidgets(
    'validates custom feed form, toggles and deletes feeds with confirmation, and displays feed error banner',
    (tester) async {
      await settingsController.addCustomSongbookFeed(
        const SongbookFeedSource(
          id: 'broken_feed',
          name: 'Unreachable Local Feed',
          manifestUrl:
              'file:///nonexistent_zestage_dialog_test_999/manifest.json',
        ),
      );

      await pumpDialog(tester);

      // Feed error banner should be shown on Browse tab while starter entries remain usable
      expect(find.textContaining('Unreachable Local Feed'), findsOneWidget);
      expect(find.text('Classic Public Domain Hymns'), findsOneWidget);

      // Switch to Custom Feeds & Publish tab
      await tester.tap(find.text('Custom Feeds & Publish'));
      await tester.pumpAndSettle();

      // Empty name validation
      await tester.tap(find.text('Add Feed'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a feed name.'), findsOneWidget);

      // Invalid URL validation
      await tester.enterText(
        find.widgetWithText(TextField, 'Feed Name (e.g. Grace Church)'),
        'My Church Feed',
      );
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'https://example.org/songs/manifest.json',
        ),
        'ftp://invalid.example/manifest.json',
      );
      await tester.tap(find.text('Add Feed'));
      await tester.pumpAndSettle();
      expect(
        find.text('URL must start with https://, http://, or file://'),
        findsOneWidget,
      );

      // Valid feed submission
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'https://example.org/songs/manifest.json',
        ),
        'file:///nonexistent_zestage_dialog_test_2/manifest.json',
      );
      await tester.tap(find.text('Add Feed'));
      await tester.pumpAndSettle();
      expect(settingsController.settings.customSongbookFeeds.length, equals(2));

      // Toggle the first feed off via Switch
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(
        settingsController.settings.customSongbookFeeds.first.enabled,
        isFalse,
      );

      // Delete a feed -> confirm dialog appears and removes feed on confirm
      await tester.tap(find.byTooltip('Remove feed').first);
      await tester.pumpAndSettle();
      expect(find.text('Remove Custom Feed?'), findsOneWidget);
      await tester.tap(find.text('Remove').last);
      await tester.pumpAndSettle();
      expect(settingsController.settings.customSongbookFeeds.length, equals(1));
    },
  );
}
