import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sizer/sizer.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/studio_ui/components/common/studio_primitives.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

DateTime fixedTestClock() => DateTime(2026, 12, 2, 10, 30, 0);

Future<StudioToastController> pumpStudioWidget(
  WidgetTester tester,
  Widget child, {
  ThemeMode themeMode = ThemeMode.dark,
  Size viewport = const Size(1440, 900),
  bool disableAnimations = false,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = viewport;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final toastController = StudioToastController();
  addTearDown(toastController.dispose);

  await tester.pumpWidget(
    Sizer(
      builder: (context, orientation, screenType) => MediaQuery(
        data: MediaQueryData(
          size: viewport,
          devicePixelRatio: 1.0,
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(
          theme: StudioTheme.lightTheme,
          darkTheme: StudioTheme.darkTheme,
          themeMode: themeMode,
          home: StudioToastOverlay(
            controller: toastController,
            child: Scaffold(body: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return toastController;
}

class StudioTestHarness {
  StudioTestHarness(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(database.close);
    addTearDown(bibles.dispose);
    addTearDown(hub.dispose);
  }

  final database = AppDatabase.inMemory();
  final bibles = BibleService();
  final hub = BroadcastHub(initialSlide: firstCue);

  static const firstCue = ProjectionSlide(
    id: 'first',
    category: SlideCategory.bible,
    header: 'John 3:16',
    body: 'For God so loved the world.',
    footer: 'KJV',
    background: BackgroundSpec.royalSanctuary,
  );
  static final nextCue = firstCue.copyWith(id: 'next', header: 'John 3:17');

  Widget shell(ThemeMode mode) => Sizer(
    builder: (context, orientation, screenType) => MaterialApp(
      theme: StudioTheme.lightTheme,
      darkTheme: StudioTheme.darkTheme,
      themeMode: mode,
      home: StudioShell(
        hub: hub,
        repository: LibraryRepository(database: database, bibleService: bibles),
        bibleService: bibles,
        playlist: ServicePlaylist(),
      ),
    ),
  );
}
