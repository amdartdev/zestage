import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps a subtree in a [RepaintBoundary] so [CueEyeDropperScope.pickColor] can
/// sample any pixel color rendered inside it with a live magnifying loupe.
///
/// Exported publicly so integrating projects can wrap their entire app or
/// workspace and share the same zero-dependency eyedropper.
class CueEyeDropperScope extends StatefulWidget {
  const CueEyeDropperScope({super.key, required this.child});

  final Widget child;

  /// Returns `true` if a [CueEyeDropperScope] ancestor is available in [context].
  static bool isAvailable(BuildContext context) {
    return context.findAncestorStateOfType<_CueEyeDropperScopeState>() != null;
  }

  /// Enters eyedropper mode over the nearest [CueEyeDropperScope] and resolves
  /// with the picked [Color], or `null` if cancelled (`Esc` / right-click).
  static Future<Color?> pickColor(BuildContext context) async {
    final state = context.findAncestorStateOfType<_CueEyeDropperScopeState>();
    if (state == null) return null;
    return state._pickColor(context);
  }

  @override
  State<CueEyeDropperScope> createState() => _CueEyeDropperScopeState();
}

class _CueEyeDropperScopeState extends State<CueEyeDropperScope> {
  final GlobalKey _boundaryKey = GlobalKey();

  Future<Color?> _pickColor(BuildContext callerContext) async {
    final boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null || !boundary.attached) return null;

    final dpr = View.of(callerContext).devicePixelRatio;
    final overlay = Overlay.of(callerContext, rootOverlay: true);
    final ui.Image image;
    try {
      image = await boundary.toImage(pixelRatio: dpr);
    } catch (_) {
      return null;
    }

    final ByteData? byteData;
    try {
      byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    } finally {
      image.dispose();
    }
    if (byteData == null || !mounted) return null;

    final width = (boundary.size.width * dpr).round();
    final height = (boundary.size.height * dpr).round();
    final bytes = byteData.buffer.asUint8List();

    Color sampleAtGlobal(Offset globalPos) {
      final local = boundary.globalToLocal(globalPos);
      final px = (local.dx * dpr).round().clamp(0, width - 1);
      final py = (local.dy * dpr).round().clamp(0, height - 1);
      final offset = (py * width + px) * 4;
      if (offset + 3 >= bytes.length) return Colors.black;
      return Color.fromARGB(
        bytes[offset + 3],
        bytes[offset],
        bytes[offset + 1],
        bytes[offset + 2],
      );
    }

    final completer = Completer<Color?>();
    late final OverlayEntry entry;

    void finish(Color? picked) {
      if (completer.isCompleted) return;
      entry.remove();
      completer.complete(picked);
    }

    entry = OverlayEntry(
      builder: (_) => _EyeDropperOverlay(
        sampleAtGlobal: sampleAtGlobal,
        onPicked: finish,
        onCancel: () => finish(null),
      ),
    );

    overlay.insert(entry);
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(key: _boundaryKey, child: widget.child);
  }
}

class _EyeDropperOverlay extends StatefulWidget {
  const _EyeDropperOverlay({
    required this.sampleAtGlobal,
    required this.onPicked,
    required this.onCancel,
  });

  final Color Function(Offset globalPosition) sampleAtGlobal;
  final ValueChanged<Color> onPicked;
  final VoidCallback onCancel;

  @override
  State<_EyeDropperOverlay> createState() => _EyeDropperOverlayState();
}

class _EyeDropperOverlayState extends State<_EyeDropperOverlay> {
  final FocusNode _focusNode = FocusNode();
  Offset? _cursor;
  Color _hoveredColor = Colors.white;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _updateHover(Offset globalPos) {
    setState(() {
      _cursor = globalPos;
      _hoveredColor = widget.sampleAtGlobal(globalPos);
    });
  }

  String _hex(Color c) {
    return '#${(c.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final cursor = _cursor;
    double? left;
    double? top;
    if (cursor != null) {
      left = cursor.dx + 18;
      if (left + 132 > screen.width) left = cursor.dx - 146;
      top = cursor.dy - 54;
      if (top < 12) top = cursor.dy + 18;
    }

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onCancel();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        onHover: (e) => _updateHover(e.position),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerMove: (e) => _updateHover(e.position),
          onPointerDown: (e) {
            if (e.buttons == 2) {
              widget.onCancel();
            } else {
              final picked = widget.sampleAtGlobal(e.position);
              widget.onPicked(picked);
            }
          },
          child: Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: Colors.transparent)),
              Positioned(
                top: 16,
                left: 0,
                right: 0,
                child: Center(
                  child: Material(
                    color: const Color(0xE60F172A),
                    borderRadius: BorderRadius.circular(20),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Text(
                        'Click anywhere to pick color · Esc or right-click to cancel',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (cursor != null && left != null && top != null)
                Positioned(
                  left: left,
                  top: top,
                  child: IgnorePointer(
                    child: Material(
                      elevation: 6,
                      color: const Color(0xF2111827),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: Colors.white24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: _hoveredColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _hex(_hoveredColor),
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'monospace',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
