import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/custom_shader_spec.dart';
import '../../../rendering/layers/background_layer.dart';
import '../../../rendering/shaders/procedural_shader_compiler.dart';
import '../../../rendering/shaders/procedural_shader_manager.dart';
import 'shader_color_picker_dialog.dart';

/// Interactive modal studio for authoring, fine-tuning, and compiling
/// custom procedural GLSL background shaders for live projection.
class ShaderBuilderDialog extends StatefulWidget {
  final CustomShaderSpec? initialShader;
  final ValueChanged<CustomShaderSpec>? onSave;
  final ValueChanged<CustomShaderSpec>? onTakeLive;

  const ShaderBuilderDialog({
    super.key,
    this.initialShader,
    this.onSave,
    this.onTakeLive,
  });

  @override
  State<ShaderBuilderDialog> createState() => _ShaderBuilderDialogState();
}

class _ShaderBuilderDialogState extends State<ShaderBuilderDialog> {
  late CustomShaderSpec _draft;
  late TextEditingController _nameController;
  late TextEditingController _glslController;
  bool _isPlaying = true;
  int _activeTab = 0; // 0 = Parameters, 1 = Templates, 2 = Harmonies, 3 = GLSL Source
  ShaderCompilationResult? _compilationResult;

  @override
  void initState() {
    super.initState();
    _draft =
        widget.initialShader ??
        CustomShaderSpec(
          id: 'custom_shader_${DateTime.now().millisecondsSinceEpoch}',
          name: 'My Custom Shader',
          basePreset: ShaderPreset.aurora,
          primaryColor: const Color(0xFF090D16),
          secondaryColor: const Color(0xFF1E1B4B),
          accentColor: const Color(0xFF0F766E),
          speed: 1.0,
          noiseScale: 1.0,
          frequency: 1.0,
          intensity: 1.0,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

    _nameController = TextEditingController(text: _draft.name);
    final initialGlsl =
        _draft.customGlslCode ??
        ProceduralShaderCompiler.generateGlslForSpec(_draft);
    _glslController = TextEditingController(text: initialGlsl);
    _validateGlsl();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _glslController.dispose();
    super.dispose();
  }

  void _validateGlsl() {
    setState(() {
      _compilationResult = ProceduralShaderCompiler.validateGlsl(
        _glslController.text,
      );
    });
  }

  void _applyHarmony({
    required Color primary,
    required Color secondary,
    required Color accent,
  }) {
    setState(() {
      _draft = _draft.copyWith(
        primaryColor: primary,
        secondaryColor: secondary,
        accentColor: accent,
        updatedAt: DateTime.now(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final size = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: colors.panel,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.borderLight),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1100,
          maxHeight: size.height * 0.92,
        ),
        child: Column(
          children: [
            // Header Bar
            _buildHeader(colors),

            // Main Body: Left 16:9 Live Preview • Right Parameter Controls
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left Column: Interactive 16:9 Canvas Preview
                  Expanded(flex: 5, child: _buildPreviewColumn(colors)),

                  // Divider
                  VerticalDivider(width: 1, color: colors.borderLight),

                  // Right Column: Controls, Palette, Sliders, GLSL
                  Expanded(flex: 6, child: _buildControlsColumn(colors)),
                ],
              ),
            ),

            // Footer Action Bar
            _buildFooter(colors),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(StudioPalette colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        border: Border(bottom: BorderSide(color: colors.borderLight)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colors.lime.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: colors.lime,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CUSTOM SHADER STUDIO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: colors.lime,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Build & Fine-Tune Hardware-Accelerated 60fps Motion Backgrounds',
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close_rounded, color: colors.textSecondary),
            tooltip: 'Close Studio',
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewColumn(StudioPalette colors) {
    final background = _draft.toBackgroundSpec().copyWith(
      speed: _isPlaying ? _draft.speed : 0.0,
    );

    return Container(
      color: const Color(0xFF070B11),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 16:9 Canvas Frame
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.6),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                      BoxShadow(
                        color: _draft.accentColor.withValues(alpha: 0.12),
                        blurRadius: 40,
                        spreadRadius: -4,
                      ),
                    ],
                    border: Border.all(color: colors.borderLight, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Active Procedural Shader
                      BackgroundLayer(background: background, isEcoMode: false),

                      // Overlay Badge
                      Positioned(
                        top: 10,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: colors.lime.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: _isPlaying
                                      ? colors.lime
                                      : Colors.amber,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _isPlaying ? '60 FPS • LIVE' : 'PAUSED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Play/Pause & Speed Preview Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.borderLight),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isPlaying = !_isPlaying;
                    });
                  },
                  icon: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: colors.lime,
                  ),
                  tooltip: _isPlaying ? 'Pause Animation' : 'Resume Animation',
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Speed: ${_draft.speed.toStringAsFixed(1)}x • Base: ${_draft.basePreset.displayName}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _draft = _draft.copyWith(
                        speed: 1.0,
                        noiseScale: 1.0,
                        frequency: 1.0,
                        intensity: 1.0,
                      );
                    });
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 14),
                  label: const Text('Reset', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsColumn(StudioPalette colors) {
    return Column(
      children: [
        // Tab Bar
        Container(
          color: colors.card,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildTabButton(0, 'Parameters', Icons.tune_rounded, colors),
                const SizedBox(width: 6),
                _buildTabButton(
                  1,
                  'Templates',
                  Icons.dashboard_customize_outlined,
                  colors,
                ),
                const SizedBox(width: 6),
                _buildTabButton(
                  2,
                  'Color Harmonies',
                  Icons.palette_outlined,
                  colors,
                ),
                const SizedBox(width: 6),
                _buildTabButton(3, 'GLSL Source', Icons.code_rounded, colors),
              ],
            ),
          ),
        ),

        // Tab Content
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Shader Name Field
              Text(
                'SHADER NAME',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.card,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.lime, width: 1.5),
                  ),
                ),
                onChanged: (val) {
                  _draft = _draft.copyWith(
                    name: val.trim(),
                    updatedAt: DateTime.now(),
                  );
                },
              ),

              const SizedBox(height: 18),

              if (_activeTab == 0) ..._buildParameterTab(colors),
              if (_activeTab == 1) ..._buildTemplatesTab(colors),
              if (_activeTab == 2) ..._buildHarmonyTab(colors),
              if (_activeTab == 3) ..._buildGlslTab(colors),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabButton(
    int index,
    String label,
    IconData icon,
    StudioPalette colors,
  ) {
    final isSelected = _activeTab == index;
    return InkWell(
      onTap: () {
        setState(() {
          _activeTab = index;
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? colors.selectedItemBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? colors.lime : colors.borderLight,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? colors.lime : colors.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildParameterTab(StudioPalette colors) {
    return [
      // Base Algorithm Preset
      Text(
        'ALGORITHM GENERATOR',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colors.textSecondary,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: ShaderPreset.values.map((preset) {
          final isSelected = _draft.basePreset == preset;
          return ChoiceChip(
            label: Text(
              preset.displayName,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? colors.limeDark : colors.textPrimary,
              ),
            ),
            selected: isSelected,
            selectedColor: colors.lime,
            backgroundColor: colors.card,
            side: BorderSide(
              color: isSelected ? colors.lime : colors.borderLight,
            ),
            onSelected: (selected) {
              if (selected) {
                setState(() {
                  _draft = _draft.copyWith(
                    basePreset: preset,
                    updatedAt: DateTime.now(),
                  );
                });
              }
            },
          );
        }).toList(),
      ),

      const SizedBox(height: 20),

      // Color Palette Stops
      Text(
        'PALETTE STOPS',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colors.textSecondary,
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _buildColorStop(
              label: 'Primary Base',
              color: _draft.primaryColor,
              onColorChanged: (c) {
                setState(() {
                  _draft = _draft.copyWith(
                    primaryColor: c,
                    updatedAt: DateTime.now(),
                  );
                });
              },
              colors: colors,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildColorStop(
              label: 'Secondary Tone',
              color: _draft.secondaryColor,
              onColorChanged: (c) {
                setState(() {
                  _draft = _draft.copyWith(
                    secondaryColor: c,
                    updatedAt: DateTime.now(),
                  );
                });
              },
              colors: colors,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildColorStop(
              label: 'Accent Ribbon',
              color: _draft.accentColor,
              onColorChanged: (c) {
                setState(() {
                  _draft = _draft.copyWith(
                    accentColor: c,
                    updatedAt: DateTime.now(),
                  );
                });
              },
              colors: colors,
            ),
          ),
        ],
      ),

      const SizedBox(height: 24),

      // Motion & Tuning Sliders
      Text(
        'ANIMATION DYNAMICS & SCALE',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colors.textSecondary,
        ),
      ),
      const SizedBox(height: 10),

      _buildSliderTile(
        title: 'Animation Flow Speed',
        value: _draft.speed,
        min: 0.1,
        max: 3.0,
        valueFormat: '${_draft.speed.toStringAsFixed(1)}x',
        onChanged: (val) {
          setState(() {
            _draft = _draft.copyWith(speed: val, updatedAt: DateTime.now());
          });
        },
        colors: colors,
      ),

      _buildSliderTile(
        title: 'Wave / Noise Scale',
        value: _draft.noiseScale,
        min: 0.5,
        max: 2.5,
        valueFormat: '${_draft.noiseScale.toStringAsFixed(1)}x',
        onChanged: (val) {
          setState(() {
            _draft = _draft.copyWith(
              noiseScale: val,
              updatedAt: DateTime.now(),
            );
          });
        },
        colors: colors,
      ),

      _buildSliderTile(
        title: 'Glow / Light Intensity',
        value: _draft.intensity,
        min: 0.3,
        max: 2.0,
        valueFormat: '${_draft.intensity.toStringAsFixed(1)}x',
        onChanged: (val) {
          setState(() {
            _draft = _draft.copyWith(intensity: val, updatedAt: DateTime.now());
          });
        },
        colors: colors,
      ),
    ];
  }

  List<Widget> _buildTemplatesTab(StudioPalette colors) {
    return [
      // Start from Scratch Hero Card
      InkWell(
        onTap: () {
          setState(() {
            _draft = CustomShaderSpec.blankCanvas();
            _nameController.text = _draft.name;
            _glslController.text =
                ProceduralShaderCompiler.generateGlslForSpec(_draft);
            _validateGlsl();
            _activeTab = 0; // Switch to Parameters
          });
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.lime.withValues(alpha: 0.5),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.lime.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.auto_fix_high_rounded,
                  color: colors.lime,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'START FROM SCRATCH (BLANK CANVAS)',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: colors.lime,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Begin with a clean neutral canvas and design your shader parameters step-by-step.',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: colors.lime,
              ),
            ],
          ),
        ),
      ),

      const SizedBox(height: 20),

      Text(
        'PRESET TEMPLATES',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colors.textSecondary,
        ),
      ),
      const SizedBox(height: 10),

      ...CustomShaderSpec.defaultPresets.map((preset) {
        final isCurrent =
            _draft.name == preset.name && _draft.basePreset == preset.basePreset;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: isCurrent ? colors.selectedItemBg : colors.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isCurrent ? colors.lime : colors.borderLight,
              width: isCurrent ? 1.5 : 1.0,
            ),
          ),
          child: InkWell(
            onTap: () {
              setState(() {
                _draft = preset.copyWith(
                  id: 'custom_shader_${DateTime.now().millisecondsSinceEpoch}',
                  name: preset.name,
                  isBuiltIn: false,
                  updatedAt: DateTime.now(),
                );
                _nameController.text = _draft.name;
                _glslController.text =
                    ProceduralShaderCompiler.generateGlslForSpec(_draft);
                _validateGlsl();
                _activeTab = 0; // Switch to Parameters
              });
            },
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  // Color swatch preview
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: preset.primaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: preset.secondaryColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: preset.accentColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preset.name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${preset.basePreset.displayName} • ${preset.speed.toStringAsFixed(1)}x speed',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isCurrent ? colors.lime : colors.panel,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isCurrent ? colors.lime : colors.borderLight,
                      ),
                    ),
                    child: Text(
                      isCurrent ? 'Active' : 'Load Template',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: isCurrent ? colors.limeDark : colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildHarmonyTab(StudioPalette colors) {
    final harmonies = [
      (
        name: 'Royal Sanctuary',
        primary: const Color(0xFF090D16),
        secondary: const Color(0xFF1E1B4B),
        accent: const Color(0xFF0F766E),
      ),
      (
        name: 'Heavenly Aurora',
        primary: const Color(0xFF020B14),
        secondary: const Color(0xFF0A2540),
        accent: const Color(0xFF00D4B2),
      ),
      (
        name: 'Warm Amber Glow',
        primary: const Color(0xFF180A04),
        secondary: const Color(0xFF381507),
        accent: const Color(0xFFF59E0B),
      ),
      (
        name: 'Deep Midnight Ocean',
        primary: const Color(0xFF020C1B),
        secondary: const Color(0xFF0A192F),
        accent: const Color(0xFF38BDF8),
      ),
      (
        name: 'Celestial Majesty',
        primary: const Color(0xFF0B0F19),
        secondary: const Color(0xFF1E293B),
        accent: const Color(0xFFFBBF24),
      ),
      (
        name: 'Starlight Violet',
        primary: const Color(0xFF0A0A10),
        secondary: const Color(0xFF1A1B2E),
        accent: const Color(0xFFA78BFA),
      ),
    ];

    return [
      Text(
        'ONE-CLICK COLOR HARMONIES',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colors.textSecondary,
        ),
      ),
      const SizedBox(height: 10),
      ...harmonies.map((h) {
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: colors.card,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: () => _applyHarmony(
                primary: h.primary,
                secondary: h.secondary,
                accent: h.accent,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: h.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.borderLight),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: h.secondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.borderLight),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: h.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.borderLight),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        h.name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildGlslTab(StudioPalette colors) {
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'GLSL FRAGMENT CODE (SPIR-V)',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: colors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<String>(
                tooltip: 'Insert GLSL Snippet',
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: colors.borderLight),
                ),
                color: colors.card,
                itemBuilder: (context) => ProceduralShaderCompiler
                    .lowCodeSnippets.entries
                    .map((entry) {
                      return PopupMenuItem<String>(
                        value: entry.key,
                        child: Text(
                          '+ ${entry.value.label}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    })
                    .toList(),
                onSelected: (key) {
                  final snippet =
                      ProceduralShaderCompiler.lowCodeSnippets[key];
                  if (snippet != null) {
                    final current = _glslController.text;
                    const hook = 'vec3 color = base + glow;';
                    if (current.contains(hook)) {
                      _glslController.text = current.replaceFirst(
                        hook,
                        '${snippet.code}\n    $hook',
                      );
                    } else {
                      _glslController.text = '$current\n${snippet.code}\n';
                    }
                    _validateGlsl();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.panel,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.borderLight),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 13,
                        color: colors.lime,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Insert Snippet',
                        style: TextStyle(fontSize: 11, color: colors.lime),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 14,
                        color: colors.lime,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: () {
                  _glslController.text =
                      ProceduralShaderCompiler.generateGlslForSpec(_draft);
                  _validateGlsl();
                },
                icon: const Icon(Icons.sync_rounded, size: 14),
                label: const Text(
                  'Sync Visual',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: 6),
      Container(
        decoration: BoxDecoration(
          color: const Color(0xFF090D14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _compilationResult?.isValid == false
                ? Colors.redAccent
                : colors.borderLight,
          ),
        ),
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _glslController,
          maxLines: 14,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            color: Color(0xFFE2E8F0),
            height: 1.4,
          ),
          decoration: const InputDecoration.collapsed(
            hintText: 'Enter GLSL Fragment Shader...',
          ),
          onChanged: (_) => _validateGlsl(),
        ),
      ),

      const SizedBox(height: 12),

      // Compiler Diagnostics
      if (_compilationResult != null) ...[
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _compilationResult!.isValid
                ? colors.lime.withValues(alpha: 0.12)
                : Colors.red.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _compilationResult!.isValid
                  ? colors.lime.withValues(alpha: 0.4)
                  : Colors.redAccent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _compilationResult!.isValid
                        ? Icons.check_circle_rounded
                        : Icons.error_outline_rounded,
                    size: 16,
                    color: _compilationResult!.isValid
                        ? colors.lime
                        : Colors.redAccent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _compilationResult!.isValid
                        ? 'GLSL Syntax Valid • Ready for GPU Execution'
                        : 'Validation Diagnostics',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _compilationResult!.isValid
                          ? colors.lime
                          : Colors.redAccent,
                    ),
                  ),
                ],
              ),
              if (_compilationResult!.diagnostics.isNotEmpty) ...[
                const SizedBox(height: 6),
                ..._compilationResult!.diagnostics.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(left: 24, top: 2),
                    child: Text(
                      d.toString(),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: d.isError ? Colors.redAccent : Colors.amber,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ];
  }

  Widget _buildColorStop({
    required String label,
    required Color color,
    required ValueChanged<Color> onColorChanged,
    required StudioPalette colors,
  }) {
    return InkWell(
      onTap: () async {
        final picked = await ShaderColorPickerDialog.show(
          context: context,
          initialColor: color,
          title: label,
        );
        if (picked != null) {
          onColorChanged(picked);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.borderLight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.colorize_rounded, size: 12, color: colors.lime),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white24),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '#${(color.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliderTile({
    required String title,
    required double value,
    required double min,
    required double max,
    required String valueFormat,
    required ValueChanged<double> onChanged,
    required StudioPalette colors,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              Text(
                valueFormat,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: colors.lime,
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: colors.lime,
              inactiveTrackColor: colors.borderLight,
              thumbColor: colors.lime,
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(StudioPalette colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
        border: Border(top: BorderSide(color: colors.borderLight)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: colors.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _showImportDialog(colors),
                icon: const Icon(Icons.file_download_outlined, size: 15),
                label: const Text('Import .zshader'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  side: BorderSide(color: colors.borderLight),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: _draft.exportZShader()),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Exported "${_draft.name}" (.zshader) to clipboard',
                      ),
                      duration: const Duration(seconds: 2),
                      backgroundColor: colors.deepGreen,
                    ),
                  );
                },
                icon: const Icon(Icons.file_upload_outlined, size: 15),
                label: const Text('Export .zshader'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  side: BorderSide(color: colors.borderLight),
                ),
              ),
            ],
          ),
          Row(
            children: [
              if (widget.onTakeLive != null) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    widget.onTakeLive!(_draft);
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.podcasts_rounded, size: 16),
                  label: const Text('Take Live Now'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.lime,
                    side: BorderSide(color: colors.lime),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              ElevatedButton.icon(
                onPressed: () {
                  final finalSpec = _draft.copyWith(
                    name: _nameController.text.trim().isEmpty
                        ? 'Custom Shader'
                        : _nameController.text.trim(),
                    customGlslCode: _activeTab == 3
                        ? _glslController.text
                        : null,
                    updatedAt: DateTime.now(),
                  );
                  widget.onSave?.call(finalSpec);
                  Navigator.of(context).pop(finalSpec);
                },
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Save Shader Preset'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.lime,
                  foregroundColor: colors.limeDark,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showImportDialog(StudioPalette colors) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.borderLight),
        ),
        title: Text(
          'IMPORT SHADER (.ZSHADER)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
            color: colors.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Paste .zshader JSON content below:',
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              decoration: InputDecoration(
                hintText: '{\n  "version": "zestage.shader.v1",\n  ...\n}',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final data = await Clipboard.getData('text/plain');
                    if (data?.text != null) {
                      controller.text = data!.text!;
                    }
                  },
                  icon: const Icon(Icons.paste_rounded, size: 14),
                  label: const Text(
                    'Paste from Clipboard',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              try {
                final imported = CustomShaderSpec.parseZShader(controller.text);
                setState(() {
                  _draft = imported;
                  _nameController.text = imported.name;
                  _glslController.text = imported.customGlslCode ??
                      ProceduralShaderCompiler.generateGlslForSpec(imported);
                  _validateGlsl();
                });
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Successfully imported "${imported.name}"'),
                    backgroundColor: colors.deepGreen,
                  ),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to parse .zshader: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.lime,
              foregroundColor: colors.limeDark,
            ),
            child: const Text('Import'),
          ),
        ],
      ),
    );
  }
}
