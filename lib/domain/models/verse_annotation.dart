import 'package:flutter/material.dart';
import '../../core/theme/studio_theme.dart';

/// Types of live interactive emphasis that an operator can apply to selected
/// words or phrases in a Bible verse or song stanza.
enum EmphasisType {
  /// Draws an animated rounded marker highlighter box behind the selected text.
  markerHighlight,

  /// Overrides the foreground glyph color for the selected text.
  textColor,

  /// Renders the selected text in italics.
  italic,

  /// Renders the selected text in extra-bold weight.
  bold,

  /// Draws an accent underline beneath the selected text.
  underline,

  /// Draws a strikethrough line across the selected text.
  strikethrough,

  /// Pastor Spotlight mode: dims all UNSELECTED words in the verse to ~35%
  /// opacity so the congregation's eyes lock onto the selected phrase.
  spotlightDim,
}

/// Non-destructive character-offset annotation applied to a projected verse.
@immutable
class VerseAnnotation {
  final String id;
  final int startOffset;
  final int endOffset;
  final Set<EmphasisType> types;
  final int? customTextColorArgb;
  final int? customHighlightColorArgb;
  final DateTime createdAt;

  const VerseAnnotation({
    required this.id,
    required this.startOffset,
    required this.endOffset,
    required this.types,
    this.customTextColorArgb,
    this.customHighlightColorArgb,
    required this.createdAt,
  });

  bool get isValid => startOffset >= 0 && endOffset > startOffset;

  Color get effectiveHighlightColor =>
      Color(customHighlightColorArgb ?? StudioColors.highlightGoldArgb);

  Color? get effectiveTextColor =>
      customTextColorArgb != null ? Color(customTextColorArgb!) : null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'startOffset': startOffset,
        'endOffset': endOffset,
        'types': types.map((e) => e.name).toList(),
        if (customTextColorArgb != null)
          'customTextColorArgb': customTextColorArgb,
        if (customHighlightColorArgb != null)
          'customHighlightColorArgb': customHighlightColorArgb,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory VerseAnnotation.fromJson(Map<String, dynamic> json) {
    final rawTypes = (json['types'] as List<dynamic>? ?? const [])
        .map((e) => EmphasisType.values.firstWhere(
              (v) => v.name == e,
              orElse: () => EmphasisType.markerHighlight,
            ))
        .toSet();
    return VerseAnnotation(
      id: json['id'] as String,
      startOffset: json['startOffset'] as int,
      endOffset: json['endOffset'] as int,
      types: rawTypes,
      customTextColorArgb: json['customTextColorArgb'] as int?,
      customHighlightColorArgb: json['customHighlightColorArgb'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as int?) ?? 0,
      ),
    );
  }
}

/// A resolved contiguous slice of text with merged formatting properties.
@immutable
class ResolvedTextSegment {
  final int start;
  final int end;
  final String text;
  final bool isHighlighted;
  final bool isBold;
  final bool isItalic;
  final bool isUnderlined;
  final bool isStrikethrough;
  final bool isDimmedBySpotlight;
  final Color? foregroundColor;
  final Color? highlightColor;

  const ResolvedTextSegment({
    required this.start,
    required this.end,
    required this.text,
    this.isHighlighted = false,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderlined = false,
    this.isStrikethrough = false,
    this.isDimmedBySpotlight = false,
    this.foregroundColor,
    this.highlightColor,
  });
}

/// Non-destructively slices [rawText] into styled [ResolvedTextSegment]s
/// based on active [annotations].
List<ResolvedTextSegment> sliceTextWithAnnotations(
  String rawText,
  List<VerseAnnotation> annotations,
) {
  if (rawText.isEmpty) return const [];
  final valid = annotations
      .where((a) => a.isValid && a.startOffset < rawText.length)
      .toList();
  if (valid.isEmpty) {
    return [
      ResolvedTextSegment(start: 0, end: rawText.length, text: rawText),
    ];
  }

  final hasGlobalSpotlight =
      valid.any((a) => a.types.contains(EmphasisType.spotlightDim));

  final boundaries = <int>{0, rawText.length};
  for (final ann in valid) {
    boundaries.add(ann.startOffset.clamp(0, rawText.length));
    boundaries.add(ann.endOffset.clamp(0, rawText.length));
  }
  final sortedPoints = boundaries.toList()..sort();

  final segments = <ResolvedTextSegment>[];
  for (var i = 0; i < sortedPoints.length - 1; i++) {
    final segStart = sortedPoints[i];
    final segEnd = sortedPoints[i + 1];
    if (segStart >= segEnd) continue;

    final covering = valid.where(
      (a) => a.startOffset <= segStart && a.endOffset >= segEnd,
    );

    if (covering.isEmpty) {
      segments.add(
        ResolvedTextSegment(
          start: segStart,
          end: segEnd,
          text: rawText.substring(segStart, segEnd),
          isDimmedBySpotlight: hasGlobalSpotlight,
        ),
      );
    } else {
      var isHighlighted = false;
      var isBold = false;
      var isItalic = false;
      var isUnderlined = false;
      var isStrikethrough = false;
      Color? fgColor;
      Color? bgColor;

      for (final ann in covering) {
        if (ann.types.contains(EmphasisType.markerHighlight)) {
          isHighlighted = true;
          bgColor = ann.effectiveHighlightColor;
        }
        if (ann.types.contains(EmphasisType.bold)) isBold = true;
        if (ann.types.contains(EmphasisType.italic)) isItalic = true;
        if (ann.types.contains(EmphasisType.underline)) isUnderlined = true;
        if (ann.types.contains(EmphasisType.strikethrough)) isStrikethrough = true;
        if (ann.types.contains(EmphasisType.textColor) &&
            ann.effectiveTextColor != null) {
          fgColor = ann.effectiveTextColor;
        }
      }

      segments.add(
        ResolvedTextSegment(
          start: segStart,
          end: segEnd,
          text: rawText.substring(segStart, segEnd),
          isHighlighted: isHighlighted,
          isBold: isBold,
          isItalic: isItalic,
          isUnderlined: isUnderlined,
          isStrikethrough: isStrikethrough,
          isDimmedBySpotlight: false,
          foregroundColor: fgColor,
          highlightColor: bgColor,
        ),
      );
    }
  }

  return segments;
}
