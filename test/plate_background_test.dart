import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/domain/models/custom_shader_spec.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/slide_style.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/rendering/shaders/procedural_shader_manager.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/settings/ui/output_layout_designer_dialog.dart';
import 'package:zestage/studio_ui/components/common/studio_surfaces.dart';

const _slide = ProjectionSlide(
  id: 'plate_test_slide',
  category: SlideCategory.song,
  header: 'Amazing Grace',
  body: 'Amazing grace, how sweet the sound',
  footer: 'John Newton',
);

Widget _canvasHost(
  OutputLayoutConfig layout, {
  bool isEcoMode = false,
  bool holdBackground = false,
  List<CustomShaderSpec> customShaders = const [],
}) {
  return MaterialApp(
    theme: StudioTheme.darkTheme,
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 800,
          height: 450,
          child: VirtualSlideCanvas(
            slide: _slide,
            layout: layout,
            style: SlideStyle.lowerThirdDefault,
            isEcoMode: isEcoMode,
            holdBackground: holdBackground,
            customShaders: customShaders,
          ),
        ),
      ),
    ),
  );
}

Iterable<BoxDecoration> _decorationsIn(WidgetTester tester, Finder root) {
  return tester
      .widgetList<DecoratedBox>(
        find.descendant(of: root, matching: find.byType(DecoratedBox)),
      )
      .map((widget) => widget.decoration)
      .whereType<BoxDecoration>();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Plate shader resolution', () {
    test('resolves built-in presets and default/saved custom shaders', () {
      final builtIn = resolvePlateShaderBackground(
        'sanctuary_sunburst',
        const [],
      );
      expect(builtIn, isNotNull);
      expect(builtIn!.presetIdOrPath, equals('sanctuary_sunburst'));

      final defaultPreset = resolvePlateShaderBackground(
        CustomShaderSpec.cathedralGlass.id,
        const [],
      );
      expect(defaultPreset, isNotNull);
      expect(defaultPreset!.presetIdOrPath, equals('stained_glass'));
      expect(
        defaultPreset.primaryColor,
        equals(CustomShaderSpec.cathedralGlass.primaryColor),
      );

      final saved = CustomShaderSpec(
        id: 'shader_saved_plate',
        name: 'Saved Plate Shader',
        basePreset: ShaderPreset.worshipSilk,
        primaryColor: const Color(0xFF010203),
        secondaryColor: const Color(0xFF040506),
        accentColor: const Color(0xFF070809),
        speed: 1.4,
        intensity: 1.3,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final resolved = resolvePlateShaderBackground(saved.id, [saved]);
      expect(resolved, isNotNull);
      expect(resolved!.presetIdOrPath, equals('worship_silk'));
      expect(resolved.primaryColor, equals(const Color(0xFF010203)));
      expect(resolved.speed, equals(1.4));
      expect(resolved.intensity, equals(1.3));

      // Exact id check: must not fall back to Aurora for unknown ids.
      expect(resolvePlateShaderBackground('unknown_shader', [saved]), isNull);
      expect(resolvePlateShaderBackground(null, [saved]), isNull);
      expect(resolvePlateShaderBackground('  ', [saved]), isNull);
    });
  });

  group('VirtualSlideCanvas plate rendering', () {
    testWidgets('renders solid plate with custom color, border, and opacity', (
      tester,
    ) async {
      final layout = OutputLayoutConfig.defaultOverlay.copyWith(
        plateBackgroundColor: const Color(0xFF123456),
        plateBorderColor: const Color(0xFFABCDEF),
        cardBackgroundOpacity: 0.6,
      );

      await tester.pumpWidget(_canvasHost(layout));

      final plate = find.byKey(const ValueKey('lower_third_card_plate'));
      expect(plate, findsOneWidget);
      expect(
        tester.widget<ColoredBox>(find.byKey(const ValueKey('plate_solid_background'))).color,
        equals(const Color(0xFF123456)),
      );
      expect(
        tester.widget<Opacity>(find.byKey(const ValueKey('plate_background_opacity'))).opacity,
        equals(0.6),
      );

      final borders = _decorationsIn(tester, plate)
          .map((decoration) => decoration.border)
          .whereType<Border>()
          .toList();
      expect(borders, isNotEmpty);
      expect(borders.first.top.color, equals(const Color(0xFFABCDEF)));
    });

    testWidgets('respects border toggle and positioned plate geometry', (
      tester,
    ) async {
      final layout = OutputLayoutConfig.defaultOverlay
          .withRegionBounds()
          .copyWith(
            plateBackgroundColor: const Color(0xFF202020),
            plateBorderColor: const Color(0xFFFF00FF),
            showCardBorder: false,
          );

      await tester.pumpWidget(_canvasHost(layout));

      final plate = find.byKey(const ValueKey('lower_third_plate'));
      expect(plate, findsOneWidget);
      expect(
        tester.widget<ColoredBox>(find.byKey(const ValueKey('plate_solid_background'))).color,
        equals(const Color(0xFF202020)),
      );
      expect(
        _decorationsIn(tester, plate).where(
          (decoration) => decoration.border != null,
        ),
        isEmpty,
      );

      await tester.pumpWidget(
        _canvasHost(
          OutputLayoutConfig.defaultOverlay
              .withRegionBounds()
              .copyWith(
                plateBorderColor: const Color(0xFF00FF88),
                showCardBorder: true,
              ),
        ),
      );
      final plate2 = find.byKey(const ValueKey('lower_third_plate'));
      final border = _decorationsIn(tester, plate2)
          .map((decoration) => decoration.border)
          .whereType<Border>()
          .first;
      expect(border.top.color, equals(const Color(0xFF00FF88)));
    });

    testWidgets('renders managed image plate and falls back when missing', (
      tester,
    ) async {
      final tempDir = Directory.systemTemp.createTempSync('plate_image_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final imageFile = File('${tempDir.path}${Platform.pathSeparator}plate.png');
      imageFile.writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );

      final imageLayout = OutputLayoutConfig.defaultOverlay.copyWith(
        plateBackgroundType: PlateBackgroundType.image,
        plateImagePath: imageFile.path,
        plateBackgroundColor: const Color(0xFF334455),
        cardBackgroundOpacity: 0.55,
      );
      await tester.pumpWidget(_canvasHost(imageLayout));
      await tester.pump();

      final imageFinder = find.byKey(const ValueKey('plate_image_background'));
      expect(imageFinder, findsOneWidget);
      final imageWidget = tester.widget<Image>(imageFinder);
      expect((imageWidget.image as FileImage).file.path, equals(imageFile.path));
      expect(imageWidget.fit, equals(BoxFit.cover));
      expect(
        tester.widget<Opacity>(find.byKey(const ValueKey('plate_background_opacity'))).opacity,
        equals(0.55),
      );

      final missingLayout = imageLayout.copyWith(
        plateImagePath: '${tempDir.path}${Platform.pathSeparator}missing.png',
      );
      await tester.pumpWidget(_canvasHost(missingLayout));
      await tester.pump();

      expect(find.byKey(const ValueKey('plate_image_background')), findsNothing);
      expect(
        tester.widget<ColoredBox>(find.byKey(const ValueKey('plate_solid_background'))).color,
        equals(const Color(0xFF334455)),
      );
    });

    testWidgets('renders shader plate with saved colors, eco mode, and freeze', (
      tester,
    ) async {
      final saved = CustomShaderSpec(
        id: 'shader_custom_plate',
        name: 'Custom Plate',
        basePreset: ShaderPreset.candlelitHaze,
        primaryColor: const Color(0xFF0A0B0C),
        secondaryColor: const Color(0xFF1D1E1F),
        accentColor: const Color(0xFFEEDDCC),
        speed: 1.6,
        intensity: 1.35,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final layout = OutputLayoutConfig.defaultOverlay.copyWith(
        plateBackgroundType: PlateBackgroundType.shader,
        plateShaderId: saved.id,
      );

      await tester.pumpWidget(
        _canvasHost(
          layout,
          isEcoMode: true,
          holdBackground: true,
          customShaders: [saved],
        ),
      );

      final shaderFinder = find.byKey(const ValueKey('plate_shader_background'));
      expect(shaderFinder, findsOneWidget);
      final shader = tester.widget<ProceduralShaderBackground>(shaderFinder);
      expect(shader.preset, equals(ShaderPreset.candlelitHaze));
      expect(shader.primaryColor, equals(saved.primaryColor));
      expect(shader.secondaryColor, equals(saved.secondaryColor));
      expect(shader.accentColor, equals(saved.accentColor));
      expect(shader.speed, equals(1.6));
      expect(shader.intensity, equals(1.35));
      expect(shader.isEcoMode, isTrue);
      expect(
        TickerMode.valuesOf(tester.element(shaderFinder)).enabled,
        isFalse,
      );

      await tester.pumpWidget(
        _canvasHost(layout, isEcoMode: true, customShaders: [saved]),
      );
      final runningFinder = find.byKey(const ValueKey('plate_shader_background'));
      expect(
        TickerMode.valuesOf(tester.element(runningFinder)).enabled,
        isTrue,
      );

      final missingLayout = layout.copyWith(plateShaderId: 'deleted_shader');
      await tester.pumpWidget(_canvasHost(missingLayout));
      expect(find.byKey(const ValueKey('plate_shader_background')), findsNothing);
      expect(find.byKey(const ValueKey('plate_solid_background')), findsOneWidget);
    });
  });

  group('OutputLayoutEditor plate controls', () {
    testWidgets('shows plate background controls and applies a shader choice', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final hub = BroadcastHub(initialSlide: _slide);
      addTearDown(hub.dispose);
      final settings = SettingsController();
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: OutputLayoutEditor(
              hub: hub,
              settings: settings,
              overlay: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Plate Background'), findsOneWidget);
      expect(find.text('Plate color'), findsOneWidget);
      expect(find.text('Border color'), findsOneWidget);
      expect(find.text('Solid'), findsOneWidget);
      expect(find.text('Image'), findsOneWidget);
      expect(find.text('Shader'), findsOneWidget);

      await tester.ensureVisible(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      expect(find.text('Import Image'), findsOneWidget);
      expect(find.textContaining('No image selected'), findsOneWidget);

      await tester.ensureVisible(find.text('Shader'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shader'));
      await tester.pumpAndSettle();
      expect(find.text('Choose shader'), findsOneWidget);

      await tester.ensureVisible(find.byType(StudioDropdown<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(StudioDropdown<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Worship Silk').last);
      await tester.pump(const Duration(milliseconds: 400));

      final shaderFinder = find.byKey(const ValueKey('plate_shader_background'));
      expect(shaderFinder, findsOneWidget);
      final shader = tester.widget<ProceduralShaderBackground>(shaderFinder);
      expect(shader.preset, equals(ShaderPreset.worshipSilk));
    });
  });
}
