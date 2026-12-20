import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/rendering/shaders/procedural_shader_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Procedural Shader Engine Unit Tests', () {
    test('ShaderPreset enum resolves presets and falls back gracefully', () {
      expect(ShaderPreset.fromId('aurora'), equals(ShaderPreset.aurora));
      expect(ShaderPreset.fromId('bokeh'), equals(ShaderPreset.bokeh));
      expect(ShaderPreset.fromId('light_rays'), equals(ShaderPreset.lightRays));
      expect(ShaderPreset.fromId('ocean'), equals(ShaderPreset.ocean));
      expect(ShaderPreset.fromId('particles'), equals(ShaderPreset.particles));
      expect(
        ShaderPreset.fromId('stained_glass'),
        equals(ShaderPreset.stainedGlass),
      );
      expect(
        ShaderPreset.fromId('sanctuary_sunburst'),
        equals(ShaderPreset.sanctuarySunburst),
      );
      expect(
        ShaderPreset.fromId('worship_silk'),
        equals(ShaderPreset.worshipSilk),
      );
      expect(
        ShaderPreset.fromId('candlelit_haze'),
        equals(ShaderPreset.candlelitHaze),
      );

      // Every bundled preset resolves from its id and exposes an asset path.
      for (final preset in ShaderPreset.values) {
        expect(ShaderPreset.fromId(preset.id), equals(preset));
        expect(preset.assetPath, startsWith('assets/shaders/'));
        expect(
          BackgroundSpec.forShaderPreset(preset.id).presetIdOrPath,
          equals(preset.id),
        );
      }

      // Unknown fallback
      expect(
        ShaderPreset.fromId('non_existent_preset'),
        equals(ShaderPreset.aurora),
      );
    });

    test('BackgroundSpec bundles official shader presets', () {
      expect(
        BackgroundSpec.shaderAurora.type,
        equals(BackgroundType.shaderPreset),
      );
      expect(BackgroundSpec.shaderAurora.presetIdOrPath, equals('aurora'));

      expect(
        BackgroundSpec.shaderWarmBokeh.type,
        equals(BackgroundType.shaderPreset),
      );
      expect(BackgroundSpec.shaderWarmBokeh.presetIdOrPath, equals('bokeh'));

      expect(
        BackgroundSpec.shaderLightRays.type,
        equals(BackgroundType.shaderPreset),
      );
      expect(
        BackgroundSpec.shaderLightRays.presetIdOrPath,
        equals('light_rays'),
      );

      expect(
        BackgroundSpec.shaderDeepOcean.type,
        equals(BackgroundType.shaderPreset),
      );
      expect(BackgroundSpec.shaderDeepOcean.presetIdOrPath, equals('ocean'));

      expect(
        BackgroundSpec.shaderParticles.type,
        equals(BackgroundType.shaderPreset),
      );
      expect(
        BackgroundSpec.shaderParticles.presetIdOrPath,
        equals('particles'),
      );
    });

    test('ProceduralShaderManager cache lifecycle handles hot reloads', () {
      final manager = ProceduralShaderManager.instance;
      manager.clear();
      expect(manager.getCachedProgram('assets/shaders/aurora.frag'), isNull);
    });
  });

  group('ProceduralShaderBackground Widget Tests', () {
    testWidgets('renders fallback gradient smoothly in headless test runtime', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 450,
              child: ProceduralShaderBackground(
                preset: ShaderPreset.aurora,
                primaryColor: Color(0xFF020B14),
                secondaryColor: Color(0xFF0A2540),
                accentColor: Color(0xFF00D4B2),
                isEcoMode: false,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(ProceduralShaderBackground), findsOneWidget);
      expect(find.byType(DecoratedBox), findsWidgets);
    });

    testWidgets(
      'VirtualSlideCanvas renders slide with shaderPreset background seamlessly',
      (tester) async {
        const slide = ProjectionSlide(
          id: 'shader_slide_test',
          category: SlideCategory.song,
          header: 'Holy, Holy, Holy',
          body: 'Early in the morning our song shall rise to Thee',
          footer: 'Traditional Hymn',
          background: BackgroundSpec.shaderAurora,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1280,
                height: 720,
                child: VirtualSlideCanvas(slide: slide, isEcoMode: true),
              ),
            ),
          ),
        );

        expect(find.byType(VirtualSlideCanvas), findsOneWidget);
        expect(find.text('HOLY, HOLY, HOLY'), findsOneWidget);
        expect(
          find.text('Early in the morning our song shall rise to Thee'),
          findsOneWidget,
        );
        expect(find.byType(ProceduralShaderBackground), findsOneWidget);
      },
    );
  });
}
