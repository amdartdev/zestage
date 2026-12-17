import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/shortcuts/shortcut_binding.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';
import 'package:zestage/core/shortcuts/windows_global_hotkeys.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/studio_ui/workspaces/settings_shortcuts.dart';

void main() {
  test('maps bare, modified, and layout-dependent shortcuts', () {
    expect(
      windowsHotkeyFor(
        const ShortcutBinding.primary(LogicalKeyboardKey.f9, shift: true),
      ),
      (key: 0x78, modifiers: 0x06, character: false),
    );
    expect(
      windowsHotkeyFor(const ShortcutBinding.single(LogicalKeyboardKey.space)),
      (key: 0x20, modifiers: 0, character: false),
    );
    expect(
      windowsHotkeyFor(const ShortcutBinding.single(LogicalKeyboardKey.keyB)),
      (key: 0x42, modifiers: 0, character: false),
    );
    expect(
      windowsHotkeyFor(
        const ShortcutBinding(trigger: LogicalKeyboardKey.keyA, meta: true),
      ),
      (key: 0x41, modifiers: 0x08, character: false),
    );
    expect(
      windowsHotkeyFor(
        const ShortcutBinding(trigger: LogicalKeyboardKey.keyA, shift: true),
      ),
      (key: 0x41, modifiers: 0x04, character: false),
    );
    expect(
      windowsHotkeyFor(const ShortcutBinding.single(LogicalKeyboardKey.comma)),
      (key: 0x2c, modifiers: 0, character: true),
    );
  });

  test(
    'conflicting alternate keeps the target primary and clears prior opt-in',
    () {
      final controller = ShortcutController();
      addTearDown(controller.dispose);
      controller.applyPreset(ShortcutPreset.proPresenterStyle);
      const target = StudioAction.nextSlide;
      const alternate = ShortcutBinding.single(LogicalKeyboardKey.f1);
      final fallback = controller.getBindings(target);
      controller.setBindings(StudioAction.logo, [
        alternate.withBackgroundEnabled(true),
      ]);
      controller.reassignBinding(target, alternate, replaceExisting: false);
      expect(controller.getBindings(target), [...fallback, alternate]);
      expect(controller.getBindings(StudioAction.blackout), isEmpty);
      expect(controller.getBindings(StudioAction.logo), isEmpty);
    },
  );

  test(
    'primary conflict swap exchanges the exact alternate with its owner',
    () {
      final controller = ShortcutController();
      addTearDown(controller.dispose);
      const alternate = ShortcutBinding.single(LogicalKeyboardKey.f9);
      const owner = StudioAction.freeze;
      const target = StudioAction.blackout;
      final previousTarget = controller.getPrimaryBinding(target);
      final ownerPrimary = controller.getPrimaryBinding(owner)!;
      controller.setBindings(owner, [
        ownerPrimary,
        alternate.withBackgroundEnabled(true),
      ]);
      controller.swapBindings(target, owner, conflictingBinding: alternate);
      expect(controller.getBindings(target), [alternate]);
      expect(controller.getBindings(owner), [ownerPrimary, previousTarget]);
    },
  );

  testWidgets(
    'alternate conflict shows reassign and keeps the primary after clicking it',
    (tester) async {
      final controller = ShortcutController();
      addTearDown(controller.dispose);
      String? saved;
      await tester.binding.setSurfaceSize(const Size(1400, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SettingsShortcuts(
                heading: const Text('Shortcuts'),
                controller: controller,
                onSaved: (value) => saved = value,
                onRecordingChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Live safety'));
      await tester.pumpAndSettle();
      final add = find.byTooltip(
        'Add alternate key for Blackout (Panic Screen)',
      );
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pumpAndSettle();
      expect(
        find.text('F is already used by Freeze Output Frame.'),
        findsOneWidget,
      );
      expect(find.text('Swap Keys'), findsNothing);
      final reassign = find.text('Reassign');
      await tester.ensureVisible(reassign);
      await tester.tap(reassign);
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(
        controller.getBindings(StudioAction.blackout).map((b) => b.trigger),
        [LogicalKeyboardKey.keyB, LogicalKeyboardKey.keyF],
      );
      expect(controller.getBindings(StudioAction.freeze), isEmpty);
      final globe = find.byTooltip(
        'Background shortcuts for Blackout (Panic Screen)',
      );
      await tester.tap(globe);
      await tester.pumpAndSettle();
      final alternate = find.byWidgetPredicate(
        (widget) =>
            widget is CheckedPopupMenuItem<ShortcutBinding> &&
            widget.value?.trigger == LogicalKeyboardKey.keyF,
      );
      await tester.tap(alternate);
      await tester.pumpAndSettle();
      expect(
        controller.getBindings(StudioAction.blackout).last.runInBackground,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.windows}),
  );

  test(
    'background opt-in persists with its binding and stays off by default',
    () {
      final controller = ShortcutController();
      addTearDown(controller.dispose);
      final binding = controller.getPrimaryBinding(
        StudioAction.toggleProjector,
      )!;
      expect(binding.runInBackground, isFalse);
      expect(binding.toJson(), isNot(contains('runInBackground')));
      final enabled = binding.withBackgroundEnabled(true);
      expect(binding.hasSameKeystroke(enabled), isTrue);
      controller.setBindings(StudioAction.toggleProjector, [enabled]);
      expect(controller.isAnyCustomized, isTrue);
      controller.addBinding(StudioAction.toggleProjector, binding);
      final restored = ShortcutController(
        initialRawJson: controller.toRawJson(),
      );
      addTearDown(restored.dispose);
      expect(restored.getBindings(StudioAction.toggleProjector), [enabled]);
      restored.swapBindings(
        StudioAction.toggleProjector,
        StudioAction.toggleNdi,
      );
      expect(
        restored.getPrimaryBinding(StudioAction.toggleNdi)?.runInBackground,
        isFalse,
      );
      restored.resetAllToDefaults();
      expect(restored.isAnyCustomized, isFalse);
    },
  );

  test(
    'reports registration conflicts and routes the current Windows binding',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('zestage/windows_global_hotkeys');
      const codec = StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final actions = <StudioAction>[];
      final controller = ShortcutController();
      final binding = const ShortcutBinding.single(LogicalKeyboardKey.keyB)
          .withBackgroundEnabled(true);
      int revision = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        revision = args['revision'] as int;
        final keys = args['keys'] as List;
        if (keys.isEmpty) return <int>[];
        expect(keys, [
          [0, 0x42, false],
        ]);
        return [0];
      });
      final hotkeys = WindowsGlobalHotkeys(controller, actions.add);
      addTearDown(() {
        hotkeys.dispose();
        controller.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      });

      controller.setBindings(StudioAction.openSettings, [binding]);
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.windowsHotkeyErrors.value[StudioAction.openSettings],
        contains('B'),
      );

      Future<void> send(String method, Map<String, Object> arguments) async {
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(MethodCall(method, arguments)),
          (_) {},
        );
      }

      await send('registrationChanged', {
        'revision': revision,
        'failed': <int>[],
      });
      expect(controller.windowsHotkeyErrors.value, isEmpty);
      await send('pressed', {'revision': revision, 'index': 0});
      expect(actions, [StudioAction.openSettings]);

      final oldRevision = revision;
      controller.clearBindings(StudioAction.openSettings);
      await Future<void>.delayed(Duration.zero);
      await send('pressed', {'revision': oldRevision, 'index': 0});
      expect(actions, [StudioAction.openSettings]);
    },
  );
}
