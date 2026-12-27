import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../core/config/app_branding.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/custom_shader_spec.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/verse_annotation.dart';
import '../layers/background_layer.dart';
import '../shaders/procedural_shader_manager.dart';
import '../../studio_ui/components/common/studio_primitives.dart';

/// Resolves an exact plate shader id to a renderable [BackgroundSpec].
///
/// Saved custom shaders and curated presets render as their base procedural
/// pattern with configured colors/speed/intensity. Unknown ids return `null`
/// so callers can fall back to the solid plate color.
BackgroundSpec? resolvePlateShaderBackground(
  String? shaderId,
  List<CustomShaderSpec> customShaders,
) {
  final id = shaderId?.trim();
  if (id == null || id.isEmpty) return null;
  for (final shader in customShaders) {
    if (shader.id == id) return shader.toBackgroundSpec();
  }
  for (final preset in ShaderPreset.values) {
    if (preset.id == id) return BackgroundSpec.forShaderPreset(id);
  }
  for (final shader in CustomShaderSpec.defaultPresets) {
    if (shader.id == id) return shader.toBackgroundSpec();
  }
  return null;
}

/// Hardware-accelerated 16:9 slide compositor shared across the Operator Preview,
/// Sanctuary Projector, and Native NDI Video Output.
///
/// Isolates the Background Layer and the Text Overlay Layer inside separate
/// [RepaintBoundary] widgets so static slides consume 0% CPU/GPU and
/// background animations never force text re-layout.
class VirtualSlideCanvas extends StatelessWidget {
  final ProjectionSlide? slide;
  final SlideStyle style;
  final ScreenDisplayState displayState;
  final bool isEcoMode;
  final bool isMuted;
  final bool holdBackground;
  final BroadcastTypographySpec typography;
  final BackgroundSpec? backgroundOverride;
  final OutputLayoutConfig? layoutConfig;
  final List<CustomShaderSpec> customShaders;
  OutputLayoutConfig? get layout => layoutConfig;

  const VirtualSlideCanvas({
    super.key,
    required this.slide,
    this.style = SlideStyle.fullScreenDefault,
    this.displayState = ScreenDisplayState.displayed,
    this.isEcoMode = false,
    this.isMuted = false,
    this.holdBackground = false,
    this.typography = const BroadcastTypographySpec(),
    this.backgroundOverride,
    OutputLayoutConfig? layoutConfig,
    OutputLayoutConfig? layout,
    this.customShaders = const [],
  }) : layoutConfig = layoutConfig ?? layout;

  @override
  Widget build(BuildContext context) {
    final holdMotion =
        holdBackground ||
        displayState == ScreenDisplayState.frozen ||
        MediaQuery.disableAnimationsOf(context);
    final colors = context.studioColors;
    final effectiveBackground =
        backgroundOverride ?? slide?.background ?? BackgroundSpec.shaderAurora;

    final effectiveLayout =
        layoutConfig ??
        (style.templateMode == OutputTemplateMode.lowerThirdOverlay
            ? OutputLayoutConfig.defaultOverlay
            : OutputLayoutConfig.standard);

    final hasSlideContent =
        slide != null &&
        (slide!.body.trim().isNotEmpty ||
            slide!.header.trim().isNotEmpty ||
            slide!.bullets.isNotEmpty);
    final cleanText = (slide != null && slide!.body.trim().isNotEmpty)
        ? (slide!.category == SlideCategory.song
              ? ChordParser.stripChords(slide!.body)
              : slide!.body)
        : (slide != null && slide!.bullets.isNotEmpty
              ? slide!.bullets.join('\n')
              : (hasSlideContent ? '' : 'Standby'));
    final headerText = hasSlideContent && slide!.header.trim().isNotEmpty
        ? slide!.header.trim()
        : (hasSlideContent ? '' : 'NO SLIDE CUED');
    final footerText = hasSlideContent && slide!.footer.trim().isNotEmpty
        ? slide!.footer.trim()
        : '';
    final annotations = slide?.annotations ?? const <VerseAnnotation>[];
    final segments = sliceTextWithAnnotations(cleanText, annotations);

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
          // Normalize relative to standard preview height so NDI, preview,
          // and projector scale identically.
          final scaleFactor = (canvasSize.height / 204.0).clamp(0.65, 5.5);

          final isBlackout = displayState == ScreenDisplayState.blackScreen;
          final isLogoScreen = displayState == ScreenDisplayState.logoScreen;
          final isTextHidden = isBlackout || isLogoScreen;

          final outline = typography.outlineThickness * scaleFactor / 2;
          final outlineShadows = [
            for (final (x, y) in const [(-1, -1), (-1, 1), (1, -1), (1, 1)])
              Shadow(
                offset: Offset(x * outline, y * outline),
                color: StudioProjectionColors.stroke,
              ),
          ];
          // 1. Build Body Spans
          final bodySpec = effectiveLayout.bodySpec;
          final effectiveBodyAlign =
              slide?.textAlignOverride ?? bodySpec.alignment;
          final baseBodyFontSize =
              typography.fontSize *
              bodySpec.fontSizeScale *
              (slide?.fontScaleOverride ?? 1.0) *
              scaleFactor;

          final List<TextSpan> textSpans = segments.map((seg) {
            final adaptedHighlight =
                seg.isHighlighted &&
                style.templateMode == OutputTemplateMode.lowerThirdOverlay &&
                effectiveLayout.semanticHighlight;
            final isBold =
                adaptedHighlight ||
                seg.isBold ||
                typography.isBold ||
                bodySpec.isBold;
            final isItalic = seg.isItalic || typography.isItalic;
            final isStrikethrough =
                seg.isStrikethrough || typography.isStrikethrough;
            final isUnderlined = seg.isUnderlined;
            final isDimmed = seg.isDimmedBySpotlight;
            final baseColor =
                seg.foregroundColor ??
                typography.customTextColor ??
                Colors.white;
            final effectiveColor = isDimmed
                ? baseColor.withValues(alpha: 0.35)
                : baseColor;

            return TextSpan(
              text: seg.text,
              style: TextStyle(
                fontFamily: typography.fontFamily,
                fontSize: baseBodyFontSize,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w400,
                fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
                decoration: TextDecoration.combine([
                  if (isUnderlined || adaptedHighlight)
                    TextDecoration.underline,
                  if (isStrikethrough) TextDecoration.lineThrough,
                ]),
                color: adaptedHighlight
                    ? StudioProjectionColors.gold
                    : effectiveColor,
                backgroundColor: seg.isHighlighted && !adaptedHighlight
                    ? (seg.highlightColor ??
                              const Color(StudioColors.highlightGoldArgb))
                          .withValues(alpha: 0.4)
                    : null,
                height: 1.25,
                shadows: [
                  ...outlineShadows,
                  Shadow(
                    color: Colors.black87,
                    blurRadius: 10 * scaleFactor,
                    offset: Offset(0, 2 * scaleFactor),
                  ),
                ],
              ),
            );
          }).toList();

          // 2. Build 3 Layout Elements according to OutputLayoutConfig
          final elementWidgets = <SlideElement, Widget>{};

          for (final element in effectiveLayout.sortedElements) {
            switch (element) {
              case SlideElement.title:
                final spec = effectiveLayout.titleSpec;
                if (!spec.visible || headerText.isEmpty) break;
                final titleFontSize =
                    typography.fontSize * spec.fontSizeScale * scaleFactor;

                elementWidgets[element] = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: _crossAxisFromAlign(spec.alignment),
                  children: [
                    Text(
                      headerText.toUpperCase(),
                      textAlign: spec.alignment,
                      style: TextStyle(
                        fontFamily: typography.fontFamily,
                        fontSize: titleFontSize.clamp(
                          8.0 * scaleFactor,
                          48.0 * scaleFactor,
                        ),
                        fontWeight: spec.isBold
                            ? FontWeight.bold
                            : FontWeight.w600,
                        letterSpacing: 2.0 * scaleFactor,
                        color: StudioProjectionColors.header,
                        shadows: [
                          Shadow(
                            color: Colors.black87,
                            blurRadius: 8 * scaleFactor,
                            offset: Offset(0, 1.5 * scaleFactor),
                          ),
                        ],
                      ),
                    ),
                    if (slide?.subHeader != null &&
                        slide!.subHeader!.isNotEmpty) ...[
                      SizedBox(height: 3 * scaleFactor),
                      Text(
                        slide!.subHeader!,
                        textAlign: spec.alignment,
                        style: TextStyle(
                          fontFamily: typography.fontFamily,
                          fontSize: (titleFontSize * 0.7).clamp(
                            7.0 * scaleFactor,
                            24.0 * scaleFactor,
                          ),
                          fontWeight: FontWeight.w400,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                    if (spec.showAccentBar) ...[
                      SizedBox(height: 4 * scaleFactor),
                      Container(
                        width: 24 * scaleFactor,
                        height: 2 * scaleFactor,
                        decoration: BoxDecoration(
                          color: colors.lime,
                          borderRadius: BorderRadius.circular(2 * scaleFactor),
                          boxShadow: [
                            BoxShadow(
                              color: colors.lime.withValues(alpha: 0.6),
                              blurRadius: 6 * scaleFactor,
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (!effectiveLayout.hasRegionBounds &&
                        spec.spacingAfter > 0)
                      SizedBox(height: spec.spacingAfter * scaleFactor),
                  ],
                );
                break;

              case SlideElement.body:
                final spec = effectiveLayout.bodySpec;
                if (!spec.visible) break;
                if (slide?.template == SlideTemplate.blankCanvas) break;

                Widget bodyContent;
                final template = slide?.template;
                if (slide != null &&
                    template == SlideTemplate.twoColumn &&
                    slide!.secondaryBody != null &&
                    slide!.secondaryBody!.isNotEmpty) {
                  bodyContent = Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: Text(
                          cleanText,
                          textAlign: slide!.textAlignOverride ?? TextAlign.left,
                          style: TextStyle(
                            fontFamily: typography.fontFamily,
                            fontSize: baseBodyFontSize * 0.9,
                            color: Colors.white,
                            height: 1.25,
                          ),
                        ),
                      ),
                      SizedBox(width: 20 * scaleFactor),
                      Container(
                        width: 1.5 * scaleFactor,
                        height: 80 * scaleFactor,
                        color: Colors.white24,
                      ),
                      SizedBox(width: 20 * scaleFactor),
                      Flexible(
                        child: Text(
                          slide!.secondaryBody!,
                          textAlign: slide!.textAlignOverride ?? TextAlign.left,
                          style: TextStyle(
                            fontFamily: typography.fontFamily,
                            fontSize: baseBodyFontSize * 0.9,
                            color: Colors.white70,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  );
                } else if (slide != null &&
                    template == SlideTemplate.keyQuote) {
                  bodyContent = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '“$cleanText”',
                        textAlign:
                            slide!.textAlignOverride ?? TextAlign.center,
                        style: TextStyle(
                          fontFamily: typography.fontFamily,
                          fontSize: baseBodyFontSize * 1.15,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          height: 1.3,
                        ),
                      ),
                    ],
                  );
                } else if (slide != null &&
                    template == SlideTemplate.scriptureCallout) {
                  bodyContent = Container(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: colors.lime,
                          width: 3.5 * scaleFactor,
                        ),
                      ),
                    ),
                    padding: EdgeInsets.only(left: 14 * scaleFactor),
                    child: Text(
                      '“$cleanText”',
                      textAlign: slide!.textAlignOverride ?? TextAlign.left,
                      style: TextStyle(
                        fontFamily: typography.fontFamily,
                        fontSize: baseBodyFontSize * 1.05,
                        fontStyle: FontStyle.italic,
                        color: Colors.white.withValues(alpha: 0.95),
                        height: 1.3,
                      ),
                    ),
                  );
                } else if (slide != null && slide!.hasBullets) {
                  final bullets = slide!.bullets;
                  final isProgressive =
                      slide!.isProgressiveReveal && slide!.visibleStep > 0;
                  final visibleCount = isProgressive
                      ? slide!.visibleStep.clamp(1, bullets.length)
                      : bullets.length;
                  final bulletAnimDuration = isEcoMode || holdMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220);

                  bodyContent = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: _crossAxisFromAlign(effectiveBodyAlign),
                    children: [
                      for (var idx = 0; idx < visibleCount; idx++) ...[
                        Builder(
                          builder: (context) {
                            final isCurrent =
                                isProgressive && (idx == visibleCount - 1);
                            final opacity =
                                isProgressive && slide!.dimPreviousBullets
                                ? (isCurrent ? 1.0 : 0.35)
                                : 1.0;
                            final marker = slide!.numberedBullets
                                ? '${idx + 1}. '
                                : '• ';
                            return AnimatedOpacity(
                              duration: bulletAnimDuration,
                              opacity: opacity,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 9.0 * scaleFactor,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      marker,
                                      style: TextStyle(
                                        fontFamily: typography.fontFamily,
                                        fontSize: baseBodyFontSize,
                                        fontWeight: FontWeight.bold,
                                        color: isCurrent
                                            ? colors.lime
                                            : Colors.white,
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        bullets[idx],
                                        textAlign: effectiveBodyAlign,
                                        style: TextStyle(
                                          fontFamily: typography.fontFamily,
                                          fontSize: baseBodyFontSize,
                                          fontWeight: isCurrent
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: Colors.white,
                                          height: 1.25,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  );
                } else {
                  if (cleanText.isEmpty) break;
                  bodyContent = Text.rich(
                    TextSpan(children: textSpans),
                    textAlign: effectiveBodyAlign,
                  );
                }

                elementWidgets[element] = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: _crossAxisFromAlign(spec.alignment),
                  children: [
                    bodyContent,
                    if (spec.showAccentBar) ...[
                      SizedBox(height: 6 * scaleFactor),
                      Container(
                        width: 32 * scaleFactor,
                        height: 2 * scaleFactor,
                        color: colors.lime,
                      ),
                    ],
                    if (!effectiveLayout.hasRegionBounds &&
                        spec.spacingAfter > 0)
                      SizedBox(height: spec.spacingAfter * scaleFactor),
                  ],
                );
                break;

              case SlideElement.footer:
                final spec = effectiveLayout.footerSpec;
                if (!spec.visible || footerText.isEmpty) break;
                final footerFontSize =
                    typography.fontSize * spec.fontSizeScale * scaleFactor;

                elementWidgets[element] = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: _crossAxisFromAlign(spec.alignment),
                  children: [
                    Text(
                      footerText,
                      textAlign: spec.alignment,
                      style: TextStyle(
                        fontFamily: typography.fontFamily,
                        fontSize: footerFontSize.clamp(
                          7.0 * scaleFactor,
                          36.0 * scaleFactor,
                        ),
                        fontWeight: spec.isBold
                            ? FontWeight.bold
                            : FontWeight.w500,
                        letterSpacing: 1.2 * scaleFactor,
                        color: Colors.white70,
                        shadows: [
                          Shadow(
                            color: Colors.black87,
                            blurRadius: 6 * scaleFactor,
                            offset: Offset(0, 1 * scaleFactor),
                          ),
                        ],
                      ),
                    ),
                    if (spec.showAccentBar) ...[
                      SizedBox(height: 3 * scaleFactor),
                      Container(
                        width: 18 * scaleFactor,
                        height: 1.5 * scaleFactor,
                        color: colors.lime,
                      ),
                    ],
                    if (!effectiveLayout.hasRegionBounds &&
                        spec.spacingAfter > 0)
                      SizedBox(height: spec.spacingAfter * scaleFactor),
                  ],
                );
                break;
            }
          }

          final isLowerThird =
              effectiveLayout.isLowerThird ||
              style.templateMode == OutputTemplateMode.lowerThirdOverlay;

          Widget contentBox = ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: canvasSize.width * effectiveLayout.contentWidthPercent,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: effectiveLayout.verticalAlignment,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: elementWidgets.values.toList(),
            ),
          );

          if (effectiveLayout.cardBackgroundOpacity > 0.0) {
            contentBox = _PlateSurface(
              key: const ValueKey('lower_third_card_plate'),
              layout: effectiveLayout,
              borderRadius: BorderRadius.circular(12 * scaleFactor),
              customShaders: customShaders,
              holdMotion: holdMotion,
              isEcoMode: isEcoMode,
              showShadow: true,
              border: effectiveLayout.showCardBorder
                  ? Border.all(
                      color: effectiveLayout.plateBorderColor,
                      width: 1 * scaleFactor,
                    )
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal:
                      effectiveLayout.paddingHorizontal * 0.6 * scaleFactor,
                  vertical:
                      effectiveLayout.paddingVertical * 0.5 * scaleFactor,
                ),
                child: contentBox,
              ),
            );
          }

          Rect pixels(Rect rect) => Rect.fromLTWH(
            rect.left * canvasSize.width,
            rect.top * canvasSize.height,
            rect.width * canvasSize.width,
            rect.height * canvasSize.height,
          );
          Rect? plate;
          if (isLowerThird && effectiveLayout.hasRegionBounds) {
            for (final region in elementWidgets.keys) {
              final rect = pixels(effectiveLayout.regionBounds(region));
              plate = plate?.expandToInclude(rect) ?? rect;
            }
            plate = plate
                ?.inflate(4 * scaleFactor)
                .intersect(Offset.zero & canvasSize);
          }
          final positionedContent = Stack(
            children: [
              if (plate != null)
                Positioned.fromRect(
                  rect: plate,
                  child: _PlateSurface(
                    key: const ValueKey('lower_third_plate'),
                    layout: effectiveLayout,
                    borderRadius: BorderRadius.circular(5 * scaleFactor),
                    customShaders: customShaders,
                    holdMotion: holdMotion,
                    isEcoMode: isEcoMode,
                    border: effectiveLayout.showCardBorder
                        ? Border(
                            top: BorderSide(
                              color: effectiveLayout.plateBorderColor,
                              width: scaleFactor,
                            ),
                          )
                        : null,
                  ),
                ),
              for (final entry in elementWidgets.entries)
                Positioned.fromRect(
                  rect: pixels(effectiveLayout.regionBounds(entry.key)),
                  child: ClipRect(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: switch (effectiveLayout
                          .specFor(entry.key)
                          .alignment) {
                        TextAlign.left ||
                        TextAlign.start => Alignment.centerLeft,
                        TextAlign.right ||
                        TextAlign.end => Alignment.centerRight,
                        _ => Alignment.center,
                      },
                      child: SizedBox(
                        width:
                            canvasSize.width *
                            effectiveLayout.regionBounds(entry.key).width,
                        child: entry.value,
                      ),
                    ),
                  ),
                ),
            ],
          );
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Layer 0: Isolated Background RepaintBoundary (Procedural GLSL Shaders / Media)
                RepaintBoundary(
                  child: TickerMode(
                    enabled: !holdMotion,
                    child: BackgroundLayer(
                      background: effectiveBackground,
                      templateMode: style.templateMode,
                      isEcoMode: isEcoMode,

                      isMuted: isMuted,
                      isPaused: holdMotion,
                    ),
                  ),
                ),

                // Layer 0.5: Optional per-slide scrim tint for text contrast over bright backgrounds
                if ((slide?.backgroundDimOpacity ?? 0.0) > 0.0 &&
                    style.templateMode != OutputTemplateMode.lowerThirdOverlay)
                  ColoredBox(
                    color: Colors.black.withValues(
                      alpha: slide!.backgroundDimOpacity,
                    ),
                  ),

                // Remove this layer on the first cleared frame, including its card.
                if (displayState != ScreenDisplayState.textCleared)
                  RepaintBoundary(
                    child: AnimatedOpacity(
                      duration: StudioMotion.duration(
                        context,
                        StudioMotion.fade,
                      ),
                      opacity: isTextHidden ? 0.0 : 1.0,
                      child: effectiveLayout.hasRegionBounds
                          ? positionedContent
                          : Padding(
                              padding: EdgeInsets.only(
                                left: 0,
                                right: 0,
                                top:
                                    (isLowerThird
                                        ? 110
                                        : effectiveLayout.paddingVertical) *
                                    scaleFactor,
                                bottom:
                                    (isLowerThird
                                        ? 16
                                        : effectiveLayout.paddingVertical) *
                                    scaleFactor,
                                // left: effectiveLayout.paddingHorizontal * scaleFactor,
                                // right: effectiveLayout.paddingHorizontal * scaleFactor,
                              ),
                              child: Align(
                                alignment: isLowerThird
                                    ? Alignment.bottomCenter
                                    : _alignmentFromVAlign(
                                        effectiveLayout.verticalAlignment,
                                      ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: contentBox,
                                ),
                              ),
                            ),
                    ),
                  ),

                // Layer 2: Sanctuary Logo Overlay
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: StudioMotion.duration(context, StudioMotion.fade),
                    opacity: isLogoScreen ? 1.0 : 0.0,
                    child: ColoredBox(
                      color: StudioProjectionColors.logo,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const ZestageBrandMark(),
                            SizedBox(height: 6 * scaleFactor),
                            Text(
                              AppBranding.displayName.toUpperCase(),
                              style: TextStyle(
                                fontSize: (14 * scaleFactor).clamp(16.0, 52.0),
                                fontWeight: FontWeight.w800,
                                letterSpacing: 4.0,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Layer 3: Blackout / Panic Curtain
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: StudioMotion.duration(context, StudioMotion.fade),
                    opacity: isBlackout ? 1.0 : 0.0,
                    child: const ColoredBox(
                      color: StudioProjectionColors.canvas,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static CrossAxisAlignment _crossAxisFromAlign(TextAlign align) {
    switch (align) {
      case TextAlign.left:
      case TextAlign.start:
        return CrossAxisAlignment.start;
      case TextAlign.right:
      case TextAlign.end:
        return CrossAxisAlignment.end;
      case TextAlign.center:
      default:
        return CrossAxisAlignment.center;
    }
  }

  static Alignment _alignmentFromVAlign(MainAxisAlignment vAlign) {
    switch (vAlign) {
      case MainAxisAlignment.start:
        return Alignment.topCenter;
      case MainAxisAlignment.end:
        return Alignment.bottomCenter;
      case MainAxisAlignment.center:
      default:
        return Alignment.center;
    }
  }
}

/// Backdrop surface for a lower-third plate (solid color, image, or shader).
///
/// Only fills the plate's own bounds; the surrounding 16:9 frame stays
/// transparent. Plate opacity applies to the backdrop while the optional
/// border stays opaque.
class _PlateSurface extends StatelessWidget {
  const _PlateSurface({
    super.key,
    required this.layout,
    required this.borderRadius,
    required this.customShaders,
    required this.holdMotion,
    required this.isEcoMode,
    this.border,
    this.showShadow = false,
    this.child,
  });

  final OutputLayoutConfig layout;
  final BorderRadius borderRadius;
  final List<CustomShaderSpec> customShaders;
  final bool holdMotion;
  final bool isEcoMode;
  final Border? border;
  final bool showShadow;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final borderForDecoration =
        border != null && border!.isUniform ? borderRadius : null;
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(child: _buildBackground()),
          ?child,
          if (border != null)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderForDecoration,
                    border: border,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBackground() {
    final opacity = layout.cardBackgroundOpacity.clamp(0.0, 1.0);
    if (opacity <= 0.0) return const SizedBox.expand();

    Widget surface;
    switch (layout.plateBackgroundType) {
      case PlateBackgroundType.solid:
        surface = ColoredBox(
          key: const ValueKey('plate_solid_background'),
          color: layout.plateBackgroundColor,
        );
      case PlateBackgroundType.image:
        final path = layout.plateImagePath?.trim();
        final imageFile = (path != null && path.isNotEmpty)
            ? File(path)
            : null;
        if (imageFile != null && imageFile.existsSync()) {
          surface = Image.file(
            imageFile,
            key: const ValueKey('plate_image_background'),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => ColoredBox(
              color: layout.plateBackgroundColor,
            ),
          );
        } else {
          surface = ColoredBox(
            key: const ValueKey('plate_solid_background'),
            color: layout.plateBackgroundColor,
          );
        }
      case PlateBackgroundType.shader:
        final background = resolvePlateShaderBackground(
          layout.plateShaderId,
          customShaders,
        );
        if (background == null) {
          surface = ColoredBox(
            key: const ValueKey('plate_solid_background'),
            color: layout.plateBackgroundColor,
          );
        } else {
          surface = TickerMode(
            enabled: !holdMotion,
            child: ProceduralShaderBackground(
              key: const ValueKey('plate_shader_background'),
              preset: ShaderPreset.fromId(background.presetIdOrPath),
              primaryColor: background.primaryColor,
              secondaryColor: background.secondaryColor,
              accentColor: background.accentColor,
              speed: background.speed,
              intensity: background.intensity,
              isEcoMode: isEcoMode,
            ),
          );
        }
    }

    return Opacity(
      key: const ValueKey('plate_background_opacity'),
      opacity: opacity,
      child: surface,
    );
  }
}
