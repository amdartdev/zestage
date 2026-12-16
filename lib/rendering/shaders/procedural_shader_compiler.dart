import '../../domain/models/custom_shader_spec.dart';

/// Validation diagnostic message produced by [ProceduralShaderCompiler].
class ShaderDiagnostic {
  final String message;
  final int? line;
  final bool isError;

  const ShaderDiagnostic({
    required this.message,
    this.line,
    this.isError = false,
  });

  @override
  String toString() => line != null
      ? '${isError ? "Error" : "Warning"} (line $line): $message'
      : '${isError ? "Error" : "Warning"}: $message';
}

/// Compilation and validation result for custom user shaders.
class ShaderCompilationResult {
  final bool isValid;
  final List<ShaderDiagnostic> diagnostics;
  final String? sanitizedGlsl;

  const ShaderCompilationResult({
    required this.isValid,
    this.diagnostics = const [],
    this.sanitizedGlsl,
  });

  bool get hasErrors => diagnostics.any((d) => d.isError);
}

/// Validator and compiler utility for user-authored GLSL fragment shaders.
///
/// Ensures code complies with Flutter SPIR-V / Impeller fragment shader requirements,
/// checks uniform bindings, and produces graceful fallback diagnostics.
class ProceduralShaderCompiler {
  /// Default boilerplate template for authoring new Flutter GLSL shaders.
  static const String starterGlslTemplate = '''
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    
    // Wave motion calculation
    float t = uTime * 0.5;
    float wave = sin(uv.x * 4.0 + t + sin(uv.y * 3.0 + t * 0.8)) * 0.5 + 0.5;
    
    // Smooth gradient blend
    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y + wave * 0.1);
    vec3 glow = uAccentColor.rgb * pow(wave, 2.5) * 0.8;
    
    fragColor = vec4(clamp(base + glow, 0.0, 1.0), 1.0);
}
''';

  /// Validates a raw GLSL fragment code string for Flutter runtime compatibility.
  static ShaderCompilationResult validateGlsl(String glsl) {
    final diagnostics = <ShaderDiagnostic>[];
    final lines = glsl.split('\n');

    final trimmed = glsl.trim();
    if (trimmed.isEmpty) {
      return const ShaderCompilationResult(
        isValid: false,
        diagnostics: [
          ShaderDiagnostic(
            message: 'GLSL source code cannot be empty.',
            isError: true,
          ),
        ],
      );
    }

    // 1. Check for runtime effect header
    if (!glsl.contains('#include <flutter/runtime_effect.glsl>')) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Missing required Flutter header: #include <flutter/runtime_effect.glsl>',
          line: 1,
          isError: true,
        ),
      );
    }

    // 2. Check for required uniforms
    if (!glsl.contains('uResolution')) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Missing uniform "vec2 uResolution;" for viewport sizing.',
          isError: true,
        ),
      );
    }

    if (!glsl.contains('uTime')) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Missing uniform "float uTime;" for animation progression.',
          isError: true,
        ),
      );
    }

    // 3. Check for out vec4 fragColor
    if (!RegExp(r'out\s+vec4\s+\w+;').hasMatch(glsl)) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Missing fragment output declaration: "out vec4 fragColor;".',
          isError: true,
        ),
      );
    }

    // 4. Check for void main()
    if (!RegExp(r'void\s+main\s*\(\s*\)').hasMatch(glsl)) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Missing entry point function: "void main() { ... }".',
          isError: true,
        ),
      );
    }

    // 5. Check for FlutterFragCoord()
    if (!glsl.contains('FlutterFragCoord()')) {
      diagnostics.add(
        const ShaderDiagnostic(
          message: 'Shader does not use "FlutterFragCoord()"; pixel coordinates may not align properly.',
          isError: false,
        ),
      );
    }

    // 6. Check for potentially dangerous constructs (infinite loops, while without bounds)
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.contains('while(') || line.contains('while (')) {
        diagnostics.add(
          ShaderDiagnostic(
            message: 'While loops in GPU fragment shaders may cause GPU driver timeouts (TDR). Prefer bounded for-loops.',
            line: i + 1,
            isError: false,
          ),
        );
      }
    }

    final hasErrors = diagnostics.any((d) => d.isError);
    return ShaderCompilationResult(
      isValid: !hasErrors,
      diagnostics: diagnostics,
      sanitizedGlsl: !hasErrors ? glsl : null,
    );
  }

  /// Generates a customized GLSL shader source string from a [CustomShaderSpec].
  static String generateGlslForSpec(CustomShaderSpec spec) {
    if (spec.customGlslCode != null && spec.customGlslCode!.trim().isNotEmpty) {
      return spec.customGlslCode!;
    }

    // Generate tailored GLSL using spec parameters
    final speed = spec.speed.toStringAsFixed(2);
    final scale = spec.noiseScale.toStringAsFixed(2);
    final freq = spec.frequency.toStringAsFixed(2);
    final intensity = spec.intensity.toStringAsFixed(2);

    return '''
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    
    // Parameters: speed=$speed, scale=$scale, freq=$freq, intensity=$intensity
    float t = uTime * 0.35 * $speed;
    float wave1 = sin(uv.x * 3.5 * $scale + t + sin(uv.y * 2.0 * $freq + t * 0.7)) * 0.5 + 0.5;
    float wave2 = cos(uv.x * 5.0 * $freq - t * 0.8 + uv.y * 3.0 * $scale) * 0.5 + 0.5;
    float ribbon = smoothstep(0.1, 0.9, sin((uv.y + wave1 * 0.25 - 0.4) * 3.14159));
    
    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y + wave2 * 0.15);
    vec3 glow = uAccentColor.rgb * ribbon * 0.65 * $intensity;
    
    vec3 color = base + glow;
    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
''';
  }

  /// Curated snippet library for low-code authoring and shader customization.
  static const Map<String, ({String label, String code})> lowCodeSnippets = {
    'vignette': (
      label: 'Radial Vignette',
      code: '''
    // Radial Vignette Falloff
    float dist = distance(uv, vec2(0.5));
    color *= (1.0 - smoothstep(0.35, 0.85, dist) * 0.75);''',
    ),
    'pulse': (
      label: 'Glow Pulse',
      code: '''
    // Periodic Breathing Glow
    float pulse = sin(uTime * 1.5) * 0.2 + 0.8;
    color += uAccentColor.rgb * pulse * 0.25;''',
    ),
    'noise': (
      label: 'Film Grain / Noise',
      code: '''
    // Procedural Noise Grain
    float grain = fract(sin(dot(uv.xy * uTime, vec2(12.9898, 78.233))) * 43758.5453) * 0.05;
    color += vec3(grain);''',
    ),
    'scanlines': (
      label: 'Subtle Scanlines',
      code: '''
    // Subtle Stage Scanlines
    float scanline = sin(uv.y * 300.0) * 0.035;
    color -= scanline;''',
    ),
  };
}

