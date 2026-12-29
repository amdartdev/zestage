import 'quote_matcher.dart';
import 'spoken_reference_parser.dart';

enum ScriptureMatchKind { exactReference, indirectQuote }

class ScriptureSuggestion {
  final ScriptureMatchKind kind;
  final String reference;
  final double confidence;
  final String? previewText;

  const ScriptureSuggestion({
    required this.kind,
    required this.reference,
    required this.confidence,
    this.previewText,
  });

  @override
  String toString() =>
      '${kind.name}: $reference (${(confidence * 100).round()}%)';
}

/// High-level scripture suggestion engine combining exact spoken reference
/// extraction and indirect lexical quote matching over a rolling transcript.
class ScriptureListenerEngine {
  final IndirectQuoteMatcher _quoteMatcher;

  ScriptureListenerEngine(Iterable<IndexedBibleVerse> corpus)
    : _quoteMatcher = IndirectQuoteMatcher(corpus);

  /// Evaluates a transcribed utterance and returns ranked [ScriptureSuggestion]s
  /// (exact spoken references pinned first at 100% confidence, followed by
  /// indirect quote matches).
  List<ScriptureSuggestion> processTranscript(
    String transcript, {
    int maxIndirectMatches = 2,
    double minIndirectConfidence = 0.42,
  }) {
    final suggestions = <ScriptureSuggestion>[];
    final seenRefs = <String>{};

    // 1. Exact spoken references (e.g. "John 3 verse 16", "First Corinthians 13:4-7")
    for (final ref in SpokenReferenceParser.extractReferences(transcript)) {
      if (seenRefs.add(ref.formatted)) {
        suggestions.add(ScriptureSuggestion(
          kind: ScriptureMatchKind.exactReference,
          reference: ref.formatted,
          confidence: 1.0,
        ));
      }
    }

    // 2. Indirect / paraphrased Bible quotes
    final quotes = _quoteMatcher.matchTranscript(
      transcript,
      maxResults: maxIndirectMatches,
      minConfidence: minIndirectConfidence,
    );
    for (final match in quotes) {
      if (seenRefs.add(match.verse.reference)) {
        suggestions.add(ScriptureSuggestion(
          kind: ScriptureMatchKind.indirectQuote,
          reference: match.verse.reference,
          confidence: match.confidence,
          previewText: match.verse.text,
        ));
      }
    }

    return suggestions;
  }
}
