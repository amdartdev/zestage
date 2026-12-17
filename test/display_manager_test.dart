import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/broadcast/projector_output_window.dart';
import 'package:zestage/domain/models/projection_slide.dart';

void main() {
  group('DisplayManager Unit Tests', () {
    test('computes overscan margins and bounding rect correctly', () {
      final manager = DisplayManager();
      const mockMonitor1 = DisplayInfo(
        id: 'mon_1',
        name: 'Operator Display',
        size: Size(1920, 1080),
        position: Offset.zero,
        isPrimary: true,
      );
      const mockMonitor2 = DisplayInfo(
        id: 'mon_2',
        name: 'Projector Sanctuary',
        size: Size(1920, 1080),
        position: Offset(1920, 0),
        isPrimary: false,
      );

      manager.setMockDisplays([mockMonitor1, mockMonitor2]);

      expect(manager.hasExternalDisplay, isTrue);
      expect(manager.primaryDisplay?.id, equals('mon_1'));
      expect(manager.targetProjectorDisplay?.id, equals('mon_2'));

      // Check default rect without overscan
      final rectNoOverscan = manager.targetProjectorRectWithOverscan;
      expect(rectNoOverscan, equals(const Rect.fromLTWH(1920, 0, 1920, 1080)));

      // Apply overscan margins
      manager.setOverscanMargins(
        const OverscanMargins(left: 20, top: 15, right: 20, bottom: 15),
      );
      final rectWithOverscan = manager.targetProjectorRectWithOverscan;
      expect(rectWithOverscan.left, equals(1940));
      expect(rectWithOverscan.top, equals(15));
      expect(rectWithOverscan.width, equals(1880));
      expect(rectWithOverscan.height, equals(1050));
    });

    test('manual selection overrides default target projector', () {
      final manager = DisplayManager();
      const mon1 = DisplayInfo(
        id: 'm1',
        name: 'Mon 1',
        size: Size(1920, 1080),
        isPrimary: true,
      );
      const mon2 = DisplayInfo(
        id: 'm2',
        name: 'Mon 2',
        size: Size(1920, 1080),
        isPrimary: false,
      );
      const mon3 = DisplayInfo(
        id: 'm3',
        name: 'Mon 3 Stage',
        size: Size(1280, 720),
        isPrimary: false,
      );

      manager.setMockDisplays([mon1, mon2, mon3]);
      expect(manager.targetProjectorDisplay?.id, equals('m2'));

      // Switch to mon3
      manager.selectProjectorDisplay('m3');
      expect(manager.targetProjectorDisplay?.id, equals('m3'));
    });

    test('toggles projector live state', () {
      final manager = DisplayManager();
      expect(manager.isProjectorLive, isFalse);

      manager.toggleProjectorLive();
      expect(manager.isProjectorLive, isTrue);

      manager.toggleProjectorLive();
      expect(manager.isProjectorLive, isFalse);
    });
  });

  group('ProjectorOutputView Widget Tests', () {
    testWidgets('renders slide canvas and reflects freeze state', (
      tester,
    ) async {
      const slide = ProjectionSlide(
        id: 'proj_slide_1',
        category: SlideCategory.bible,
        header: 'Matthew 5:14',
        body: 'Ye are the light of the world. A city that is set on an hill cannot be hid.',
        footer: 'King James Version',
      );

      final hub = BroadcastHub(initialSlide: slide);
      final manager = DisplayManager();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1280,
              height: 720,
              child: ProjectorOutputView(hub: hub, displayManager: manager),
            ),
          ),
        ),
      );

      expect(find.text('MATTHEW 5:14'), findsOneWidget);
      expect(find.text('FROZEN ON STAGE'), findsNothing);

      // Freeze output
      hub.setDisplayState(ScreenDisplayState.frozen);
      await tester.pump();
      expect(find.text('FROZEN ON STAGE'), findsOneWidget);
    });

    testWidgets('ProjectorWindowLauncher shows preview modal on demand', (
      tester,
    ) async {
      const slide = ProjectionSlide(
        id: 'proj_slide_2',
        category: SlideCategory.song,
        header: 'Great Are You Lord',
        body: 'It\'s Your breath in our lungs\nSo we pour out our praise',
        footer: 'All Sons & Daughters',
      );

      final hub = BroadcastHub(initialSlide: slide);
      final manager = DisplayManager();

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  ProjectorWindowLauncher.showPreviewDialog(
                    context: context,
                    hub: hub,
                    displayManager: manager,
                  );
                },
                child: const Text('Launch Preview'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Preview'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('PROJECTOR OUTPUT MONITOR'), findsOneWidget);
      expect(find.text('GREAT ARE YOU LORD'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('PROJECTOR OUTPUT MONITOR'), findsNothing);
    });
  });
}
