import 'package:material_ui/material_ui.dart';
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

  VerseAnnotation copyWith({
    String? id,
    int? startOffset,
    int? endOffset,
    Set<EmphasisType>? types,
    int? customTextColorArgb,
    int? customHighlightColorArgb,
    DateTime? createdAt,
  }) {
    return VerseAnnotation(
      id: id ?? this.id,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      types: types ?? this.types,
      customTextColorArgb: customTextColorArgb ?? this.customTextColorArgb,
      customHighlightColorArgb:
          customHighlightColorArgb ?? this.customHighlightColorArgb,
      createdAt: createdAt ?? this.createdAt,
    );
  }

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

/// Threads formatting changes onto an existing list of [VerseAnnotation]s.
/// Supports accumulating, toggling, and overriding emphasis types, custom text color,
/// custom highlight color, or clearing formatting across [startOffset] to [endOffset].
List<VerseAnnotation> threadFormattingOnRange({
  required List<VerseAnnotation> annotations,
  required int startOffset,
  required int endOffset,
  EmphasisType? toggleType,
  Set<EmphasisType>? addTypes,
  Set<EmphasisType>? removeTypes,
  int? setTextColorArgb,
  bool clearTextColor = false,
  int? setHighlightColorArgb,
  bool clearHighlightColor = false,
  bool clearAll = false,
}) {
  if (startOffset >= endOffset) return List.from(annotations);

  // 1. Identify existing annotations overlapping [startOffset, endOffset]
  final overlapping = annotations
      .where((a) =>
          a.isValid && a.startOffset < endOffset && a.endOffset > startOffset)
      .toList();

  final currentTypes = <EmphasisType>{};
  int? currentTextColor;
  int? currentHighlightColor;

  for (final a in overlapping) {
    currentTypes.addAll(a.types);
    if (a.customTextColorArgb != null) {
      currentTextColor = a.customTextColorArgb;
    }
    if (a.customHighlightColorArgb != null) {
      currentHighlightColor = a.customHighlightColorArgb;
    }
  }

  // 2. Determine new styles for [startOffset, endOffset]
  final newTypes = Set<EmphasisType>.from(currentTypes);
  int? newTextColor = currentTextColor;
  int? newHighlightColor = currentHighlightColor;

  if (clearAll) {
    newTypes.clear();
    newTextColor = null;
    newHighlightColor = null;
  } else {
    if (addTypes != null) {
      newTypes.addAll(addTypes);
    }

    if (removeTypes != null) {
      newTypes.removeAll(removeTypes);
    }

    if (toggleType != null) {
      if (newTypes.contains(toggleType)) {
        newTypes.remove(toggleType);
      } else {
        newTypes.add(toggleType);
      }
    }

    if (setTextColorArgb != null) {
      newTextColor = setTextColorArgb;
      newTypes.add(EmphasisType.textColor);
    } else if (clearTextColor) {
      newTextColor = null;
      newTypes.remove(EmphasisType.textColor);
    }

    if (setHighlightColorArgb != null) {
      newHighlightColor = setHighlightColorArgb;
      newTypes.add(EmphasisType.markerHighlight);
    } else if (clearHighlightColor) {
      newHighlightColor = null;
      newTypes.remove(EmphasisType.markerHighlight);
    }
  }

  // 3. Rebuild annotation list
  final result = <VerseAnnotation>[];

  for (final a in annotations) {
    if (a.endOffset <= startOffset || a.startOffset >= endOffset) {
      result.add(a);
    } else {
      if (a.startOffset < startOffset) {
        result.add(a.copyWith(
          id: '${a.id}_pre',
          endOffset: startOffset,
        ));
      }
      if (a.endOffset > endOffset) {
        result.add(a.copyWith(
          id: '${a.id}_post',
          startOffset: endOffset,
        ));
      }
    }
  }

  final hasContentFormatting = newTypes.isNotEmpty ||
      newTextColor != null ||
      newHighlightColor != null;

  if (hasContentFormatting && !clearAll) {
    result.add(VerseAnnotation(
      id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
      startOffset: startOffset,
      endOffset: endOffset,
      types: newTypes,
      customTextColorArgb: newTextColor,
      customHighlightColorArgb: newHighlightColor,
      createdAt: DateTime.now(),
    ));
  }

  result.sort((a, b) => a.startOffset.compareTo(b.startOffset));
  return _mergeAdjacentAnnotations(result);
}

List<VerseAnnotation> _mergeAdjacentAnnotations(List<VerseAnnotation> list) {
  if (list.length <= 1) return list;
  final merged = <VerseAnnotation>[list.first];

  for (var i = 1; i < list.length; i++) {
    final prev = merged.last;
    final curr = list[i];

    final sameTypes = prev.types.length == curr.types.length &&
        prev.types.containsAll(curr.types);
    final sameTextColor = prev.customTextColorArgb == curr.customTextColorArgb;
    final sameHighlightColor =
        prev.customHighlightColorArgb == curr.customHighlightColorArgb;

    if (prev.endOffset == curr.startOffset &&
        sameTypes &&
        sameTextColor &&
        sameHighlightColor) {
      merged[merged.length - 1] = prev.copyWith(endOffset: curr.endOffset);
    } else {
      merged.add(curr);
    }
  }

  return merged;
}

