import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/rendering/layers/background_layer.dart';
import 'package:zestage/studio_ui/components/common/studio_primitives.dart';
import 'package:zestage/studio_ui/components/navigation/studio_workspace_rail.dart';

import 'helpers/studio_test_harness.dart';

void main() {
  testWidgets('Broadcast and OBS layout edits preserve uploaded media', (
    tester,
  ) async {
    final harness = StudioTestHarness(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(harness.shell(ThemeMode.dark));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('workspace-layouts')));
    await tester.pump();

    const image = BackgroundSpec(
      type: BackgroundType.imageFile,
      presetIdOrPath: 'uploaded.png',
    );
    const video = BackgroundSpec(
      type: BackgroundType.videoLoop,
      presetIdOrPath: 'uploaded.mp4',
    );

    for (final (overlay, background) in [(false, image), (true, video)]) {
      if (overlay) {
        await tester.tap(find.text('OBS Lower-Third Overlay'));
        await tester.pump();
      }
      harness.hub.setBackground(background);
      await tester.pump();
      final before = overlay
          ? harness.hub.projectedOverlayLayout
          : harness.hub.projectedBroadcastLayout;
      for (final label in [
        'Horizontal X',
        'Vertical Y',
        'Region Width',
        'Region Height',
        'Font Scale (%)',
      ]) {
        final field = find.widgetWithText(StudioSliderField, label);
        await tester.ensureVisible(field);
        await tester.pump();
        final slider = tester.widget<Slider>(
          find.descendant(of: field, matching: find.byType(Slider)),
        );
        final value = slider.value == slider.min ? slider.max : slider.min;
        slider.onChanged!(value);
        await tester.pump();
        final layout = overlay
            ? harness.hub.projectedOverlayLayout
            : harness.hub.projectedBroadcastLayout;
        final region = layout.regionBounds(SlideElement.body);
        final actual = switch (label) {
          'Horizontal X' => region.left,
          'Vertical Y' => region.top,
          'Region Width' => region.width,
          'Region Height' => region.height,
          _ => layout.bodySpec.fontSizeScale,
        };
        expect(actual, closeTo(value, 1e-9), reason: label);
        expect(harness.hub.projectedSlide.background, same(background));
      }
      final left = find.text('Left');
      await tester.ensureVisible(left);
      await tester.pump();
      await tester.tap(left);
      await tester.pump();
      final after = overlay
          ? harness.hub.projectedOverlayLayout
          : harness.hub.projectedBroadcastLayout;
      expect(after, isNot(before));
      expect(after.bodySpec.alignment, TextAlign.left);
      expect(after.hasRegionBounds, isTrue);
      expect(
        after.regionBounds(SlideElement.title),
        before.regionBounds(SlideElement.title),
      );
      expect(OutputLayoutConfig.fromJson(after.toJson()), after);
      expect(harness.hub.activeBackground, same(background));
      expect(harness.hub.projectedSlide.background, same(background));
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Clear removes the Program overlay on the first frame', (
    tester,
  ) async {
    final harness = StudioTestHarness(tester);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(harness.shell(ThemeMode.dark));
    await tester.pump();
    harness.hub.setBackground(BackgroundSpec.warmGoldGlow);
    await tester.pump();

    final clearedCanvases = find.byWidgetPredicate(
      (widget) =>
          widget is VirtualSlideCanvas &&
          widget.displayState == ScreenDisplayState.textCleared,
    );
    final clear = find.byKey(const ValueKey('panic-clearText'));
    await tester.tap(clear);
    await tester.pump();
    expect(clearedCanvases, findsWidgets);
    expect(
      find.descendant(
        of: clearedCanvases,
        matching: find.text(StudioTestHarness.firstCue.header),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: clearedCanvases,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is BackgroundLayer &&
              widget.background == BackgroundSpec.warmGoldGlow,
        ),
      ),
      findsWidgets,
    );
    expect(harness.hub.liveSlide.header, StudioTestHarness.firstCue.header);
    await tester.tap(clear);
    await tester.pump();
    expect(harness.hub.displayState, ScreenDisplayState.displayed);
    await tester.pumpWidget(const SizedBox());
  });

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
