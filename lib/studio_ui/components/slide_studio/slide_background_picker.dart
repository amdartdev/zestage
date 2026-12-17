import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../domain/models/media_item.dart';
import '../../../domain/models/projection_slide.dart';
import '../common/studio_primitives.dart';

/// Rich background selector for the Slide & Sermon Notes Studio inspector.
///
/// Supports built-in GLSL shaders, user-created custom shaders, curated
/// gradients/solids, uploaded media images, background scrim dimming, and
/// one-click deck-wide application.
class SlideBackgroundPicker extends StatefulWidget {
  final LibraryRepository repository;
  final BackgroundSpec activeBackground;
  final double backgroundDimOpacity;
  final ValueChanged<BackgroundSpec> onSelectBackground;
  final ValueChanged<double> onDimOpacityChanged;
  final VoidCallback onApplyToAllSlides;

  const SlideBackgroundPicker({
    super.key,
    required this.repository,
    required this.activeBackground,
    required this.backgroundDimOpacity,
    required this.onSelectBackground,
    required this.onDimOpacityChanged,
    required this.onApplyToAllSlides,
  });

  @override
  State<SlideBackgroundPicker> createState() => _SlideBackgroundPickerState();
}

enum _BackgroundCategory { shaders, gradients, media }

class _SlideBackgroundPickerState extends State<SlideBackgroundPicker> {
  _BackgroundCategory _category = _BackgroundCategory.shaders;

  static const _builtInShaders = <(String id, String label, Color swatch)>[
    ('aurora', 'Aurora', Color(0xFF00D4B2)),
    ('bokeh', 'Warm Bokeh', Color(0xFFF59E0B)),
    ('light_rays', 'God Rays', Color(0xFF38BDF8)),
    ('ocean', 'Deep Ocean', Color(0xFF0C4A6E)),
    ('particles', 'Particles', Color(0xFFA78BFA)),
  ];

  static const _gradientPresets = <(String label, BackgroundSpec spec)>[
    ('Royal Sanctuary', BackgroundSpec.royalSanctuary),
    ('Warm Gold', BackgroundSpec.warmGoldGlow),
    ('Deep Ocean', BackgroundSpec.deepOcean),
    (
      'Midnight Slate',
      BackgroundSpec(
        type: BackgroundType.gradient,
        presetIdOrPath: 'midnight_slate',
        primaryColor: Color(0xFF090D16),
        secondaryColor: Color(0xFF111827),
        accentColor: Color(0xFF1F2937),
      ),
    ),
    (
      'Obsidian Black',
      BackgroundSpec(
        type: BackgroundType.gradient,
        presetIdOrPath: 'obsidian_black',
        primaryColor: Color(0xFF05070B),
        secondaryColor: Color(0xFF0B0F17),
        accentColor: Color(0xFF111827),
      ),
    ),
    (
      'Crimson Dusk',
      BackgroundSpec(
        type: BackgroundType.gradient,
        presetIdOrPath: 'crimson_dusk',
        primaryColor: Color(0xFF1C0910),
        secondaryColor: Color(0xFF4C0D24),
        accentColor: Color(0xFF881337),
      ),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _syncCategoryFromActive();
  }

  void _syncCategoryFromActive() {
    final type = widget.activeBackground.type;
    if (type == BackgroundType.gradient) {
      _category = _BackgroundCategory.gradients;
    } else if (type == BackgroundType.imageFile ||
        type == BackgroundType.videoLoop) {
      _category = _BackgroundCategory.media;
    } else {
      _category = _BackgroundCategory.shaders;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final customShaders = widget.repository.getAllCustomShaders();
    final uploadedImages = widget.repository.getUploadedMedia(
      typeFilter: MediaType.image,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StudioSegmentedControl<_BackgroundCategory>(
          labels: {
            _BackgroundCategory.shaders: 'Shaders',
            _BackgroundCategory.gradients: 'Gradients',
            _BackgroundCategory.media: 'Media (${uploadedImages.length})',
          },
          value: _category,
          onChanged: (cat) => setState(() => _category = cat),
        ),
        const SizedBox(height: 10),
        if (_category == _BackgroundCategory.shaders) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final shader in _builtInShaders)
                _buildPresetTile(
                  colors: colors,
                  label: shader.$2,
                  swatch: shader.$3,
                  selected:
                      widget.activeBackground.type ==
                          BackgroundType.shaderPreset &&
                      widget.activeBackground.customShaderId == null &&
                      (widget.activeBackground.presetIdOrPath ?? 'aurora') ==
                          shader.$1,
                  onTap: () => widget.onSelectBackground(
                    BackgroundSpec.forShaderPreset(shader.$1),
                  ),
                ),
              for (final custom in customShaders)
                _buildPresetTile(
                  colors: colors,
                  label: custom.name,
                  swatch: custom.accentColor,
                  badge: 'CUSTOM',
                  selected: widget.activeBackground.customShaderId == custom.id,
                  onTap: () => widget.onSelectBackground(
                    custom.toBackgroundSpec(),
                  ),
                ),
            ],
          ),
        ] else if (_category == _BackgroundCategory.gradients) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in _gradientPresets)
                _buildPresetTile(
                  colors: colors,
                  label: preset.$1,
                  swatch: preset.$2.secondaryColor,
                  accent: preset.$2.accentColor,
                  selected:
                      widget.activeBackground.type == BackgroundType.gradient &&
                      widget.activeBackground.presetIdOrPath ==
                          preset.$2.presetIdOrPath,
                  onTap: () => widget.onSelectBackground(preset.$2),
                ),
            ],
          ),
        ] else ...[
          if (uploadedImages.isEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.borderLight),
              ),
              child: Text(
                'No uploaded images yet. Add images in Media Manager to use them as slide backgrounds.',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final media in uploadedImages.take(12))
                  _buildMediaTile(
                    colors: colors,
                    media: media,
                    selected:
                        widget.activeBackground.type ==
                            BackgroundType.imageFile &&
                        widget.activeBackground.presetIdOrPath ==
                            media.filePath,
                    onTap: () => widget.onSelectBackground(
                      media.toBackgroundSpec(),
                    ),
                  ),
              ],
            ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Text(
              'Scrim Dimming',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const Spacer(),
            Text(
              '${(widget.backgroundDimOpacity * 100).round()}%',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(
            value: widget.backgroundDimOpacity.clamp(0.0, 0.75),
            min: 0.0,
            max: 0.75,
            divisions: 15,
            activeColor: colors.lime,
            inactiveColor: colors.borderLight,
            onChanged: widget.onDimOpacityChanged,
          ),
        ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: widget.onApplyToAllSlides,
          icon: const Icon(Icons.layers_rounded, size: 15),
          label: const Text('Apply Background to All Slides'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(34),
            side: BorderSide(color: colors.borderLight),
            foregroundColor: colors.textPrimary,
            textStyle: const TextStyle(fontSize: 11.5),
          ),
        ),
      ],
    );
  }

  Widget _buildPresetTile({
    required StudioThemeColors colors,
    required String label,
    required Color swatch,
    Color? accent,
    String? badge,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.deepGreen : colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? colors.lime : colors.borderLight,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: accent != null
                    ? LinearGradient(colors: [swatch, accent])
                    : null,
                color: accent == null ? swatch : null,
                border: Border.all(color: Colors.white24),
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? colors.lime : colors.textPrimary,
                ),
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 4),
              Text(
                badge,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMediaTile({
    required StudioThemeColors colors,
    required UploadedMediaItem media,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final file = File(media.filePath);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 88,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: selected ? colors.deepGreen : colors.card,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? colors.lime : colors.borderLight,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 36,
                child: file.existsSync()
                    ? Image.file(file, fit: BoxFit.cover)
                    : Container(
                        color: colors.elevated,
                        child: Icon(
                          Icons.image_outlined,
                          size: 16,
                          color: colors.textMuted,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              media.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: selected ? colors.lime : colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
