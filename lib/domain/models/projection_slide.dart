import 'package:flutter/material.dart';

import 'verse_annotation.dart';

/// Category of the currently projected slide.
enum SlideCategory { bible, song, announcement, custom }

/// Live projector output state (controls panic states like Blackout, Clear Text, Freeze).
enum ScreenDisplayState {
  displayed,
  textCleared,
  blackScreen,
  logoScreen,
  frozen,
}

/// Visual background type for a slide.
enum BackgroundType {
  gradient,
  shaderPreset,
  imageFile,
  videoLoop,
  transparentAlpha,
}

/// Configuration for the background layer of a slide.
@immutable
class BackgroundSpec {
  final BackgroundType type;
  final String? presetIdOrPath;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final double speed;
  final double intensity;

  const BackgroundSpec({
    this.type = BackgroundType.gradient,
    this.presetIdOrPath,
    this.primaryColor = const Color(0xFF0F172A),
    this.secondaryColor = const Color(0xFF1E1B4B),
    this.accentColor = const Color(0xFF312E81),
    this.speed = 1.0,
    this.intensity = 1.0,
  });

  BackgroundSpec copyWith({
    BackgroundType? type,
    String? presetIdOrPath,
    Color? primaryColor,
    Color? secondaryColor,
    Color? accentColor,
    double? speed,
    double? intensity,
  }) {
    return BackgroundSpec(
      type: type ?? this.type,
      presetIdOrPath: presetIdOrPath ?? this.presetIdOrPath,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      accentColor: accentColor ?? this.accentColor,
      speed: speed ?? this.speed,
      intensity: intensity ?? this.intensity,
    );
  }

  static const BackgroundSpec royalSanctuary = BackgroundSpec(
    type: BackgroundType.gradient,
    presetIdOrPath: 'royal_sanctuary',
    primaryColor: Color(0xFF090D16),
    secondaryColor: Color(0xFF1E1B4B),
    accentColor: Color(0xFF0F766E),
  );

  static const BackgroundSpec warmGoldGlow = BackgroundSpec(
    type: BackgroundType.gradient,
    presetIdOrPath: 'warm_gold_glow',
    primaryColor: Color(0xFF1C1917),
    secondaryColor: Color(0xFF451A03),
    accentColor: Color(0xFF78350F),
  );

  static const BackgroundSpec deepOcean = BackgroundSpec(
    type: BackgroundType.gradient,
    presetIdOrPath: 'deep_ocean',
    primaryColor: Color(0xFF020617),
    secondaryColor: Color(0xFF0C4A6E),
    accentColor: Color(0xFF155E75),
  );

  static const BackgroundSpec transparentOverlay = BackgroundSpec(
    type: BackgroundType.transparentAlpha,
    primaryColor: Colors.transparent,
    secondaryColor: Colors.transparent,
    accentColor: Colors.transparent,
  );

  static const BackgroundSpec shaderAurora = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'aurora',
    primaryColor: Color(0xFF020B14),
    secondaryColor: Color(0xFF0A2540),
    accentColor: Color(0xFF00D4B2),
  );

  static const BackgroundSpec shaderWarmBokeh = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'bokeh',
    primaryColor: Color(0xFF180A04),
    secondaryColor: Color(0xFF381507),
    accentColor: Color(0xFFF59E0B),
  );

  static const BackgroundSpec shaderLightRays = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'light_rays',
    primaryColor: Color(0xFF0B0F19),
    secondaryColor: Color(0xFF1E293B),
    accentColor: Color(0xFF38BDF8),
  );

  static const BackgroundSpec shaderDeepOcean = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'ocean',
    primaryColor: Color(0xFF020C1B),
    secondaryColor: Color(0xFF0A192F),
    accentColor: Color(0xFF64FFDA),
  );

  static const BackgroundSpec shaderParticles = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'particles',
    primaryColor: Color(0xFF0A0A10),
    secondaryColor: Color(0xFF1A1B2E),
    accentColor: Color(0xFFA78BFA),
  );

  /// Resolves a [BackgroundSpec] for one of the 5 built-in procedural shader presets.
  static BackgroundSpec forShaderPreset(String? presetId) {
    switch (presetId) {
      case 'bokeh':
        return shaderWarmBokeh;
      case 'light_rays':
        return shaderLightRays;
      case 'ocean':
        return shaderDeepOcean;
      case 'particles':
        return shaderParticles;
      case 'aurora':
      default:
        return shaderAurora;
    }
  }
}

/// Immutable representation of a slide ready for projection across all outputs.
@immutable
class ProjectionSlide {
  final String id;
  final SlideCategory category;
  final String header;
  final String body;
  final String footer;
  final int? verseNumber;
  final String? stanzaTag;
  final bool showChords;
  final int chordTransposeSemitones;
  final List<VerseAnnotation> annotations;
  final BackgroundSpec background;

  const ProjectionSlide({
    required this.id,
    required this.category,
    required this.header,
    required this.body,
    required this.footer,
    this.verseNumber,
    this.stanzaTag,
    this.showChords = false,
    this.chordTransposeSemitones = 0,
    this.annotations = const [],
    this.background = BackgroundSpec.shaderAurora,
  });

  ProjectionSlide copyWith({
    String? id,
    SlideCategory? category,
    String? header,
    String? body,
    String? footer,
    int? verseNumber,
    String? stanzaTag,
    bool? showChords,
    int? chordTransposeSemitones,
    List<VerseAnnotation>? annotations,
    BackgroundSpec? background,
  }) {
    return ProjectionSlide(
      id: id ?? this.id,
      category: category ?? this.category,
      header: header ?? this.header,
      body: body ?? this.body,
      footer: footer ?? this.footer,
      verseNumber: verseNumber ?? this.verseNumber,
      stanzaTag: stanzaTag ?? this.stanzaTag,
      showChords: showChords ?? this.showChords,
      chordTransposeSemitones:
          chordTransposeSemitones ?? this.chordTransposeSemitones,
      annotations: annotations ?? this.annotations,
      background: background ?? this.background,
    );
  }
}
