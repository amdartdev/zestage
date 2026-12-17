import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/services/media_storage_service.dart';
import 'package:zestage/domain/models/media_item.dart';
import 'package:zestage/domain/models/presentation_deck.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/rendering/layers/background_layer.dart';
import 'package:zestage/studio_ui/components/library/content_filter_tab_bar.dart';
import 'package:zestage/studio_ui/components/library/content_library_panel.dart';
import 'package:zestage/studio_ui/components/media/media_manager_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UploadedMediaItem Model Tests', () {
    test('formattedFileSize handles bytes, KB, and MB correctly', () {
      final small = UploadedMediaItem(
        id: '1',
        name: 'tiny.png',
        filePath: '/tmp/tiny.png',
        mediaType: MediaType.image,
        fileSizeBytes: 500,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(small.formattedFileSize, equals('500 B'));

      final medium = UploadedMediaItem(
        id: '2',
        name: 'photo.jpg',
        filePath: '/tmp/photo.jpg',
        mediaType: MediaType.image,
        fileSizeBytes: 2048 * 1024, // 2 MB
        createdAt: DateTime(2026, 1, 1),
      );
      expect(medium.formattedFileSize, equals('2.0 MB'));

      final video = UploadedMediaItem(
        id: '3',
        name: 'loop.mp4',
        filePath: '/tmp/loop.mp4',
        mediaType: MediaType.video,
        fileSizeBytes: 1536 * 1024, // 1.5 MB
        createdAt: DateTime(2026, 1, 1),
      );
      expect(video.formattedFileSize, equals('1.5 MB'));
    });

    test('toBackgroundSpec produces valid image or video BackgroundSpec', () {
      final img = UploadedMediaItem(
        id: 'img_1',
        name: 'cross.png',
        filePath: 'C:/assets/cross.png',
        mediaType: MediaType.image,
        fileSizeBytes: 1000,
        createdAt: DateTime.now(),
      );
      final imgBg = img.toBackgroundSpec();
      expect(imgBg.type, equals(BackgroundType.imageFile));
      expect(imgBg.presetIdOrPath, equals('C:/assets/cross.png'));

      final vid = UploadedMediaItem(
        id: 'vid_1',
        name: 'ocean.mp4',
        filePath: 'C:/assets/ocean.mp4',
        mediaType: MediaType.video,
        fileSizeBytes: 5000,
        createdAt: DateTime.now(),
      );
      final vidBg = vid.toBackgroundSpec();
      expect(vidBg.type, equals(BackgroundType.videoLoop));
      expect(vidBg.presetIdOrPath, equals('C:/assets/ocean.mp4'));
    });

    test('toPlaylistItem converts item into projection-ready playlist item', () {
      final img = UploadedMediaItem(
        id: 'img_test',
        name: 'Background Graphic.png',
        filePath: 'C:/media/test.png',
        mediaType: MediaType.image,
        fileSizeBytes: 4096,
        createdAt: DateTime.now(),
      );

      final playlistItem = img.toPlaylistItem();
      expect(playlistItem.category, equals(SlideCategory.custom));
      expect(playlistItem.title, equals('Background Graphic.png'));
      expect(playlistItem.slides.length, equals(1));
      expect(playlistItem.slides.first.background.type, equals(BackgroundType.imageFile));
      expect(playlistItem.slides.first.background.presetIdOrPath, equals('C:/media/test.png'));
    });

    test('serializes and deserializes accurately with JSON', () {
      final item = UploadedMediaItem(
        id: 'media_json_test',
        name: 'worship_backdrop.mp4',
        filePath: '/path/to/worship_backdrop.mp4',
        mediaType: MediaType.video,
        fileSizeBytes: 10485760,
        createdAt: DateTime.utc(2026, 11, 6, 4, 0),
      );

      final json = item.toJson();
      final revived = UploadedMediaItem.fromJson(json);

      expect(revived.id, equals(item.id));
      expect(revived.name, equals(item.name));
      expect(revived.filePath, equals(item.filePath));
      expect(revived.mediaType, equals(MediaType.video));
      expect(revived.fileSizeBytes, equals(item.fileSizeBytes));
      expect(revived.createdAt, equals(item.createdAt));
    });
  });

  group('Database & LibraryRepository Uploaded Media CRUD Tests', () {
    late AppDatabase db;
    late BibleService bibleService;
    late LibraryRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      bibleService = BibleService();
      repository = LibraryRepository(database: db, bibleService: bibleService);
    });

    tearDown(() {
      db.close();
    });

    test('can insert, list, filter, and delete uploaded media', () {
      final img1 = UploadedMediaItem(
        id: 'm1',
        name: 'Cross Silhouette.png',
        filePath: '/storage/m1.png',
        mediaType: MediaType.image,
        fileSizeBytes: 1024,
        createdAt: DateTime.now(),
      );

      final img2 = UploadedMediaItem(
        id: 'm2',
        name: 'Communion Bread.jpg',
        filePath: '/storage/m2.jpg',
        mediaType: MediaType.image,
        fileSizeBytes: 2048,
        createdAt: DateTime.now(),
      );

      final vid1 = UploadedMediaItem(
        id: 'm3',
        name: 'Clouds Time-lapse.mp4',
        filePath: '/storage/m3.mp4',
        mediaType: MediaType.video,
        fileSizeBytes: 5242880,
        createdAt: DateTime.now(),
      );

      repository.saveUploadedMedia(img1);
      repository.saveUploadedMedia(img2);
      repository.saveUploadedMedia(vid1);

      // List all media
      final all = repository.getUploadedMedia();
      expect(all.length, equals(3));

      // Filter by query
      final filteredQuery = repository.getUploadedMedia(query: 'Cross');
      expect(filteredQuery.length, equals(1));
      expect(filteredQuery.first.id, equals('m1'));

      // Filter by media type: videos only
      final videosOnly = repository.getUploadedMedia(typeFilter: MediaType.video);
      expect(videosOnly.length, equals(1));
      expect(videosOnly.first.name, equals('Clouds Time-lapse.mp4'));

      // Filter by media type: images only
      final imagesOnly = repository.getUploadedMedia(typeFilter: MediaType.image);
      expect(imagesOnly.length, equals(2));

      // Retrieve by ID
      final retrieved = repository.getUploadedMediaById('m2');
      expect(retrieved, isNotNull);
      expect(retrieved!.name, equals('Communion Bread.jpg'));

      // Delete media
      repository.deleteUploadedMedia('m1');
      final afterDelete = repository.getUploadedMedia();
      expect(afterDelete.length, equals(2));
      expect(repository.getUploadedMediaById('m1'), isNull);
    });
  });

  group('ContentFilterTabBar Tests', () {
    testWidgets('renders Songs, Sermon Decks, and Scripture tabs with counts',
        (tester) async {
      int selected = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: ContentFilterTabBar(
              selectedTabIndex: selected,
              onTabSelected: (index) => selected = index,
              songsCount: 42,
              sermonDecksCount: 5,
              scriptureCount: 3,
            ),
          ),
        ),
      );

      expect(find.text('Songs'), findsOneWidget);
      expect(find.text('Sermon Decks'), findsOneWidget);
      expect(find.text('Scripture'), findsOneWidget);

      expect(find.text('42'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      // Tap on Sermon Decks tab
      await tester.tap(find.text('Sermon Decks'));
      await tester.pumpAndSettle();
      expect(selected, equals(1));

      // Tap on Scripture tab
      await tester.tap(find.text('Scripture'));
      await tester.pumpAndSettle();
      expect(selected, equals(2));
    });
  });

  group('ContentLibraryPanel Sermon Decks View Tests', () {
    late AppDatabase db;
    late BibleService bibleService;
    late LibraryRepository repository;

    setUp(() {
      db = AppDatabase.inMemory();
      bibleService = BibleService();
      repository = LibraryRepository(database: db, bibleService: bibleService);
    });

    tearDown(() {
      db.close();
    });

    testWidgets('displays Sermon Decks tab and triggers deck creation',
        (tester) async {
      // Seed a test presentation deck in repository
      final now = DateTime.now();
      final deck = PresentationDeck(
        id: 'deck_1',
        title: 'Sunday Sermon: Walk by Faith',
        speaker: 'Pastor Paul',
        description: 'Faith vs Sight series',
        tags: const ['faith', 'sunday'],
        slides: [
          ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Walk by Faith',
            body: 'Now faith is confidence in what we hope for.',
            footer: 'Hebrews 11:1',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      repository.savePresentation(deck);

      String? openedDeckPresentationId;
      PlaylistItem? addedItem;
      final searchController = TextEditingController();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 700,
              child: StatefulBuilder(
                builder: (context, setState) {
                  return ContentLibraryPanel(
                    repository: repository,
                    bibleService: bibleService,
                    selectedTabIndex: 1, // Start on Sermon Decks tab
                    searchQuery: '',
                    searchController: searchController,
                    onTabSelected: (_) {},
                    onSearchQueryChanged: (_) {},
                    onClearSearch: () {},
                    onAddItemToService: (item) => addedItem = item,
                    onImportPressed: () {},
                    onOpenSlideStudio: ({String? presentationId}) {
                      openedDeckPresentationId = presentationId ?? 'new_deck';
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify deck is rendered
      expect(find.text('Sunday Sermon: Walk by Faith'), findsOneWidget);
      expect(find.text('Pastor Paul'), findsOneWidget);

      // Verify New Deck button triggers callback
      expect(find.byTooltip('New Sermon Deck / Presentation'), findsOneWidget);
      await tester.tap(find.byTooltip('New Sermon Deck / Presentation'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(openedDeckPresentationId, equals('new_deck'));

      // Verify Add to Service Plan button works
      expect(find.byTooltip('Add to Service Plan'), findsOneWidget);
      await tester.tap(find.byTooltip('Add to Service Plan'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(addedItem, isNotNull);
      expect(addedItem!.title, equals('Sunday Sermon: Walk by Faith'));
    });
  });

  group('MediaManagerView Interactive Tests', () {
    late AppDatabase db;
    late BibleService bibleService;
    late LibraryRepository repository;
    late MediaStorageService mediaService;
    late BroadcastHub hub;

    setUp(() {
      db = AppDatabase.inMemory();
      bibleService = BibleService();
      repository = LibraryRepository(database: db, bibleService: bibleService);
      mediaService = MediaStorageService(repository: repository);
      hub = BroadcastHub(
        initialSlide: ProjectionSlide(
          id: 'test_slide',
          category: SlideCategory.custom,
          header: 'Initial Slide',
          body: 'Content',
          footer: '',
        ),
      );
    });

    tearDown(() {
      hub.dispose();
      db.close();
    });

    testWidgets('renders templates and updates live broadcast background on click',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 800,
              child: MediaManagerView(
                hub: hub,
                repository: repository,
                mediaService: mediaService,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Verify Live Output Peek header and category tabs
      expect(find.text('LIVE OUTPUT PEEK'), findsOneWidget);
      expect(find.text('16:9 OUTPUT'), findsOneWidget);
      expect(find.text('Background Templates'), findsOneWidget);
      expect(find.text('Northern Lights Aurora'), findsOneWidget);

      // Click on Warm Floating Bokeh preset
      await tester.tap(find.text('Warm Floating Bokeh'));
      await tester.pump(const Duration(milliseconds: 100));

      // Verify BroadcastHub background was updated
      expect(hub.activeBackground.type, equals(BackgroundType.shaderPreset));
      expect(hub.activeBackground.presetIdOrPath, equals('bokeh'));
    });

    testWidgets('double clicking uploaded media sends it directly to live output',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);

      // Seed an uploaded image into repository
      final imageMedia = UploadedMediaItem(
        id: 'uploaded_1',
        name: 'Majestic Mountains.jpg',
        filePath: 'C:/assets/majestic_mountains.jpg',
        mediaType: MediaType.image,
        fileSizeBytes: 2048576,
        createdAt: DateTime.now(),
      );
      repository.saveUploadedMedia(imageMedia);
      final original = hub.liveSlide;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 800,
              child: MediaManagerView(
                hub: hub,
                repository: repository,
                mediaService: mediaService,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Switch to Images tab
      await tester.tap(find.text('Images'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Majestic Mountains.jpg'), findsOneWidget);

      // Double tap card to project live
      await tester.tap(find.text('Majestic Mountains.jpg'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Majestic Mountains.jpg'));
      await tester.pump(const Duration(milliseconds: 100));

      // Verify hub live slide has been projected
      expect(hub.liveSlide.id, original.id);
      expect(hub.liveSlide.header, original.header);
      expect(hub.liveSlide.body, original.body);
      expect(hub.liveSlide.background.type, equals(BackgroundType.imageFile));
      expect(
        hub.liveSlide.background.presetIdOrPath,
        equals('C:/assets/majestic_mountains.jpg'),
      );
    });

    testWidgets('double clicking uploaded video sends video loop to live output and renders BackgroundLayer',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetPhysicalSize);

      final videoMedia = UploadedMediaItem(
        id: 'vid_1',
        name: 'Worship Motion Loop.mp4',
        filePath: 'C:/assets/worship_motion_loop.mp4',
        mediaType: MediaType.video,
        fileSizeBytes: 10485760,
        createdAt: DateTime.now(),
      );
      repository.saveUploadedMedia(videoMedia);
      final original = hub.liveSlide;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              height: 800,
              child: MediaManagerView(
                hub: hub,
                repository: repository,
                mediaService: mediaService,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));

      // Switch to Videos tab
      await tester.tap(find.text('Videos'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Worship Motion Loop.mp4'), findsOneWidget);

      // Double tap video card to project live
      await tester.tap(find.text('Worship Motion Loop.mp4'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Worship Motion Loop.mp4'));
      await tester.pump(const Duration(milliseconds: 100));

      // Verify hub live slide has videoLoop background
      expect(hub.liveSlide.id, original.id);
      expect(hub.liveSlide.header, original.header);
      expect(hub.liveSlide.body, original.body);
      expect(hub.liveSlide.background.type, equals(BackgroundType.videoLoop));
      expect(
        hub.liveSlide.background.presetIdOrPath,
        equals('C:/assets/worship_motion_loop.mp4'),
      );
      expect(hub.activeBackground.type, equals(BackgroundType.videoLoop));
    });
  });

  group('BackgroundLayer VideoLoop Tests', () {
    testWidgets('renders videoLoop BackgroundLayer without crashing and uses fallback gracefully if file not present',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 640,
              height: 360,
              child: BackgroundLayer(
                background: const BackgroundSpec(
                  type: BackgroundType.videoLoop,
                  presetIdOrPath: 'C:/assets/test_video.mp4',
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(BackgroundLayer), findsOneWidget);
    });
  });
}