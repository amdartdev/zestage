import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/shortcuts/shortcut_binding.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';
import 'package:zestage/settings/ui/shortcuts_settings_tab.dart';

void main() {
  group('ShortcutsSettingsTab Widget Tests', () {
    late ShortcutController controller;
    String? savedJson;

    setUp(() {
      controller = ShortcutController();
      savedJson = null;
    });

    Widget buildTestWidget() {
      return MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ShortcutsSettingsTab(
            shortcutController: controller,
            onShortcutsSaved: (json) {
              savedJson = json;
            },
          ),
        ),
      );
    }

    testWidgets('renders category filter pills and action cards',
        (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Verify category pills are rendered
      expect(find.textContaining('All ('), findsOneWidget);
      for (final cat in StudioActionCategory.values) {
        expect(find.textContaining(cat.label), findsOneWidget);
      }

      // Verify some default action labels are displayed
      expect(find.text(StudioAction.nextSlide.label), findsOneWidget);
      expect(find.text(StudioAction.previousSlide.label), findsOneWidget);
      expect(find.text(StudioAction.blackout.label), findsOneWidget);
    });

    testWidgets('filters actions by category pill selection', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Tap on Panic & Playback Overrides category pill
      final panicPill = find.textContaining(StudioActionCategory.playback.label);
      expect(panicPill, findsOneWidget);
      await tester.tap(panicPill);
      await tester.pumpAndSettle();

      // Panic actions should be visible
      expect(find.text(StudioAction.blackout.label), findsOneWidget);
      expect(find.text(StudioAction.clearText.label), findsOneWidget);
      expect(find.text(StudioAction.freeze.label), findsOneWidget);
      expect(find.text(StudioAction.logo.label), findsOneWidget);

      // Navigation actions should NOT be visible
      expect(find.text(StudioAction.nextSlide.label), findsNothing);
      expect(find.text(StudioAction.previousSlide.label), findsNothing);
    });

    testWidgets('filters actions by search query', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Enter search query "spotlight"
      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'spotlight');
      await tester.pumpAndSettle();

      // Only Pastor Spotlight should match
      expect(find.text('Pastor Spotlight (Dim Others)'), findsOneWidget);
      expect(find.text('Blackout Screen'), findsNothing);
      expect(find.text('Next Slide'), findsNothing);
    });

    testWidgets('resets an individual customized action to default',
        (tester) async {
      // Customize blackout action
      controller.setBindings(StudioAction.blackout, const [
        ShortcutBinding.single(LogicalKeyboardKey.keyK),
      ]);
      expect(controller.isCustomized(StudioAction.blackout), isTrue);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Find the reset icon button by tooltip 'Reset to default'
      final resetBtn = find.byTooltip('Reset to default');
      expect(resetBtn, findsWidgets);

      await tester.tap(resetBtn.first);
      await tester.pumpAndSettle();

      // Should be restored to default (B)
      expect(controller.isCustomized(StudioAction.blackout), isFalse);
      expect(controller.getPrimaryBinding(StudioAction.blackout)?.trigger,
          LogicalKeyboardKey.keyB);
      expect(savedJson, isNotNull);
    });

    testWidgets('resets all actions to defaults via header button and dialog',
        (tester) async {
      // Customize multiple actions
      controller.setBindings(StudioAction.blackout, const []);
      controller.setBindings(StudioAction.nextSlide, const []);
      expect(controller.isAnyCustomized, isTrue);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Tap "Reset All" button in header
      final resetAllBtn = find.textContaining('Reset All');
      expect(resetAllBtn, findsOneWidget);
      await tester.tap(resetAllBtn);
      await tester.pumpAndSettle();

      // Confirm in the dialog
      final confirmBtn = find.widgetWithText(ElevatedButton, 'Reset All');
      expect(confirmBtn, findsOneWidget);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      // All should be reset and onShortcutsSaved invoked with null
      expect(controller.isAnyCustomized, isFalse);
      expect(savedJson, isNull);
    });
  });
}
