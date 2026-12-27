import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:video_player_win/video_player_win_plugin.dart';

import 'broadcast/broadcast_hub.dart';
import 'broadcast/display_manager.dart';
import 'core/config/app_branding.dart';
import 'core/fonts/font_manager.dart';
import 'core/licensing/license_controller.dart';
import 'core/updates/app_update_controller.dart';
import 'core/theme/studio_theme.dart';
import 'data/database/app_database.dart';
import 'data/database/bible_service.dart';
import 'domain/models/projection_slide.dart';
import 'domain/models/service_playlist.dart';
import 'rendering/shaders/procedural_shader_manager.dart';
import 'settings/services/settings_controller.dart';
import 'studio_ui/studio_shell.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Register native Windows video player implementation
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    WindowsVideoPlayer.registerWith();
  }

  // 0. Pre-warm all bundled procedural GLSL background shaders and font catalog
  await ProceduralShaderManager.instance.prewarmAll();
  await FontManager().initialize();

  // 1. Initialize Settings & Offline License Services
  final settingsController = SettingsController();
  await settingsController.initialize();
  final licenseController = LicenseController();
  await licenseController.initialize();
  final updateController = AppUpdateController();
  await updateController.initialize();

  // 2. Open Disk-backed SQLite3 FTS5 Database (Songs, Stanzas, FTS5 index)
  final database = await AppDatabase.openDiskDatabase();

  // 3. Initialize Physical Bible File Engine (Per VideoPsalm design, verses reside in files)
  final bibleService = BibleService();
  await bibleService.initialize(database: database);

  final repository = LibraryRepository(
    database: database,
    bibleService: bibleService,
  );

  // Sync active Bible metadata to DB catalog
  if (bibleService.activeVersion != null) {
    database.registerBibleMetadata(bibleService.activeVersion!);
  }

  // 4. Initialize Live Service Playlist
  final playlist = ServicePlaylist(name: 'Sunday Morning Worship');

  final initialVerses = repository.searchVerses('');
  final firstVerse = initialVerses.isNotEmpty ? initialVerses.first : null;

  final initialSlide = firstVerse != null
      ? ProjectionSlide(
          id: firstVerse.id,
          category: SlideCategory.bible,
          header: firstVerse.fullHeader,
          body: firstVerse.text,
          footer:
              '${bibleService.activeVersion?.name ?? 'Bible'} • Public Domain',
          verseNumber: firstVerse.verse,
        )
      : const ProjectionSlide(
          id: 'standby',
          category: SlideCategory.custom,
          header: '',
          body: '',
          footer: '',
        );

  final broadcastHub = BroadcastHub(initialSlide: initialSlide);
  await broadcastHub.startServer(
    port: settingsController.settings.broadcastPort,
  );

  final displayManager = DisplayManager();
  await displayManager.refreshDisplays();
  settingsController.attachDisplayManager(displayManager);

  runApp(
    ZestageStudioApp(
      hub: broadcastHub,
      repository: repository,
      bibleService: bibleService,
      playlist: playlist,
      displayManager: displayManager,
      settingsController: settingsController,
      licenseController: licenseController,
      updateController: updateController,
    ),
  );
}

class ZestageStudioApp extends StatelessWidget {
  final BroadcastHub hub;
  final LibraryRepository repository;
  final BibleService? bibleService;
  final ServicePlaylist? playlist;
  final DisplayManager? displayManager;
  final SettingsController? settingsController;
  final LicenseController? licenseController;
  final AppUpdateController? updateController;

  const ZestageStudioApp({
    super.key,
    required this.hub,
    required this.repository,
    this.bibleService,
    this.playlist,
    this.displayManager,
    this.settingsController,
    this.licenseController,
    this.updateController,
  });

  @override
  Widget build(BuildContext context) {
    final controller = settingsController;
    if (controller != null) {
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return Sizer(
            builder: (context, orientation, screenType) {
              return MaterialApp(
                title: AppBranding.studioWindowTitle,
                debugShowCheckedModeBanner: false,
                theme: StudioTheme.lightTheme,
                darkTheme: StudioTheme.darkTheme,
                themeMode: controller.flutterThemeMode,
                home: StudioShell(
                  hub: hub,
                  repository: repository,
                  bibleService: bibleService,
                  playlist: playlist,
                  displayManager: displayManager,
                  settingsController: settingsController,
                  licenseController: licenseController,
                  updateController: updateController,
                ),
              );
            },
          );
        },
      );
    }

    return MaterialApp(
      title: AppBranding.studioWindowTitle,
      debugShowCheckedModeBanner: false,
      theme: StudioTheme.lightTheme,
      darkTheme: StudioTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: StudioShell(
        hub: hub,
        repository: repository,
        bibleService: bibleService,
        playlist: playlist,
        displayManager: displayManager,
        settingsController: settingsController,
        licenseController: licenseController,
        updateController: updateController,
      ),
    );
  }
}
