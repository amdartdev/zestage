import 'package:material_ui/material_ui.dart';
import '../../core/theme/studio_theme.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/verse_annotation.dart';

/// High-contrast custom vector text painter supporting:
/// - Binary-search auto-fit font sizing inside any bounding box
/// - Vector outline stroke pass + interior fill pass (`OutlinedText`)
/// - Geometric rounded marker highlighter boxes (`TextPainter.getBoxesForSelection`)
/// - Pastor Spotlight dimming on unselected spans
/// - Superscript Bible verse numerals and transposed inline `[G]` musical chords
class SlideFormattedTextPainter extends CustomPainter {
  final String rawText;
  final int? verseNumber;
  final bool showChords;
  final int chordTransposeSemitones;
  final List<VerseAnnotation> annotations;
  final double maxFontSize;
  final double minFontSize;
  final double outlineStrokeWidth;
  final TextAlign textAlign;
  final double highlightAnimationProgress;

  SlideFormattedTextPainter({
    required this.rawText,
    this.verseNumber,
    this.showChords = false,
    this.chordTransposeSemitones = 0,
    required this.annotations,
    this.maxFontSize = 56.0,
    this.minFontSize = 16.0,
    this.outlineStrokeWidth = 2.2,
    this.textAlign = TextAlign.center,
    this.highlightAnimationProgress = 1.0,
  });

  static String _toSuperscript(int number) {
    const map = {
      '0': '⁰',
      '1': '¹',
      '2': '²',
      '3': '³',
      '4': '⁴',
      '5': '⁵',
      '6': '⁶',
      '7': '⁷',
      '8': '⁸',
      '9': '⁹',
    };
    return number.toString().split('').map((c) => map[c] ?? c).join();
  }

  /// Formats raw lyrics with optional transposed inline chords in `[C]` brackets.
  static String _formatTextWithTransposedChords(
    String raw,
    bool showChords,
    int semitones,
  ) {
    if (!showChords) {
      return ChordParser.stripChords(raw);
    }
    return raw.replaceAllMapped(RegExp(r'\[([^\]]+)\]'), (match) {
      final chord = match.group(1) ?? '';
      final transposed = ChordParser.transposeChord(chord, semitones);
      return '[$transposed]';
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || rawText.trim().isEmpty) return;

    final displayText = _formatTextWithTransposedChords(
      rawText,
      showChords,
      chordTransposeSemitones,
    );
    final segments = sliceTextWithAnnotations(displayText, annotations);
    final prefixSuperscript =
        verseNumber != null ? '${_toSuperscript(verseNumber!)} ' : '';
    final prefixLen = prefixSuperscript.length;

    // 1. Binary search for the optimal font size that fits inside [size]
    double low = minFontSize;
    double high = maxFontSize;
    double bestSize = minFontSize;

    for (var step = 0; step < 6; step++) {
      final mid = (low + high) / 2.0;
      final testPainter = _buildPainter(
        segments: segments,
        prefixSuperscript: prefixSuperscript,
        fontSize: mid,
        maxWidth: size.width,
        isStrokePass: false,
      );
      if (testPainter.height <= size.height &&
          testPainter.width <= size.width) {
        bestSize = mid;
        low = mid;
      } else {
        high = mid;
      }
    }

    final fillPainter = _buildPainter(
      segments: segments,
      prefixSuperscript: prefixSuperscript,
      fontSize: bestSize,
      maxWidth: size.width,
      isStrokePass: false,
    );

    final strokePainter = outlineStrokeWidth > 0
        ? _buildPainter(
            segments: segments,
            prefixSuperscript: prefixSuperscript,
            fontSize: bestSize,
            maxWidth: size.width,
            isStrokePass: true,
          )
        : null;

    // Vertically center the text block inside the body region
    final verticalOffset =
        ((size.height - fillPainter.height) / 2.0).clamp(0.0, size.height);
    final origin = Offset(0, verticalOffset);

    // 2. Draw geometric rounded marker highlights behind the text
    for (final ann in annotations) {
      if (!ann.isValid || !ann.types.contains(EmphasisType.markerHighlight)) {
        continue;
      }
      final clampedStart =
          (ann.startOffset + prefixLen).clamp(0, displayText.length + prefixLen);
      final clampedEnd =
          (ann.endOffset + prefixLen).clamp(0, displayText.length + prefixLen);
      if (clampedStart >= clampedEnd) continue;

      final selectionBoxes = fillPainter.getBoxesForSelection(
        TextSelection(baseOffset: clampedStart, extentOffset: clampedEnd),
      );

      final markerPaint = Paint()
        ..color = ann.effectiveHighlightColor
        ..style = PaintingStyle.fill;

      for (final box in selectionBoxes) {
        final rawRect = box.toRect().shift(origin).inflate(4.5);
        final animatedWidth =
            rawRect.width * highlightAnimationProgress.clamp(0.0, 1.0);
        final animatedRect = Rect.fromLTWH(
          rawRect.left,
          rawRect.top,
          animatedWidth,
          rawRect.height,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(animatedRect, const Radius.circular(6.5)),
          markerPaint,
        );
      }
    }

    // 3. Pass 1: Vector Outline Stroke (ensures readability on any background)
    strokePainter?.paint(canvas, origin);

    // 4. Pass 2: Crisp Interior Glyph Fill & Span Overrides
    fillPainter.paint(canvas, origin);
  }

  TextPainter _buildPainter({
    required List<ResolvedTextSegment> segments,
    required String prefixSuperscript,
    required double fontSize,
    required double maxWidth,
    required bool isStrokePass,
  }) {
    final spans = <InlineSpan>[];

    if (prefixSuperscript.isNotEmpty) {
      final isDimmed = segments.any((s) => s.isDimmedBySpotlight);
      spans.add(
        TextSpan(
          text: prefixSuperscript,
          style: _createSpanStyle(
            fontSize: fontSize * 0.78,
            color: StudioColors.accentAmber,
            isBold: true,
            isItalic: false,
            isUnderlined: false,
            isDimmed: isDimmed,
            isStrokePass: isStrokePass,
          ),
        ),
      );
    }

    for (final seg in segments) {
      final baseColor = seg.foregroundColor ?? Colors.white;
      spans.add(
        TextSpan(
          text: seg.text,
          style: _createSpanStyle(
            fontSize: fontSize,
            color: baseColor,
            isBold: seg.isBold,
            isItalic: seg.isItalic,
            isUnderlined: seg.isUnderlined,
            isStrikethrough: seg.isStrikethrough,
            isDimmed: seg.isDimmedBySpotlight,
            isStrokePass: isStrokePass,
          ),
        ),
      );
    }

    final painter = TextPainter(
      text: TextSpan(children: spans),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    );
    painter.layout(minWidth: maxWidth, maxWidth: maxWidth);
    return painter;
  }

  TextStyle _createSpanStyle({
    required double fontSize,
    required Color color,
    required bool isBold,
    required bool isItalic,
    required bool isUnderlined,
    bool isStrikethrough = false,
    required bool isDimmed,
    required bool isStrokePass,
  }) {
    final alphaFactor = isDimmed ? 0.34 : 1.0;

    if (isStrokePass) {
      return TextStyle(
        fontSize: fontSize,
        height: 1.32,
        fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
        fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outlineStrokeWidth
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xDD000000).withValues(alpha: 0.85 * alphaFactor),
      );
    }

    final effectiveColor = color.withValues(alpha: color.a * alphaFactor);
    final decorations = <TextDecoration>[
      if (isUnderlined) TextDecoration.underline,
      if (isStrikethrough) TextDecoration.lineThrough,
    ];
    return TextStyle(
      fontSize: fontSize,
      height: 1.32,
      color: effectiveColor,
      fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
      fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
      decoration: decorations.isEmpty
          ? TextDecoration.none
          : TextDecoration.combine(decorations),
      decorationColor: effectiveColor,
      decorationThickness: 2.2,
      shadows: [
        Shadow(
          color: const Color(0xCC000000).withValues(alpha: 0.8 * alphaFactor),
          blurRadius: 10.0,
          offset: const Offset(0, 2.5),
        ),
      ],
    );
  }

  @override
  bool shouldRepaint(covariant SlideFormattedTextPainter oldDelegate) {
    return oldDelegate.rawText != rawText ||
        oldDelegate.verseNumber != verseNumber ||
        oldDelegate.showChords != showChords ||
        oldDelegate.chordTransposeSemitones != chordTransposeSemitones ||
        oldDelegate.annotations != annotations ||
        oldDelegate.maxFontSize != maxFontSize ||
        oldDelegate.highlightAnimationProgress != highlightAnimationProgress;
  }
}
