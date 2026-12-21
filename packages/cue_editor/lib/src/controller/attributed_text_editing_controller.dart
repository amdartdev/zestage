import 'package:flutter/widgets.dart';

import '../model/cue_document.dart';

/// A [TextEditingController] that renders [CueTextSpan] formatting attributes
/// (bold, italic, underline, strikethrough, foreground color, marker highlight,
/// and spotlight dim) natively inside Flutter's [EditableText] / [TextField].
class AttributedTextEditingController extends TextEditingController {
  AttributedTextEditingController({
    super.text,
    List<CueTextSpan> spans = const [],
    this.defaultHighlightColorArgb = 0xFFFACC15,
    this.highlightOpacity = 0.35,
    this.spotlightDimOpacity = 0.35,
  }) : _spans = List<CueTextSpan>.unmodifiable(spans);

  List<CueTextSpan> _spans;
  final int defaultHighlightColorArgb;
  final double highlightOpacity;
  final double spotlightDimOpacity;

  List<CueTextSpan> get spans => _spans;

  void updateSpans(List<CueTextSpan> nextSpans) {
    if (nextSpans.length == _spans.length) {
      var identical = true;
      for (var i = 0; i < nextSpans.length; i++) {
        if (nextSpans[i] != _spans[i]) {
          identical = false;
          break;
        }
      }
      if (identical) return;
    }
    _spans = List<CueTextSpan>.unmodifiable(nextSpans);
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? const TextStyle();
    if (text.isEmpty) {
      return TextSpan(style: baseStyle, text: '');
    }

    final segments = resolveCueTextSegments(text, _spans);
    if (segments.isEmpty) {
      return TextSpan(style: baseStyle, text: text);
    }

    final baseColor = baseStyle.color;
    return TextSpan(
      style: baseStyle,
      children: [
        for (final segment in segments)
          TextSpan(
            text: segment.text,
            style: _styleForSegment(baseStyle, baseColor, segment),
          ),
      ],
    );
  }

  TextStyle _styleForSegment(
    TextStyle baseStyle,
    Color? baseColor,
    ResolvedCueSegment segment,
  ) {
    final effectiveColor = segment.foregroundColorArgb != null
        ? Color(segment.foregroundColorArgb!)
        : baseColor;
    final dimmedColor = segment.isDimmedBySpotlight && effectiveColor != null
        ? effectiveColor.withValues(alpha: spotlightDimOpacity)
        : effectiveColor;

    final decorations = <TextDecoration>[
      if (segment.isUnderlined) TextDecoration.underline,
      if (segment.isStrikethrough) TextDecoration.lineThrough,
    ];

    return baseStyle.copyWith(
      fontWeight: segment.isBold ? FontWeight.w800 : baseStyle.fontWeight,
      fontStyle: segment.isItalic ? FontStyle.italic : baseStyle.fontStyle,
      color: dimmedColor,
      backgroundColor: segment.isHighlighted
          ? Color(
              segment.highlightColorArgb ?? defaultHighlightColorArgb,
            ).withValues(alpha: highlightOpacity)
          : null,
      decoration: decorations.isEmpty
          ? TextDecoration.none
          : TextDecoration.combine(decorations),
    );
  }
}
