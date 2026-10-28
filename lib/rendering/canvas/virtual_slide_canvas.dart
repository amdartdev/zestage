import 'package:flutter/material.dart';
import '../../broadcast/broadcast_hub.dart';
import '../../core/config/app_branding.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/verse_annotation.dart';
import '../layers/background_layer.dart';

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
  final BroadcastTypographySpec typography;
  final BackgroundSpec? backgroundOverride;

  const VirtualSlideCanvas({
    super.key,
    required this.slide,
    this.style = SlideStyle.fullScreenDefault,
    this.displayState = ScreenDisplayState.displayed,
    this.isEcoMode = false,
    this.typography = const BroadcastTypographySpec(),
    this.backgroundOverride,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final effectiveBackground = backgroundOverride ??
        slide?.background ??
        BackgroundSpec.shaderAurora;

    final hasSlideContent = slide != null && slide!.body.trim().isNotEmpty;
    final cleanText = hasSlideContent
        ? ChordParser.stripChords(slide!.body)
        : 'Standby';
    final captionText = hasSlideContent && slide!.header.trim().isNotEmpty
        ? slide!.header.toUpperCase()
        : 'NO SLIDE CUED';
    final annotations = slide?.annotations ?? const <VerseAnnotation>[];
    final segments = sliceTextWithAnnotations(cleanText, annotations);

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
          // Normalize relative to the standard 360px preview height so 1080p/720p NDI
          // and full-screen projector scale with identical visual proportions.
          final scaleFactor = (canvasSize.height / 204.0).clamp(0.65, 5.5);

          final isBlackout = displayState == ScreenDisplayState.blackScreen;
          final isLogoScreen = displayState == ScreenDisplayState.logoScreen;
          final isTextHidden = isBlackout ||
              isLogoScreen ||
              displayState == ScreenDisplayState.textCleared;

          final List<TextSpan> textSpans = segments.map((seg) {
            final isBold = seg.isBold || typography.isBold;
            final isItalic = seg.isItalic || typography.isItalic;
            final isStrikethrough =
                seg.isStrikethrough || typography.isStrikethrough;
            final isUnderlined = seg.isUnderlined;
            final isDimmed = seg.isDimmedBySpotlight;
            final baseColor = seg.foregroundColor ??
                typography.customTextColor ??
                Colors.white;
            final effectiveColor =
                isDimmed ? baseColor.withValues(alpha: 0.35) : baseColor;

            return TextSpan(
              text: seg.text,
              style: TextStyle(
                fontFamily: typography.fontFamily,
                fontSize: typography.fontSize * scaleFactor,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w400,
                fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
                decoration: TextDecoration.combine([
                  if (isUnderlined) TextDecoration.underline,
                  if (isStrikethrough) TextDecoration.lineThrough,
                ]),
                color: effectiveColor,
                backgroundColor: seg.isHighlighted
                    ? (seg.highlightColor ??
                            const Color(StudioColors.highlightGoldArgb))
                        .withValues(alpha: 0.4)
                    : null,
                height: 1.25,
                shadows: [
                  Shadow(
                    color: Colors.black87,
                    blurRadius: 10 * scaleFactor,
                    offset: Offset(0, 2 * scaleFactor),
                  ),
                ],
              ),
            );
          }).toList();

          final isLowerThird =
              style.templateMode == OutputTemplateMode.lowerThirdOverlay;

          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Layer 0: Isolated Background RepaintBoundary (Procedural GLSL Shaders / Media)
                RepaintBoundary(
                  child: BackgroundLayer(
                    background: effectiveBackground,
                    templateMode: style.templateMode,
                    isEcoMode: isEcoMode,
                  ),
                ),

                // Layer 1: Isolated Presentation Text & Caption RepaintBoundary
                RepaintBoundary(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: isTextHidden ? 0.0 : 1.0,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: (isLowerThird ? 110 : 40) * scaleFactor,
                        bottom: (isLowerThird ? 16 : 30) * scaleFactor,
                        left: 32 * scaleFactor,
                        right: 32 * scaleFactor,
                      ),
                      child: Align(
                        alignment: isLowerThird
                            ? Alignment.bottomCenter
                            : Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: 800 * scaleFactor,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text.rich(
                                  TextSpan(children: textSpans),
                                  textAlign: typography.textAlign,
                                ),
                                SizedBox(height: 12 * scaleFactor),
                                // Caption with Lime Accent Underline
                                Column(
                                  children: [
                                    Text(
                                      captionText,
                                      style: TextStyle(
                                        fontSize: 9 * scaleFactor,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 2.5 * scaleFactor,
                                        color: const Color(0xFF6EE7B7)
                                            .withValues(alpha: 0.8),
                                      ),
                                    ),
                                    SizedBox(height: 4 * scaleFactor),
                                    Container(
                                      width: 24 * scaleFactor,
                                      height: 2 * scaleFactor,
                                      decoration: BoxDecoration(
                                        color: colors.lime,
                                        borderRadius: BorderRadius.circular(
                                          2 * scaleFactor,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: colors.lime.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 6 * scaleFactor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Layer 2: Sanctuary Logo Overlay
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: isLogoScreen ? 1.0 : 0.0,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: (24 * scaleFactor).clamp(28.0, 96.0),
                            color: StudioColors.accentAmber,
                          ),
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

                // Layer 3: Blackout / Panic Curtain
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: isBlackout ? 1.0 : 0.0,
                    child: const ColoredBox(color: Colors.black),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
