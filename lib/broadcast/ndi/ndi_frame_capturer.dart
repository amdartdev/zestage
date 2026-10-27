import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../domain/models/projection_slide.dart';
import '../../domain/models/slide_style.dart';
import '../../rendering/canvas/virtual_slide_canvas.dart';
import '../broadcast_hub.dart';
import 'ndi_sender_service.dart';

/// Offscreen compositor that renders [VirtualSlideCanvas] onto an isolated
/// [RepaintBoundary] and feeds raw 32-bit RGBA pixel frames to [NdiSenderService].
///
/// Designed with zero-jank dirty-frame capture: when slides are static, no frames
/// are re-rendered, reducing GPU/CPU load to 0%.
class NdiFrameCapturer extends StatefulWidget {
  final BroadcastHub hub;
  final NdiSenderService sender;

  const NdiFrameCapturer({
    super.key,
    required this.hub,
    required this.sender,
  });

  @override
  State<NdiFrameCapturer> createState() => _NdiFrameCapturerState();
}

class _NdiFrameCapturerState extends State<NdiFrameCapturer> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    widget.hub.addListener(_onBroadcastStateChanged);
    widget.sender.addListener(_onSenderStateChanged);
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
  }

  @override
  void dispose() {
    widget.hub.removeListener(_onBroadcastStateChanged);
    widget.sender.removeListener(_onSenderStateChanged);
    super.dispose();
  }

  void _onSenderStateChanged() {
    if (widget.sender.isRunning) {
      _scheduleFrameCapture();
    }
  }

  void _onBroadcastStateChanged() {
    if (!widget.sender.isRunning) return;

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
        _isCapturing = false;
        return;
      }

      final ro = _boundaryKey.currentContext?.findRenderObject();
      if (ro is RenderRepaintBoundary) {
        await widget.sender.captureRepaintBoundary(ro);
      }
      _isCapturing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = widget.sender.isRunning;
    final config = widget.sender.config;

    final isLowerThird =
        config.outputMode == NdiOutputMode.transparentLowerThird;
    final style =
        isLowerThird ? SlideStyle.lowerThirdDefault : SlideStyle.fullScreenDefault;

    // Render offscreen at native NDI resolution (e.g. 1920x1080)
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
              style: style,
              displayState: widget.hub.displayState,
              isEcoMode: widget.hub.lowSpecEcoMode,
            ),
          ),
        ),
      ),
    );
  }
}
