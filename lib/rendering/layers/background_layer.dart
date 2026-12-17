import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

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
  final bool isMuted;
  final bool isPaused;

  const BackgroundLayer({
    super.key,
    required this.background,
    this.templateMode = OutputTemplateMode.fullScreen,
    this.isEcoMode = false,
    this.isMuted = false,
    this.isPaused = false,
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
          isMuted: isMuted,
          isPaused: isPaused,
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

/// Hardware-accelerated looping video background surface using [VideoPlayerController].
///
/// Features:
/// - Windows Media Foundation hardware acceleration (low CPU/GPU overhead)
/// - Continuous seamless video loop playback (`setLooping(true)`)
/// - Aspect ratio cover (`BoxFit.cover`) to fully fill projection outputs
/// - Automatic fallback gradient if the file is buffering, missing, or undergoing reload
class _VideoLoopBackgroundSurface extends StatefulWidget {
  final String? videoPath;
  final Color fallbackPrimary;
  final Color fallbackSecondary;
  final Color fallbackAccent;
  final bool isEcoMode;
  final bool isMuted;
  final bool isPaused;

  const _VideoLoopBackgroundSurface({
    this.videoPath,
    required this.fallbackPrimary,
    required this.fallbackSecondary,
    required this.fallbackAccent,
    this.isEcoMode = false,
    this.isMuted = false,
    this.isPaused = false,
  });

  @override
  State<_VideoLoopBackgroundSurface> createState() =>
      _VideoLoopBackgroundSurfaceState();
}

class _VideoLoopBackgroundSurfaceState
    extends State<_VideoLoopBackgroundSurface> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  @override
  void didUpdateWidget(_VideoLoopBackgroundSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath) {
      _disposePlayer();
      _initPlayer();
      return;
    }
    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    if (oldWidget.isMuted != widget.isMuted) {
      unawaited(controller.setVolume(widget.isMuted ? 0.0 : 1.0));
    }
    if (oldWidget.isPaused != widget.isPaused) {
      unawaited(widget.isPaused ? controller.pause() : controller.play());
    }
  }

  void _disposePlayer() {
    _controller?.dispose();
    _controller = null;
    _isInitialized = false;
    _hasError = false;
  }

  Future<void> _initPlayer() async {
    final path = widget.videoPath;
    if (path == null || path.isEmpty) {
      return;
    }

    final file = File(path);
    if (!file.existsSync()) {
      if (mounted) setState(() => _hasError = true);
      return;
    }

    try {
      final controller = VideoPlayerController.file(file);
      _controller = controller;

      await controller.initialize();
      if (!mounted || _controller != controller) {
        controller.dispose();
        return;
      }

      await controller.setLooping(true);
      await controller.setVolume(widget.isMuted ? 0.0 : 1.0);
      if (!widget.isPaused) await controller.play();

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget videoWidget;

    if (_isInitialized &&
        _controller != null &&
        !_hasError &&
        !_controller!.value.hasError) {
      final size = _controller!.value.size;
      videoWidget = SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: size.width > 0 ? size.width : 16,
            height: size.height > 0 ? size.height : 9,
            child: VideoPlayer(_controller!),
          ),
        ),
      );
    } else {
      videoWidget = _buildFallback();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        videoWidget,
        if (widget.isEcoMode)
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

  Widget _buildFallback() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 1.2,
          colors: [
            widget.fallbackAccent.withValues(alpha: 0.35),
            widget.fallbackSecondary,
            widget.fallbackPrimary,
          ],
        ),
      ),
    );
  }
}
