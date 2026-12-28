import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zestage/core/shortcuts/contextual_save_scope.dart';

void main() {
  setUp(() {
    ContextualSaveRegistry.instance.resetForTesting();
  });

  tearDown(() {
    ContextualSaveRegistry.instance.resetForTesting();
  });

  test('ContextualSaveRegistry follows LIFO order and falls back when empty', () {
    final registry = ContextualSaveRegistry.instance;
    final calls = <String>[];

    expect(registry.triggerActiveSave(), isFalse);

    final deckToken = Object();
    final modalToken = Object();
    registry.register(deckToken, () => calls.add('deck'));
    expect(registry.triggerActiveSave(), isTrue);
    expect(calls, ['deck']);

    // Modal opened on top takes priority over underlying workspace editor
    registry.register(modalToken, () => calls.add('song_modal'));
    expect(registry.triggerActiveSave(), isTrue);
    expect(calls, ['deck', 'song_modal']);

    // Closing modal restores underlying deck editor
    registry.unregister(modalToken);
    expect(registry.triggerActiveSave(), isTrue);
    expect(calls, ['deck', 'song_modal', 'deck']);

    // Leaving deck editor returns false so StudioShell saves the service plan
    registry.unregister(deckToken);
    expect(registry.triggerActiveSave(), isFalse);
  });

  testWidgets(
    'ContextualSaveScope registers while mounted and handles Ctrl+S in modal routes',
    (tester) async {
      final calls = <String>[];
      var showEditor = true;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => setState(() => showEditor = !showEditor),
                      child: const Text('Toggle'),
                    ),
                    if (showEditor)
                      ContextualSaveScope(
                        onSave: () => calls.add('modal_save'),
                        bindLocalShortcut: true,
                        child: const TextField(autofocus: true),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      expect(ContextualSaveRegistry.instance.hasActiveHandler, isTrue);

      // Ctrl+S triggers modal save even while TextField is focused
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(calls, ['modal_save']);

      // Triggering via registry also hits the active scope
      expect(ContextualSaveRegistry.instance.triggerActiveSave(), isTrue);
      expect(calls, ['modal_save', 'modal_save']);

      // Unmounting unregisters cleanly
      await tester.tap(find.text('Toggle'));
      await tester.pump();
      expect(ContextualSaveRegistry.instance.hasActiveHandler, isFalse);
      expect(ContextualSaveRegistry.instance.triggerActiveSave(), isFalse);
    },
  );
}
