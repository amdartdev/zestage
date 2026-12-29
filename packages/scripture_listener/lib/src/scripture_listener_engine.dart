import 'quote_matcher.dart';
import 'spoken_reference_parser.dart';

enum ScriptureMatchKind { exactReference, indirectQuote }

/// Confidence tier matching operator UI presentation:
/// - [confident]: `>= 0.50` (ready for 1-click Preview / Go Live)
/// - [maybe]: `0.40 .. 0.50` (secondary suggestion for operator review)
enum ScriptureConfidenceBand { confident, maybe }

class ScriptureSuggestion {
  final ScriptureMatchKind kind;
  final String reference;
  final double confidence;
  final ScriptureConfidenceBand band;
  final String? previewText;

  const ScriptureSuggestion({
    required this.kind,
    required this.reference,
    required this.confidence,
    required this.band,
    this.previewText,
  });

  @override
  String toString() =>
      '${kind.name}[${band.name}]: $reference (${(confidence * 100).round()}%)';
}

/// High-level scripture suggestion engine combining exact spoken reference
/// extraction and indirect lexical quote matching over a rolling transcript.
class ScriptureListenerEngine {
  static const double defaultMaybeThreshold = 0.50;
  static const double defaultConfidentThreshold = 0.58;
  static const Duration defaultDedupWindow = Duration(milliseconds: 1200);

  final IndirectQuoteMatcher _quoteMatcher;
  final Map<String, String> _verseTextLookup = {};
  final Duration dedupWindow;

  /// Tail of the previous utterance kept so references split across a brief
  /// preacher pause (e.g. "Turn to Isaiah..." -> "...chapter 40 verse 31")
  /// still resolve cleanly.
  String _previousUtteranceTail = '';
  Set<String> _previousEmittedRefs = const {};
  final Map<String, DateTime> _recentEmissions = {};

  ScriptureListenerEngine(
    Iterable<IndexedBibleVerse> corpus, {
    this.dedupWindow = defaultDedupWindow,
  }) : _quoteMatcher = IndirectQuoteMatcher(corpus) {
    for (final v in corpus) {
      _verseTextLookup[_lookupKey(v.book, v.chapter, v.verse)] = v.text;
    }
  }

  int get indexedVerseCount => _quoteMatcher.verseCount;

  /// Clears rolling cross-utterance context and deduplication history.
  void resetContext() {
    _previousUtteranceTail = '';
    _previousEmittedRefs = const {};
    _recentEmissions.clear();
  }

  /// Evaluates a transcribed utterance and returns ranked [ScriptureSuggestion]s
  /// (exact spoken references pinned first at 100% confidence, followed by
  /// indirect quote matches classified into `confident` >= 0.50 vs `maybe` 0.40..0.50).
  List<ScriptureSuggestion> processTranscript(
    String transcript, {
    int maxIndirectMatches = 2,
    double minIndirectConfidence = defaultMaybeThreshold,
    double confidentThreshold = defaultConfidentThreshold,
    DateTime? now,
  }) {
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) return const [];

    final timestamp = now ?? DateTime.now();
    final suggestions = <ScriptureSuggestion>[];
    final seenRefs = <String>{};

    bool isWithinDedupWindow(String reference) {
      final last = _recentEmissions[reference];
      if (last == null) return false;
      return timestamp.difference(last) < dedupWindow;
    }

    // 1. Exact spoken references in the current utterance
    final currentExact = SpokenReferenceParser.extractReferences(trimmed);
    for (final ref in currentExact) {
      if (isWithinDedupWindow(ref.formatted)) continue;
      if (seenRefs.add(ref.formatted)) {
        _recentEmissions[ref.formatted] = timestamp;
        suggestions.add(ScriptureSuggestion(
          kind: ScriptureMatchKind.exactReference,
          reference: ref.formatted,
          confidence: 1.0,
          band: ScriptureConfidenceBand.confident,
          previewText: _lookupVersePreview(ref),
        ));
      }
    }

    // 1b. Cross-utterance boundary check (catches "Book of Isaiah..." + "...chapter 40 verse 31")
    if (_previousUtteranceTail.isNotEmpty) {
      final stitched = '$_previousUtteranceTail $trimmed';
      for (final ref in SpokenReferenceParser.extractReferences(stitched)) {
        if (_previousEmittedRefs.contains(ref.formatted)) continue;
        if (isWithinDedupWindow(ref.formatted)) continue;
        if (seenRefs.add(ref.formatted)) {
          _recentEmissions[ref.formatted] = timestamp;
          suggestions.add(ScriptureSuggestion(
            kind: ScriptureMatchKind.exactReference,
            reference: ref.formatted,
            confidence: 1.0,
            band: ScriptureConfidenceBand.confident,
            previewText: _lookupVersePreview(ref),
          ));
        }
      }
    }

    // 2. Indirect / paraphrased Bible quotes
    final quoteInput = _previousUtteranceTail.isEmpty
        ? trimmed
        : '$_previousUtteranceTail $trimmed';
    final quotes = _quoteMatcher.matchTranscript(
      quoteInput,
      maxResults: maxIndirectMatches,
      minConfidence: minIndirectConfidence,
    );
    for (final match in quotes) {
      if (_previousEmittedRefs.contains(match.verse.reference)) continue;
      if (isWithinDedupWindow(match.verse.reference)) continue;
      if (seenRefs.add(match.verse.reference)) {
        _recentEmissions[match.verse.reference] = timestamp;
        suggestions.add(ScriptureSuggestion(
          kind: ScriptureMatchKind.indirectQuote,
          reference: match.verse.reference,
          confidence: match.confidence,
          band: match.confidence >= confidentThreshold
              ? ScriptureConfidenceBand.confident
              : ScriptureConfidenceBand.maybe,
          previewText: match.verse.text,
        ));
      }
    }

    // Update rolling tail (last ~12 words) for next utterance
    final words = trimmed.split(RegExp(r'\s+'));
    _previousUtteranceTail = words.length > 12
        ? words.sublist(words.length - 12).join(' ')
        : trimmed;
    _previousEmittedRefs = seenRefs;

    return suggestions;
  }

  String? _lookupVersePreview(SpokenScriptureReference ref) {
    final start = ref.startVerse;
    final end = ref.endVerse;
    if (end == null || end <= start) {
      return _verseTextLookup[_lookupKey(ref.book, ref.chapter, start)];
    }
    final parts = <String>[];
    final cappedEnd = (end - start > 3) ? start + 3 : end;
    for (var v = start; v <= cappedEnd; v++) {
      final text = _verseTextLookup[_lookupKey(ref.book, ref.chapter, v)];
      if (text != null) {
        parts.add('[$v] $text');
      }
    }
    return parts.isEmpty ? null : parts.join(' ');
  }

  static String _lookupKey(String book, int chapter, int verse) =>
      '${book.toLowerCase()}|$chapter|$verse';
}
