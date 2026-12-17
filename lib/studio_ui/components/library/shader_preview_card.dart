import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../rendering/layers/background_layer.dart';

/// A library backdrop action with an isolated, throttled preview.
class ShaderPreviewCard extends StatelessWidget {
  const ShaderPreviewCard({
    super.key,
    required this.title,
    required this.background,
    required this.onPressed,
  });

  static const double _titleFontSize = 12;
  static const double _titleLineHeight = 1.25;
  static const int _titleLines = 2;

  static double titleHeight(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(_titleFontSize) *
              _titleLineHeight *
              _titleLines)
          .ceilToDouble();

  final String title;
  final BackgroundSpec background;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final titleStyle = StudioTheme.ofTypography(context).bodySmall?.copyWith(
      fontSize: _titleFontSize,
      height: _titleLineHeight,
      fontWeight: FontWeight.w600,
    );

    return Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.all(StudioSpacing.sm),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: palette.textPrimary,
          backgroundColor: palette.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(StudioRadii.sm)),
          ),
        ).copyWith(
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: palette.telemetry, width: 2);
            }
            return BorderSide(
              color: states.contains(WidgetState.hovered)
                  ? palette.borderActive
                  : palette.border,
            );
          }),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(StudioRadii.xs),
                child: TickerMode(
                  enabled: !MediaQuery.disableAnimationsOf(context),
                  child: RepaintBoundary(
                    child: BackgroundLayer(
                      background: background,
                      isEcoMode: true,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: StudioSpacing.sm),
            SizedBox(
              height: titleHeight(context),
              child: Text(
                title,
                maxLines: _titleLines,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
