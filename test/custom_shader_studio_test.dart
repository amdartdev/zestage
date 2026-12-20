import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/custom_shader_spec.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/rendering/shaders/procedural_shader_compiler.dart';
import 'package:zestage/rendering/shaders/procedural_shader_manager.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/shaders/shader_builder_dialog.dart';
import 'package:zestage/studio_ui/components/shaders/shader_color_picker_dialog.dart';
import 'package:zestage/studio_ui/studio_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CustomShaderSpec Domain Model Tests', () {
    test('default presets have expected identities and configurations', () {
      final presets = CustomShaderSpec.defaultPresets;
      expect(presets.length, equals(16));

      expect(CustomShaderSpec.cathedralGlass.basePreset,
          equals(ShaderPreset.stainedGlass));
      expect(CustomShaderSpec.easterDawn.basePreset,
          equals(ShaderPreset.sanctuarySunburst));
      expect(CustomShaderSpec.royalSilk.basePreset,
          equals(ShaderPreset.worshipSilk));
      expect(CustomShaderSpec.candlelitVigil.basePreset,
          equals(ShaderPreset.candlelitHaze));

      final sunrise = CustomShaderSpec.sundaySunrise;
      expect(sunrise.id, equals('preset_sunday_sunrise'));
      expect(sunrise.name, equals('Sunday Sunrise'));
      expect(sunrise.basePreset, equals(ShaderPreset.aurora));
      expect(sunrise.speed, equals(0.8));
      expect(sunrise.isBuiltIn, isTrue);

      final ocean = CustomShaderSpec.midnightOcean;
      expect(ocean.basePreset, equals(ShaderPreset.ocean));
      expect(ocean.speed, equals(0.7));

      final bg = sunrise.toBackgroundSpec();
      expect(bg.presetIdOrPath, equals('aurora'));
      expect(bg.primaryColor, equals(sunrise.primaryColor));
      expect(bg.secondaryColor, equals(sunrise.secondaryColor));
      expect(bg.accentColor, equals(sunrise.accentColor));
      expect(bg.speed, equals(0.8));

      final blank = CustomShaderSpec.blankCanvas();
      expect(blank.name, equals('Untitled Shader'));
      expect(blank.isBuiltIn, isFalse);
    });

    test('serializes and deserializes cleanly through JSON', () {
      final custom = CustomShaderSpec(
        id: 'shader_heavenly_gold',
        name: 'Heavenly Gold',
        basePreset: ShaderPreset.lightRays,
        primaryColor: const Color(0xFF1E1B4B),
        secondaryColor: const Color(0xFF312E81),
        accentColor: const Color(0xFFFBBF24),
        highlightColor: const Color(0xFFFFFFFF),
        speed: 1.5,
        noiseScale: 1.25,
        frequency: 1.4,
        intensity: 1.8,
        customGlslCode: '// custom GLSL test',
        createdAt: DateTime(2026, 3, 15, 10, 0),
        updatedAt: DateTime(2026, 3, 15, 12, 30),
      );

      final json = custom.toJson();
      final restored = CustomShaderSpec.fromJson(json);

      expect(restored.id, equals('shader_heavenly_gold'));
      expect(restored.name, equals('Heavenly Gold'));
      expect(restored.basePreset, equals(ShaderPreset.lightRays));
      expect(restored.primaryColor, equals(const Color(0xFF1E1B4B)));
      expect(restored.accentColor, equals(const Color(0xFFFBBF24)));
      expect(restored.highlightColor, equals(const Color(0xFFFFFFFF)));
      expect(restored.speed, equals(1.5));
      expect(restored.noiseScale, equals(1.25));
      expect(restored.frequency, equals(1.4));
      expect(restored.intensity, equals(1.8));
      expect(restored.customGlslCode, equals('// custom GLSL test'));
    });

    test('exports and imports portable .zshader bundle format', () {
      final original = CustomShaderSpec.goldenBokeh;
      final exportedJson = original.exportZShader();

      expect(exportedJson, contains('zestage.shader.v1'));
      expect(exportedJson, contains('Golden Worship Bokeh'));

      final imported = CustomShaderSpec.parseZShader(exportedJson);
      expect(imported.name, equals(original.name));
      expect(imported.basePreset, equals(original.basePreset));
      expect(imported.speed, equals(original.speed));
      expect(imported.primaryColor, equals(original.primaryColor));
    });
  });

  group('ProceduralShaderCompiler Tests', () {
    test('validates valid starter GLSL template successfully', () {
      const template = ProceduralShaderCompiler.starterGlslTemplate;
      final result = ProceduralShaderCompiler.validateGlsl(template);

      expect(result.isValid, isTrue);
      expect(result.hasErrors, isFalse);
    });

    test('detects missing Flutter runtime header', () {
      const invalid = '''
uniform vec2 uResolution;
uniform float uTime;
out vec4 fragColor;
void main() { fragColor = vec4(1.0); }
''';
      final result = ProceduralShaderCompiler.validateGlsl(invalid);
      expect(result.isValid, isFalse);
      expect(
        result.diagnostics.any(
          (d) => d.message.contains('runtime_effect.glsl'),
        ),
        isTrue,
      );
    });

    test('detects missing uniforms and output variables', () {
      const invalid = '''
#include <flutter/runtime_effect.glsl>
void main() {}
''';
      final result = ProceduralShaderCompiler.validateGlsl(invalid);
      expect(result.isValid, isFalse);
      expect(
        result.diagnostics.any((d) => d.message.contains('uResolution')),
        isTrue,
      );
      expect(
        result.diagnostics.any((d) => d.message.contains('uTime')),
        isTrue,
      );
      expect(
        result.diagnostics.any((d) => d.message.contains('out vec4 fragColor')),
        isTrue,
      );
    });

    test('warns on potentially dangerous while loops', () {
      const loopShader = '''
#include <flutter/runtime_effect.glsl>
uniform vec2 uResolution;
uniform float uTime;
out vec4 fragColor;
void main() {
    int i = 0;
    while (i < 100) { i++; }
    fragColor = vec4(1.0);
}
''';
      final result = ProceduralShaderCompiler.validateGlsl(loopShader);
      expect(result.isValid, isTrue); // Warning only, not an error
      expect(
        result.diagnostics.any((d) => d.message.contains('While loops')),
        isTrue,
      );
    });

    test('generates tailored GLSL source from CustomShaderSpec', () {
      final spec = CustomShaderSpec.sundaySunrise.copyWith(
        speed: 1.8,
        noiseScale: 2.2,
      );
      final glsl = ProceduralShaderCompiler.generateGlslForSpec(spec);

      expect(glsl, contains('#include <flutter/runtime_effect.glsl>'));
      expect(glsl, contains('uResolution'));
      expect(glsl, contains('uTime'));
      expect(glsl, contains('speed=1.80'));
      expect(glsl, contains('scale=2.20'));
    });
  });

  group('SQLite Custom Shader Persistence Tests', () {
    late AppDatabase db;
    late LibraryRepository repo;

    setUp(() {
      db = AppDatabase.inMemory();
      repo = LibraryRepository(database: db, bibleService: BibleService());
    });

    tearDown(() {
      db.close();
    });

    test('inserts, queries, updates, and deletes custom shaders cleanly', () {
      expect(repo.getAllCustomShaders(), isEmpty);

      final shader1 = CustomShaderSpec(
        id: 'shader_sunrise',
        name: 'Easter Sunrise',
        basePreset: ShaderPreset.aurora,
        primaryColor: const Color(0xFF090D16),
        secondaryColor: const Color(0xFF1E1B4B),
        accentColor: const Color(0xFFF59E0B),
        speed: 1.2,
        createdAt: DateTime(2026, 4, 1),
        updatedAt: DateTime(2026, 4, 1),
      );

      // 1. Insert
      repo.saveCustomShader(shader1);

      var shaders = repo.getAllCustomShaders();
      expect(shaders.length, equals(1));
      expect(shaders.first.id, equals('shader_sunrise'));
      expect(shaders.first.name, equals('Easter Sunrise'));
      expect(shaders.first.speed, equals(1.2));

      // 2. Lookup by ID
      final lookedUp = db.getCustomShaderById('shader_sunrise');
      expect(lookedUp, isNotNull);
      expect(lookedUp!.name, equals('Easter Sunrise'));

      // 3. Update
      final updated = shader1.copyWith(
        name: 'Resurrection Glow',
        speed: 1.8,
        updatedAt: DateTime(2026, 4, 2),
      );
      repo.saveCustomShader(updated);

      shaders = repo.getAllCustomShaders();
      expect(shaders.length, equals(1));
      expect(shaders.first.name, equals('Resurrection Glow'));
      expect(shaders.first.speed, equals(1.8));

      // 4. Delete
      repo.deleteCustomShader('shader_sunrise');
      expect(repo.getAllCustomShaders(), isEmpty);
      expect(db.getCustomShaderById('shader_sunrise'), isNull);
    });
  });

  group('ShaderBuilderDialog Widget Tests', () {
    testWidgets('creates an independent saved shader from a library template', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final database = AppDatabase.inMemory();
      final bibles = BibleService();
      addTearDown(database.close);
      addTearDown(bibles.dispose);
      final repo = LibraryRepository(database: database, bibleService: bibles);
      final source = CustomShaderSpec.sundaySunrise
          .asNewShader(name: 'Library Sunrise')
          .copyWith(customGlslCode: 'void main() {}');
      repo.saveCustomShader(source);
      CustomShaderSpec? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ShaderBuilderDialog(
                    savedShaders: repo.getAllCustomShaders(),
                    onTakeLive: (shader) {
                      repo.saveCustomShader(shader);
                      selected = shader;
                    },
                  ),
                ),
                child: const Text('Open Shader Studio'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Shader Studio'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Templates'));
      await tester.pump();
      await tester.tap(find.text('Library Sunrise'));
      await tester.pump();
      expect(find.text('Library Sunrise Copy'), findsOneWidget);
      await tester.tap(find.text('Take Live Now'));
      await tester.pump();
      expect(selected, isNotNull);
      final derived = selected!;
      expect(derived.id, isNot(source.id));
      expect(derived.isBuiltIn, isFalse);
      expect(derived.basePreset, source.basePreset);
      expect(derived.primaryColor, source.primaryColor);
      expect(derived.customGlslCode, source.customGlslCode);
      expect(derived.toBackgroundSpec().customShaderId, derived.id);
      expect(repo.getAllCustomShaders(), hasLength(2));
      expect(repo.getCustomShaderById(source.id)?.name, source.name);
      repo.deleteCustomShader(source.id);
      expect(
        repo.getCustomShaderById(derived.id)?.customGlslCode,
        source.customGlslCode,
      );
    });

    testWidgets(
      'restores and switches between independent shaders with the same base',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final database = AppDatabase.inMemory();
        final bibles = BibleService();
        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'first',
            category: SlideCategory.custom,
            header: '',
            body: '',
            footer: '',
          ),
        );
        addTearDown(database.close);
        addTearDown(bibles.dispose);
        addTearDown(hub.dispose);
        final repo = LibraryRepository(
          database: database,
          bibleService: bibles,
        );
        final source = CustomShaderSpec.sundaySunrise.asNewShader();
        final copy = source.asNewShader().copyWith(speed: 1.8);
        repo.saveCustomShader(source);
        repo.saveCustomShader(copy);
        final stored = AppSettings.defaults.copyWith(
          defaultShaderPreset: copy.basePreset.id,
          defaultCustomShaderId: copy.id,
        );
        final settings = SettingsController(
          initialSettings: AppSettings.fromRawJson(stored.toRawJson()),
        );
        addTearDown(settings.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: StudioShell(
              hub: hub,
              repository: repo,
              bibleService: bibles,
              settingsController: settings,
              playlist: ServicePlaylist(),
            ),
          ),
        );
        await tester.pump();
        expect(hub.activeBackground.customShaderId, copy.id);
        expect(hub.activeBackground.speed, 1.8);
        expect(
          BackgroundSpec.fromJson(hub.activeBackground.toJson()).customShaderId,
          copy.id,
        );
        await settings.updateSettings(
          stored.copyWith(defaultCustomShaderId: source.id),
        );
        await tester.pump();
        expect(hub.activeBackground.customShaderId, source.id);
        expect(hub.activeBackground.speed, source.speed);
        await settings.updateSettings(
          stored.copyWith(defaultShaderPreset: copy.basePreset.id),
        );
        await tester.pump();
        expect(hub.activeBackground.customShaderId, isNull);
        expect(hub.activeBackground.presetIdOrPath, copy.basePreset.id);
      },
    );

    testWidgets('renders interactive preview and parameter sliders', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      CustomShaderSpec? savedShader;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ShaderBuilderDialog(
              initialShader: CustomShaderSpec.sundaySunrise,
              onSave: (shader) => savedShader = shader,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Header and Canvas Badge
      expect(find.text('CUSTOM SHADER STUDIO'), findsOneWidget);
      expect(find.text('Sunday Sunrise'), findsOneWidget);

      // Sliders present
      expect(find.text('Animation Flow Speed'), findsOneWidget);
      await tester.drag(
        find.byType(ListView).first,
        const Offset(0, -260),
      );
      await tester.pump();
      expect(find.text('Wave / Noise Scale'), findsOneWidget);
      await tester.drag(
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      await tester.pump();
      expect(find.text('Glow / Light Intensity'), findsOneWidget);

      // Tabs
      expect(find.text('Parameters'), findsOneWidget);
      expect(find.text('Color Harmonies'), findsOneWidget);
      expect(find.text('GLSL Source'), findsOneWidget);

      // Switch to Harmonies tab
      await tester.tap(find.text('Color Harmonies'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('ONE-CLICK COLOR HARMONIES'), findsOneWidget);
      expect(find.text('Royal Sanctuary'), findsOneWidget);
      expect(find.text('Deep Midnight Ocean'), findsOneWidget);

      // Switch to GLSL tab
      await tester.ensureVisible(find.text('GLSL Source'));
      await tester.tap(find.text('GLSL Source'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('GLSL FRAGMENT CODE (SPIR-V)'), findsOneWidget);
      expect(find.textContaining('GLSL Syntax Valid'), findsOneWidget);

      // Switch to Templates tab and test Start from Scratch
      expect(find.text('Templates'), findsOneWidget);
      await tester.ensureVisible(find.text('Templates'));
      await tester.tap(find.text('Templates'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('START FROM SCRATCH (BLANK CANVAS)'), findsOneWidget);
      expect(find.text('PRESET TEMPLATES'), findsOneWidget);

      await tester.tap(find.text('START FROM SCRATCH (BLANK CANVAS)'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Untitled Shader'), findsOneWidget);

      // Save Shader
      await tester.tap(find.text('Save Shader Preset'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(savedShader, isNotNull);
      expect(savedShader!.name, equals('Untitled Shader'));
    });

    testWidgets(
      'ShaderColorPickerDialog allows selecting curated and RGB colors',
      (tester) async {
        Color? selectedColor;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    selectedColor = await ShaderColorPickerDialog.show(
                      context: context,
                      initialColor: const Color(0xFF020B14),
                      title: 'Primary Base',
                    );
                  },
                  child: const Text('Open Picker'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Picker'));
        await tester.pumpAndSettle();

        expect(find.text('PRIMARY BASE'), findsOneWidget);
        expect(find.text('SANCTUARY BASES'), findsOneWidget);
        expect(find.text('AMBIENT MIDS'), findsOneWidget);
        expect(find.text('RADIANT ACCENTS'), findsOneWidget);

        // Tap Apply Color
        await tester.tap(find.text('Apply Color'));
        await tester.pumpAndSettle();

        expect(selectedColor, equals(const Color(0xFF020B14)));
      },
    );
  });
}
