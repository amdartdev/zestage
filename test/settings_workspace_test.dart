import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/broadcast/server/local_broadcast_server.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/library/bible_translations_dialog.dart';
import 'package:zestage/studio_ui/workspaces/settings_workspace.dart';

import 'helpers/studio_test_harness.dart';

const _sections = [
  'Bible Versions',
  'Displays',
  'Broadcast',
  'Appearance & Performance',
  'Keyboard Shortcuts',
];

void main() {
  testWidgets(
    'workspace switches between five sections across the Windows layout matrix',
    (tester) async {
      final harness = StudioTestHarness(tester);
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        for (final size in const [
          Size(1440, 900),
          Size(1150, 768),
          Size(900, 720),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(harness.shell(mode));
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('workspace-settings')));
          await _pumpTransition(tester);
          final workspace = find.byType(SettingsWorkspace);
          expect(workspace, findsOneWidget);
          final narrow = tester.getSize(workspace).width <= 760;
          final first = tester.getTopLeft(_nav(_sections[0]));
          final second = tester.getTopLeft(_nav(_sections[1]));
          if (narrow) {
            expect(second.dx, greaterThan(first.dx));
            expect(second.dy, first.dy);
          } else {
            expect(second.dx, first.dx);
            expect(second.dy, greaterThan(first.dy));
          }
          expect(
            tester.getSize(_nav(_sections[0])).height,
            greaterThanOrEqualTo(44),
          );
          for (final (index, content) in [
            (0, 'Search by name or abbreviation'),
            (1, 'Projector margins'),
            (2, 'Local feeds'),
            (3, 'Projected text'),
            (4, 'Live safety'),
          ]) {
            await _select(tester, _sections[index]);
            final contentInWorkspace = find.descendant(
              of: workspace,
              matching: find.text(content),
            );
            expect(contentInWorkspace, findsWidgets);
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      }
    },
  );

  testWidgets(
    'single-column section navigation is keyboard reachable and scrolls',
    (tester) async {
      final fixture = _Fixture();
      await fixture.pump(tester, size: const Size(460, 620));
      final bibles = _nav('Bible Versions');
      final displays = _nav('Displays');
      expect(tester.getTopLeft(displays).dx, tester.getTopLeft(bibles).dx);
      expect(
        tester.getTopLeft(displays).dy,
        greaterThan(tester.getTopLeft(bibles).dy),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<TextButton>(),
        isNotNull,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final margins = find.text('Projector margins');
      expect(margins, findsOneWidget);
      await tester.ensureVisible(_field('Bottom'));
      await tester.pumpAndSettle();
      expect(_field('Bottom').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'display assignments update and margins keep the last valid value',
    (tester) async {
      final fixture = _Fixture();
      await fixture.pump(tester);
      await _select(tester, 'Displays');
      final projector = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Sanctuary projector',
      );
      final stage = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Stage confidence monitor',
      );
      await tester.tap(projector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Control room').last);
      await tester.pumpAndSettle();
      expect(fixture.displays.selectedProjectorDisplayId, 'control');
      await tester.tap(projector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatic').last);
      await tester.pumpAndSettle();
      expect(fixture.displays.selectedProjectorDisplayId, isNull);
      expect(fixture.displays.targetProjectorDisplay?.id, 'sanctuary');

      await tester.tap(stage);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sanctuary').last);
      await tester.pumpAndSettle();
      expect(fixture.settings.settings.stageDisplayId, 'sanctuary');
      fixture.displays.setMockDisplays([_Fixture.control]);
      await tester.pump();
      expect(find.text('Saved display unavailable'), findsOneWidget);
      await tester.tap(stage);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unassigned').last);
      await tester.pumpAndSettle();
      expect(fixture.settings.settings.stageDisplayId, isNull);

      await tester.enterText(_field('Top'), '120');
      await tester.enterText(_field('Right'), '0');
      await tester.pump();
      expect(fixture.displays.overscan.top, 120);
      expect(fixture.displays.overscan.right, 0);
      for (final invalid in ['121', '-1']) {
        await tester.enterText(_field('Top'), invalid);
        await tester.pump();
        expect(find.text('0–120 px'), findsOneWidget);
        expect(fixture.settings.overscanMargins.top, 120);
      }
    },
  );

  testWidgets(
    'broadcast validates and applies ports, keeps old URLs on failure, and copies feeds',
    (tester) async {
      final fixture = _Fixture();
      final clipboard = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await fixture.pump(tester);
      await _select(tester, 'Broadcast');
      final source = _field('Source name');
      final port = _field('Broadcast port');
      await tester.enterText(source, '  Sanctuary NDI  ');
      await tester.tap(port);
      await tester.pump();
      expect(fixture.settings.settings.ndiSourceName, 'Sanctuary NDI');
      await tester.tap(
        find.widgetWithText(SwitchListTile, 'Send transparency'),
      );
      await tester.pump();
      expect(fixture.settings.settings.ndiOutputMode, 'transparentLowerThird');
      final initialPort = fixture.settings.settings.broadcastPort;
      final apply = find.text('Apply');
      await tester.enterText(port, '1023');
      await tester.tap(apply);
      await tester.pump();
      expect(find.text('Enter a port from 1024 to 65535.'), findsOneWidget);
      expect(fixture.server.requestedPorts, isEmpty);
      await tester.enterText(port, '9100');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(fixture.server.requestedPorts, isEmpty);
      await tester.tap(apply);
      await tester.pump();
      expect(find.text('Applying…'), findsOneWidget);
      expect(fixture.server.requestedPorts, [9100]);
      expect(
        find.text('http://192.168.1.25:$initialPort/overlay'),
        findsOneWidget,
      );
      fixture.server.portResult.complete(false);
      await tester.pumpAndSettle();
      expect(find.text('Could not open broadcast port 9100.'), findsOneWidget);
      expect(fixture.settings.settings.broadcastPort, initialPort);
      expect(fixture.server.requestedPorts, [9100, initialPort]);
      expect(fixture.server.port, initialPort);
      expect(fixture.server.isRunning, isTrue);

      fixture.server.portResult = Completer<bool>();
      await tester.tap(apply);
      await tester.pump();
      fixture.server.portResult.complete(true);
      await tester.pumpAndSettle();
      expect(fixture.settings.settings.broadcastPort, 9100);
      expect(fixture.server.port, 9100);
      expect(find.text('http://192.168.1.25:9100/stage'), findsOneWidget);
      for (final label in ['OBS overlay', 'Stage feed']) {
        final copy = find.byTooltip('Copy $label URL');
        await tester.ensureVisible(copy);
        await tester.tap(copy);
        await tester.pump();
      }
      expect(clipboard, [
        'http://192.168.1.25:9100/overlay',
        'http://192.168.1.25:9100/stage',
      ]);
      expect(fixture.feedback, [
        'Copied OBS overlay URL',
        'Copied Stage feed URL',
      ]);
    },
  );

  testWidgets('broadcast host can use a detected IP, localhost or custom host', (
    tester,
  ) async {
    final fixture = _Fixture();
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await fixture.pump(tester);
    await _select(tester, 'Broadcast');
    await tester.pumpAndSettle();
    expect(find.text('http://192.168.1.25:7777/overlay'), findsOneWidget);
    expect(find.text('http://192.168.1.25:7777/stage'), findsOneWidget);

    Future<void> tap(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tap('Use localhost');
    expect(fixture.settings.settings.broadcastHost, 'localhost');
    expect(find.text('http://localhost:7777/stage'), findsOneWidget);
    final host = _field('Broadcast host');
    final copy = find.byTooltip('Copy Stage feed URL');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pump();
    expect(copied, ['http://localhost:7777/stage']);

    await tester.ensureVisible(host);
    await tester.enterText(host, 'http://invalid.local');
    await tap('Apply host');
    expect(find.text('Enter a valid IPv4 address or host name.'), findsOneWidget);
    expect(fixture.settings.settings.broadcastHost, 'localhost');

    await tester.enterText(host, 'booth.local');
    await tap('Apply host');
    expect(fixture.settings.settings.broadcastHost, 'booth.local');
    expect(find.text('http://booth.local:7777/overlay'), findsOneWidget);

    await tap('Automatic IP');
    expect(fixture.settings.settings.broadcastHost, isEmpty);
    expect(find.text('http://192.168.1.25:7777/stage'), findsOneWidget);
    final detected = find.byTooltip('Choose detected address');
    await tester.ensureVisible(detected);
    await tester.tap(detected);
    await tester.pumpAndSettle();
    await tap('10.0.0.12');
    expect(fixture.settings.settings.broadcastHost, '10.0.0.12');
    expect(find.text('http://10.0.0.12:7777/overlay'), findsOneWidget);
    expect(fixture.server.requestedPorts, isEmpty);
    expect(fixture.server.isRunning, isTrue);
  });

  testWidgets('Markdown output needs a destination and copies its path', (
    tester,
  ) async {
    final fixture = _Fixture();
    final clipboard = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await fixture.pump(tester, size: const Size(900, 720));
    await _select(tester, 'Broadcast');
    final toggle = find.widgetWithText(
      SwitchListTile,
      'Export live Bible and song text',
    );
    await tester.ensureVisible(toggle);
    expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
    expect(find.text('Markdown output is off.'), findsOneWidget);

    final destination = p.join(Directory.systemTemp.path, 'overlay.md');
    await fixture.settings.setMarkdownOutput(path: destination);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(fixture.settings.settings.markdownOutputEnabled, isTrue);
    expect(find.text('Waiting for a live Bible or song cue.'), findsOneWidget);
    final copy = find.byTooltip('Copy Markdown path');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pump();
    expect(clipboard, [destination]);
    expect(fixture.feedback, ['Copied Markdown path']);
  });

  testWidgets(
    'appearance updates the booth theme, projected text and Eco Mode',
    (tester) async {
      final fixture = _Fixture();
      await fixture.pump(tester);
      await _select(tester, 'Appearance & Performance');
      final theme = find.byType(DropdownButton<String>).first;
      for (final mode in ['Light', 'System', 'Dark']) {
        await tester.tap(theme);
        await tester.pumpAndSettle();
        await tester.tap(find.text(mode).last);
        await tester.pumpAndSettle();
        expect(fixture.settings.themeMode, mode.toLowerCase());
      }
      final slider = find.byType(Slider);
      tester.widget<Slider>(slider).onChanged!(3.2);
      await tester.pump();
      expect(find.text('3.2 px'), findsOneWidget);
      expect(fixture.settings.settings.outlineThickness, 3.2);
      final originalEco = fixture.settings.isEcoMode;
      await tester.tap(find.widgetWithText(SwitchListTile, 'Eco Mode'));
      await tester.pump();
      expect(fixture.settings.isEcoMode, !originalEco);
      final font = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Slide font',
      );
      tester.widget<DropdownButtonFormField<String>>(font).onChanged!(
        'Georgia',
      );
      await tester.pump();
      expect(fixture.settings.settings.defaultFontFamily, 'Georgia');
    },
  );

  testWidgets(
    'inline rebind intercepts keys, detects collisions, cancels, saves and resets',
    (tester) async {
      final harness = StudioTestHarness(tester);
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(harness.shell(ThemeMode.dark));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('workspace-settings')));
      await _pumpTransition(tester);
      await _select(tester, 'Keyboard Shortcuts');
      expect(find.text('Ctrl+K / ⌘K'), findsOneWidget);
      final row = find.byTooltip('Change Blackout (Panic Screen), currently B');
      await tester.tap(row);
      await tester.pump();
      expect(find.text('Press a key…'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(
        find.text('Ctrl+K is already used by Quick Jump.'),
        findsOneWidget,
      );
      expect(find.byType(SettingsWorkspace), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(
        find.text('Ctrl+S is already used by Save Active Service Plan.'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      expect(
        find.text('F is already used by Freeze Output Frame.'),
        findsOneWidget,
      );
      expect(harness.hub.isPanicActive(ScreenDisplayState.frozen), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Press a key…'), findsNothing);
      await tester.tap(row);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await _pumpTransition(tester);
      expect(
        find.byTooltip('Change Blackout (Panic Screen), currently Q'),
        findsOneWidget,
      );
      expect(
        harness.hub.isPanicActive(ScreenDisplayState.blackScreen),
        isFalse,
      );
      await tester.tap(find.text('Reset defaults'));
      await _pumpTransition(tester);
      expect(row, findsOneWidget);

      final workspace = tester.widget<SettingsWorkspace>(
        find.byType(SettingsWorkspace),
      );
      final present = find.byTooltip(
        'Change Present Active Slide, currently F8',
      );
      await tester.ensureVisible(present);
      await tester.pump();
      await tester.tap(present);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.f9);
      await tester.pump();
      final bindings = workspace.shortcutController.getBindings(
        StudioAction.presentLive,
      );
      expect(bindings.map((binding) => binding.trigger), [
        LogicalKeyboardKey.f9,
        LogicalKeyboardKey.enter,
      ]);
    },
  );

  for (final inDialog in [false, true]) {
    testWidgets(
      'catalog groups and filters languages in ${inDialog ? 'the dialog' : 'Settings'}',
      (tester) async {
        final fixture = _Fixture();
        fixture.bibles.otherCatalogVersions.addAll([
          _version('FRA', language: 'fr', languageName: 'French'),
          _version('RV', language: 'es', languageName: 'Spanish'),
        ]);
        await fixture.pump(tester, bibleDialog: inDialog);
        final filter = find.widgetWithText(
          DropdownButtonFormField<String>,
          'Language',
        );
        expect(filter, findsNothing);
        await tester.tap(find.text('Explore Catalog (3)'));
        await tester.pumpAndSettle();
        expect(find.text('All languages'), findsOneWidget);
        expect(find.text('French'), findsOneWidget);
        expect(find.text('Spanish'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('French')).dy,
          lessThan(tester.getTopLeft(find.text('Spanish')).dy),
        );
        expect(find.text('Spanish translation'), findsOneWidget);
        expect(find.text('RV translation'), findsOneWidget);
        await tester.tap(filter);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Spanish').last);
        await tester.pumpAndSettle();
        expect(find.text('FRA translation'), findsNothing);
        expect(find.text('Spanish translation'), findsOneWidget);
        expect(find.text('RV translation'), findsOneWidget);

        final search = _field('Search by name or abbreviation');
        await tester.enterText(search, 'RV');
        await tester.pump();
        expect(find.text('RV translation'), findsOneWidget);
        expect(find.text('Spanish translation'), findsNothing);
        await tester.enterText(search, 'FRA');
        await tester.pump();
        expect(find.text('No matching Bible versions'), findsOneWidget);
        await tester.tap(filter);
        await tester.pumpAndSettle();
        await tester.tap(find.text('All languages').last);
        await tester.pumpAndSettle();
        expect(find.text('FRA translation'), findsOneWidget);
        expect(find.text('Explore Catalog (3)'), findsOneWidget);
      },
    );

    testWidgets(
      'Bible version manager actions and guards work in ${inDialog ? 'the dialog' : 'Settings'}',
      (tester) async {
        final fixture = _Fixture();
        fixture.bibles.installed.addAll([
          for (final code in ['KJV', 'WEB', 'BSB', 'ASV']) _version(code),
        ]);
        await fixture.pump(tester, bibleDialog: inDialog);
        expect(find.byType(BibleVersionsManager), findsOneWidget);
        expect(find.text('Installed (4)'), findsOneWidget);
        expect(find.text('Explore Catalog (1)'), findsOneWidget);
        expect(find.text('Currently on air'), findsOneWidget);
        fixture.hub.setDisplayState(ScreenDisplayState.frozen);
        fixture.hub.projectSlide(
          StudioTestHarness.firstCue.copyWith(footer: 'WEB'),
        );
        await tester.pump();
        expect(find.text('Currently frozen on output'), findsOneWidget);
        expect(find.text('Currently on air'), findsOneWidget);
        final search = _field('Search by name or abbreviation');
        await tester.enterText(search, 'BSB translation');
        await tester.pump();
        expect(find.text('KJV translation'), findsNothing);
        await tester.tap(find.text('Use'));
        await tester.tap(find.text('Pin'));
        await tester.pumpAndSettle();
        expect(fixture.bibles.activeVersion?.id, 'BSB');
        expect(fixture.settings.settings.pinnedBibleVersions, ['BSB']);
        await fixture.settings.updateSettings(
          fixture.settings.settings.copyWith(
            pinnedBibleVersions: ['KJV', 'WEB', 'ASV'],
          ),
        );
        await tester.pump();
        expect(
          find.text('Pinned 3 of 3 for quick access in Live Studio'),
          findsOneWidget,
        );
        expect(find.text('Pin').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Pin'), warnIfMissed: false);
        await tester.pump();
        expect(fixture.settings.settings.pinnedBibleVersions, [
          'KJV',
          'WEB',
          'ASV',
        ]);
        await tester.tap(find.text('Remove'));
        await tester.pump();
        expect(find.text('Remove this version?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pump();
        expect(fixture.bibles.installed, hasLength(4));
        fixture.bibles.retainOnly('BSB');
        await tester.pump();
        expect(find.text('Last remaining installed version'), findsOneWidget);
        await tester.enterText(search, '');
        await tester.tap(find.text('Explore Catalog (1)'));
        await tester.pump();
        expect(find.text('Spanish translation'), findsOneWidget);
        await tester.tap(find.text('Download'));
        await tester.pumpAndSettle();
        expect(find.text('Installed (2)'), findsOneWidget);
      },
    );
  }
}

Finder _nav(String name) => find.widgetWithText(TextButton, name);
Finder _field(String label) => find.widgetWithText(TextField, label);

Future<void> _select(WidgetTester tester, String section) async {
  await tester.ensureVisible(_nav(section));
  await tester.tap(_nav(section));
  await _pumpTransition(tester);
}

Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

class _Fixture {
  _Fixture() {
    displays.setMockDisplays([control, sanctuary]);
    settings.attachDisplayManager(displays);
    addTearDown(displays.dispose);
    addTearDown(settings.dispose);
    addTearDown(shortcuts.dispose);
    addTearDown(hub.dispose);
    addTearDown(bibles.dispose);
  }

  static const control = DisplayInfo(
    id: 'control',
    name: 'Control room',
    size: Size(1920, 1080),
    isPrimary: true,
  );
  static const sanctuary = DisplayInfo(
    id: 'sanctuary',
    name: 'Sanctuary',
    size: Size(1920, 1080),
    isPrimary: false,
  );

  final settings = SettingsController(
    broadcastAddressDiscovery: () async => ['192.168.1.25', '10.0.0.12'],
  );
  final displays = DisplayManager();
  final shortcuts = ShortcutController();
  final server = _PortServer();
  late final hub = BroadcastHub(
    initialSlide: StudioTestHarness.firstCue,
    server: server,
  );
  final bibles = _BibleFixture();
  final feedback = <String>[];

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1120, 820),
    bool bibleDialog = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final Widget body;
    if (bibleDialog) {
      final database = AppDatabase.inMemory();
      addTearDown(database.close);
      body = BibleTranslationsDialog(
        bibleService: bibles,
        repository: LibraryRepository(database: database, bibleService: bibles),
        settings: settings,
        hub: hub,
      );
    } else {
      body = SettingsWorkspace(
        settingsController: settings,
        displayManager: displays,
        hub: hub,
        shortcutController: shortcuts,
        bibleService: bibles,
        onFeedback: feedback.add,
        onRecordingChanged: (_) {},
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: StudioTheme.darkTheme,
        home: Scaffold(body: body),
      ),
    );
    await tester.pumpAndSettle();
  }
}

class _PortServer extends LocalBroadcastServer {
  final requestedPorts = <int>[];
  var portResult = Completer<bool>();
  int? _runningPort = 7777;

  @override
  bool get isRunning => _runningPort != null;

  @override
  int get port => _runningPort!;

  @override
  Future<bool> start({int port = 7777, InternetAddress? address}) async {
    requestedPorts.add(port);
    if (port != 7777 && !await portResult.future) return false;
    _runningPort = port;
    return true;
  }

  @override
  Future<void> stop() async {
    _runningPort = null;
  }
}

class _BibleFixture extends BibleService {
  final installed = <BibleVersion>[];
  final otherCatalogVersions = <BibleVersion>[];
  final spanish = _version(
    'SPA',
    name: 'Spanish translation',
    language: 'es',
    languageName: 'Spanish',
  );
  BibleVersion? _active;

  @override
  List<BibleVersion> get installedVersions => installed;

  @override
  List<BibleMetadata> get allCatalogVersions => [
    for (final version in [...installed, spanish, ...otherCatalogVersions])
      version.metadata,
  ];

  @override
  BibleVersion? get activeVersion => _active;

  @override
  Future<BibleVersion?> loadAndActivateVersion(String versionIdOrAbbr) async {
    _active = installed.firstWhere((version) => version.id == versionIdOrAbbr);
    notifyListeners();
    return _active;
  }

  @override
  Future<BibleVersion> pinVersionOffline(
    String versionIdOrAbbr, {
    bool includeApocrypha = false,
  }) async {
    installed.add(spanish);
    notifyListeners();
    return spanish;
  }

  void retainOnly(String id) {
    installed.removeWhere((version) => version.id != id);
    notifyListeners();
  }
}

BibleVersion _version(
  String code, {
  String? name,
  String language = 'en',
  String languageName = 'English',
}) => BibleVersion(
  id: code,
  abbreviation: code,
  name: name ?? '$code translation',
  language: language,
  languageName: languageName,
  books: [],
);
