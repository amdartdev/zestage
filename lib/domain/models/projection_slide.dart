import 'package:material_ui/material_ui.dart';

export 'slide_template.dart';
import 'slide_template.dart';
import 'verse_annotation.dart';

/// Category of the currently projected slide.
enum SlideCategory { bible, song, announcement, custom, section, presentation }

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
  final String? customShaderId;

  /// Identifies the backdrop independently of its rendering preset.
  ({BackgroundType type, String? shader, String? preset}) get selectionKey =>
      (type: type, shader: customShaderId, preset: presetIdOrPath);
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final double speed;
  final double intensity;

  const BackgroundSpec({
    this.type = BackgroundType.gradient,
    this.presetIdOrPath,
    this.customShaderId,
    this.primaryColor = const Color(0xFF0F172A),
    this.secondaryColor = const Color(0xFF1E1B4B),
    this.accentColor = const Color(0xFF312E81),
    this.speed = 1.0,
    this.intensity = 1.0,
  });

  BackgroundSpec copyWith({
    BackgroundType? type,
    String? presetIdOrPath,
    String? customShaderId,
    Color? primaryColor,
    Color? secondaryColor,
    Color? accentColor,
    double? speed,
    double? intensity,
  }) {
    return BackgroundSpec(
      type: type ?? this.type,
      presetIdOrPath: presetIdOrPath ?? this.presetIdOrPath,
      customShaderId:
          customShaderId ??
          (presetIdOrPath != null || (type != null && type != this.type)
              ? null
              : this.customShaderId),
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      accentColor: accentColor ?? this.accentColor,
      speed: speed ?? this.speed,
      intensity: intensity ?? this.intensity,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    if (presetIdOrPath != null) 'presetIdOrPath': presetIdOrPath,
    if (customShaderId != null) 'customShaderId': customShaderId,
    'primaryColor': primaryColor.toARGB32(),
    'secondaryColor': secondaryColor.toARGB32(),
    'accentColor': accentColor.toARGB32(),
    'speed': speed,
    'intensity': intensity,
  };

  factory BackgroundSpec.fromJson(Map<String, dynamic> json) {
    const fallback = BackgroundSpec();
    return BackgroundSpec(
      type: BackgroundType.values.firstWhere(
        (v) => v.name == json['type'],
        orElse: () => BackgroundType.gradient,
      ),
      presetIdOrPath: json['presetIdOrPath'] as String?,
      customShaderId: json['customShaderId'] as String?,
      primaryColor: json['primaryColor'] is int
          ? Color(json['primaryColor'] as int)
          : fallback.primaryColor,
      secondaryColor: json['secondaryColor'] is int
          ? Color(json['secondaryColor'] as int)
          : fallback.secondaryColor,
      accentColor: json['accentColor'] is int
          ? Color(json['accentColor'] as int)
          : fallback.accentColor,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      intensity: (json['intensity'] as num?)?.toDouble() ?? 1.0,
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

  static const BackgroundSpec shaderStainedGlass = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'stained_glass',
    primaryColor: Color(0xFF07101F),
    secondaryColor: Color(0xFF1E1B4B),
    accentColor: Color(0xFFF59E0B),
  );

  static const BackgroundSpec shaderSanctuarySunburst = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'sanctuary_sunburst',
    primaryColor: Color(0xFF0B0F19),
    secondaryColor: Color(0xFF1E293B),
    accentColor: Color(0xFFFBBF24),
  );

  static const BackgroundSpec shaderWorshipSilk = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'worship_silk',
    primaryColor: Color(0xFF0B1026),
    secondaryColor: Color(0xFF3B0764),
    accentColor: Color(0xFFA78BFA),
  );

  static const BackgroundSpec shaderCandlelitHaze = BackgroundSpec(
    type: BackgroundType.shaderPreset,
    presetIdOrPath: 'candlelit_haze',
    primaryColor: Color(0xFF180A04),
    secondaryColor: Color(0xFF451A03),
    accentColor: Color(0xFFF59E0B),
  );

  /// Resolves a [BackgroundSpec] for one of the built-in procedural shader presets.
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
      case 'stained_glass':
        return shaderStainedGlass;
      case 'sanctuary_sunburst':
        return shaderSanctuarySunburst;
      case 'worship_silk':
        return shaderWorshipSilk;
      case 'candlelit_haze':
        return shaderCandlelitHaze;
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
  final SlideTemplate template;
  final String header;
  final String? subHeader;
  final String body;
  final String? secondaryBody;
  final String footer;
  final String speakerNotes;
  final List<String> bullets;
  final int visibleStep;
  final int totalSteps;
  final bool isProgressiveReveal;
  final bool numberedBullets;
  final bool dimPreviousBullets;
  final TextAlign? textAlignOverride;
  final double fontScaleOverride;
  final double backgroundDimOpacity;
  final int? verseNumber;
  final String? stanzaTag;
  final bool showChords;
  final int chordTransposeSemitones;
  final List<VerseAnnotation> annotations;
  final BackgroundSpec background;

  const ProjectionSlide({
    required this.id,
    required this.category,
    this.template = SlideTemplate.titleSubtitle,
    required this.header,
    this.subHeader,
    required this.body,
    this.secondaryBody,
    required this.footer,
    this.speakerNotes = '',
    this.bullets = const [],
    this.visibleStep = 0,
    this.totalSteps = 0,
    this.isProgressiveReveal = false,
    this.numberedBullets = false,
    this.dimPreviousBullets = true,
    this.textAlignOverride,
    this.fontScaleOverride = 1.0,
    this.backgroundDimOpacity = 0.0,
    this.verseNumber,
    this.stanzaTag,
    this.showChords = false,
    this.chordTransposeSemitones = 0,
    this.annotations = const [],
    this.background = BackgroundSpec.shaderAurora,
  });

  bool get hasBullets => bullets.isNotEmpty;
  bool get isProgressiveRevealActive =>
      isProgressiveReveal && totalSteps > 0 && visibleStep < totalSteps;
  bool get isFullyRevealed =>
      !isProgressiveReveal || totalSteps == 0 || visibleStep >= totalSteps;

  ProjectionSlide copyWith({
    String? id,
    SlideCategory? category,
    SlideTemplate? template,
    String? header,
    String? subHeader,
    String? body,
    String? secondaryBody,
    String? footer,
    String? speakerNotes,
    List<String>? bullets,
    int? visibleStep,
    int? totalSteps,
    bool? isProgressiveReveal,
    bool? numberedBullets,
    bool? dimPreviousBullets,
    TextAlign? textAlignOverride,
    bool clearTextAlignOverride = false,
    double? fontScaleOverride,
    double? backgroundDimOpacity,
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
      template: template ?? this.template,
      header: header ?? this.header,
      subHeader: subHeader ?? this.subHeader,
      body: body ?? this.body,
      secondaryBody: secondaryBody ?? this.secondaryBody,
      footer: footer ?? this.footer,
      speakerNotes: speakerNotes ?? this.speakerNotes,
      bullets: bullets ?? this.bullets,
      visibleStep: visibleStep ?? this.visibleStep,
      totalSteps: totalSteps ?? bullets?.length ?? this.totalSteps,
      isProgressiveReveal: isProgressiveReveal ?? this.isProgressiveReveal,
      numberedBullets: numberedBullets ?? this.numberedBullets,
      dimPreviousBullets: dimPreviousBullets ?? this.dimPreviousBullets,
      textAlignOverride: clearTextAlignOverride
          ? null
          : (textAlignOverride ?? this.textAlignOverride),
      fontScaleOverride: (fontScaleOverride ?? this.fontScaleOverride)
          .clamp(0.7, 1.4)
          .toDouble(),
      backgroundDimOpacity: (backgroundDimOpacity ?? this.backgroundDimOpacity)
          .clamp(0.0, 0.75)
          .toDouble(),
      verseNumber: verseNumber ?? this.verseNumber,
      stanzaTag: stanzaTag ?? this.stanzaTag,
      showChords: showChords ?? this.showChords,
      chordTransposeSemitones:
          chordTransposeSemitones ?? this.chordTransposeSemitones,
      annotations: annotations ?? this.annotations,
      background: background ?? this.background,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category.name,
    'template': template.id,
    'header': header,
    if (subHeader != null && subHeader!.isNotEmpty) 'subHeader': subHeader,
    'body': body,
    if (secondaryBody != null && secondaryBody!.isNotEmpty)
      'secondaryBody': secondaryBody,
    'footer': footer,
    if (speakerNotes.isNotEmpty) 'speakerNotes': speakerNotes,
    if (bullets.isNotEmpty) 'bullets': bullets,
    'visibleStep': visibleStep,
    'totalSteps': totalSteps,
    'isProgressiveReveal': isProgressiveReveal,
    if (numberedBullets) 'numberedBullets': numberedBullets,
    if (!dimPreviousBullets) 'dimPreviousBullets': dimPreviousBullets,
    if (textAlignOverride != null) 'textAlignOverride': textAlignOverride!.name,
    if (fontScaleOverride != 1.0) 'fontScaleOverride': fontScaleOverride,
    if (backgroundDimOpacity > 0.0)
      'backgroundDimOpacity': backgroundDimOpacity,
    if (verseNumber != null) 'verseNumber': verseNumber,
    if (stanzaTag != null) 'stanzaTag': stanzaTag,
    'showChords': showChords,
    'chordTransposeSemitones': chordTransposeSemitones,
    'annotations': annotations.map((a) => a.toJson()).toList(),
    'background': background.toJson(),
  };

  factory ProjectionSlide.fromJson(Map<String, dynamic> json) {
    final bulletsRaw = (json['bullets'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    final templateRaw = json['template'] as String?;
    final template = templateRaw != null
        ? SlideTemplate.fromId(templateRaw)
        : (bulletsRaw.isNotEmpty
              ? SlideTemplate.headingBullets
              : SlideTemplate.titleSubtitle);

    final totalSteps =
        (json['totalSteps'] as num?)?.toInt() ?? bulletsRaw.length;
    final visibleStep =
        (json['visibleStep'] as num?)?.toInt() ??
        (bulletsRaw.isNotEmpty ? 1 : 0);
    final isProgressive =
        (json['isProgressiveReveal'] as bool?) ?? (bulletsRaw.length > 1);
    final alignRaw = json['textAlignOverride'] as String?;
    final parsedAlign = alignRaw == null
        ? null
        : TextAlign.values.cast<TextAlign?>().firstWhere(
            (a) => a?.name == alignRaw,
            orElse: () => null,
          );

    return ProjectionSlide(
      id: json['id'] as String,
      category: SlideCategory.values.firstWhere(
        (v) => v.name == json['category'],
        orElse: () => SlideCategory.custom,
      ),
      template: template,
      header: json['header'] as String? ?? '',
      subHeader: json['subHeader'] as String?,
      body: json['body'] as String? ?? '',
      secondaryBody: json['secondaryBody'] as String?,
      footer: json['footer'] as String? ?? '',
      speakerNotes: json['speakerNotes'] as String? ?? '',
      bullets: bulletsRaw,
      visibleStep: visibleStep,
      totalSteps: totalSteps,
      isProgressiveReveal: isProgressive,
      numberedBullets: json['numberedBullets'] as bool? ?? false,
      dimPreviousBullets: json['dimPreviousBullets'] as bool? ?? true,
      textAlignOverride: parsedAlign,
      fontScaleOverride: ((json['fontScaleOverride'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.7, 1.4)
          .toDouble(),
      backgroundDimOpacity:
          ((json['backgroundDimOpacity'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 0.75)
              .toDouble(),
      verseNumber: json['verseNumber'] as int?,
      stanzaTag: json['stanzaTag'] as String?,
      showChords: json['showChords'] as bool? ?? false,
      chordTransposeSemitones: json['chordTransposeSemitones'] as int? ?? 0,
      annotations: (json['annotations'] as List<dynamic>? ?? const [])
          .map((a) => VerseAnnotation.fromJson(a as Map<String, dynamic>))
          .toList(),
      background: json['background'] is Map<String, dynamic>
          ? BackgroundSpec.fromJson(json['background'] as Map<String, dynamic>)
          : BackgroundSpec.shaderAurora,
    );
  }
}
