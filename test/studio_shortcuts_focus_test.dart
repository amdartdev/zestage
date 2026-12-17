import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/shortcuts/shortcut_binding.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';
import 'package:zestage/studio_ui/components/common/keyboard_shortcut_tag.dart';
import 'package:zestage/studio_ui/components/common/shortcut_cheatsheet_dialog.dart';

void main() {
  group('Studio Shortcuts Focus Guard & Action Dispatching', () {
    late ShortcutController controller;
    late List<StudioAction> dispatchedActions;
    late TextEditingController textController;

    setUp(() {
      controller = ShortcutController();
      dispatchedActions = [];
      textController = TextEditingController();
    });

    tearDown(() {
      textController.dispose();
      controller.dispose();
    });

    Widget buildTestHarness() {
      return MaterialApp(
        home: Scaffold(
          body: Shortcuts(
            shortcuts: controller.buildShortcutsMap(isMacOS: false),
            child: Actions(
              actions: {
                StudioActionIntent: FocusSafeStudioAction(
                  onInvokeAction: (intent) {
                    dispatchedActions.add(intent.action);
                  },
                ),
              },
              child: Focus(
                autofocus: true,
                child: Column(
                  children: [
                    const Text('Studio Canvas'),
                    TextField(
                      controller: textController,
                      decoration: const InputDecoration(hintText: 'Search...'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('triggers single-key action when text field is not focused',
        (tester) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      // Trigger 'B' key (Blackout default) without focusing text field
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();

      expect(dispatchedActions, contains(StudioAction.blackout));
    });

    testWidgets(
        'suppresses single-key action and does not consume key when text field is focused',
        (tester) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      // Focus the text field
      final textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pumpAndSettle();
      expect(FocusSafeStudioAction.isTextInputFocused(), isTrue);

      // Verify FocusSafeStudioAction.isEnabled returns false for unmodified key
      final action = FocusSafeStudioAction(onInvokeAction: (_) {});
      expect(
        action.isEnabled(const StudioActionIntent(StudioAction.blackout)),
        isFalse,
      );

      // Press 'B' key — should NOT trigger blackout
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();

      expect(dispatchedActions, isNot(contains(StudioAction.blackout)));
    });

    testWidgets(
        'allows modified shortcuts (Ctrl+B) even when text field is focused',
        (tester) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      // Focus the text field
      final textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pumpAndSettle();
      expect(FocusSafeStudioAction.isTextInputFocused(), isTrue);

      // Press Ctrl+B (Bold formatting)
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Modified shortcut should execute safely!
      expect(dispatchedActions, contains(StudioAction.bold));
    });

    testWidgets(
        'allows function key shortcuts (F5) even when text field is focused',
        (tester) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      // Focus the text field
      final textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pumpAndSettle();
      expect(FocusSafeStudioAction.isTextInputFocused(), isTrue);

      // Press F5 (Toggle Projector)
      await tester.sendKeyEvent(LogicalKeyboardKey.f5);
      await tester.pumpAndSettle();

      expect(dispatchedActions, contains(StudioAction.toggleProjector));
    });

    testWidgets(
      'KeyboardShortcutTag.forAction reacts live to controller updates and hides when unassigned',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: KeyboardShortcutTag.forAction(
                action: StudioAction.blackout,
                controller: controller,
                fallback: 'STALE',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('B'), findsOneWidget);

        controller.setBindings(StudioAction.blackout, [
          const ShortcutBinding.single(LogicalKeyboardKey.f1),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('F1'), findsOneWidget);

        controller.clearBindings(StudioAction.blackout);
        await tester.pumpAndSettle();
        expect(find.text('F1'), findsNothing);
        expect(find.text('STALE'), findsNothing);
      },
    );

    testWidgets(
      'ShortcutCheatsheetDialog displays live bindings and filters by query',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1000, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: ShortcutCheatsheetDialog(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Keyboard Shortcuts Cheat Sheet'), findsOneWidget);
        expect(find.text('Blackout (Panic Screen)'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Blackout');
        await tester.pumpAndSettle();
        expect(find.text('Blackout (Panic Screen)'), findsOneWidget);
        expect(find.text('Freeze Output Frame'), findsNothing);
      },
    );

    testWidgets(
      'panic shortcuts keep working after switching workspaces unmounts a focused widget',
      (tester) async {
        final scopeNode = FocusScopeNode();
        final rootNode = FocusNode();
        addTearDown(() {
          rootNode.dispose();
          scopeNode.dispose();
        });

        var showSettings = true;
        late StateSetter setHostState;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return Shortcuts(
                  shortcuts: controller.buildShortcutsMap(),
                  child: Actions(
                    actions: {
                      StudioActionIntent: FocusSafeStudioAction(
                        onInvokeAction: (intent) =>
                            dispatchedActions.add(intent.action),
                      ),
                    },
                    child: FocusScope(
                      node: scopeNode,
                      autofocus: true,
                      child: Focus(
                        focusNode: rootNode,
                        autofocus: true,
                        child: Scaffold(
                          body: showSettings
                              ? ElevatedButton(
                                  autofocus: true,
                                  onPressed: () {},
                                  child: const Text('Rebind Panic'),
                                )
                              : const Text('Live Workspace'),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Simulate clicking rebind button inside Settings, then navigating away
        await tester.tap(find.text('Rebind Panic'));
        await tester.pumpAndSettle();

        setHostState(() => showSettings = false);
        await tester.pumpAndSettle();

        // Press all 4 panic keys without clicking anything in the new workspace
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
        await tester.pumpAndSettle();

        expect(
          dispatchedActions,
          containsAllInOrder([
            StudioAction.blackout,
            StudioAction.clearText,
            StudioAction.freeze,
            StudioAction.logo,
          ]),
        );
      },
    );
  });
}
