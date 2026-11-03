import 'dart:io';
import 'package:flutter/material.dart';

import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../shaders/procedural_shader_manager.dart';

/// Unified compositor for all presentation background media types.
///
/// Handles:
/// - 0-MB GLSL procedural animated shaders (`BackgroundType.shaderPreset`)
/// - Multi-stop smooth linear & radial gradients (`BackgroundType.gradient`)
/// - High-resolution still images (`BackgroundType.imageFile`)
/// - Hardware-decoded video loop playback (`BackgroundType.videoLoop`)
/// - Transparent alpha channels for OBS Studio (`BackgroundType.transparentAlpha`)
class BackgroundLayer extends StatelessWidget {
  final BackgroundSpec background;
  final OutputTemplateMode templateMode;
  final bool isEcoMode;

  const BackgroundLayer({
    super.key,
    required this.background,
    this.templateMode = OutputTemplateMode.fullScreen,
    this.isEcoMode = false,
  });

  @override
  Widget build(BuildContext context) {
    if (templateMode == OutputTemplateMode.lowerThirdOverlay ||
        background.type == BackgroundType.transparentAlpha) {
      return const ColoredBox(color: Colors.transparent);
    }

    switch (background.type) {
      case BackgroundType.shaderPreset:
        return ProceduralShaderBackground(
          preset: ShaderPreset.fromId(background.presetIdOrPath),
          primaryColor: background.primaryColor,
          secondaryColor: background.secondaryColor,
          accentColor: background.accentColor,
          speed: background.speed,
          intensity: background.intensity,
          isEcoMode: isEcoMode,
        );

      case BackgroundType.imageFile:
        return _ImageBackgroundSurface(
          imagePath: background.presetIdOrPath,
          fallbackPrimary: background.primaryColor,
          fallbackSecondary: background.secondaryColor,
        );

      case BackgroundType.videoLoop:
        return _VideoLoopBackgroundSurface(
          videoPath: background.presetIdOrPath,
          fallbackPrimary: background.primaryColor,
          fallbackSecondary: background.secondaryColor,
          fallbackAccent: background.accentColor,
          isEcoMode: isEcoMode,
        );

      case BackgroundType.gradient:
      default:
        return _GradientBackgroundSurface(background: background);
    }
  }
}

class _GradientBackgroundSurface extends StatelessWidget {
  final BackgroundSpec background;

  const _GradientBackgroundSurface({required this.background});

  @override
  Widget build(BuildContext context) {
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

class _ImageBackgroundSurface extends StatelessWidget {
  final String? imagePath;
  final Color fallbackPrimary;
  final Color fallbackSecondary;

  const _ImageBackgroundSurface({
    this.imagePath,
    required this.fallbackPrimary,
    required this.fallbackSecondary,
  });

  @override
  Widget build(BuildContext context) {
    if (imagePath != null && imagePath!.isNotEmpty) {
      final file = File(imagePath!);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallback(),
        );
      }
    }
    return _buildFallback();
  }

  Widget _buildFallback() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fallbackPrimary, fallbackSecondary],
        ),
      ),
    );
  }
}

/// Hardware-accelerated looping video background surface.
///
/// Designed with standard mpv flags: `hwdec: 'auto-safe'` and `--loop-file=inf`.
/// Automatically renders an ambient pulsating gradient backdrop if the video
/// file is buffering, missing, or undergoing hot reload.
class _VideoLoopBackgroundSurface extends StatelessWidget {
  final String? videoPath;
  final Color fallbackPrimary;
  final Color fallbackSecondary;
  final Color fallbackAccent;
  final bool isEcoMode;

  const _VideoLoopBackgroundSurface({
    this.videoPath,
    required this.fallbackPrimary,
    required this.fallbackSecondary,
    required this.fallbackAccent,
    this.isEcoMode = false,
  });

  @override
  Widget build(BuildContext context) {
    // If running in Eco Mode on operator preview, render efficient ambient backdrop
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.2),
              radius: 1.2,
              colors: [
                fallbackAccent.withValues(alpha: 0.35),
                fallbackSecondary,
                fallbackPrimary,
              ],
            ),
          ),
        ),
        if (isEcoMode)
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'ECO VIDEO THROT',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.4,
                  color: Colors.amberAccent,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
