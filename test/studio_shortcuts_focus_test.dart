import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';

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

    bool isTextInputFocused() {
      final focus = FocusManager.instance.primaryFocus;
      if (focus == null) return false;
      final context = focus.context;
      if (context == null) return false;
      if (context.widget is EditableText) return true;
      return context.findAncestorWidgetOfExactType<EditableText>() != null;
    }

    void handleStudioAction(StudioActionIntent intent) {
      if (isTextInputFocused()) {
        final keys = HardwareKeyboard.instance;
        final hasModifier =
            keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed;
        if (!hasModifier) {
          return; // Suppress unguarded single key while typing
        }
      }
      dispatchedActions.add(intent.action);
    }

    Widget buildTestHarness() {
      return MaterialApp(
        home: Scaffold(
          body: Shortcuts(
            shortcuts: controller.buildShortcutsMap(isMacOS: false),
            child: Actions(
              actions: {
                StudioActionIntent: CallbackAction<StudioActionIntent>(
                  onInvoke: (intent) {
                    handleStudioAction(intent);
                    return null;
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
        'suppresses single-key action when text field is actively focused',
        (tester) async {
      await tester.pumpWidget(buildTestHarness());
      await tester.pumpAndSettle();

      // Focus the text field
      final textField = find.byType(TextField);
      await tester.tap(textField);
      await tester.pumpAndSettle();
      expect(isTextInputFocused(), isTrue);

      // Press 'B' key
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();

      // Should NOT have triggered blackout action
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
      expect(isTextInputFocused(), isTrue);

      // Press Ctrl+B (Bold formatting)
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Modified shortcut should execute safely!
      expect(dispatchedActions, contains(StudioAction.bold));
    });
  });
}
