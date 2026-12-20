import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../rendering/shaders/procedural_shader_manager.dart';
import 'projection_slide.dart';

/// Specification for a user-customizable procedural GLSL background shader.
@immutable
class CustomShaderSpec {
  final String id;
  final String name;
  final ShaderPreset basePreset;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final Color? highlightColor;
  final double speed; // Animation speed multiplier (0.1 to 3.0)
  final double noiseScale; // Spatial scale multiplier (0.5 to 3.0)
  final double frequency; // Wave/particle frequency (0.5 to 3.0)
  final double intensity; // Brightness/glow intensity (0.2 to 2.0)
  final String? customGlslCode; // Optional custom GLSL fragment code
  final bool isBuiltIn;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CustomShaderSpec({
    required this.id,
    required this.name,
    this.basePreset = ShaderPreset.aurora,
    this.primaryColor = const Color(0xFF020B14),
    this.secondaryColor = const Color(0xFF0A2540),
    this.accentColor = const Color(0xFF00D4B2),
    this.highlightColor,
    this.speed = 1.0,
    this.noiseScale = 1.0,
    this.frequency = 1.0,
    this.intensity = 1.0,
    this.customGlslCode,
    this.isBuiltIn = false,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Default preset: Sunday Sunrise
  static final CustomShaderSpec sundaySunrise = CustomShaderSpec(
    id: 'preset_sunday_sunrise',
    name: 'Sunday Sunrise',
    basePreset: ShaderPreset.aurora,
    primaryColor: const Color(0xFF1E0B24),
    secondaryColor: const Color(0xFF4A154B),
    accentColor: const Color(0xFFF59E0B),
    speed: 0.8,
    noiseScale: 1.2,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Deep Midnight Ocean
  static final CustomShaderSpec midnightOcean = CustomShaderSpec(
    id: 'preset_midnight_ocean',
    name: 'Midnight Ocean',
    basePreset: ShaderPreset.ocean,
    primaryColor: const Color(0xFF020C1B),
    secondaryColor: const Color(0xFF0A192F),
    accentColor: const Color(0xFF38BDF8),
    speed: 0.7,
    noiseScale: 1.0,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Celestial Sanctuary Rays
  static final CustomShaderSpec celestialRays = CustomShaderSpec(
    id: 'preset_celestial_rays',
    name: 'Celestial Sanctuary',
    basePreset: ShaderPreset.lightRays,
    primaryColor: const Color(0xFF0B0F19),
    secondaryColor: const Color(0xFF1E293B),
    accentColor: const Color(0xFFFBBF24),
    speed: 0.6,
    intensity: 1.25,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Golden Worship Bokeh
  static final CustomShaderSpec goldenBokeh = CustomShaderSpec(
    id: 'preset_golden_bokeh',
    name: 'Golden Worship Bokeh',
    basePreset: ShaderPreset.bokeh,
    primaryColor: const Color(0xFF180A04),
    secondaryColor: const Color(0xFF381507),
    accentColor: const Color(0xFFF59E0B),
    speed: 0.9,
    frequency: 1.1,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Starlight Cosmos
  static final CustomShaderSpec starlightCosmos = CustomShaderSpec(
    id: 'preset_starlight_cosmos',
    name: 'Starlight Cosmos',
    basePreset: ShaderPreset.particles,
    primaryColor: const Color(0xFF0A0A10),
    secondaryColor: const Color(0xFF1A1B2E),
    accentColor: const Color(0xFFA78BFA),
    speed: 1.0,
    frequency: 1.3,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Royal Sanctuary
  static final CustomShaderSpec royalSanctuary = CustomShaderSpec(
    id: 'preset_royal_sanctuary',
    name: 'Royal Sanctuary',
    basePreset: ShaderPreset.aurora,
    primaryColor: const Color(0xFF090D16),
    secondaryColor: const Color(0xFF1E1B4B),
    accentColor: const Color(0xFF0F766E),
    speed: 0.9,
    noiseScale: 1.1,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Living Waters
  static final CustomShaderSpec livingWaters = CustomShaderSpec(
    id: 'preset_living_waters',
    name: 'Living Waters',
    basePreset: ShaderPreset.ocean,
    primaryColor: const Color(0xFF021622),
    secondaryColor: const Color(0xFF042F2E),
    accentColor: const Color(0xFF2DD4BF),
    speed: 0.85,
    noiseScale: 1.3,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Sacred Ember
  static final CustomShaderSpec sacredEmber = CustomShaderSpec(
    id: 'preset_sacred_ember',
    name: 'Sacred Ember',
    basePreset: ShaderPreset.bokeh,
    primaryColor: const Color(0xFF180A04),
    secondaryColor: const Color(0xFF451A03),
    accentColor: const Color(0xFFF97316),
    speed: 0.75,
    intensity: 1.3,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Cathedral Glass
  static final CustomShaderSpec cathedralGlass = CustomShaderSpec(
    id: 'preset_cathedral_glass',
    name: 'Cathedral Glass',
    basePreset: ShaderPreset.stainedGlass,
    primaryColor: const Color(0xFF07101F),
    secondaryColor: const Color(0xFF1E1B4B),
    accentColor: const Color(0xFFF59E0B),
    speed: 0.75,
    intensity: 1.05,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Rose Window
  static final CustomShaderSpec roseWindow = CustomShaderSpec(
    id: 'preset_rose_window',
    name: 'Rose Window',
    basePreset: ShaderPreset.stainedGlass,
    primaryColor: const Color(0xFF160617),
    secondaryColor: const Color(0xFF4C1D95),
    accentColor: const Color(0xFFFB7185),
    speed: 0.65,
    intensity: 1.15,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Easter Dawn
  static final CustomShaderSpec easterDawn = CustomShaderSpec(
    id: 'preset_easter_dawn',
    name: 'Easter Dawn',
    basePreset: ShaderPreset.sanctuarySunburst,
    primaryColor: const Color(0xFF0B0F19),
    secondaryColor: const Color(0xFF1E293B),
    accentColor: const Color(0xFFFBBF24),
    speed: 0.8,
    intensity: 1.2,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Mercy Light
  static final CustomShaderSpec mercyLight = CustomShaderSpec(
    id: 'preset_mercy_light',
    name: 'Mercy Light',
    basePreset: ShaderPreset.sanctuarySunburst,
    primaryColor: const Color(0xFF04131A),
    secondaryColor: const Color(0xFF0C4A6E),
    accentColor: const Color(0xFF7DD3FC),
    speed: 0.7,
    intensity: 1.1,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Royal Silk
  static final CustomShaderSpec royalSilk = CustomShaderSpec(
    id: 'preset_royal_silk',
    name: 'Royal Silk',
    basePreset: ShaderPreset.worshipSilk,
    primaryColor: const Color(0xFF0B1026),
    secondaryColor: const Color(0xFF3B0764),
    accentColor: const Color(0xFFC4B5FD),
    speed: 0.85,
    intensity: 1.15,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Emerald Silk
  static final CustomShaderSpec emeraldSilk = CustomShaderSpec(
    id: 'preset_emerald_silk',
    name: 'Emerald Silk',
    basePreset: ShaderPreset.worshipSilk,
    primaryColor: const Color(0xFF021A15),
    secondaryColor: const Color(0xFF064E3B),
    accentColor: const Color(0xFF6EE7B7),
    speed: 0.9,
    intensity: 1.1,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Candlelit Vigil
  static final CustomShaderSpec candlelitVigil = CustomShaderSpec(
    id: 'preset_candlelit_vigil',
    name: 'Candlelit Vigil',
    basePreset: ShaderPreset.candlelitHaze,
    primaryColor: const Color(0xFF180A04),
    secondaryColor: const Color(0xFF451A03),
    accentColor: const Color(0xFFFBBF24),
    speed: 0.7,
    intensity: 1.25,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  /// Default preset: Sanctuary Embers
  static final CustomShaderSpec sanctuaryEmbers = CustomShaderSpec(
    id: 'preset_sanctuary_embers',
    name: 'Sanctuary Embers',
    basePreset: ShaderPreset.candlelitHaze,
    primaryColor: const Color(0xFF1A0505),
    secondaryColor: const Color(0xFF5B1230),
    accentColor: const Color(0xFFF97316),
    speed: 0.8,
    intensity: 1.3,
    isBuiltIn: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  static String _newId(DateTime now) =>
      'custom_shader_${now.microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 30)}';

  /// Copies the shader settings into a new, independently saved shader.
  CustomShaderSpec asNewShader({String? name}) {
    final now = DateTime.now();
    return copyWith(
      id: _newId(now),
      name: name,
      isBuiltIn: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Clean blank-canvas starting point for building custom shaders from scratch.
  static CustomShaderSpec blankCanvas() => CustomShaderSpec(
    id: _newId(DateTime.now()),
    name: 'Untitled Shader',
    basePreset: ShaderPreset.aurora,
    primaryColor: const Color(0xFF070B12),
    secondaryColor: const Color(0xFF1E1B4B),
    accentColor: const Color(0xFF00D4B2),
    speed: 1.0,
    noiseScale: 1.0,
    frequency: 1.0,
    intensity: 1.0,
    isBuiltIn: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  /// Built-in curated presets
  static final List<CustomShaderSpec> defaultPresets = [
    sundaySunrise,
    midnightOcean,
    celestialRays,
    goldenBokeh,
    starlightCosmos,
    royalSanctuary,
    livingWaters,
    sacredEmber,
    cathedralGlass,
    roseWindow,
    easterDawn,
    mercyLight,
    royalSilk,
    emeraldSilk,
    candlelitVigil,
    sanctuaryEmbers,
  ];

  /// Creates a ready-to-render [BackgroundSpec] from this shader definition.
  BackgroundSpec toBackgroundSpec() {
    return BackgroundSpec(
      type: BackgroundType.shaderPreset,
      presetIdOrPath: basePreset.id,
      customShaderId: id,
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      accentColor: accentColor,
      speed: speed,
      intensity: intensity,
    );
  }

  CustomShaderSpec copyWith({
    String? id,
    String? name,
    ShaderPreset? basePreset,
    Color? primaryColor,
    Color? secondaryColor,
    Color? accentColor,
    Color? highlightColor,
    double? speed,
    double? noiseScale,
    double? frequency,
    double? intensity,
    String? customGlslCode,
    bool? isBuiltIn,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CustomShaderSpec(
      id: id ?? this.id,
      name: name ?? this.name,
      basePreset: basePreset ?? this.basePreset,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      accentColor: accentColor ?? this.accentColor,
      highlightColor: highlightColor ?? this.highlightColor,
      speed: speed ?? this.speed,
      noiseScale: noiseScale ?? this.noiseScale,
      frequency: frequency ?? this.frequency,
      intensity: intensity ?? this.intensity,
      customGlslCode: customGlslCode ?? this.customGlslCode,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'basePreset': basePreset.id,
    'primaryColor': primaryColor.toARGB32(),
    'secondaryColor': secondaryColor.toARGB32(),
    'accentColor': accentColor.toARGB32(),
    if (highlightColor != null) 'highlightColor': highlightColor!.toARGB32(),
    'speed': speed,
    'noiseScale': noiseScale,
    'frequency': frequency,
    'intensity': intensity,
    if (customGlslCode != null) 'customGlslCode': customGlslCode,
    'isBuiltIn': isBuiltIn,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  String toRawJson() => jsonEncode(toJson());

  /// Exports this shader specification as a formatted .zshader JSON bundle.
  String exportZShader() {
    final map = {
      'format': 'zestage.shader.v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'shader': toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Parses a .zshader file content (supports both wrapped format and raw JSON).
  static CustomShaderSpec parseZShader(String content) {
    final decoded = jsonDecode(content);
    if (decoded is Map<String, dynamic> && decoded.containsKey('shader')) {
      return CustomShaderSpec.fromJson(
        decoded['shader'] as Map<String, dynamic>,
      );
    }
    return CustomShaderSpec.fromJson(decoded as Map<String, dynamic>);
  }

  factory CustomShaderSpec.fromJson(Map<String, dynamic> json) {
    return CustomShaderSpec(
      id:
          json['id'] as String? ??
          'shader_${DateTime.now().millisecondsSinceEpoch}',
      name: json['name'] as String? ?? 'Untitled Shader',
      basePreset: ShaderPreset.fromId(json['basePreset'] as String?),
      primaryColor: Color(json['primaryColor'] as int? ?? 0xFF020B14),
      secondaryColor: Color(json['secondaryColor'] as int? ?? 0xFF0A2540),
      accentColor: Color(json['accentColor'] as int? ?? 0xFF00D4B2),
      highlightColor: json['highlightColor'] != null
          ? Color(json['highlightColor'] as int)
          : null,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      noiseScale: (json['noiseScale'] as num?)?.toDouble() ?? 1.0,
      frequency: (json['frequency'] as num?)?.toDouble() ?? 1.0,
      intensity: (json['intensity'] as num?)?.toDouble() ?? 1.0,
      customGlslCode: json['customGlslCode'] as String?,
      isBuiltIn: json['isBuiltIn'] as bool? ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int)
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int)
          : DateTime.now(),
    );
  }

  factory CustomShaderSpec.fromRawJson(String raw) =>
      CustomShaderSpec.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomShaderSpec &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          basePreset == other.basePreset &&
          primaryColor == other.primaryColor &&
          secondaryColor == other.secondaryColor &&
          accentColor == other.accentColor &&
          highlightColor == other.highlightColor &&
          speed == other.speed &&
          noiseScale == other.noiseScale &&
          frequency == other.frequency &&
          intensity == other.intensity &&
          customGlslCode == other.customGlslCode;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    basePreset,
    primaryColor,
    secondaryColor,
    accentColor,
    highlightColor,
    speed,
    noiseScale,
    frequency,
    intensity,
    customGlslCode,
  );
}
