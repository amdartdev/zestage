import 'package:material_ui/material_ui.dart';

/// Represents a rectangle inside the normalized `10000 x 10000` virtual canvas
/// coordinate space (compatible with legacy VideoPsalm's `ScreenControl`).
@immutable
class VirtualRect {
  static const double virtualSpan = 10000.0;

  final double x;
  final double y;
  final double width;
  final double height;

  const VirtualRect(this.x, this.y, this.width, this.height);

  /// Projects this virtual rectangle onto an actual pixel canvas of [canvasSize].
  Rect toScreenRect(Size canvasSize) {
    final scaleX = canvasSize.width / virtualSpan;
    final scaleY = canvasSize.height / virtualSpan;
    return Rect.fromLTWH(
      x * scaleX,
      y * scaleY,
      width * scaleX,
      height * scaleY,
    );
  }
}

/// Template mode for an output surface (Full Screen Projector vs Lower-Third Stream).
enum OutputTemplateMode {
  fullScreen,
  lowerThirdOverlay,
  stageMonitor,
}

/// Complete layout and typographic style configuration for a slide canvas.
@immutable
class SlideStyle {
  final OutputTemplateMode templateMode;
  final VirtualRect headerRect;
  final VirtualRect bodyRect;
  final VirtualRect footerRect;
  final double maxBodyFontSize;
  final double minBodyFontSize;
  final double outlineStrokeWidth;
  final Color textFillColor;
  final Color outlineStrokeColor;
  final TextAlign bodyAlignment;

  const SlideStyle({
    required this.templateMode,
    required this.headerRect,
    required this.bodyRect,
    required this.footerRect,
    this.maxBodyFontSize = 68.0,
    this.minBodyFontSize = 18.0,
    this.outlineStrokeWidth = 2.5,
    this.textFillColor = Colors.white,
    this.outlineStrokeColor = const Color(0xDD000000),
    this.bodyAlignment = TextAlign.center,
  });

  /// Standard 16:9 Full-Screen Sanctuary Projector preset.
  static const SlideStyle fullScreenDefault = SlideStyle(
    templateMode: OutputTemplateMode.fullScreen,
    headerRect: VirtualRect(500, 450, 9000, 850),
    bodyRect: VirtualRect(650, 1450, 8700, 7250),
    footerRect: VirtualRect(500, 8950, 9000, 600),
    maxBodyFontSize: 64.0,
    minBodyFontSize: 20.0,
    outlineStrokeWidth: 2.5,
    bodyAlignment: TextAlign.center,
  );

  /// Broadcast Lower-Third Overlay preset for NDI & OBS Browser Sources.
  static const SlideStyle lowerThirdDefault = SlideStyle(
    templateMode: OutputTemplateMode.lowerThirdOverlay,
    headerRect: VirtualRect(600, 6800, 8800, 550),
    bodyRect: VirtualRect(600, 7400, 8800, 1950),
    footerRect: VirtualRect(600, 9400, 8800, 350),
    maxBodyFontSize: 42.0,
    minBodyFontSize: 18.0,
    outlineStrokeWidth: 3.0,
    bodyAlignment: TextAlign.center,
  );
}
