import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/studio_ui/components/common/studio_primitives.dart';
import 'package:zestage/studio_ui/components/navigation/studio_workspace_rail.dart';

import 'helpers/studio_test_harness.dart';

void main() {
  test(
    'Freeze survives other panic modes and holds the original cue and backdrop',
    () {
      final hub = BroadcastHub(initialSlide: StudioTestHarness.firstCue);
      addTearDown(hub.dispose);
      hub.setDisplayState(ScreenDisplayState.frozen);
      hub.setDisplayState(ScreenDisplayState.textCleared);
      hub.projectSlide(StudioTestHarness.nextCue);
      hub.setBackground(BackgroundSpec.warmGoldGlow);
      final originalTypography = hub.projectedTypography;
      final originalLayout = hub.projectedBroadcastLayout;
      hub.setTypography(originalTypography.copyWith(fontSize: 42));
      hub.setBroadcastLayout(OutputLayoutConfig.lyricsCentered);
      expect(hub.projectedTypography, originalTypography);
      expect(hub.projectedBroadcastLayout, originalLayout);
      expect(hub.displayState, ScreenDisplayState.textCleared);
      expect(hub.projectedSlide.id, StudioTestHarness.firstCue.id);
      expect(
        hub.projectedSlide.background,
        StudioTestHarness.firstCue.background,
      );
      hub.setDisplayState(ScreenDisplayState.blackScreen);
      expect(hub.displayState, ScreenDisplayState.blackScreen);
      hub.setDisplayState(ScreenDisplayState.logoScreen);
      expect(hub.isPanicActive(ScreenDisplayState.blackScreen), isFalse);
      expect(hub.displayState, ScreenDisplayState.logoScreen);
      hub.setDisplayState(ScreenDisplayState.logoScreen);
      expect(hub.displayState, ScreenDisplayState.textCleared);
      hub.setDisplayState(ScreenDisplayState.textCleared);
      expect(hub.displayState, ScreenDisplayState.frozen);
      hub.setDisplayState(ScreenDisplayState.frozen);
      expect(hub.projectedSlide.id, StudioTestHarness.nextCue.id);
      expect(hub.projectedTypography.fontSize, 42);
      expect(hub.projectedBroadcastLayout, OutputLayoutConfig.lyricsCentered);
    },
  );

  for (final size in const [Size(1440, 900), Size(1150, 768), Size(900, 720)]) {
    for (final theme in const [ThemeMode.dark, ThemeMode.light]) {
      testWidgets('All workspaces render at $size in ${theme.name}', (
        tester,
      ) async {
        final harness = StudioTestHarness(tester);
        tester.view.physicalSize = size;
        await tester.pumpWidget(harness.shell(theme));
        await tester.pump();
        for (final workspace in StudioWorkspace.values) {
          await tester.tap(find.byKey(ValueKey('workspace-${workspace.name}')));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: workspace.label);
          if (workspace == StudioWorkspace.stage) {
            expect(find.byType(DarkCalibratedMonitorScope), findsOneWidget);
          }
        }
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('Quick Jump opens from a focused input and Escape closes it', (
    tester,
  ) async {
    final harness = StudioTestHarness(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(harness.shell(ThemeMode.dark));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final dialog = find.byType(StudioDialogFrame);
    expect(dialog, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(dialog, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
