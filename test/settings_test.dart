import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/domain/models/songbook_catalog.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/settings/ui/settings_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSettings Model Tests', () {
    test('default settings have expected values', () {
      const settings = AppSettings.defaults;
      expect(settings.churchName, equals('Grace Sanctuary'));
      expect(settings.lowSpecEcoMode, isFalse);
      expect(settings.broadcastPort, equals(7777));
      expect(settings.broadcastHost, isEmpty);
      expect(AppSettings.fromJson({}).broadcastHost, isEmpty);
      expect(settings.overscanMargins.left, equals(0.0));
      expect(settings.defaultShaderPreset, equals('aurora'));
      expect(settings.themeMode, equals('dark'));
      expect(settings.isDarkMode, isTrue);
      expect(settings.isLightMode, isFalse);
    });

    test('serializes and deserializes cleanly through JSON', () {
      const original = AppSettings(
        churchName: 'Faith Fellowship',
        operatorName: 'Bro John',
        lowSpecEcoMode: true,
        previewThrottleFps: 15,
        overscanLeft: 25.0,
        overscanTop: 18.0,
        targetProjectorDisplayId: 'monitor_aud_2',
        broadcastPort: 8888,
        broadcastHost: 'booth.local',
        defaultShaderPreset: 'bokeh',
        themeMode: 'light',
      );

      final json = original.toJson();
      final reloaded = AppSettings.fromJson(json);

      expect(reloaded.churchName, equals('Faith Fellowship'));
      expect(reloaded.operatorName, equals('Bro John'));
      expect(reloaded.lowSpecEcoMode, isTrue);
      expect(reloaded.previewThrottleFps, equals(15));
      expect(reloaded.overscanMargins.left, equals(25.0));
      expect(reloaded.overscanMargins.top, equals(18.0));
      expect(reloaded.targetProjectorDisplayId, equals('monitor_aud_2'));
      expect(reloaded.broadcastPort, equals(8888));
      expect(reloaded.broadcastHost, equals('booth.local'));
      expect(reloaded.defaultShaderPreset, equals('bokeh'));
      expect(reloaded.themeMode, equals('light'));
      expect(reloaded.isLightMode, isTrue);
      expect(reloaded.isDarkMode, isFalse);
    });

    test(
      'round-trips customSongbookFeeds and installedSongbookCatalogVersions via JSON',
      () {
        expect(AppSettings.defaults.customSongbookFeeds, isEmpty);
        expect(AppSettings.defaults.installedSongbookCatalogVersions, isEmpty);

        const original = AppSettings(
          customSongbookFeeds: [
            SongbookFeedSource(
              id: 'feed_grace',
              name: 'Grace Church',
              manifestUrl: 'https://grace.example/manifest.json',
              enabled: true,
            ),
            SongbookFeedSource(
              id: 'feed_lan',
              name: 'Sanctuary LAN',
              manifestUrl: 'file:///Z:/Songs/manifest.json',
              enabled: false,
            ),
          ],
          installedSongbookCatalogVersions: {
            'pd_classic_hymns_en': '1.0.0',
            'grace_sunday': '2.1.0',
          },
        );

        final reloaded = AppSettings.fromRawJson(original.toRawJson());
        expect(reloaded.customSongbookFeeds.length, equals(2));
        expect(reloaded.customSongbookFeeds.first, equals(original.customSongbookFeeds.first));
        expect(reloaded.customSongbookFeeds[1].enabled, isFalse);
        expect(
          reloaded.installedSongbookCatalogVersions,
          equals({
            'pd_classic_hymns_en': '1.0.0',
            'grace_sunday': '2.1.0',
          }),
        );
      },
    );
  });

  group('SettingsController Service Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('settings_test_');
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('initializes and saves to local disk file', () async {
      final controller = SettingsController();
      await controller.initialize(customDirectory: tempDir);

      expect(controller.settings.churchName, equals('Grace Sanctuary'));

      // Update setting
      await controller.updateSettings(
        controller.settings.copyWith(churchName: 'New Hope Tabernacle'),
      );

      // Verify physical disk persistence
      final files = tempDir.listSync().whereType<File>().toList();
      expect(files.any((f) => f.path.endsWith('zestage_settings.json')), isTrue);

      // Create new controller pointing to same directory and verify loaded state
      final controller2 = SettingsController();
      await controller2.initialize(customDirectory: tempDir);
      expect(controller2.settings.churchName, equals('New Hope Tabernacle'));
    });

    test('broadcast host follows discovery until a valid override is saved', () async {
      var addresses = ['192.168.1.25', '10.0.0.12'];
      final controller = SettingsController(
        broadcastAddressDiscovery: () async => addresses,
      );
      addTearDown(controller.dispose);
      await controller.initialize(customDirectory: tempDir);
      expect(controller.broadcastUrl('/stage'), 'http://192.168.1.25:7777/stage');
      expect(controller.broadcastAddresses, addresses);

      expect(await controller.setBroadcastHost(' LOCALHOST '), isTrue);
      for (final invalid in ['http://host', 'host:7777', '0.0.0.0', '999.1.2.3', 'host/path']) {
        expect(await controller.setBroadcastHost(invalid), isFalse);
      }
      addresses = ['192.168.1.26'];
      await controller.refreshBroadcastAddresses();
      expect(controller.broadcastUrl('/overlay'), 'http://localhost:7777/overlay');

      final reloaded = SettingsController(
        broadcastAddressDiscovery: () async => addresses,
      );
      addTearDown(reloaded.dispose);
      await reloaded.initialize(customDirectory: tempDir);
      expect(reloaded.settings.broadcastHost, 'localhost');
      expect(await reloaded.setBroadcastHost(''), isTrue);
      expect(reloaded.broadcastUrl('/overlay'), 'http://192.168.1.26:7777/overlay');
      expect(await reloaded.setBroadcastHost('booth.local'), isTrue);
      expect(reloaded.broadcastUrl('/stage'), 'http://booth.local:7777/stage');
      await reloaded.setBroadcastHost('');
      addresses = [];
      await reloaded.refreshBroadcastAddresses();
      expect(reloaded.broadcastUrl('/stage'), 'http://localhost:7777/stage');
    });

    test('syncs overscan and target display with DisplayManager', () async {
      final displayManager = DisplayManager();
      const mon1 = DisplayInfo(id: 'm1', name: 'Mon 1', size: Size(1920, 1080), isPrimary: true);
      const mon2 = DisplayInfo(id: 'm2', name: 'Mon 2', size: Size(1920, 1080), isPrimary: false);
      displayManager.setMockDisplays([mon1, mon2]);

      final controller = SettingsController(
        displayManager: displayManager,
        broadcastAddressDiscovery: () async => ['192.168.1.25'],
      );
      await controller.initialize(customDirectory: tempDir);

      await controller.setOverscanMargins(
        const OverscanMargins(left: 30, top: 20, right: 30, bottom: 20),
      );

      expect(displayManager.overscan.left, equals(30.0));
      expect(displayManager.overscan.top, equals(20.0));

      await controller.setTargetProjectorDisplay('m2');
      expect(displayManager.targetProjectorDisplay?.id, equals('m2'));
    });

    test('toggles eco mode and notifies listeners', () async {
      final controller = SettingsController();
      await controller.initialize(customDirectory: tempDir);

      int notifyCount = 0;
      controller.addListener(() => notifyCount++);

      expect(controller.isEcoMode, isFalse);

      await controller.toggleEcoMode();
      expect(controller.isEcoMode, isTrue);
      expect(notifyCount, greaterThanOrEqualTo(1));

      await controller.toggleEcoMode();
      expect(controller.isEcoMode, isFalse);
    });

    test('manages and toggles theme mode seamlessly', () async {
      final controller = SettingsController();
      await controller.initialize(customDirectory: tempDir);

      expect(controller.themeMode, equals('dark'));
      expect(controller.isDarkMode, isTrue);
      expect(controller.isLightMode, isFalse);
      expect(controller.flutterThemeMode, equals(ThemeMode.dark));

      // Set to light mode
      await controller.setThemeMode('light');
      expect(controller.themeMode, equals('light'));
      expect(controller.isLightMode, isTrue);
      expect(controller.isDarkMode, isFalse);
      expect(controller.flutterThemeMode, equals(ThemeMode.light));

      // Toggle back to dark
      await controller.toggleThemeMode();
      expect(controller.themeMode, equals('dark'));
      expect(controller.isDarkMode, isTrue);

      // Set to system
      await controller.setThemeMode('system');
      expect(controller.flutterThemeMode, equals(ThemeMode.system));
    });

    test(
      'manages custom songbook feeds and batch-records installed catalog versions',
      () async {
        final controller = SettingsController();
        await controller.initialize(customDirectory: tempDir);

        const feed = SongbookFeedSource(
          id: 'feed_1',
          name: 'Grace Church',
          manifestUrl: 'https://grace.example/manifest.json',
        );
        await controller.addCustomSongbookFeed(feed);
        expect(controller.settings.customSongbookFeeds, equals([feed]));

        // Toggle disabled
        await controller.toggleCustomSongbookFeed('feed_1', false);
        expect(controller.settings.customSongbookFeeds.first.enabled, isFalse);

        // Single version record & removal
        await controller.recordInstalledSongbookVersion('sb_a', '1.0.0');
        expect(
          controller.settings.installedSongbookCatalogVersions['sb_a'],
          equals('1.0.0'),
        );
        await controller.removeInstalledSongbookVersion('sb_a');
        expect(
          controller.settings.installedSongbookCatalogVersions.containsKey('sb_a'),
          isFalse,
        );

        // Batch record notifies listeners once and persists all entries
        int notifyCount = 0;
        controller.addListener(() => notifyCount++);
        await controller.recordInstalledSongbookVersions({
          'sb_1': '1.0.0',
          'sb_2': '2.3.1',
        });
        expect(notifyCount, equals(1));
        expect(
          controller.settings.installedSongbookCatalogVersions,
          equals({'sb_1': '1.0.0', 'sb_2': '2.3.1'}),
        );

        // Remove feed
        await controller.removeCustomSongbookFeed('feed_1');
        expect(controller.settings.customSongbookFeeds, isEmpty);

        // Reload from disk to verify persistence
        final reloaded = SettingsController();
        await reloaded.initialize(customDirectory: tempDir);
        expect(reloaded.settings.customSongbookFeeds, isEmpty);
        expect(
          reloaded.settings.installedSongbookCatalogVersions,
          equals({'sb_1': '1.0.0', 'sb_2': '2.3.1'}),
        );
      },
    );
  });

  group('SettingsDialog Widget Tests', () {
    testWidgets('renders all preference tabs and applies changes', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final displayManager = DisplayManager();
      const mon1 = DisplayInfo(id: 'm1', name: 'Operator', size: Size(1920, 1080), isPrimary: true);
      const mon2 = DisplayInfo(id: 'm2', name: 'Sanctuary Projector', size: Size(1920, 1080), isPrimary: false);
      displayManager.setMockDisplays([mon1, mon2]);

      final controller = SettingsController(
        displayManager: displayManager,
        broadcastAddressDiscovery: () async => ['192.168.1.25'],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  SettingsDialog.show(
                    context: context,
                    settingsController: controller,
                    displayManager: displayManager,
                  );
                },
                child: const Text('Open Settings'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();

      expect(find.text('STUDIO PREFERENCES & TUNING'), findsOneWidget);
      expect(find.text('Performance'), findsOneWidget);
      expect(find.text('Projection'), findsOneWidget);
      expect(find.text('Broadcast'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      // Toggle Eco Mode switch in Performance tab
      final ecoSwitch = find.byType(Switch).first;
      await tester.tap(ecoSwitch);
      await tester.pump();

      // Tap Projection tab
      await tester.tap(find.text('Projection'));
      await tester.pumpAndSettle();

      expect(find.text('Target Sanctuary Display'), findsOneWidget);
      expect(find.textContaining('Overscan Margins'), findsOneWidget);

      // Tap Broadcast tab
      await tester.tap(find.text('Broadcast'));
      await tester.pumpAndSettle();

      expect(find.text('OBS Studio Lower-Third URL'), findsOneWidget);
      expect(find.text('http://192.168.1.25:7777/overlay'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Stage Confidence Monitor URL'),
        120,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(find.text('Stage Confidence Monitor URL'), findsOneWidget);

      // Tap Appearance tab
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();

      expect(find.text('STUDIO THEME & COLOR SCHEME'), findsOneWidget);
      expect(find.text('Light Mode'), findsOneWidget);
      expect(find.text('Sanctuary Dark'), findsOneWidget);
      expect(find.text('Sanctuary Light'), findsOneWidget);
      expect(find.text('Follow System'), findsOneWidget);

      // Tap Light Mode card
      await tester.tap(find.text('Sanctuary Light'));
      await tester.pumpAndSettle();

      expect(controller.isLightMode, isTrue);

      // Save & Apply
      await tester.tap(find.text('Save & Apply'));
      await tester.pumpAndSettle();

      expect(find.text('STUDIO PREFERENCES & TUNING'), findsNothing);
      expect(controller.isEcoMode, isTrue);
      expect(controller.isLightMode, isTrue);
    });
  });
}
