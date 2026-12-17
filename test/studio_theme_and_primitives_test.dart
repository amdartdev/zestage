import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/studio_ui/components/common/keyboard_shortcut_tag.dart';
import 'package:zestage/studio_ui/components/common/studio_primitives.dart';
import 'package:zestage/studio_ui/components/common/studio_status_badge.dart';

import 'helpers/studio_test_harness.dart';
import 'helpers/studio_test_matchers.dart';

void main() {
  test('StudioPalette tokens match Dark/Light spec and lerp cleanly', () {
    expect(StudioPalette.dark.background, const Color(0xFF0A0D12));
    expect(StudioPalette.dark.panel, const Color(0xFF11161F));
    expect(StudioPalette.dark.card, const Color(0xFF171E2B));
    expect(StudioPalette.dark.accent, const Color(0xFFE8A33D));
    expect(StudioPalette.dark.live, const Color(0xFFEF4444));
    expect(StudioPalette.dark.telemetry, const Color(0xFF38BDF8));

    expect(StudioPalette.light.background, const Color(0xFFE8EBF1));
    expect(StudioPalette.light.panel, const Color(0xFFF4F6FA));
    expect(StudioPalette.light.card, const Color(0xFFFCFDFE));
    expect(StudioPalette.light.accent, const Color(0xFFA85E0A));
    expect(StudioPalette.light.live, const Color(0xFFC82D2D));
    expect(StudioPalette.light.telemetry, const Color(0xFF0B74A3));

    for (final t in const [0.0, 0.5, 1.0]) {
      final lerped = StudioPalette.dark.lerp(StudioPalette.light, t);
      expect(lerped, isA<StudioPalette>());
    }
  });

  testWidgets(
    'DarkCalibratedMonitorScope stays dark inside ThemeMode.light',
    (tester) async {
      await pumpStudioWidget(
        tester,
        const DarkCalibratedMonitorScope(
          child: SizedBox(key: ValueKey('monitor-inner')),
        ),
        themeMode: ThemeMode.light,
      );
      expectDarkCalibratedScope(tester, find.byKey(const ValueKey('monitor-inner')));
    },
  );

  testWidgets('StudioMotion.duration respects disableAnimations', (tester) async {
    Duration? normalDuration;
    Duration? reducedDuration;

    await pumpStudioWidget(
      tester,
      Builder(
        builder: (context) {
          normalDuration = StudioMotion.duration(context, StudioMotion.fade);
          return const SizedBox.shrink();
        },
      ),
      disableAnimations: false,
    );
    expect(normalDuration, StudioMotion.fade);

    await pumpStudioWidget(
      tester,
      Builder(
        builder: (context) {
          reducedDuration = StudioMotion.duration(context, StudioMotion.fade);
          return const SizedBox.shrink();
        },
      ),
      disableAnimations: true,
    );
    expect(reducedDuration, Duration.zero);
  });

  testWidgets(
    'MonitorFrame16x9 maintains 16:9 ratio and PanicOverlayLayer transitions cleanly',
    (tester) async {
      await pumpStudioWidget(
        tester,
        const SizedBox(
          width: 320,
          child: MonitorFrame16x9(
            tally: StudioColors.liveProgramRed,
            statusBadge: StudioStatusBadge(
              label: 'PGM LIVE',
              status: StudioBadgeStatus.live,
              showDot: true,
            ),
            child: PanicOverlayLayer(
              displayState: ScreenDisplayState.blackScreen,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byType(MonitorFrame16x9));
      expect(size.width / size.height, closeTo(16 / 9, 0.01));
      expect(find.text('PROJECTOR BLACKOUT'), findsOneWidget);
      expect(find.text('PGM LIVE'), findsOneWidget);
      expectNoRenderOverflow(tester);
    },
  );

  testWidgets(
    'StudioSegmentedControl updates selection cleanly with Sizer active',
    (tester) async {
      var selected = 'grid';
      await pumpStudioWidget(
        tester,
        StatefulBuilder(
          builder: (context, setState) => StudioSegmentedControl<String>(
            labels: const {'grid': 'Grid', 'list': 'List'},
            value: selected,
            onChanged: (value) => setState(() => selected = value),
          ),
        ),
      );
      await tester.tap(find.text('List'));
      await tester.pump();
      expect(selected, 'list');
      expectNoRenderOverflow(tester);
    },
  );

  testWidgets('StudioToastOverlay stacks and auto-dismisses without timer leaks', (
    tester,
  ) async {
    final toasts = await pumpStudioWidget(tester, const SizedBox.shrink());
    toasts.show('First toast');
    toasts.show('Second toast');
    await tester.pump();
    expect(find.text('First toast'), findsOneWidget);
    expect(find.text('Second toast'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2300));
    expect(find.text('First toast'), findsNothing);
    expect(find.text('Second toast'), findsNothing);
  });

  testWidgets('Shared surface primitives render without overflow and use tabular telemetry', (
    tester,
  ) async {
    var tapped = false;
    var dropdownValue = 'a';
    var tallyActive = false;

    await pumpStudioWidget(
      tester,
      SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StudioSectionHeader(
              title: 'Run of Show',
              subtitle: '3 items · 18 min',
              badge: StudioStatusBadge(
                label: 'LIVE',
                status: StudioBadgeStatus.live,
              ),
            ),
            const SizedBox(height: StudioSpacing.sm),
            StudioCapsule(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ZestageBrandMark(),
                  const SizedBox(width: StudioSpacing.sm),
                  StudioTallyButton(
                    label: 'OBS :7777',
                    active: tallyActive,
                    onPressed: () => tallyActive = !tallyActive,
                  ),
                  const SizedBox(width: StudioSpacing.sm),
                  const KeyboardShortcutTag('Ctrl+K'),
                ],
              ),
            ),
            const SizedBox(height: StudioSpacing.sm),
            StudioCard(
              tone: StudioCardTone.selected,
              onTap: () => tapped = true,
              child: const Text('Selected Cue Card'),
            ),
            const SizedBox(height: StudioSpacing.sm),
            StudioDropdown<String>(
              value: dropdownValue,
              items: const [
                DropdownMenuItem(value: 'a', child: Text('Option A')),
                DropdownMenuItem(value: 'b', child: Text('Option B')),
              ],
              onChanged: (value) {
                if (value != null) dropdownValue = value;
              },
            ),
            const SizedBox(height: StudioSpacing.sm),
            const StudioAlertBanner(
              label: 'BOOTH ALERT',
              message: '5 minutes remaining',
            ),
            const SizedBox(height: StudioSpacing.sm),
            const StudioEmptyState(
              icon: Icons.layers_outlined,
              title: 'No cues loaded',
              subtitle: 'Select an item from the Library.',
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Selected Cue Card'));
    await tester.pump();
    expect(tapped, isTrue);
    expectTabularFigures(tester, find.text('Ctrl+K'));
    expectTabularFigures(tester, find.text('3 items · 18 min'));
    expectNoRenderOverflow(tester);
  });
}
