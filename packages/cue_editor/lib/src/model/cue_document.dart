import 'package:flutter/foundation.dart';

/// Semantic text emphasis attributes supported by [CueTextSpan].
///
/// Designed to serialize cleanly to portable JSON so non-Flutter renderers
/// (e.g. web overlays, OBS browser sources, native apps) can interpret the
/// exact same document format.
enum CueEmphasis {
  bold,
  italic,
  underline,
  strikethrough,
  markerHighlight,
  textColor,
  spotlightDim,
}

/// Non-destructive character-offset formatting span applied to a [CueBlock].
@immutable
class CueTextSpan {
  const CueTextSpan({
    required this.id,
    required this.start,
    required this.end,
    required this.emphases,
    this.foregroundColorArgb,
    this.highlightColorArgb,
    this.createdAt,
  });

  final String id;
  final int start;
  final int end;
  final Set<CueEmphasis> emphases;
  final int? foregroundColorArgb;
  final int? highlightColorArgb;
  final DateTime? createdAt;

  bool get isValid => start >= 0 && end > start && emphases.isNotEmpty;

  CueTextSpan copyWith({
    String? id,
    int? start,
    int? end,
    Set<CueEmphasis>? emphases,
    int? foregroundColorArgb,
    bool clearForegroundColor = false,
    int? highlightColorArgb,
    bool clearHighlightColor = false,
    DateTime? createdAt,
  }) {
    return CueTextSpan(
      id: id ?? this.id,
      start: start ?? this.start,
      end: end ?? this.end,
      emphases: emphases ?? this.emphases,
      foregroundColorArgb: clearForegroundColor
          ? null
          : (foregroundColorArgb ?? this.foregroundColorArgb),
      highlightColorArgb: clearHighlightColor
          ? null
          : (highlightColorArgb ?? this.highlightColorArgb),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start,
    'end': end,
    'emphases': emphases.map((e) => e.name).toList(),
    if (foregroundColorArgb != null) 'foregroundColorArgb': foregroundColorArgb,
    if (highlightColorArgb != null) 'highlightColorArgb': highlightColorArgb,
    if (createdAt != null) 'createdAt': createdAt!.millisecondsSinceEpoch,
  };

  factory CueTextSpan.fromJson(Map<String, dynamic> json) {
    final rawEmphases = (json['emphases'] as List<dynamic>? ?? const [])
        .map(
          (e) => CueEmphasis.values.firstWhere(
            (v) => v.name == e,
            orElse: () => CueEmphasis.markerHighlight,
          ),
        )
        .toSet();
    final createdAtMs = json['createdAt'] as int?;
    return CueTextSpan(
      id: json['id'] as String? ?? '',
      start: (json['start'] as num?)?.toInt() ?? 0,
      end: (json['end'] as num?)?.toInt() ?? 0,
      emphases: rawEmphases,
      foregroundColorArgb: (json['foregroundColorArgb'] as num?)?.toInt(),
      highlightColorArgb: (json['highlightColorArgb'] as num?)?.toInt(),
      createdAt: createdAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(createdAtMs),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CueTextSpan &&
        other.id == id &&
        other.start == start &&
        other.end == end &&
        setEquals(other.emphases, emphases) &&
        other.foregroundColorArgb == foregroundColorArgb &&
        other.highlightColorArgb == highlightColorArgb;
  }

  @override
  int get hashCode => Object.hash(
    id,
    start,
    end,
    Object.hashAllUnordered(emphases),
    foregroundColorArgb,
    highlightColorArgb,
  );
}

/// An individual cueable text block (e.g. a song stanza or Bible verse).
@immutable
class CueBlock {
  const CueBlock({
    required this.id,
    required this.label,
    required this.text,
    this.spans = const [],
    this.readOnly = false,
    this.metadata = const {},
  });

  final String id;
  final String label;
  final String text;
  final List<CueTextSpan> spans;

  /// When true, text edits are guarded until explicitly unlocked via
  /// `CueEditorController.requestUnlockBlock`, while drag-selection and live
  /// span formatting remain immediately available.
  final bool readOnly;

  /// Arbitrary host metadata (e.g. verse number, chord pills, stanza tag).
  final Map<String, dynamic> metadata;

  CueBlock copyWith({
    String? id,
    String? label,
    String? text,
    List<CueTextSpan>? spans,
    bool? readOnly,
    Map<String, dynamic>? metadata,
  }) {
    return CueBlock(
      id: id ?? this.id,
      label: label ?? this.label,
      text: text ?? this.text,
      spans: spans ?? this.spans,
      readOnly: readOnly ?? this.readOnly,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'text': text,
    'spans': spans.map((s) => s.toJson()).toList(),
    if (readOnly) 'readOnly': true,
    if (metadata.isNotEmpty) 'metadata': metadata,
  };

  factory CueBlock.fromJson(Map<String, dynamic> json) {
    return CueBlock(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      text: json['text'] as String? ?? '',
      spans: (json['spans'] as List<dynamic>? ?? const [])
          .map((s) => CueTextSpan.fromJson(s as Map<String, dynamic>))
          .toList(),
      readOnly: json['readOnly'] as bool? ?? false,
      metadata: json['metadata'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['metadata'] as Map<String, dynamic>)
          : const {},
    );
  }
}

/// Option descriptor for contextual "+ Add" actions in [CueEditorView]
/// (e.g. Song stanzas like Verse/Chorus/Bridge or custom host block types).
@immutable
class CueBlockOption {
  const CueBlockOption({
    required this.id,
    required this.label,
    this.description,
  });

  final String id;
  final String label;
  final String? description;
}

/// Ordered collection of cueable text blocks representing a loaded item.
@immutable
class CueDocument {
  const CueDocument({
    required this.id,
    this.title = '',
    this.blocks = const [],
  });

  final String id;
  final String title;
  final List<CueBlock> blocks;

  CueDocument copyWith({
    String? id,
    String? title,
    List<CueBlock>? blocks,
  }) {
    return CueDocument(
      id: id ?? this.id,
      title: title ?? this.title,
      blocks: blocks ?? this.blocks,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'blocks': blocks.map((b) => b.toJson()).toList(),
  };

  factory CueDocument.fromJson(Map<String, dynamic> json) {
    return CueDocument(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      blocks: (json['blocks'] as List<dynamic>? ?? const [])
          .map((b) => CueBlock.fromJson(b as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// A resolved contiguous slice of block text with merged styling attributes.
@immutable
class ResolvedCueSegment {
  const ResolvedCueSegment({
    required this.start,
    required this.end,
    required this.text,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderlined = false,
    this.isStrikethrough = false,
    this.isHighlighted = false,
    this.isDimmedBySpotlight = false,
    this.foregroundColorArgb,
    this.highlightColorArgb,
  });

  final int start;
  final int end;
  final String text;
  final bool isBold;
  final bool isItalic;
  final bool isUnderlined;
  final bool isStrikethrough;
  final bool isHighlighted;
  final bool isDimmedBySpotlight;
  final int? foregroundColorArgb;
  final int? highlightColorArgb;
}

/// Non-destructively slices [text] into styled [ResolvedCueSegment]s based on
/// overlapping [spans].
List<ResolvedCueSegment> resolveCueTextSegments(
  String text,
  List<CueTextSpan> spans,
) {
  if (text.isEmpty) return const [];
  final valid = spans
      .where((s) => s.isValid && s.start < text.length)
      .toList();
  if (valid.isEmpty) {
    return [ResolvedCueSegment(start: 0, end: text.length, text: text)];
  }

  final hasSpotlight = valid.any(
    (s) => s.emphases.contains(CueEmphasis.spotlightDim),
  );

  final boundaries = <int>{0, text.length};
  for (final span in valid) {
    boundaries.add(span.start.clamp(0, text.length));
    boundaries.add(span.end.clamp(0, text.length));
  }
  final sorted = boundaries.toList()..sort();

  final segments = <ResolvedCueSegment>[];
  for (var i = 0; i < sorted.length - 1; i++) {
    final segStart = sorted[i];
    final segEnd = sorted[i + 1];
    if (segStart >= segEnd) continue;

    var isBold = false;
    var isItalic = false;
    var isUnderlined = false;
    var isStrikethrough = false;
    var isHighlighted = false;
    var inSpotlightFocus = false;
    int? fgArgb;
    int? hlArgb;

    for (final span in valid) {
      if (span.start <= segStart && span.end >= segEnd) {
        if (span.emphases.contains(CueEmphasis.bold)) isBold = true;
        if (span.emphases.contains(CueEmphasis.italic)) isItalic = true;
        if (span.emphases.contains(CueEmphasis.underline)) isUnderlined = true;
        if (span.emphases.contains(CueEmphasis.strikethrough)) {
          isStrikethrough = true;
        }
        if (span.emphases.contains(CueEmphasis.markerHighlight)) {
          isHighlighted = true;
          hlArgb = span.highlightColorArgb ?? hlArgb;
        }
        if (span.emphases.contains(CueEmphasis.textColor) &&
            span.foregroundColorArgb != null) {
          fgArgb = span.foregroundColorArgb;
        }
        if (span.emphases.contains(CueEmphasis.spotlightDim)) {
          inSpotlightFocus = true;
        }
      }
    }

    segments.add(
      ResolvedCueSegment(
        start: segStart,
        end: segEnd,
        text: text.substring(segStart, segEnd),
        isBold: isBold,
        isItalic: isItalic,
        isUnderlined: isUnderlined,
        isStrikethrough: isStrikethrough,
        isHighlighted: isHighlighted,
        isDimmedBySpotlight: hasSpotlight && !inSpotlightFocus,
        foregroundColorArgb: fgArgb,
        highlightColorArgb: hlArgb,
      ),
    );
  }
  return segments;
}

/// Deterministically shifts and adjusts character-offset [spans] when [oldText]
/// is edited into [newText], preserving existing live highlights/styles across
/// insertions, deletions, and replacements.
List<CueTextSpan> shiftSpansForTextEdit({
  required String oldText,
  required String newText,
  required List<CueTextSpan> spans,
}) {
  if (spans.isEmpty || oldText == newText) return List<CueTextSpan>.of(spans);
  if (newText.isEmpty) return const [];

  var prefixLen = 0;
  final minLen = oldText.length < newText.length
      ? oldText.length
      : newText.length;
  while (prefixLen < minLen &&
      oldText.codeUnitAt(prefixLen) == newText.codeUnitAt(prefixLen)) {
    prefixLen++;
  }

  var suffixLen = 0;
  final maxSuffix = minLen - prefixLen;
  while (suffixLen < maxSuffix &&
      oldText.codeUnitAt(oldText.length - 1 - suffixLen) ==
          newText.codeUnitAt(newText.length - 1 - suffixLen)) {
    suffixLen++;
  }

  final editStart = prefixLen;
  final oldEditEnd = oldText.length - suffixLen;
  final newEditEnd = newText.length - suffixLen;
  final delta = newEditEnd - oldEditEnd;

  final updated = <CueTextSpan>[];
  for (final span in spans) {
    if (!span.isValid) continue;
    final s = span.start;
    final e = span.end;

    late final int newStart;
    late final int newEnd;

    if (e <= editStart) {
      // Strictly before edit
      newStart = s;
      newEnd = e;
    } else if (s >= oldEditEnd) {
      // Strictly after edit (also shifts right for pure insertion at s)
      newStart = s + delta;
      newEnd = e + delta;
    } else {
      // Overlaps edited range
      newStart = s < editStart ? s : newEditEnd;
      newEnd = e > oldEditEnd ? e + delta : editStart;
    }

    final clampedStart = newStart.clamp(0, newText.length);
    final clampedEnd = newEnd.clamp(0, newText.length);
    if (clampedEnd > clampedStart) {
      updated.add(span.copyWith(start: clampedStart, end: clampedEnd));
    }
  }
  return updated;
}
