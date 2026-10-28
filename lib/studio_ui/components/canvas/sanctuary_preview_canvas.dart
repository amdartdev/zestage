import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';

/// High-fidelity 16:9 projection monitor rendering the exact visual feed for
/// the audience or stage display.
/// Strict convention: Output text is presentation-only (no text selection).
class SanctuaryPreviewCanvas extends StatelessWidget {
  final ProjectionSlide? slide;
  final int currentSlideIndex;
  final int totalSlideCount;
  final bool isBlanked;
  final bool isEcoMode;
  final SlideFormattingController controller;
  final VoidCallback? onClearAnnotations;
  final double? aspectRatio;

  const SanctuaryPreviewCanvas({
    super.key,
    required this.slide,
    required this.currentSlideIndex,
    required this.totalSlideCount,
    this.isBlanked = false,
    this.isEcoMode = false,
    required this.controller,
    this.onClearAnnotations,
    this.aspectRatio = 16 / 9,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final hasSlideContent =
        slide != null && slide!.body.trim().isNotEmpty;
    final cleanText = hasSlideContent
        ? ChordParser.stripChords(slide!.body)
        : 'Standby';
    final captionText = hasSlideContent && slide!.header.trim().isNotEmpty
        ? slide!.header.toUpperCase()
        : 'NO SLIDE CUED';
    final annotations = slide?.annotations ?? const <VerseAnnotation>[];
    final segments = sliceTextWithAnnotations(cleanText, annotations);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final List<TextSpan> textSpans = segments.map((seg) {
          final isBold = seg.isBold || controller.isBold;
          final isItalic = seg.isItalic || controller.isItalic;
          final isStrikethrough = seg.isStrikethrough || controller.isStrikethrough;
          final isUnderlined = seg.isUnderlined;
          final isDimmed = seg.isDimmedBySpotlight;
          final baseColor =
              seg.foregroundColor ?? controller.customTextColor ?? Colors.white;
          final effectiveColor =
              isDimmed ? baseColor.withValues(alpha: 0.35) : baseColor;

          return TextSpan(
            text: seg.text,
            style: TextStyle(
              fontFamily: controller.fontFamily,
              fontSize: controller.fontSize,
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
              shadows: const [
                Shadow(
                  color: Colors.black87,
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
            ),
          );
        }).toList();

        final canvasContainer = Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: RadialGradient(
                center: const Alignment(0.0, -0.2),
                radius: 0.8,
                colors: [
                  colors.stageGradientCenter,
                  colors.stageGradientMid,
                  colors.stageGradientOuter,
                ],
              ),
              border: Border.all(color: colors.deepGreenBorder, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                // Slide Content Layer (Presentation Text & Caption)
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: 40,
                      bottom: 30,
                      left: 32,
                      right: 32,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text.rich(
                                TextSpan(children: textSpans),
                                textAlign: controller.textAlign,
                              ),
                              const SizedBox(height: 12),
                              // Caption with Lime Accent Underline
                              Column(
                                children: [
                                  Text(
                                    captionText,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2.5,
                                      color: const Color(0xFF6EE7B7)
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    width: 24,
                                    height: 2,
                                    decoration: BoxDecoration(
                                      color: colors.lime,
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: colors.lime.withValues(
                                            alpha: 0.6,
                                          ),
                                          blurRadius: 6,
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

                // Top Row: PREVIEW Badge & Clear Annotations
                Positioned(
                  top: 14,
                  left: 16,
                  right: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xD90D2216),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: colors.lime.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 6,
                                  color: colors.lime,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'PREVIEW',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.6,
                                    color: colors.lime,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isEcoMode) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xD9331C05),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color:
                                      Colors.amberAccent.withValues(alpha: 0.5),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.bolt_rounded,
                                    size: 10,
                                    color: Colors.amberAccent,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'ECO MODE (20 FPS)',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                      color: Colors.amberAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          if (slide != null && slide!.annotations.isNotEmpty) ...[
                            InkWell(
                              onTap: onClearAnnotations,
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.emergencyRed.withValues(
                                    alpha: 0.2,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: colors.emergencyRed.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.layers_clear_rounded,
                                      size: 11,
                                      color: colors.emergencyRed,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Clear Annotations',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: colors.emergencyRed,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.05),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 5,
                                  color: colors.lime,
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  '1920 × 1080',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xB36EE7B7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Bottom Right: Slide Index (e.g. 1 / 4 or 0 / 0)
                Positioned(
                  bottom: 12,
                  right: 16,
                  child: Text(
                    totalSlideCount > 0
                        ? '${currentSlideIndex + 1} / $totalSlideCount'
                        : '0 / 0',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xB36EE7B7),
                      letterSpacing: 0.5,
                    ),
                  ),
                ),

                // Blackout Curtain
                if (isBlanked)
                  Positioned.fill(
                    child: AnimatedOpacity(
                      opacity: isBlanked ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        color: Colors.black,
                        child: const Center(
                          child: Text(
                            'STAGE DISPLAY BLACKOUT',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              color: Colors.white24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );

        return aspectRatio != null
            ? AspectRatio(aspectRatio: aspectRatio!, child: canvasContainer)
            : canvasContainer;
      },
    );
  }
}
