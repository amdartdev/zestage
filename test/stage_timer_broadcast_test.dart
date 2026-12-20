import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/models/broadcast_packet.dart';
import 'package:zestage/broadcast/server/web_templates/stage_template.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/studio_ui/components/canvas/studio_monitors.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LiveBroadcastPacket Serialization with Milestone 10 Fields', () {
    test('slideUpdate serializes speakerNotes, template, and progressive reveal state', () {
      const slide = ProjectionSlide(
        id: 'sermon_slide_01',
        category: SlideCategory.presentation,
        template: SlideTemplate.headingBullets,
        header: 'Point 1: Walking by Faith',
        subHeader: 'Living in Victory',
        body: 'Trust God unconditionally\nWalk in holiness',
        secondaryBody: 'Contextual notes',
        footer: 'Pastor John • Part 1',
        speakerNotes: 'CONFIDENTIAL: Remember to pause for 5 seconds after reading the main point.',
        bullets: ['Trust God unconditionally', 'Walk in holiness'],
        visibleStep: 1,
        totalSteps: 2,
        isProgressiveReveal: true,
      );

      final packet = LiveBroadcastPacket.slideUpdate(
        sequence: 15,
        slide: slide,
        screenState: ScreenDisplayState.displayed,
      );

      expect(packet.type, equals(BroadcastPacketType.slideUpdate));
      expect(packet.sequence, equals(15));

      final json = packet.toJson();
      expect(json['type'], equals('SLIDE_UPDATE'));
      expect(json['sequence'], equals(15));
      expect(json['screenState'], equals('DISPLAYED'));

      final slideJson = json['slide'] as Map<String, dynamic>;
      expect(slideJson['id'], equals('sermon_slide_01'));
      expect(slideJson['template'], equals('heading_bullets'));
      expect(slideJson['subHeader'], equals('Living in Victory'));
      expect(slideJson['secondaryBody'], equals('Contextual notes'));
      expect(
        slideJson['speakerNotes'],
        equals(
          'CONFIDENTIAL: Remember to pause for 5 seconds after reading the main point.',
        ),
      );
      expect(
        slideJson['bullets'],
        equals(['Trust God unconditionally', 'Walk in holiness']),
      );
      expect(slideJson['visibleStep'], equals(1));
      expect(slideJson['totalSteps'], equals(2));
      expect(slideJson['isProgressiveReveal'], isTrue);

      // Deserialization roundtrip
      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.slideUpdate));
      expect(restored.sequence, equals(15));
      expect(restored.slide, isNotNull);
      expect(restored.slide!.id, equals('sermon_slide_01'));
      expect(restored.slide!.template, equals(SlideTemplate.headingBullets));
      expect(restored.slide!.speakerNotes, equals(slide.speakerNotes));
      expect(restored.slide!.bullets, equals(slide.bullets));
      expect(restored.slide!.visibleStep, equals(1));
      expect(restored.slide!.totalSteps, equals(2));
      expect(restored.slide!.isProgressiveReveal, isTrue);
    });

    test('backward compatibility: deserializing legacy packet json without M10 fields works safely', () {
      final legacyJson = {
        'type': 'SLIDE_UPDATE',
        'sequence': 1,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'screenState': 'DISPLAYED',
        'slide': {
          'id': 'legacy_slide_1',
          'category': 'song',
          'header': 'Hymn #101',
          'body': 'Holy, Holy, Holy',
          'footer': 'Reginald Heber',
        },
      };

      final packet = LiveBroadcastPacket.fromJson(legacyJson);
      expect(packet.type, equals(BroadcastPacketType.slideUpdate));
      expect(packet.slide, isNotNull);
      expect(packet.slide!.id, equals('legacy_slide_1'));
      expect(packet.slide!.template, equals(SlideTemplate.titleSubtitle));
      expect(packet.slide!.speakerNotes, equals(''));
      expect(packet.slide!.bullets, isEmpty);
      expect(packet.slide!.visibleStep, equals(0));
      expect(packet.slide!.totalSteps, equals(0));
      expect(packet.slide!.isProgressiveReveal, isFalse);
    });
  });

  group('StageTimerState Model & Threshold Dynamics', () {
    test(
      'default constructor initializes standard 30m sermon timer parameters',
      () {
        const timer = StageTimerState();
        expect(timer.label, equals('Sermon'));
        expect(timer.totalSeconds, equals(1800)); // 30 minutes
        expect(timer.remainingSeconds, equals(1800));
        expect(timer.isRunning, isFalse);
        expect(timer.warningThresholdSeconds, equals(300)); // 5 minutes
        expect(timer.criticalThresholdSeconds, equals(60)); // 1 minute
        expect(timer.countUp, isFalse);
        expect(timer.isWarning, isFalse);
        expect(timer.isCritical, isFalse);
        expect(timer.isOvertime, isFalse);
      },
    );

    test('threshold status getters transition correctly (Normal -> Warning -> Critical -> Overtime)', () {
      // 1. Normal state: 10 minutes remaining
      const normalTimer = StageTimerState(remainingSeconds: 600);
      expect(normalTimer.isWarning, isFalse);
      expect(normalTimer.isCritical, isFalse);
      expect(normalTimer.isOvertime, isFalse);

      // 2. Warning state: 4 minutes remaining (<= 300s and > 60s)
      const warningTimer = StageTimerState(remainingSeconds: 240);
      expect(warningTimer.isWarning, isTrue);
      expect(warningTimer.isCritical, isFalse);
      expect(warningTimer.isOvertime, isFalse);

      // Boundary condition: exactly 300s
      const warningBoundaryTimer = StageTimerState(remainingSeconds: 300);
      expect(warningBoundaryTimer.isWarning, isTrue);

      // 3. Critical state: 45 seconds remaining (<= 60s and > 0)
      const criticalTimer = StageTimerState(remainingSeconds: 45);
      expect(criticalTimer.isWarning, isFalse);
      expect(criticalTimer.isCritical, isTrue);
      expect(criticalTimer.isOvertime, isFalse);

      // Boundary condition: exactly 60s
      const criticalBoundaryTimer = StageTimerState(remainingSeconds: 60);
      expect(criticalBoundaryTimer.isCritical, isTrue);

      // 4. Overtime state: 0 seconds
      const zeroTimer = StageTimerState(remainingSeconds: 0);
      expect(zeroTimer.isWarning, isFalse);
      expect(zeroTimer.isCritical, isFalse);
      expect(zeroTimer.isOvertime, isTrue);

      // Overtime negative: -30 seconds
      const negativeTimer = StageTimerState(remainingSeconds: -30);
      expect(negativeTimer.isOvertime, isTrue);
    });

    test('copyWith updates state cleanly during countdown ticks', () {
      const initial = StageTimerState(
        label: 'Worship',
        totalSeconds: 1200,
        remainingSeconds: 1200,
        isRunning: false,
      );

      final running = initial.copyWith(isRunning: true);
      expect(running.isRunning, isTrue);
      expect(running.label, equals('Worship'));

      final ticked = running.copyWith(remainingSeconds: 1199);
      expect(ticked.remainingSeconds, equals(1199));
      expect(ticked.totalSeconds, equals(1200));
    });

    test('toJson and fromJson full serialization roundtrip', () {
      const timer = StageTimerState(
        label: 'Communion',
        totalSeconds: 600,
        remainingSeconds: 150,
        isRunning: true,
        warningThresholdSeconds: 180,
        criticalThresholdSeconds: 45,
        countUp: false,
      );

      final json = timer.toJson();
      expect(json['label'], equals('Communion'));
      expect(json['totalSeconds'], equals(600));
      expect(json['remainingSeconds'], equals(150));
      expect(json['isRunning'], isTrue);
      expect(json['warningThresholdSeconds'], equals(180));
      expect(json['criticalThresholdSeconds'], equals(45));
      expect(json['isOvertime'], isFalse);

      final restored = StageTimerState.fromJson(json);
      expect(restored.label, equals('Communion'));
      expect(restored.totalSeconds, equals(600));
      expect(restored.remainingSeconds, equals(150));
      expect(restored.isRunning, isTrue);
      expect(restored.warningThresholdSeconds, equals(180));
      expect(restored.criticalThresholdSeconds, equals(45));
      expect(restored.countUp, isFalse);
    });
  });

  group('BroadcastPacketType.timerUpdate Wire Protocol', () {
    test(
      'wireName maps to TIMER_UPDATE and fromWire parses case-insensitively',
      () {
        expect(
          BroadcastPacketType.timerUpdate.wireName,
          equals('TIMER_UPDATE'),
        );
        expect(
          BroadcastPacketTypeWire.fromWire('TIMER_UPDATE'),
          equals(BroadcastPacketType.timerUpdate),
        );
        expect(
          BroadcastPacketTypeWire.fromWire('timer_update'),
          equals(BroadcastPacketType.timerUpdate),
        );
        expect(
          BroadcastPacketTypeWire.fromWire('timerUpdate'),
          equals(BroadcastPacketType.timerUpdate),
        );
      },
    );

    test('LiveBroadcastPacket with timerUpdate serializes StageTimerState', () {
      final packet = LiveBroadcastPacket(
        type: BroadcastPacketType.timerUpdate,
        sequence: 88,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        screenState: ScreenDisplayState.displayed,
        timer: const StageTimerState(
          label: 'Altar Call',
          totalSeconds: 900,
          remainingSeconds: 450,
          isRunning: true,
        ),
      );

      final json = packet.toJson();
      expect(json['type'], equals('TIMER_UPDATE'));
      expect(json['sequence'], equals(88));
      expect(json['timer'], isNotNull);
      expect(json['timer']['label'], equals('Altar Call'));
      expect(json['timer']['remainingSeconds'], equals(450));
      expect(json['timer']['isRunning'], isTrue);

      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.timerUpdate));
      expect(restored.timer, isNotNull);
      expect(restored.timer!.label, equals('Altar Call'));
      expect(restored.timer!.remainingSeconds, equals(450));
      expect(restored.timer!.isRunning, isTrue);
    });
  });

  group('Audience Canvas Privacy Guarantee vs Stage Streaming', () {
    testWidgets(
      'VirtualSlideCanvas displays header, body, footer and strictly withholds speakerNotes',
      (tester) async {
        const privateNotes =
            'SECRET PASTOR NOTES: DO NOT SHOW ON AUDIENCE PROJECTOR';
        const publicHeader = 'Audience Header Text';
        const publicBody = 'Audience Body Content';
        const publicFooter = 'Audience Footer Attribution';

        const slide = ProjectionSlide(
          id: 'privacy_test_slide',
          category: SlideCategory.presentation,
          header: publicHeader,
          body: publicBody,
          footer: publicFooter,
          speakerNotes: privateNotes,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 640,
                  height: 360,
                  child: VirtualSlideCanvas(
                    slide: slide,
                    typography: BroadcastTypographySpec.sanctuaryDefault,
                    layout: OutputLayoutConfig.widescreen16x9,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Verify audience text is rendered on the canvas
        expect(find.text(publicHeader.toUpperCase()), findsOneWidget);
        expect(find.text(publicBody), findsOneWidget);
        expect(find.text(publicFooter), findsOneWidget);

        // Strictly verify confidential speakerNotes are NOT rendered on the audience canvas
        expect(find.text(privateNotes), findsNothing);
        expect(find.textContaining('SECRET PASTOR NOTES'), findsNothing);
      },
    );

    test('LiveBroadcastPacket includes speakerNotes intended for Stage Confidence Monitor', () {
      const slide = ProjectionSlide(
        id: 'stage_sync_slide',
        category: SlideCategory.presentation,
        header: 'Point 1',
        body: 'Living Faith',
        footer: '',
        speakerNotes: 'Stage Monitor Note: Wrap up by 11:45 AM',
      );

      final packet = LiveBroadcastPacket.slideUpdate(
        sequence: 1,
        slide: slide,
        screenState: ScreenDisplayState.displayed,
      );

      final json = packet.toJson();
      final slideJson = json['slide'] as Map<String, dynamic>;
      expect(
        slideJson['speakerNotes'],
        equals('Stage Monitor Note: Wrap up by 11:45 AM'),
      );
    });
  });

  group('Stage Timer Modes, Live Speaker Notes & StageMonitorWorkspace', () {
    test(
      'StageTimerState supports stopwatch, count-to-time, and allowOvertime serialization',
      () {
        const stopwatch = StageTimerState(
          label: 'Worship',
          totalSeconds: 600,
          remainingSeconds: 120,
          countUp: true,
          allowOvertime: false,
        );
        expect(stopwatch.isWarning, isFalse);
        expect(stopwatch.isCritical, isFalse);
        expect(stopwatch.isOvertime, isFalse);
        expect(stopwatch.remainingFraction, closeTo(0.2, 0.001));

        final target = DateTime.now().add(const Duration(minutes: 15));
        final countTo = StageTimerState(
          label: 'Pre-Service',
          totalSeconds: 900,
          remainingSeconds: 900,
          targetTimeIso: target.toIso8601String(),
          allowOvertime: false,
        );
        expect(countTo.isCountToTime, isTrue);

        final restored = StageTimerState.fromJson(countTo.toJson());
        expect(restored.allowOvertime, isFalse);
        expect(restored.targetTimeIso, equals(target.toIso8601String()));
        expect(restored.isCountToTime, isTrue);
      },
    );

    test(
      'BroadcastHub timer modes, nudges, and live speaker-note updates work cleanly',
      () {
        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'slide_live_1',
            category: SlideCategory.presentation,
            header: 'Sermon Point 1',
            body: 'Walk by faith',
            footer: '',
            speakerNotes: 'Initial note',
          ),
        );
        addTearDown(hub.dispose);

        hub.setTimerPreset(20, label: 'Sermon');
        expect(hub.timerState.totalSeconds, equals(1200));
        expect(hub.timerState.remainingSeconds, equals(1200));

        hub.adjustTimer(60);
        expect(hub.timerState.remainingSeconds, equals(1260));
        expect(hub.timerState.totalSeconds, equals(1260));

        hub.adjustTimer(-120);
        expect(hub.timerState.remainingSeconds, equals(1140));

        hub.setTimerMode(countUp: true, label: 'Worship');
        expect(hub.timerState.countUp, isTrue);
        expect(hub.timerState.remainingSeconds, equals(0));
        expect(hub.timerState.label, equals('Worship'));

        final target = DateTime.now().add(const Duration(minutes: 10));
        hub.setCountToTime(target, label: 'Service Start', autoStart: false);
        expect(hub.timerState.isCountToTime, isTrue);
        expect(hub.timerState.label, equals('Service Start'));

        hub.updateLiveSpeakerNotes('Updated private note for pulpit');
        expect(
          hub.liveSlide.speakerNotes,
          equals('Updated private note for pulpit'),
        );
      },
    );

    test(
      'StageWebTemplate includes Pulpit/Musician/Timer modes, chord transposition, and progressive bullets',
      () {
        expect(StageWebTemplate.html, contains("setMode('pulpit')"));
        expect(StageWebTemplate.html, contains("setMode('musician')"));
        expect(StageWebTemplate.html, contains("setMode('timer')"));
        expect(StageWebTemplate.html, contains('transposeChord'));
        expect(StageWebTemplate.html, contains('bullet-item'));
        expect(StageWebTemplate.html, contains('timerProgressFill'));
      },
    );

    testWidgets(
      'StageMonitorWorkspace controls timer nudges, modes, and inline live speaker notes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'stage_ui_slide',
            category: SlideCategory.presentation,
            header: 'Sunday Message',
            body: 'Grace upon grace',
            footer: '',
            speakerNotes: 'Original pulpit note',
          ),
        );
        addTearDown(hub.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: hub,
                builder: (context, _) => StageMonitorWorkspace(
                  hub: hub,
                  port: 7777,
                  host: 'booth.local',
                  step: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Stage Clock & Countdown Timer'), findsOneWidget);
        expect(find.text('Original pulpit note'), findsOneWidget);

        // Nudge timer +1m from default 30:00 -> 31:00
        await tester.tap(find.text('+1m'));
        await tester.pumpAndSettle();
        expect(hub.timerState.remainingSeconds, equals(1860));

        // Switch to Stopwatch mode
        await tester.tap(find.text('Stopwatch'));
        await tester.pumpAndSettle();
        expect(hub.timerState.countUp, isTrue);
        expect(hub.timerState.remainingSeconds, equals(0));

        // Edit live speaker notes inline
        await tester.tap(find.text('Edit Live'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Private notes synced only to /stage...',
          ),
          'Wrap up before communion',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(hub.liveSlide.speakerNotes, equals('Wrap up before communion'));
        expect(find.text('Wrap up before communion'), findsOneWidget);

        final clipboard = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        final copy = find.text('Copy Stage URL');
        await tester.ensureVisible(copy);
        await tester.tap(copy);
        await tester.pump();
        expect(clipboard, ['http://booth.local:7777/stage']);
        expect(
          find.textContaining('http://booth.local:7777/stage'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 2));
      },
    );
  });
}
