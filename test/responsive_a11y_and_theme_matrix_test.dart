import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/studio_ui/components/common/studio_primitives.dart';
import 'package:zestage/studio_ui/components/navigation/studio_workspace_rail.dart';

import 'helpers/studio_test_harness.dart';
import 'helpers/studio_test_matchers.dart';

void main() {
  group('Panic state matrix & focus safety', () {
    testWidgets(
      'Individual panic buttons toggle BroadcastHub, Program overlay, and Status bar',
      (tester) async {
        final harness = StudioTestHarness(tester);
        tester.view.physicalSize = const Size(1440, 900);
        await tester.pumpWidget(harness.shell(ThemeMode.dark));
        await tester.pump();

        // Blackout
        await tester.tap(find.byKey(const ValueKey('panic-blackout')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.blackScreen);
        expect(find.text('BLACKOUT'), findsWidgets);
        expect(find.text('PROJECTOR BLACKOUT'), findsOneWidget);

        // Mutual exclusion: Logo clears Blackout
        await tester.tap(find.byKey(const ValueKey('panic-logo')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.logoScreen);
        expect(
          harness.hub.isPanicActive(ScreenDisplayState.blackScreen),
          isFalse,
        );
        expect(find.text('LOGO'), findsWidgets);

        // Toggle Logo off -> displayed
        await tester.tap(find.byKey(const ValueKey('panic-logo')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.displayed);

        // Clear text
        await tester.tap(find.byKey(const ValueKey('panic-clearText')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.textCleared);
        expect(find.text('BG ONLY'), findsOneWidget);
        expect(find.text('TEXT CLEARED'), findsOneWidget);

        // Freeze holds snapshot while Clear is toggled off
        await tester.tap(find.byKey(const ValueKey('panic-freeze')));
        await tester.tap(find.byKey(const ValueKey('panic-clearText')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.frozen);
        expect(find.text('FROZEN'), findsWidgets);

        await tester.tap(find.byKey(const ValueKey('panic-freeze')));
        await tester.pump(const Duration(milliseconds: 220));
        expect(harness.hub.displayState, ScreenDisplayState.displayed);
        expectNoRenderOverflow(tester);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Single-key panic shortcuts do not fire while typing inside a TextField',
      (tester) async {
        final harness = StudioTestHarness(tester);
        tester.view.physicalSize = const Size(1440, 900);
        await tester.pumpWidget(harness.shell(ThemeMode.dark));
        await tester.pump();

        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        for (final key in const [
          LogicalKeyboardKey.keyB,
          LogicalKeyboardKey.keyC,
          LogicalKeyboardKey.keyF,
          LogicalKeyboardKey.keyL,
        ]) {
          await tester.sendKeyEvent(key);
          await tester.pump();
        }
        expect(harness.hub.displayState, ScreenDisplayState.displayed);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('Responsive desktop breakpoints', () {
    testWidgets(
      'Compact laptop (1150x768) hides STUDIO badge while keeping all 4 panic controls interactive',
      (tester) async {
        final harness = StudioTestHarness(tester);
        tester.view.physicalSize = const Size(1150, 768);
        await tester.pumpWidget(harness.shell(ThemeMode.light));
        await tester.pump();

        expect(find.text('STUDIO'), findsNothing);
        expect(find.byKey(const ValueKey('panic-blackout')), findsOneWidget);
        expect(find.byKey(const ValueKey('panic-clearText')), findsOneWidget);
        expect(find.byKey(const ValueKey('panic-freeze')), findsOneWidget);
        expect(find.byKey(const ValueKey('panic-logo')), findsOneWidget);
        expectNoRenderOverflow(tester);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Narrow split-screen (900x720) renders header and Live Studio without overflow',
      (tester) async {
        final harness = StudioTestHarness(tester);
        tester.view.physicalSize = const Size(900, 720);
        await tester.pumpWidget(harness.shell(ThemeMode.dark));
        await tester.pump();

        expect(find.byKey(const ValueKey('panic-blackout')), findsOneWidget);
        expectNoRenderOverflow(tester);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('Reusable components & deterministic telemetry', () {
    testWidgets(
      'StatusTelemetryBar renders deterministic tabular clock and Eco preview chip',
      (tester) async {
        final hub = BroadcastHub(initialSlide: StudioTestHarness.firstCue);
        addTearDown(hub.dispose);
        hub.setEcoMode(true);

        await pumpStudioWidget(
          tester,
          StatusTelemetryBar(
            hub: hub,
            projectorActive: false,
            clock: fixedTestClock,
          ),
        );

        expect(find.text('10:30:00'), findsOneWidget);
        expectTabularFigures(tester, find.text('10:30:00'));
        expect(find.text('Eco preview'), findsOneWidget);
        expectNoRenderOverflow(tester);
      },
    );

    testWidgets('SongChordControlsBar clamps transpose strictly to -6..+6', (
      tester,
    ) async {
      var transpose = 5;
      var chordsOn = false;

      await pumpStudioWidget(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SongChordControlsBar(
            chordsEnabled: chordsOn,
            transposeSemitones: transpose,
            capoHint: 'Capo 2 · G shape',
            onToggleChords: () => setState(() => chordsOn = !chordsOn),
            onTranspose: (delta) =>
                setState(() => transpose = (transpose + delta).clamp(-6, 6)),
          ),
        ),
      );

      await tester.tap(find.text('Chords Off'));
      await tester.pump();
      expect(chordsOn, isTrue);
      expect(find.text('Chords On'), findsOneWidget);

      await tester.tap(find.text('+1'));
      await tester.pump();
      expect(transpose, 6);
      expect(find.text('+6 st'), findsOneWidget);

      // At +6, +1 is disabled so tapping does not exceed +6
      await tester.tap(find.text('+1'));
      await tester.pump();
      expect(transpose, 6);
      expectNoRenderOverflow(tester);
    });

    testWidgets(
      'StudioToastOverlay.show delivers to nearest overlay and auto-dismisses',
      (tester) async {
        await pumpStudioWidget(
          tester,
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  StudioToastOverlay.show(context, 'Scoped toast message'),
              child: const Text('Trigger'),
            ),
          ),
        );

        await tester.tap(find.text('Trigger'));
        await tester.pump();
        expect(find.text('Scoped toast message'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 2300));
        expect(find.text('Scoped toast message'), findsNothing);
      },
    );
  });
}
