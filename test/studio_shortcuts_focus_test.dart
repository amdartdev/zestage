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
  });
}
