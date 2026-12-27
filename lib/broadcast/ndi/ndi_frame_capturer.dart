import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../broadcast_hub.dart';
import 'ndi_sender_service.dart';

/// Offscreen compositor that renders [VirtualSlideCanvas] onto an isolated
/// [RepaintBoundary] and feeds raw 32-bit RGBA pixel frames to [NdiSenderService].
///
/// Designed with zero-jank dirty-frame capture when slides are static, and
/// hardware-synchronized continuous frame capture when procedural GLSL shaders
/// or video loops are actively animating on the background layer.
class NdiFrameCapturer extends StatefulWidget {
  final BroadcastHub hub;
  final NdiSenderService sender;

  const NdiFrameCapturer({super.key, required this.hub, required this.sender});

  @override
  State<NdiFrameCapturer> createState() => _NdiFrameCapturerState();
}

class _NdiFrameCapturerState extends State<NdiFrameCapturer>
    with SingleTickerProviderStateMixin {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _isCapturing = false;
  Ticker? _animationCaptureTicker;
  Duration _lastCaptureElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.hub.addListener(_onBroadcastStateChanged);
    widget.sender.addListener(_onSenderStateChanged);
    _syncContinuousCaptureTicker();
  }

  @override
  void didUpdateWidget(covariant NdiFrameCapturer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hub != widget.hub) {
      oldWidget.hub.removeListener(_onBroadcastStateChanged);
      widget.hub.addListener(_onBroadcastStateChanged);
    }
    if (oldWidget.sender != widget.sender) {
      oldWidget.sender.removeListener(_onSenderStateChanged);
      widget.sender.addListener(_onSenderStateChanged);
    }
    _syncContinuousCaptureTicker();
  }

  @override
  void dispose() {
    _animationCaptureTicker?.dispose();
    widget.hub.removeListener(_onBroadcastStateChanged);
    widget.sender.removeListener(_onSenderStateChanged);
    super.dispose();
  }

  bool get _shouldContinuouslyCaptureAnimatedBackground {
    if (!widget.sender.isRunning) return false;
    final displayState = widget.hub.displayState;
    if (displayState == ScreenDisplayState.blackScreen ||
        widget.hub.frozenSlide != null) {
      return false;
    }
    if (widget.sender.config.outputMode ==
        NdiOutputMode.transparentLowerThird) {
      final overlayLayout = widget.hub.projectedOverlayLayout;
      return overlayLayout.plateBackgroundType == PlateBackgroundType.shader &&
          overlayLayout.cardBackgroundOpacity > 0.0 &&
          displayState != ScreenDisplayState.textCleared;
    }
    final bgType = widget.hub.projectedSlide.background.type;
    return bgType == BackgroundType.shaderPreset ||
        bgType == BackgroundType.videoLoop;
  }

  void _syncContinuousCaptureTicker() {
    final shouldRun = _shouldContinuouslyCaptureAnimatedBackground;
    if (shouldRun) {
      _animationCaptureTicker ??= createTicker(_onAnimationTick);
      if (!_animationCaptureTicker!.isActive) {
        _lastCaptureElapsed = Duration.zero;
        _animationCaptureTicker!.start();
      }
    } else {
      if (_animationCaptureTicker?.isActive ?? false) {
        _animationCaptureTicker!.stop();
      }
    }
  }

  void _onAnimationTick(Duration elapsed) {
    if (!mounted || !widget.sender.isRunning || _isCapturing) return;

    final targetFps = widget.hub.lowSpecEcoMode
        ? 20
        : widget.sender.config.frameRateNumerator.clamp(15, 60);
    final minIntervalMicros = 1000000 ~/ targetFps;

    if (_lastCaptureElapsed != Duration.zero &&
        (elapsed - _lastCaptureElapsed).inMicroseconds < minIntervalMicros) {
      return;
    }
    _lastCaptureElapsed = elapsed;
    _captureCurrentBoundaryFrame();
  }

  void _onSenderStateChanged() {
    _syncContinuousCaptureTicker();
    if (mounted) {
      setState(() {});
    }
    if (widget.sender.isRunning) {
      _scheduleFrameCapture();
    }
  }

  void _onBroadcastStateChanged() {
    _syncContinuousCaptureTicker();
    if (mounted) {
      setState(() {});
    }
    if (!widget.sender.isRunning) return;
    if (_isCapturing) {
      _broadcastFramePending = true;
      return;
    }

    _sendBroadcastFrame();
  }

  bool _broadcastFramePending = false;

  void _finishCapture() {
    _isCapturing = false;
    if (!_broadcastFramePending) return;
    _broadcastFramePending = false;
    if (mounted && widget.sender.isRunning) _sendBroadcastFrame();
  }

  void _sendBroadcastFrame() {
    final displayState = widget.hub.displayState;
    if (displayState == ScreenDisplayState.blackScreen) {
      // Direct solid black frame bypasses UI repaint boundary
      widget.sender.sendSolidFrame(colorArgb: 0xFF000000);
      return;
    }

    if (displayState == ScreenDisplayState.textCleared &&
        widget.sender.config.outputMode ==
            NdiOutputMode.transparentLowerThird) {
      // Direct transparent frame bypasses UI repaint boundary
      widget.sender.sendSolidFrame(colorArgb: 0x00000000);
      return;
    }

    _scheduleFrameCapture();
  }

  void _scheduleFrameCapture() {
    if (_isCapturing || !widget.sender.isRunning) return;
    _isCapturing = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !widget.sender.isRunning) {
        _finishCapture();
        return;
      }

      try {
        final ro = _boundaryKey.currentContext?.findRenderObject();
        if (ro is RenderRepaintBoundary) {
          await widget.sender.captureRepaintBoundary(ro);
        }
      } finally {
        _finishCapture();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _captureCurrentBoundaryFrame() async {
    if (_isCapturing || !mounted || !widget.sender.isRunning) return;
    final ro = _boundaryKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return;

    _isCapturing = true;
    try {
      await widget.sender.captureRepaintBoundary(ro);
    } finally {
      _finishCapture();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = widget.sender.isRunning;
    final config = widget.sender.config;

    final isLowerThird =
        config.outputMode == NdiOutputMode.transparentLowerThird;
    final style = isLowerThird
        ? SlideStyle.lowerThirdDefault
        : SlideStyle.fullScreenDefault;

    // Render offscreen at native NDI resolution (e.g. 1920x1080 or 1280x720)
    // using the exact same VirtualSlideCanvas, shader background, and typography as Preview!
    return Positioned(
      left: -99999,
      top: -99999,
      child: Visibility(
        visible: isRunning,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        maintainSemantics: false,
        maintainInteractivity: false,
        child: RepaintBoundary(
          key: _boundaryKey,
          child: SizedBox(
            width: config.width.toDouble(),
            height: config.height.toDouble(),
            child: VirtualSlideCanvas(
              slide: widget.hub.projectedSlide,
              backgroundOverride: widget.hub.projectedSlide.background,
              typography: widget.hub.projectedTypography,
              layoutConfig: isLowerThird
                  ? widget.hub.projectedOverlayLayout
                  : widget.hub.projectedBroadcastLayout,
              customShaders: widget.hub.customShaders,
              style: style,
              displayState: widget.hub.displayState,
              holdBackground: widget.hub.frozenSlide != null,
              isEcoMode: widget.hub.lowSpecEcoMode,
            ),
          ),
        ),
      ),
    );
  }
}
