import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

/// Pre-bundled procedural GLSL shader presets for zero-MB background animation.
enum ShaderPreset {
  aurora('aurora', 'assets/shaders/aurora.frag', 'Northern Lights Aurora'),
  bokeh('bokeh', 'assets/shaders/bokeh.frag', 'Warm Floating Bokeh'),
  lightRays('light_rays', 'assets/shaders/light_rays.frag', 'Heavenly God Rays'),
  ocean('ocean', 'assets/shaders/ocean.frag', 'Deep Ocean Waves'),
  particles('particles', 'assets/shaders/particles.frag', 'Starlight Particles'),
  stainedGlass(
    'stained_glass',
    'assets/shaders/stained_glass.frag',
    'Stained Glass',
  ),
  sanctuarySunburst(
    'sanctuary_sunburst',
    'assets/shaders/sanctuary_sunburst.frag',
    'Sanctuary Sunburst',
  ),
  worshipSilk(
    'worship_silk',
    'assets/shaders/worship_silk.frag',
    'Worship Silk',
  ),
  candlelitHaze(
    'candlelit_haze',
    'assets/shaders/candlelit_haze.frag',
    'Candlelit Haze',
  );

  final String id;
  final String assetPath;
  final String displayName;

  const ShaderPreset(this.id, this.assetPath, this.displayName);

  static ShaderPreset fromId(String? id) {
    return ShaderPreset.values.firstWhere(
      (p) => p.id == id,
      orElse: () => ShaderPreset.aurora,
    );
  }
}

/// Central cache and loader for Flutter [FragmentProgram]s.
class ProceduralShaderManager {
  static final ProceduralShaderManager instance = ProceduralShaderManager._();
  ProceduralShaderManager._();

  final Map<String, FragmentProgram> _cache = {};
  final Set<String> _failedAssets = {};

  /// Pre-warms or retrieves a compiled [FragmentProgram] from asset path.
  Future<FragmentProgram?> loadProgram(String assetPath) async {
    if (_failedAssets.contains(assetPath)) return null;
    if (_cache.containsKey(assetPath)) return _cache[assetPath];

    try {
      final program = await FragmentProgram.fromAsset(assetPath);
      _cache[assetPath] = program;
      return program;
    } catch (e) {
      // In headless test environments or unsupported GPUs, gracefully mark as failed
      if (kDebugMode) {
        debugPrint('[ProceduralShaderManager] Failed to load $assetPath: $e');
      }
      _failedAssets.add(assetPath);
      return null;
    }
  }

  /// Synchronously returns a cached program if available.
  FragmentProgram? getCachedProgram(String assetPath) => _cache[assetPath];

  /// Pre-warms all bundled procedural fragment shaders into GPU memory.
  Future<void> prewarmAll() async {
    for (final preset in ShaderPreset.values) {
      await loadProgram(preset.assetPath);
    }
  }

  /// Clears cache (useful for hot-reloads and testing).
  void clear() {
    _cache.clear();
    _failedAssets.clear();
  }
}

/// Hardware-accelerated 60fps canvas widget for procedural fragment shaders.
///
/// Automatically falls back to a 3-stop linear gradient if fragment shaders
/// are unsupported or running in a headless test harness.
class ProceduralShaderBackground extends StatefulWidget {
  final ShaderPreset preset;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final double speed;
  final double intensity;
  final bool isEcoMode;

  const ProceduralShaderBackground({
    super.key,
    required this.preset,
    this.primaryColor = const Color(0xFF090D16),
    this.secondaryColor = const Color(0xFF1E1B4B),
    this.accentColor = const Color(0xFF0F766E),
    this.speed = 1.0,
    this.intensity = 1.0,
    this.isEcoMode = false,
  });

  @override
  State<ProceduralShaderBackground> createState() =>
      _ProceduralShaderBackgroundState();
}

class _ProceduralShaderBackgroundState extends State<ProceduralShaderBackground>
    with TickerProviderStateMixin {
  Ticker? _ticker;
  double _elapsedTime = 0.0;
  FragmentProgram? _program;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _initTicker();
  }

  @override
  void didUpdateWidget(covariant ProceduralShaderBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preset != widget.preset) {
      _loadShader();
    }
  }

  void _loadShader() {
    _program = ProceduralShaderManager.instance
        .getCachedProgram(widget.preset.assetPath);
    if (_program != null) {
      return;
    }

    ProceduralShaderManager.instance
        .loadProgram(widget.preset.assetPath)
        .then((program) {
      if (mounted) {
        setState(() {
          _program = program;
        });
      }
    });
  }

  void _initTicker() {
    _ticker?.dispose();
    int frameCount = 0;
    _ticker = createTicker((elapsed) {
      if (!mounted) return;
      // In Eco Mode, throttle repaints to every 3rd frame (~20fps) to save GPU/laptop battery
      if (widget.isEcoMode) {
        frameCount++;
        if (frameCount % 3 != 0) return;
      }
      setState(() {
        _elapsedTime = (elapsed.inMilliseconds / 1000.0) * widget.speed;
      });
    });
    _ticker?.start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_program != null) {
      return CustomPaint(
        painter: _ProceduralShaderPainter(
          program: _program!,
          elapsedTime: _elapsedTime,
          primaryColor: widget.primaryColor,
          secondaryColor: widget.secondaryColor,
          accentColor: widget.accentColor,
          intensity: widget.intensity,
        ),
      );
    }

    // Fallback gradient for test environments or whilst compiling
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            widget.primaryColor,
            widget.secondaryColor,
            widget.accentColor,
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
      ),
    );
  }
}

class _ProceduralShaderPainter extends CustomPainter {
  final FragmentProgram program;
  final double elapsedTime;
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;
  final double intensity;

  _ProceduralShaderPainter({
    required this.program,
    required this.elapsedTime,
    required this.primaryColor,
    required this.secondaryColor,
    required this.accentColor,
    this.intensity = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final shader = program.fragmentShader();

    // Uniform 0, 1: uResolution
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);

    // Uniform 2: uTime
    shader.setFloat(2, elapsedTime);

    // Uniform 3..6: uPrimaryColor
    shader.setFloat(3, primaryColor.r);
    shader.setFloat(4, primaryColor.g);
    shader.setFloat(5, primaryColor.b);
    shader.setFloat(6, primaryColor.a);

    // Uniform 7..10: uSecondaryColor
    shader.setFloat(7, secondaryColor.r);
    shader.setFloat(8, secondaryColor.g);
    shader.setFloat(9, secondaryColor.b);
    shader.setFloat(10, secondaryColor.a);

    // Uniform 11..14: uAccentColor
    shader.setFloat(11, accentColor.r);
    shader.setFloat(12, accentColor.g);
    shader.setFloat(13, accentColor.b);
    shader.setFloat(14, accentColor.a);

    final scale = intensity.clamp(0.0, 4.0);
    final paint = Paint()..shader = shader;
    if ((scale - 1.0).abs() > 0.001) {
      paint.colorFilter = ColorFilter.matrix(<double>[
        scale, 0, 0, 0, 0,
        0, scale, 0, 0, 0,
        0, 0, scale, 0, 0,
        0, 0, 0, 1, 0,
      ]);
    }
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ProceduralShaderPainter oldDelegate) {
    return oldDelegate.elapsedTime != elapsedTime ||
        oldDelegate.intensity != intensity ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.secondaryColor != secondaryColor ||
        oldDelegate.accentColor != accentColor;
  }
}
