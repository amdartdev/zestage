import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/core/updates/app_update_controller.dart';
import 'package:zestage/core/updates/app_update_models.dart';
import 'package:zestage/core/updates/app_update_service.dart';
import 'package:zestage/studio_ui/components/updates/update_available_dialog.dart';

class _FakeUpdateService extends AppUpdateService {
  final AppReleaseInfo? latest;
  final Object? error;

  _FakeUpdateService({this.latest, this.error});

  @override
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (error != null) throw error!;
    return latest;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SemanticVersion & GitHub Release parsing', () {
    test('compares semantic versions including build and pre-release tags', () {
      expect(
        SemanticVersion.tryParse('v1.1.1+14'),
        equals(SemanticVersion.tryParse('1.1.1')),
      );
      expect(
        SemanticVersion.tryParse('1.1.2')! > SemanticVersion.tryParse('1.1.1')!,
        isTrue,
      );
      expect(
        SemanticVersion.tryParse('1.2.0')! >
            SemanticVersion.tryParse('1.2.0-rc.1')!,
        isTrue,
      );
      expect(
        SemanticVersion.tryParse('1.1.0')! > SemanticVersion.tryParse('1.1.1')!,
        isFalse,
      );
    });

    test('extracts installer, portable ZIP, and SHA256SUMS assets from GitHub JSON', () {
      final info = AppReleaseInfo.tryFromGitHubJson({
        'tag_name': 'v1.2.0',
        'name': 'Zestage v1.2.0',
        'html_url': 'https://github.com/amdartdev/zestage/releases/tag/v1.2.0',
        'body': 'Added automatic updates and lower-third WebGL shaders.',
        'assets': [
          {
            'name': 'ZestageSetup-1.2.0-x64.exe',
            'browser_download_url':
                'https://github.com/amdartdev/zestage/releases/download/v1.2.0/ZestageSetup-1.2.0-x64.exe',
            'size': 26000000,
          },
          {
            'name': 'Zestage-1.2.0-windows-portable.zip',
            'browser_download_url':
                'https://github.com/amdartdev/zestage/releases/download/v1.2.0/Zestage-1.2.0-windows-portable.zip',
            'size': 25000000,
          },
          {
            'name': 'SHA256SUMS.txt',
            'browser_download_url':
                'https://github.com/amdartdev/zestage/releases/download/v1.2.0/SHA256SUMS.txt',
            'size': 256,
          },
        ],
      });

      expect(info, isNotNull);
      expect(info!.version, const SemanticVersion(1, 2, 0));
      expect(info.windowsInstallerAsset?.name, 'ZestageSetup-1.2.0-x64.exe');
      expect(
        info.windowsPortableAsset?.name,
        'Zestage-1.2.0-windows-portable.zip',
      );
      expect(info.checksumAsset?.name, 'SHA256SUMS.txt');
    });
  });

  group('SHA-256 verification & Windows handoff script', () {
    test('parses SHA256SUMS.txt and hashes local files deterministically', () async {
      final tempDir = await Directory.systemTemp.createTemp('zestage_upd_');
      addTearDown(() => tempDir.delete(recursive: true));

      final sample = File('${tempDir.path}${Platform.pathSeparator}ZestageSetup-1.2.0-x64.exe');
      await sample.writeAsString('zestage-release-binary');
      final digest = await AppUpdateService.computeFileSha256(sample);
      expect(digest, hasLength(64));

      final parsed = AppUpdateService.parseSha256Sums(
        '$digest  ZestageSetup-1.2.0-x64.exe\n# comment\n',
      );
      expect(parsed['zestagesetup-1.2.0-x64.exe'], digest);
    });

    test('builds silent installer and portable extraction scripts cleanly', () {
      final installedScript = AppUpdateService.buildWindowsUpdateScript(
        pid: 4242,
        downloadedFilePath: r'C:\Temp\ZestageSetup-1.2.0-x64.exe',
        installDir: r'C:\Users\Booth\AppData\Local\Programs\Zestage',
        executablePath:
            r'C:\Users\Booth\AppData\Local\Programs\Zestage\zestage.exe',
        portableMode: false,
      );
      expect(installedScript, contains('/SILENT'));
      expect(installedScript, contains('4242'));
      expect(installedScript, contains('Get-Process -Id'));
      expect(installedScript, contains('-WindowStyle Hidden'));

      final portableScript = AppUpdateService.buildWindowsUpdateScript(
        pid: 4242,
        downloadedFilePath: r'C:\Temp\Zestage-1.2.0-windows-portable.zip',
        installDir: r'D:\ZestagePortable',
        executablePath: r'D:\ZestagePortable\zestage.exe',
        portableMode: true,
      );
      expect(portableScript, contains('Expand-Archive'));
      expect(portableScript, contains(r'D:\ZestagePortable'));
    });
  });

  group('AppUpdateController & UpdateAvailableDialog', () {
    test('detects newer version, persists skippedVersion, and handles offline silently', () async {
      final tempDir = await Directory.systemTemp.createTemp('zestage_upd_ctrl_');
      addTearDown(() => tempDir.delete(recursive: true));

      final release = AppReleaseInfo(
        tagName: 'v1.2.0',
        version: const SemanticVersion(1, 2, 0),
        title: 'Zestage v1.2.0',
        releaseNotes: 'Performance and lower-third improvements.',
        htmlUrl: Uri.parse('https://github.com/amdartdev/zestage/releases/tag/v1.2.0'),
      );

      final controller = AppUpdateController(
        service: _FakeUpdateService(latest: release),
        currentVersion: '1.1.1',
      );
      await controller.initialize(customDirectory: tempDir);
      final found = await controller.checkForUpdates(silent: true);
      expect(found, isNotNull);
      expect(controller.shouldPromptUser, isTrue);

      await controller.skipVersion('1.2.0');
      expect(controller.shouldPromptUser, isFalse);
      controller.dispose();

      // Reloaded controller remembers skipped version
      final reloaded = AppUpdateController(
        service: _FakeUpdateService(latest: release),
        currentVersion: '1.1.1',
      );
      await reloaded.initialize(customDirectory: tempDir);
      await reloaded.checkForUpdates(silent: true);
      expect(reloaded.shouldPromptUser, isFalse);
      reloaded.dispose();

      // Silent check swallows offline errors
      final offline = AppUpdateController(
        service: _FakeUpdateService(error: const SocketException('offline')),
        currentVersion: '1.1.1',
      );
      expect(await offline.checkForUpdates(silent: true), isNull);
      expect(offline.state.phase, UpdatePhase.idle);
      offline.dispose();
    });

    testWidgets('UpdateAvailableDialog asks user permission before updating', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final release = AppReleaseInfo(
        tagName: 'v1.2.0',
        version: const SemanticVersion(1, 2, 0),
        title: 'Zestage v1.2.0',
        releaseNotes: '- WebGL lower-third shaders\n- Faster startup',
        htmlUrl: Uri.parse(
          'https://github.com/amdartdev/zestage/releases/tag/v1.2.0',
        ),
        windowsInstallerAsset: ReleaseAsset(
          name: 'ZestageSetup-1.2.0-x64.exe',
          downloadUrl: Uri.parse(
            'https://github.com/amdartdev/zestage/releases/download/v1.2.0/ZestageSetup-1.2.0-x64.exe',
          ),
          sizeBytes: 25 * 1024 * 1024,
        ),
      );
      final controller = AppUpdateController(
        service: _FakeUpdateService(latest: release),
        currentVersion: '1.1.1',
      );
      addTearDown(controller.dispose);
      await controller.checkForUpdates(silent: false);

      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => UpdateAvailableDialog.show(
                  context: ctx,
                  controller: controller,
                ),
                child: const Text('Show Update'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Update'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsOneWidget);
      expect(find.text('V1.1.1 → V1.2.0'), findsOneWidget);
      expect(find.text('Remind Me Later'), findsOneWidget);
      expect(find.text('Skip Version'), findsOneWidget);
      expect(
        find.text(Platform.isWindows ? 'Download & Install' : 'Open Release Page'),
        findsOneWidget,
      );

      await tester.tap(find.text('Remind Me Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update Available'), findsNothing);
    });
  });
}
