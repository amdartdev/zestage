import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/display_manager.dart';
import 'package:zestage/broadcast/ndi/ndi_bindings.dart';
import 'package:zestage/broadcast/ndi/ndi_frame_capturer.dart';
import 'package:zestage/broadcast/ndi/ndi_sender_service.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/rendering/shaders/procedural_shader_manager.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/settings/ui/settings_dialog.dart';
import 'package:zestage/studio_ui/components/canvas/sanctuary_preview_canvas.dart';
import 'package:zestage/studio_ui/components/canvas/workspace_header.dart';
import 'package:zestage/studio_ui/controllers/slide_formatting_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Milestone 5: Native NDI FFI Bindings & C Struct Architecture', () {
    test('Candidate paths include NDI Tools runtime installations on Windows', () {
      final paths = RealNdiNativeAdapter.resolveCandidatePaths();
      expect(paths, isNotEmpty);
      if (Platform.isWindows) {
        expect(
          paths.any((p) => p.contains(r'NDI 6 Tools\Runtime\Processing.NDI.Lib.x64.dll')),
          isTrue,
        );
        expect(
          paths.any((p) => p.contains(r'NDI 5 Tools\Runtime\Processing.NDI.Lib.x64.dll')),
          isTrue,
        );
      }
    });

    test('NDI FourCC and frame format constants match NDI SDK specification', () {
      expect(NdiFourCC.rgba, equals(0x41424752));
      expect(NdiFourCC.bgra, equals(0x41524742));
      expect(NdiFourCC.uyvy, equals(0x59565955));
      expect(NdiFrameFormatType.progressive, equals(1));
      expect(NdiTimecode.synthesize, equals(0x7fffffffffffffff));
    });

    test('NDIlibVideoFrameV2 struct allocates in native memory and assigns fields', () {
      final pFrame = calloc<NDIlibVideoFrameV2>();
      try {
        pFrame.ref
          ..xres = 1920
          ..yres = 1080
          ..fourCC = NdiFourCC.rgba
          ..frameRateN = 60
          ..frameRateD = 1
          ..pictureAspectRatio = 16.0 / 9.0
          ..frameFormatType = NdiFrameFormatType.progressive
          ..timecode = NdiTimecode.synthesize
          ..lineStrideInBytes = 1920 * 4
          ..pMetadata = ffi.nullptr
          ..timestamp = 10002000;

        expect(pFrame.ref.xres, equals(1920));
        expect(pFrame.ref.yres, equals(1080));
        expect(pFrame.ref.fourCC, equals(NdiFourCC.rgba));
        expect(pFrame.ref.frameRateN, equals(60));
        expect(pFrame.ref.lineStrideInBytes, equals(7680));
      } finally {
        calloc.free(pFrame);
      }
    });

    test('NDIlibSendCreateV2 struct allocates and correctly holds UTF-8 native strings', () {
      final pCreate = calloc<NDIlibSendCreateV2>();
      final pName = 'Zestage Sanctuary Feed'.toNativeUtf8();
      try {
        pCreate.ref
          ..pNdiName = pName
          ..pGroups = ffi.nullptr.cast<Utf8>()
          ..clockVideo = true
          ..clockAudio = false;

        expect(pCreate.ref.pNdiName.toDartString(), equals('Zestage Sanctuary Feed'));
        expect(pCreate.ref.clockVideo, isTrue);
        expect(pCreate.ref.clockAudio, isFalse);
      } finally {
        calloc.free(pName);
        calloc.free(pCreate);
      }
    });

    test('RealNdiNativeAdapter operates in graceful fallback when runtime DLL is absent', () {
      final adapter = RealNdiNativeAdapter(
        customLibraryPath: 'non_existent_ndi_library_path_xyz.dll',
      );
      expect(adapter.isAvailable, isFalse);
      expect(adapter.loadError, isNotNull);
      expect(adapter.initialize(), isFalse);
      expect(adapter.getVersion(), isNull);
      expect(adapter.sendCreate(sourceName: 'Test'), equals(ffi.nullptr));
    });
  });

  group('Milestone 5: NdiVideoConfig & AppSettings NDI Configuration', () {
    test('NdiVideoConfig presets calculate exact buffer bytes and strides', () {
      const p1080 = NdiVideoConfig.p1080fps60FullScreen;
      expect(p1080.width, equals(1920));
      expect(p1080.height, equals(1080));
      expect(p1080.frameSizeBytes, equals(1920 * 1080 * 4)); // 8,294,400 bytes
      expect(p1080.lineStrideInBytes, equals(7680));
      expect(p1080.frameRateNumerator, equals(60));
      expect(p1080.outputMode, equals(NdiOutputMode.fullScreen));

      const p720 = NdiVideoConfig.p720fps30FullScreen;
      expect(p720.width, equals(1280));
      expect(p720.height, equals(720));
      expect(p720.frameSizeBytes, equals(1280 * 720 * 4)); // 3,686,400 bytes
      expect(p720.lineStrideInBytes, equals(5120));
      expect(p720.frameRateNumerator, equals(30));
    });

    test('AppSettings serializes and deserializes rich NDI broadcast properties', () {
      final original = AppSettings.defaults.copyWith(
        ndiEnabled: true,
        ndiSourceName: 'Main Stage Broadcast',
        ndiOutputMode: 'transparentLowerThird',
        ndiResolutionWidth: 1280,
        ndiResolutionHeight: 720,
        ndiFrameRate: 30,
      );

      final json = original.toJson();
      final roundtrip = AppSettings.fromJson(json);

      expect(roundtrip.ndiEnabled, isTrue);
      expect(roundtrip.ndiSourceName, equals('Main Stage Broadcast'));
      expect(roundtrip.ndiOutputMode, equals('transparentLowerThird'));
      expect(roundtrip.ndiResolutionWidth, equals(1280));
      expect(roundtrip.ndiResolutionHeight, equals(720));
      expect(roundtrip.ndiFrameRate, equals(30));
    });
  });

  group('Milestone 5: NdiSenderService Zero-Jank Double Buffering & Streaming Pipeline', () {
    late MockNdiNativeAdapter mockAdapter;
    late NdiSenderService service;

    setUp(() {
      mockAdapter = MockNdiNativeAdapter(
        available: true,
        mockVersion: 'NDI 6.0.0 (Mock Engine)',
      );
      service = NdiSenderService(
        adapter: mockAdapter,
        config: NdiVideoConfig.p1080fps60FullScreen,
        sourceName: 'Zestage Test Stream',
        keepAliveInterval: const Duration(milliseconds: 100),
      );
    });

    tearDown(() async {
      await service.stop();
      service.dispose();
    });

    test('Fails gracefully when NDI runtime is unavailable', () async {
      final unavailableAdapter = MockNdiNativeAdapter(available: false);
      final unavailService = NdiSenderService(adapter: unavailableAdapter);

      final started = await unavailService.start();
      expect(started, isFalse);
      expect(unavailService.status, equals(NdiSenderStatus.runtimeNotAvailable));
      expect(unavailService.lastError, contains('Simulated missing NDI runtime'));
    });

    test('Starts stream, invokes NDI SDK lifecycle, and allocates double buffers', () async {
      final started = await service.start();
      expect(started, isTrue);
      expect(service.status, equals(NdiSenderStatus.running));
      expect(service.isRunning, isTrue);
      expect(mockAdapter.initializeCount, equals(1));
      expect(mockAdapter.sendCreateCount, equals(1));
      expect(mockAdapter.lastCreatedSourceName, equals('Zestage Test Stream'));
    });

    test('Transmits 1080p RGBA frames, alternates double buffers, and records frame metrics', () async {
      await service.start();

      final frameSize = service.config.frameSizeBytes;
      final dummyFrame1 = Uint8List(frameSize);
      dummyFrame1[0] = 255; // Red channel
      dummyFrame1[3] = 255; // Alpha channel

      final dummyFrame2 = Uint8List(frameSize);
      dummyFrame2[1] = 255; // Green channel
      dummyFrame2[3] = 255; // Alpha channel

      // Frame 1
      final sent1 = service.sendRgbaFrame(dummyFrame1);
      expect(sent1, isTrue);
      expect(service.totalFramesSent, equals(1));
      expect(mockAdapter.sendVideoAsyncCount, equals(1));
      final frame1Snapshot = mockAdapter.sentFrames.last;
      expect(frame1Snapshot.xres, equals(1920));
      expect(frame1Snapshot.yres, equals(1080));
      expect(frame1Snapshot.fourCC, equals(NdiFourCC.rgba));
      expect(frame1Snapshot.lineStrideInBytes, equals(7680));

      // Frame 2: Must toggle to alternate native memory buffer
      final sent2 = service.sendRgbaFrame(dummyFrame2);
      expect(sent2, isTrue);
      expect(service.totalFramesSent, equals(2));
      expect(mockAdapter.sendVideoAsyncCount, equals(2));
      final frame2Snapshot = mockAdapter.sentFrames.last;

      // Verify double-buffering: buffer addresses must be distinct!
      expect(
        frame1Snapshot.bufferAddress,
        isNot(equals(frame2Snapshot.bufferAddress)),
        reason: 'Double buffering must alternate between Buffer A and Buffer B',
      );
    });

    test('Rejects mis-sized frame byte arrays to prevent buffer overruns', () async {
      await service.start();

      // Send undersized frame
      final invalidFrame = Uint8List(100);
      final sent = service.sendRgbaFrame(invalidFrame);
      expect(sent, isFalse);
      expect(service.totalFramesSent, equals(0));
    });

    test('Generates solid black and transparent alpha frames on demand', () async {
      await service.start();

      // Solid black frame for stage blackout
      final okBlack = service.sendSolidFrame(colorArgb: 0xFF000000);
      expect(okBlack, isTrue);
      expect(service.totalFramesSent, equals(1));

      // Transparent frame for lower third overlay
      final okAlpha = service.sendSolidFrame(colorArgb: 0x00000000);
      expect(okAlpha, isTrue);
      expect(service.totalFramesSent, equals(2));
    });

    test('Emits keep-alive frames when slides are static to prevent receiver timeout', () async {
      await service.start();

      // Seed initial frame
      service.sendSolidFrame(colorArgb: 0xFF000000);
      final initialSent = service.totalFramesSent;
      expect(initialSent, equals(1));

      // Wait for keep-alive timer to tick
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(service.totalFramesSent, greaterThan(initialSent));
    });

    test('Stops stream and destroys native sender instance cleanly', () async {
      await service.start();
      expect(service.isRunning, isTrue);

      await service.stop();
      expect(service.isRunning, isFalse);
      expect(service.status, equals(NdiSenderStatus.stopped));
      expect(mockAdapter.sendDestroyCount, equals(1));
    });
  });

  group('Milestone 5: BroadcastHub Integration with NDI Output', () {
    late MockNdiNativeAdapter mockAdapter;
    late NdiSenderService sender;
    late BroadcastHub hub;

    setUp(() {
      mockAdapter = MockNdiNativeAdapter(available: true);
      sender = NdiSenderService(adapter: mockAdapter);
      hub = BroadcastHub(
        initialSlide: const ProjectionSlide(
          id: 'slide_1',
          category: SlideCategory.bible,
          header: 'Psalm 23:1',
          body: 'The Lord is my shepherd; I shall not want.',
          footer: 'King James Version • Public Domain',
        ),
        ndiSender: sender,
      );
    });

    tearDown(() {
      hub.dispose();
    });

    test('BroadcastHub controls NDI sender lifecycle and status', () async {
      expect(hub.ndiOutputEnabled, isFalse);
      expect(hub.ndiSender.isRunning, isFalse);

      final ok = await hub.setNdiOutputEnabled(
        true,
        sourceName: 'Sanctuary Main Feed',
        config: NdiVideoConfig.p1080fps60FullScreen,
      );

      expect(ok, isTrue);
      expect(hub.ndiOutputEnabled, isTrue);
      expect(hub.ndiSender.isRunning, isTrue);
      expect(hub.ndiSender.sourceName, equals('Sanctuary Main Feed'));

      await hub.toggleNdiOutput();
      expect(hub.ndiOutputEnabled, isFalse);
      expect(hub.ndiSender.isRunning, isFalse);
    });
  });

  group('Milestone 5: Studio UI NDI Configuration Panel & Workspace Header Controls', () {
    late DisplayManager displayManager;
    late SettingsController settingsController;

    setUp(() {
      displayManager = DisplayManager();
      settingsController = SettingsController(displayManager: displayManager);
      NdiBindings.setMockAdapter(
        MockNdiNativeAdapter(available: true, mockVersion: 'NDI 6.0.2'),
      );
    });

    tearDown(() {
      NdiBindings.setMockAdapter(null);
    });

    testWidgets('SettingsDialog Broadcast Tab displays NDI stream controls and toggles', (tester) async {
      tester.view.physicalSize = const Size(1920, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsDialog(
              settingsController: settingsController,
              displayManager: displayManager,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Broadcast Tab (3rd tab)
      final broadcastTab = find.text('Broadcast');
      expect(broadcastTab, findsOneWidget);
      await tester.tap(broadcastTab);
      await tester.pumpAndSettle();

      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      final heading = find.textContaining('NDI® Network Video Output');
      await tester.scrollUntilVisible(heading, 120, scrollable: scrollable);

      // Verify NDI UI sections
      expect(heading, findsOneWidget);
      expect(find.textContaining('NDI Runtime Active'), findsOneWidget);

      final ndiSwitch = find.widgetWithText(SwitchListTile, 'Enable NDI® Video Output');
      await tester.scrollUntilVisible(ndiSwitch, 120, scrollable: scrollable);
      expect(ndiSwitch, findsOneWidget);

      // Enable NDI Output
      await tester.tap(ndiSwitch);
      await tester.pumpAndSettle();

      // Verify detail controls appear: Source Name, Segmented Mode, Resolution, Frame Rate
      for (final label in [
        'NDI Source Name (Shown in vMix / OBS)',
        'Full-Screen Presentation',
        'Transparent Lower-Third (Key+Fill)',
        'Stream Resolution',
        'Frame Rate',
      ]) {
        final control = find.text(label);
        await tester.scrollUntilVisible(control, 100, scrollable: scrollable);
        expect(control, findsOneWidget);
      }
    });

    testWidgets('WorkspaceHeader renders NDI status badge and invokes onToggleNdi', (tester) async {
      bool toggleCalled = false;
      final controller = SlideFormattingController();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkspaceHeader(
              viewMode: 0,
              onViewModeChanged: (_) {},
              controller: controller,
              onResetSlideFormatting: () {},
              onAnnotationCreated: (_) {},
              onClearSelectionFormatting: () {},
              isNdiActive: true,
              onToggleNdi: () {
                toggleCalled = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find NDI badge
      final ndiBadge = find.text('NDI');
      expect(ndiBadge, findsOneWidget);

      // Tap NDI badge
      await tester.tap(ndiBadge);
      await tester.pumpAndSettle();

      expect(toggleCalled, isTrue);
    });

    testWidgets(
      'Preview and NDI outputs share identical VirtualSlideCanvas, ProceduralShaderBackground, and typography',
      (tester) async {
        final mockAdapter = MockNdiNativeAdapter(available: true);
        final sender = NdiSenderService(adapter: mockAdapter);
        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'ps_23',
            category: SlideCategory.bible,
            header: 'Psalm 23:1',
            body: 'The LORD is my shepherd; I shall not want.',
            footer: 'KJV',
          ),
          ndiSender: sender,
        );
        addTearDown(hub.dispose);

        final controller = SlideFormattingController();
        addTearDown(controller.dispose);

        // Verify all 5 shader presets resolve cleanly
        for (final preset in ShaderPreset.values) {
          final bg = BackgroundSpec.forShaderPreset(preset.id);
          expect(bg.type, equals(BackgroundType.shaderPreset));
          expect(bg.presetIdOrPath, equals(preset.id));
        }

        // Apply Heavenly God Rays shader and custom typography
        hub.setBackground(BackgroundSpec.shaderLightRays);
        controller.setFontFamily('Montserrat');
        controller.setFontSize(36.0);
        controller.toggleItalic();
        hub.setTypography(
          BroadcastTypographySpec(
            fontFamily: controller.fontFamily,
            fontSize: controller.fontSize,
            isBold: controller.isBold,
            isItalic: controller.isItalic,
            isStrikethrough: controller.isStrikethrough,
            textAlign: controller.textAlign,
            customTextColor: controller.customTextColor,
          ),
        );

        await hub.setNdiOutputEnabled(true);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  SizedBox(
                    width: 480,
                    height: 270,
                    child: SanctuaryPreviewCanvas(
                      slide: hub.projectedSlide,
                      activeBackground: hub.activeBackground,
                      currentSlideIndex: 0,
                      totalSlideCount: 1,
                      controller: controller,
                    ),
                  ),
                  NdiFrameCapturer(
                    hub: hub,
                    sender: sender,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // Both SanctuaryPreviewCanvas and NdiFrameCapturer render VirtualSlideCanvas and ProceduralShaderBackground
        final canvases = tester
            .widgetList<VirtualSlideCanvas>(find.byType(VirtualSlideCanvas))
            .toList();
        expect(canvases.length, equals(2));

        final previewCanvas = canvases[0];
        final ndiCanvas = canvases[1];

        expect(
          previewCanvas.backgroundOverride?.presetIdOrPath,
          equals('light_rays'),
        );
        expect(
          ndiCanvas.backgroundOverride?.presetIdOrPath,
          equals('light_rays'),
        );
        expect(previewCanvas.typography, equals(ndiCanvas.typography));
        expect(ndiCanvas.typography.fontFamily, equals('Montserrat'));
        expect(ndiCanvas.typography.fontSize, equals(36.0));
        expect(ndiCanvas.typography.isBold, isTrue);
        expect(ndiCanvas.typography.isItalic, isTrue);

        final shaderWidgets = tester
            .widgetList<ProceduralShaderBackground>(
              find.byType(ProceduralShaderBackground),
            )
            .toList();
        expect(shaderWidgets.length, equals(2));
        expect(shaderWidgets[0].preset, equals(ShaderPreset.lightRays));
        expect(shaderWidgets[1].preset, equals(ShaderPreset.lightRays));

        await hub.setNdiOutputEnabled(false);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });
}
