import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// The 3 distinct structural components of a presentation slide.
enum SlideElement { title, body, footer }

/// How the lower-third plate is filled behind its text.
enum PlateBackgroundType { solid, image, shader }

/// Configuration specification for an individual slide element box.
@immutable
class ElementBoxSpec {
  final bool visible;
  final int order; // 0 = first/top, 1 = middle, 2 = bottom/last
  final TextAlign alignment;
  final double fontSizeScale; // Multiplier relative to base font size
  final bool isBold;
  final bool showAccentBar; // Decorative colored accent line underneath
  final double spacingAfter;
  final Rect? bounds;

  const ElementBoxSpec({
    this.visible = true,
    this.order = 0,
    this.alignment = TextAlign.center,
    this.fontSizeScale = 1.0,
    this.isBold = false,
    this.showAccentBar = false,
    this.spacingAfter = 12.0,
    this.bounds,
  });

  ElementBoxSpec copyWith({
    bool? visible,
    int? order,
    TextAlign? alignment,
    double? fontSizeScale,
    bool? isBold,
    bool? showAccentBar,
    double? spacingAfter,
    Rect? bounds,
  }) {
    return ElementBoxSpec(
      visible: visible ?? this.visible,
      order: order ?? this.order,
      alignment: alignment ?? this.alignment,
      fontSizeScale: fontSizeScale ?? this.fontSizeScale,
      isBold: isBold ?? this.isBold,
      showAccentBar: showAccentBar ?? this.showAccentBar,
      spacingAfter: spacingAfter ?? this.spacingAfter,
      bounds: bounds ?? this.bounds,
    );
  }

  Map<String, dynamic> toJson() => {
    'visible': visible,
    'order': order,
    'alignment': alignment.name,
    'fontSizeScale': fontSizeScale,
    'isBold': isBold,
    'showAccentBar': showAccentBar,
    'spacingAfter': spacingAfter,
    if (bounds case final rect?)
      'bounds': [rect.left, rect.top, rect.width, rect.height],
  };

  factory ElementBoxSpec.fromJson(Map<String, dynamic> json) {
    TextAlign parseAlign(String? str) {
      if (str == null) return TextAlign.center;
      for (final a in TextAlign.values) {
        if (a.name == str) return a;
      }
      return TextAlign.center;
    }

    return ElementBoxSpec(
      visible: json['visible'] as bool? ?? true,
      order: json['order'] as int? ?? 0,
      alignment: parseAlign(json['alignment'] as String?),
      fontSizeScale: (json['fontSizeScale'] as num?)?.toDouble() ?? 1.0,
      isBold: json['isBold'] as bool? ?? false,
      showAccentBar: json['showAccentBar'] as bool? ?? false,
      spacingAfter: (json['spacingAfter'] as num?)?.toDouble() ?? 12.0,
      bounds: _readBounds(json['bounds']),
    );
  }

  static Rect? _readBounds(Object? value) {
    if (value is! List ||
        value.length != 4 ||
        value.any((v) => v is! num || !v.isFinite)) {
      return null;
    }
    final [x, y, width, height] = value
        .cast<num>()
        .map((v) => v.toDouble())
        .toList();
    if (width <= 0 ||
        height <= 0 ||
        x < 0 ||
        y < 0 ||
        x + width > 1.000001 ||
        y + height > 1.000001) {
      return null;
    }
    return Rect.fromLTWH(x, y, width, height);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ElementBoxSpec &&
          other.visible == visible &&
          other.order == order &&
          other.alignment == alignment &&
          other.fontSizeScale == fontSizeScale &&
          other.isBold == isBold &&
          other.showAccentBar == showAccentBar &&
          other.spacingAfter == spacingAfter &&
          other.bounds == bounds;

  @override
  int get hashCode => Object.hash(
    visible,
    order,
    alignment,
    fontSizeScale,
    isBold,
    showAccentBar,
    spacingAfter,
    bounds,
  );
}

/// Customizable layout geometry defining the spatial arrangement of Title,
/// Body, and Footer across outputs (Live View, Display Output, NDI Output, or Overlay).
@immutable
class OutputLayoutConfig {
  bool get hasRegionBounds =>
      sortedElements.any((region) => specFor(region).bounds != null);

  Rect regionBounds(SlideElement region) =>
      specFor(region).bounds ??
      (isLowerThird
          ? switch (region) {
              SlideElement.title => const Rect.fromLTWH(.045, .67, .91, .07),
              SlideElement.body => const Rect.fromLTWH(.045, .74, .91, .19),
              SlideElement.footer => const Rect.fromLTWH(.045, .94, .91, .04),
            }
          : switch (region) {
              SlideElement.title => Rect.fromLTWH(
                .03,
                id == 'title_bottom' ? .88 : .03,
                .94,
                .10,
              ),
              SlideElement.body => const Rect.fromLTWH(.065, .16, .87, .71),
              SlideElement.footer => Rect.fromLTWH(
                .03,
                id == 'title_bottom' ? .03 : .89,
                .94,
                .08,
              ),
            });

  OutputLayoutConfig withRegionBounds() => copyWith(
    titleSpec: titleSpec.copyWith(bounds: regionBounds(SlideElement.title)),
    bodySpec: bodySpec.copyWith(bounds: regionBounds(SlideElement.body)),
    footerSpec: footerSpec.copyWith(bounds: regionBounds(SlideElement.footer)),
  );

  final String id;
  final String name;
  final ElementBoxSpec titleSpec;
  final ElementBoxSpec bodySpec;
  final ElementBoxSpec footerSpec;
  final MainAxisAlignment verticalAlignment;
  final double contentWidthPercent; // 0.5 to 1.0 (clamped)
  final double paddingHorizontal;
  final double paddingVertical;
  final bool isLowerThird; // Whether anchored to bottom
  final double cardBackgroundOpacity; // 0.0 (transparent) to 1.0 (opaque)
  final bool showCardBorder;
  final bool semanticHighlight;
  final Color plateBackgroundColor;
  final Color plateBorderColor;
  final PlateBackgroundType plateBackgroundType;
  final String? plateImagePath;
  final String? plateShaderId;

  static const Color defaultPlateBackgroundColor = Color(0xFF080B10);
  static const Color defaultPlateBorderColor = Color(0xFFF8D46B);

  bool get plateUsesImage =>
      plateBackgroundType == PlateBackgroundType.image &&
      (plateImagePath?.trim().isNotEmpty ?? false);

  bool get plateUsesShader =>
      plateBackgroundType == PlateBackgroundType.shader &&
      (plateShaderId?.trim().isNotEmpty ?? false);

  const OutputLayoutConfig({
    this.id = 'standard',
    this.name = 'Standard Broadcast',
    this.titleSpec = const ElementBoxSpec(
      visible: true,
      order: 0,
      alignment: TextAlign.center,
      fontSizeScale: 0.45,
      isBold: true,
      showAccentBar: true,
      spacingAfter: 14.0,
    ),
    this.bodySpec = const ElementBoxSpec(
      visible: true,
      order: 1,
      alignment: TextAlign.center,
      fontSizeScale: 1.0,
      isBold: false,
      showAccentBar: false,
      spacingAfter: 12.0,
    ),
    this.footerSpec = const ElementBoxSpec(
      visible: true,
      order: 2,
      alignment: TextAlign.center,
      fontSizeScale: 0.38,
      isBold: false,
      showAccentBar: false,
      spacingAfter: 0.0,
    ),
    this.verticalAlignment = MainAxisAlignment.center,
    this.contentWidthPercent = 0.90,
    this.paddingHorizontal = 32.0,
    this.paddingVertical = 36.0,
    this.isLowerThird = false,
    this.cardBackgroundOpacity = 0.0,
    this.semanticHighlight = true,
    this.showCardBorder = false,
    this.plateBackgroundColor = defaultPlateBackgroundColor,
    this.plateBorderColor = defaultPlateBorderColor,
    this.plateBackgroundType = PlateBackgroundType.solid,
    this.plateImagePath,
    this.plateShaderId,
  });

  /// Standard projection layout (Title top with accent line, Body centered, Footer bottom).
  static const OutputLayoutConfig standard = OutputLayoutConfig();

  /// Standard 16:9 widescreen layout alias.
  static const OutputLayoutConfig widescreen16x9 = standard;

  /// Worship Lyrics Centered (Body center stage, subtle Title top, Footer bottom).
  static const OutputLayoutConfig lyricsCentered = OutputLayoutConfig(
    id: 'lyrics_centered',
    name: 'Worship Lyrics (Centered)',
    titleSpec: ElementBoxSpec(
      visible: false,
      order: 0,
      alignment: TextAlign.center,
      fontSizeScale: 0.40,
      spacingAfter: 8.0,
    ),
    bodySpec: ElementBoxSpec(
      visible: true,
      order: 1,
      alignment: TextAlign.center,
      fontSizeScale: 1.15,
      isBold: false,
      spacingAfter: 8.0,
    ),
    footerSpec: ElementBoxSpec(
      visible: true,
      order: 2,
      alignment: TextAlign.center,
      fontSizeScale: 0.35,
      spacingAfter: 0.0,
    ),
    verticalAlignment: MainAxisAlignment.center,
    contentWidthPercent: 0.92,
  );

  /// Scripture Classic (Prominent Title/Reference header top, Body center, Bible Translation footer).
  static const OutputLayoutConfig scriptureClassic = OutputLayoutConfig(
    id: 'scripture_classic',
    name: 'Scripture Classic',
    titleSpec: ElementBoxSpec(
      visible: true,
      order: 0,
      alignment: TextAlign.center,
      fontSizeScale: 0.48,
      isBold: true,
      showAccentBar: true,
      spacingAfter: 16.0,
    ),
    bodySpec: ElementBoxSpec(
      visible: true,
      order: 1,
      alignment: TextAlign.center,
      fontSizeScale: 1.0,
      isBold: false,
      spacingAfter: 12.0,
    ),
    footerSpec: ElementBoxSpec(
      visible: true,
      order: 2,
      alignment: TextAlign.center,
      fontSizeScale: 0.36,
      spacingAfter: 0.0,
    ),
    verticalAlignment: MainAxisAlignment.center,
    contentWidthPercent: 0.88,
  );

  /// Title at Bottom (Body top/center, Title & Citation anchored at bottom).
  static const OutputLayoutConfig titleBottom = OutputLayoutConfig(
    id: 'title_bottom',
    name: 'Title at Bottom',
    titleSpec: ElementBoxSpec(
      visible: true,
      order: 2,
      alignment: TextAlign.center,
      fontSizeScale: 0.42,
      isBold: true,
      showAccentBar: true,
      spacingAfter: 0.0,
    ),
    bodySpec: ElementBoxSpec(
      visible: true,
      order: 0,
      alignment: TextAlign.center,
      fontSizeScale: 1.0,
      spacingAfter: 16.0,
    ),
    footerSpec: ElementBoxSpec(
      visible: true,
      order: 1,
      alignment: TextAlign.center,
      fontSizeScale: 0.36,
      spacingAfter: 8.0,
    ),
    verticalAlignment: MainAxisAlignment.center,
    contentWidthPercent: 0.90,
  );

  /// OBS Lower-Third Overlay default preset.
  static const OutputLayoutConfig defaultOverlay = OutputLayoutConfig(
    id: 'default_overlay',
    name: 'OBS Lower-Third Overlay',
    titleSpec: ElementBoxSpec(
      visible: true,
      order: 0,
      alignment: TextAlign.left,
      fontSizeScale: 0.45,
      isBold: true,
      showAccentBar: true,
      spacingAfter: 8.0,
    ),
    bodySpec: ElementBoxSpec(
      visible: true,
      order: 1,
      alignment: TextAlign.left,
      fontSizeScale: 0.85,
      isBold: false,
      spacingAfter: 6.0,
    ),
    footerSpec: ElementBoxSpec(
      visible: false,
      order: 2,
      alignment: TextAlign.left,
      fontSizeScale: 0.35,
      spacingAfter: 0.0,
    ),
    verticalAlignment: MainAxisAlignment.end,
    contentWidthPercent: 0.90,
    paddingHorizontal: 48.0,
    paddingVertical: 24.0,
    isLowerThird: true,
    cardBackgroundOpacity: 0.85,
    showCardBorder: true,
  );

  /// Returns the 3 elements sorted by their defined [order].
  List<SlideElement> get sortedElements {
    final elements = [
      (SlideElement.title, titleSpec.order),
      (SlideElement.body, bodySpec.order),
      (SlideElement.footer, footerSpec.order),
    ];
    elements.sort((a, b) => a.$2.compareTo(b.$2));
    return elements.map((e) => e.$1).toList();
  }

  ElementBoxSpec specFor(SlideElement element) {
    switch (element) {
      case SlideElement.title:
        return titleSpec;
      case SlideElement.body:
        return bodySpec;
      case SlideElement.footer:
        return footerSpec;
    }
  }

  OutputLayoutConfig copyWith({
    String? id,
    String? name,
    ElementBoxSpec? titleSpec,
    ElementBoxSpec? bodySpec,
    ElementBoxSpec? footerSpec,
    MainAxisAlignment? verticalAlignment,
    double? contentWidthPercent,
    double? paddingHorizontal,
    double? paddingVertical,
    bool? isLowerThird,
    double? cardBackgroundOpacity,
    bool? showCardBorder,
    bool? semanticHighlight,
    Color? plateBackgroundColor,
    Color? plateBorderColor,
    PlateBackgroundType? plateBackgroundType,
    String? plateImagePath,
    bool clearPlateImagePath = false,
    String? plateShaderId,
    bool clearPlateShaderId = false,
  }) {
    return OutputLayoutConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      titleSpec: titleSpec ?? this.titleSpec,
      bodySpec: bodySpec ?? this.bodySpec,
      footerSpec: footerSpec ?? this.footerSpec,
      verticalAlignment: verticalAlignment ?? this.verticalAlignment,
      contentWidthPercent: contentWidthPercent ?? this.contentWidthPercent,
      paddingHorizontal: paddingHorizontal ?? this.paddingHorizontal,
      paddingVertical: paddingVertical ?? this.paddingVertical,
      isLowerThird: isLowerThird ?? this.isLowerThird,
      cardBackgroundOpacity:
          cardBackgroundOpacity ?? this.cardBackgroundOpacity,
      showCardBorder: showCardBorder ?? this.showCardBorder,
      semanticHighlight: semanticHighlight ?? this.semanticHighlight,
      plateBackgroundColor:
          plateBackgroundColor ?? this.plateBackgroundColor,
      plateBorderColor: plateBorderColor ?? this.plateBorderColor,
      plateBackgroundType: plateBackgroundType ?? this.plateBackgroundType,
      plateImagePath: clearPlateImagePath
          ? null
          : (plateImagePath ?? this.plateImagePath),
      plateShaderId: clearPlateShaderId
          ? null
          : (plateShaderId ?? this.plateShaderId),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'titleSpec': titleSpec.toJson(),
    'bodySpec': bodySpec.toJson(),
    'footerSpec': footerSpec.toJson(),
    'verticalAlignment': verticalAlignment.name,
    'contentWidthPercent': contentWidthPercent,
    'paddingHorizontal': paddingHorizontal,
    'paddingVertical': paddingVertical,
    'isLowerThird': isLowerThird,
    'cardBackgroundOpacity': cardBackgroundOpacity,
    'showCardBorder': showCardBorder,
    'semanticHighlight': semanticHighlight,
    'plateBackgroundColor': plateBackgroundColor.toARGB32(),
    'plateBorderColor': plateBorderColor.toARGB32(),
    'plateBackgroundType': plateBackgroundType.name,
    if (plateImagePath != null) 'plateImagePath': plateImagePath,
    if (plateShaderId != null) 'plateShaderId': plateShaderId,
  };

  factory OutputLayoutConfig.fromJson(Map<String, dynamic> json) {
    MainAxisAlignment parseVAlign(String? str) {
      if (str == null) return MainAxisAlignment.center;
      for (final a in MainAxisAlignment.values) {
        if (a.name == str) return a;
      }
      return MainAxisAlignment.center;
    }

    Color parseColor(Object? value, Color fallback) {
      if (value is int) return Color(value);
      if (value is num) return Color(value.toInt());
      return fallback;
    }

    PlateBackgroundType parsePlateBackgroundType(String? str) {
      for (final type in PlateBackgroundType.values) {
        if (type.name == str) return type;
      }
      return PlateBackgroundType.solid;
    }

    String? parseOptionalString(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return OutputLayoutConfig(
      id: json['id'] as String? ?? 'custom',
      name: json['name'] as String? ?? 'Custom Layout',
      titleSpec: json['titleSpec'] != null
          ? ElementBoxSpec.fromJson(json['titleSpec'] as Map<String, dynamic>)
          : const ElementBoxSpec(),
      bodySpec: json['bodySpec'] != null
          ? ElementBoxSpec.fromJson(json['bodySpec'] as Map<String, dynamic>)
          : const ElementBoxSpec(order: 1),
      footerSpec: json['footerSpec'] != null
          ? ElementBoxSpec.fromJson(json['footerSpec'] as Map<String, dynamic>)
          : const ElementBoxSpec(order: 2),
      verticalAlignment: parseVAlign(json['verticalAlignment'] as String?),
      contentWidthPercent:
          (json['contentWidthPercent'] as num?)?.toDouble() ?? 0.90,
      paddingHorizontal:
          (json['paddingHorizontal'] as num?)?.toDouble() ?? 32.0,
      paddingVertical: (json['paddingVertical'] as num?)?.toDouble() ?? 36.0,
      isLowerThird: json['isLowerThird'] as bool? ?? false,
      cardBackgroundOpacity:
          (json['cardBackgroundOpacity'] as num?)?.toDouble() ?? 0.0,
      showCardBorder: json['showCardBorder'] as bool? ?? false,
      semanticHighlight: json['semanticHighlight'] as bool? ?? true,
      plateBackgroundColor: parseColor(
        json['plateBackgroundColor'],
        OutputLayoutConfig.defaultPlateBackgroundColor,
      ),
      plateBorderColor: parseColor(
        json['plateBorderColor'],
        OutputLayoutConfig.defaultPlateBorderColor,
      ),
      plateBackgroundType: parsePlateBackgroundType(
        json['plateBackgroundType'] as String?,
      ),
      plateImagePath: parseOptionalString(json['plateImagePath']),
      plateShaderId: parseOptionalString(json['plateShaderId']),
    );
  }

  String toRawJson() => jsonEncode(toJson());
  factory OutputLayoutConfig.fromRawJson(String str) =>
      OutputLayoutConfig.fromJson(jsonDecode(str) as Map<String, dynamic>);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutputLayoutConfig &&
          other.id == id &&
          other.titleSpec == titleSpec &&
          other.bodySpec == bodySpec &&
          other.footerSpec == footerSpec &&
          other.verticalAlignment == verticalAlignment &&
          other.contentWidthPercent == contentWidthPercent &&
          other.paddingHorizontal == paddingHorizontal &&
          other.paddingVertical == paddingVertical &&
          other.isLowerThird == isLowerThird &&
          other.cardBackgroundOpacity == cardBackgroundOpacity &&
          other.showCardBorder == showCardBorder &&
          other.semanticHighlight == semanticHighlight &&
          other.plateBackgroundColor == plateBackgroundColor &&
          other.plateBorderColor == plateBorderColor &&
          other.plateBackgroundType == plateBackgroundType &&
          other.plateImagePath == plateImagePath &&
          other.plateShaderId == plateShaderId;

  @override
  int get hashCode => Object.hash(
    id,
    titleSpec,
    bodySpec,
    footerSpec,
    verticalAlignment,
    contentWidthPercent,
    paddingHorizontal,
    paddingVertical,
    isLowerThird,
    cardBackgroundOpacity,
    showCardBorder,
    semanticHighlight,
    plateBackgroundColor,
    plateBorderColor,
    plateBackgroundType,
    plateImagePath,
    plateShaderId,
  );
}
