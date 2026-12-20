import 'package:material_ui/material_ui.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/custom_shader_spec.dart';
import '../../../domain/models/output_layout_config.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../../controllers/slide_formatting_controller.dart';

/// High-fidelity 16:9 projection monitor rendering the exact visual feed for
/// the audience, stage display, and NDI video stream.
/// Strict convention: Output text is presentation-only (no text selection).
class SanctuaryPreviewCanvas extends StatelessWidget {
  final ProjectionSlide? slide;
  final BackgroundSpec? activeBackground;
  final int currentSlideIndex;
  final int totalSlideCount;
  final bool isBlanked;
  final bool isEcoMode;
  final SlideFormattingController controller;
  final VoidCallback? onClearAnnotations;
  final double? aspectRatio;
  final OutputLayoutConfig? layoutConfig;
  final List<CustomShaderSpec> customShaders;

  const SanctuaryPreviewCanvas({
    super.key,
    required this.slide,
    this.activeBackground,
    required this.currentSlideIndex,
    required this.totalSlideCount,
    this.isBlanked = false,
    this.isEcoMode = false,
    required this.controller,
    this.onClearAnnotations,
    this.aspectRatio = 16 / 9,
    this.layoutConfig,
    this.customShaders = const [],
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final typography = BroadcastTypographySpec(
          fontFamily: controller.fontFamily,
          fontSize: controller.fontSize,
          isBold: controller.isBold,
          isItalic: controller.isItalic,
          isStrikethrough: controller.isStrikethrough,
          textAlign: controller.textAlign,
          customTextColor: controller.customTextColor,
        );

        final canvasContainer = Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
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
            fit: StackFit.expand,
            children: [
              // Core Shared Broadcast Surface (Shader Background + Typography + Annotations)
              Positioned.fill(
                child: VirtualSlideCanvas(
                  slide: slide,
                  backgroundOverride: activeBackground,
                  typography: typography,
                  layoutConfig: layoutConfig,
                  customShaders: customShaders,
                  displayState: isBlanked
                      ? ScreenDisplayState.blackScreen
                      : ScreenDisplayState.displayed,
                  isEcoMode: isEcoMode,
                  isMuted: true,
                ),
              ),

              // Top Row: PREVIEW Badge & Clear Annotations HUD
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
                              Icon(Icons.circle, size: 6, color: colors.lime),
                              const SizedBox(width: 5),
                              Text(
                                'LIVE VIEW',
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
                                color: Colors.amberAccent.withValues(
                                  alpha: 0.5,
                                ),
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
                              Icon(Icons.circle, size: 5, color: colors.lime),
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

              // Blackout Curtain Label Overlay
              if (isBlanked)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: isBlanked ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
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
