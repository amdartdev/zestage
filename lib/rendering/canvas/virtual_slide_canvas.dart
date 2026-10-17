import 'package:flutter/material.dart';
import '../../core/config/app_branding.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import 'outlined_text_painter.dart';

/// Hardware-accelerated `10000 x 10000` virtual slide compositor.
///
/// Isolates the Background Layer and the Text Overlay Layer inside separate
/// [RepaintBoundary] widgets so static slides consume 0% CPU/GPU and
/// background animations never force text re-layout.
class VirtualSlideCanvas extends StatelessWidget {
  final ProjectionSlide slide;
  final SlideStyle style;
  final ScreenDisplayState displayState;

  const VirtualSlideCanvas({
    super.key,
    required this.slide,
    this.style = SlideStyle.fullScreenDefault,
    this.displayState = ScreenDisplayState.displayed,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvasSize =
              Size(constraints.maxWidth, constraints.maxHeight);
          final scaleY = canvasSize.height / VirtualRect.virtualSpan;

          final headerRect = style.headerRect.toScreenRect(canvasSize);
          final bodyRect = style.bodyRect.toScreenRect(canvasSize);
          final footerRect = style.footerRect.toScreenRect(canvasSize);

          final isBlackout = displayState == ScreenDisplayState.blackScreen;
          final isLogoScreen = displayState == ScreenDisplayState.logoScreen;
          final isTextHidden = isBlackout ||
              isLogoScreen ||
              displayState == ScreenDisplayState.textCleared;

          final annotationAnimKey = slide.annotations.isEmpty
              ? 'no_ann'
              : slide.annotations.last.id;

          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Layer 0: Isolated Background RepaintBoundary
                RepaintBoundary(
                  child: _SlideBackgroundSurface(
                    background: slide.background,
                    templateMode: style.templateMode,
                  ),
                ),

                // Layer 1: Isolated Text & Live Highlight RepaintBoundary
                RepaintBoundary(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: isTextHidden ? 0.0 : 1.0,
                    child: Stack(
                      children: [
                        // Header Region
                        Positioned.fromRect(
                          rect: headerRect,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              slide.header,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: (260 * scaleY).clamp(11.0, 28.0),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black87,
                                    blurRadius: 6,
                                    offset: Offset(0, 1.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Body Region (Auto-Fit + Animated Live Scripture Highlights)
                        Positioned.fromRect(
                          rect: bodyRect,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey(annotationAnimKey),
                            tween: Tween<double>(
                              begin: slide.annotations.isEmpty ? 1.0 : 0.0,
                              end: 1.0,
                            ),
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOutCubic,
                            builder: (context, animProgress, _) {
                              return CustomPaint(
                                size: bodyRect.size,
                                painter: SlideFormattedTextPainter(
                                  rawText: slide.body,
                                  verseNumber: slide.verseNumber,
                                  showChords: slide.showChords,
                                  chordTransposeSemitones:
                                      slide.chordTransposeSemitones,
                                  annotations: slide.annotations,
                                  maxFontSize:
                                      (style.maxBodyFontSize * scaleY * 10)
                                          .clamp(18.0, 68.0),
                                  minFontSize:
                                      (style.minBodyFontSize * scaleY * 10)
                                          .clamp(11.0, 22.0),
                                  outlineStrokeWidth:
                                      (style.outlineStrokeWidth * scaleY * 10)
                                          .clamp(1.2, 3.5),
                                  textAlign: style.bodyAlignment,
                                  highlightAnimationProgress: animProgress,
                                ),
                              );
                            },
                          ),
                        ),

                        // Footer Region
                        Positioned.fromRect(
                          rect: footerRect,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              slide.footer,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: (190 * scaleY).clamp(9.5, 18.0),
                                fontWeight: FontWeight.w500,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black87,
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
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
                            size: (1100 * scaleY).clamp(28.0, 72.0),
                            color: StudioColors.accentAmber,
                          ),
                          SizedBox(height: 120 * scaleY),
                          Text(
                            AppBranding.displayName.toUpperCase(),
                            style: TextStyle(
                              fontSize: (520 * scaleY).clamp(16.0, 42.0),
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

class _SlideBackgroundSurface extends StatelessWidget {
  final BackgroundSpec background;
  final OutputTemplateMode templateMode;

  const _SlideBackgroundSurface({
    required this.background,
    required this.templateMode,
  });

  @override
  Widget build(BuildContext context) {
    if (templateMode == OutputTemplateMode.lowerThirdOverlay ||
        background.type == BackgroundType.transparentAlpha) {
      return const ColoredBox(color: Colors.transparent);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            background.primaryColor,
            background.secondaryColor,
            background.accentColor,
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
      ),
    );
  }
}
