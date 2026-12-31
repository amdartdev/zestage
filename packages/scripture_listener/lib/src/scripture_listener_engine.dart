import 'quote_matcher.dart';
import 'spoken_reference_parser.dart';

enum ScriptureMatchKind {
  exactReference,
  contextualFollowUp,
  chapterReference,
  indirectQuote,
}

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

/// Single active `(book, chapter)` context window.
///
/// Only one `(book, chapter)` pairing is held at a time; recognizing a new
/// pairing immediately overrides the previous one.
class _ActiveChapterContext {
  final String book;
  final int chapter;
  final int? currentVerse;
  final DateTime armedAt;
  final DateTime updatedAt;
  bool awaitingFirstVerse;
  int nonVerseUtterancesRemaining = 2;

  _ActiveChapterContext({
    required this.book,
    required this.chapter,
    required this.armedAt,
    required this.updatedAt,
    this.currentVerse,
    this.awaitingFirstVerse = false,
  });
}

/// High-level scripture suggestion engine combining exact spoken reference
/// extraction, auto-disarming chapter context, contextual follow-ups, and
/// indirect lexical quote matching over a rolling transcript.
class ScriptureListenerEngine {
  static const double defaultMaybeThreshold = 0.50;
  static const double defaultConfidentThreshold = 0.58;
  static const Duration defaultDedupWindow = Duration(milliseconds: 1200);
  static const Duration pendingChapterTtl = Duration(seconds: 15);
  static const Duration confirmedPassageTtl = Duration(minutes: 3);

  final IndirectQuoteMatcher _quoteMatcher;
  final Map<String, String> _verseTextLookup = {};
  final Duration dedupWindow;

  /// Tail of the previous utterance kept so references split across a brief
  /// preacher pause (e.g. "Turn to Isaiah..." -> "...chapter 40 verse 31")
  /// still resolve cleanly.
  String _previousUtteranceTail = '';
  Set<String> _previousEmittedRefs = const {};
  final Map<String, DateTime> _recentEmissions = {};

  _ActiveChapterContext? _activeChapterContext;

  ScriptureListenerEngine(
    Iterable<IndexedBibleVerse> corpus, {
    this.dedupWindow = defaultDedupWindow,
  }) : _quoteMatcher = IndirectQuoteMatcher(corpus) {
    for (final v in corpus) {
      _verseTextLookup[_lookupKey(v.book, v.chapter, v.verse)] = v.text;
    }
  }

  int get indexedVerseCount => _quoteMatcher.verseCount;

  /// Clears rolling cross-utterance context, discourse memory, and
  /// deduplication history.
  void resetContext() {
    _previousUtteranceTail = '';
    _previousEmittedRefs = const {};
    _recentEmissions.clear();
    _activeChapterContext = null;
  }

  /// Evaluates a transcribed utterance and returns ranked [ScriptureSuggestion]s:
  /// exact spoken references pinned first (100%, or 95% when promoted from a
  /// pending chapter context), chapter announcements and contextual follow-ups
  /// at 85%, followed by indirect quote matches classified into `confident` vs
  /// `maybe`.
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

    // Expire stale single-slot chapter context before evaluating the utterance.
    final activeBefore = _activeChapterContext;
    if (activeBefore != null) {
      if (timestamp.difference(activeBefore.updatedAt) > confirmedPassageTtl) {
        _activeChapterContext = null;
      } else if (activeBefore.awaitingFirstVerse &&
          timestamp.difference(activeBefore.armedAt) > pendingChapterTtl) {
        activeBefore.awaitingFirstVerse = false;
      }
    }

    final mentionedBooks = SpokenReferenceParser.extractBookMentions(trimmed);

    bool isWithinDedupWindow(String reference) {
      final last = _recentEmissions[reference];
      if (last == null) return false;
      return timestamp.difference(last) < dedupWindow;
    }

    var emittedChapterOnlyThisTurn = false;
    var resolvedVerseThisTurn = false;

    void handleExtractedRef(SpokenScriptureReference ref) {
      if (ref.isChapterOnly) {
        // Override the single active (book, chapter) context window and
        // suggest an 85% match of verse 1 of that chapter.
        _activeChapterContext = _ActiveChapterContext(
          book: ref.book,
          chapter: ref.chapter,
          currentVerse: 1,
          armedAt: timestamp,
          updatedAt: timestamp,
          awaitingFirstVerse: true,
        );
        emittedChapterOnlyThisTurn = true;
        final verseOneRef = '${ref.book} ${ref.chapter}:1';
        if (isWithinDedupWindow(verseOneRef)) return;
        if (seenRefs.add(verseOneRef)) {
          _recentEmissions[verseOneRef] = timestamp;
          suggestions.add(ScriptureSuggestion(
            kind: ScriptureMatchKind.chapterReference,
            reference: verseOneRef,
            confidence: 0.85,
            band: ScriptureConfidenceBand.confident,
            previewText: _lookupVersePreview(ref),
          ));
        }
      } else {
        resolvedVerseThisTurn = true;
        _activeChapterContext = _ActiveChapterContext(
          book: ref.book,
          chapter: ref.chapter,
          currentVerse: ref.endVerse ?? ref.startVerse!,
          armedAt: timestamp,
          updatedAt: timestamp,
          awaitingFirstVerse: false,
        );
        if (isWithinDedupWindow(ref.formatted)) return;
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

    // 1. Exact & chapter-only spoken references in the current utterance
    final currentExtracted = SpokenReferenceParser.extractReferences(trimmed);
    for (final ref in currentExtracted) {
      handleExtractedRef(ref);
    }

    // 1b. Cross-utterance boundary check (catches "Book of Isaiah..." + "...chapter 40 verse 31")
    if (_previousUtteranceTail.isNotEmpty) {
      final stitched = '$_previousUtteranceTail $trimmed';
      for (final ref in SpokenReferenceParser.extractReferences(stitched)) {
        final dedupKey =
            ref.isChapterOnly ? '${ref.book} ${ref.chapter}:1' : ref.formatted;
        if (_previousEmittedRefs.contains(dedupKey)) continue;
        if (seenRefs.contains(dedupKey)) continue;
        handleExtractedRef(ref);
      }
    }

    // 1c. Pair verse cue with the single active (book, chapter) context window
    if (!resolvedVerseThisTurn &&
        !emittedChapterOnlyThisTurn &&
        _activeChapterContext != null) {
      final active = _activeChapterContext!;
      final mentionsOtherBook =
          mentionedBooks.any((b) => b != active.book);
      if (mentionsOtherBook) {
        // Do not falsely attach a verse cue to the previous book when another
        // book is explicitly named in this utterance.
        active.awaitingFirstVerse = false;
      } else {
        final followUp = SpokenReferenceParser.extractContextualFollowUp(
          trimmed,
          activeBook: active.book,
          activeChapter: active.chapter,
          activeVerse: active.awaitingFirstVerse ? null : active.currentVerse,
        );
        if (followUp != null && !followUp.isChapterOnly) {
          final isPromotion = active.awaitingFirstVerse;
          resolvedVerseThisTurn = true;
          _activeChapterContext = _ActiveChapterContext(
            book: followUp.book,
            chapter: followUp.chapter,
            currentVerse: followUp.endVerse ?? followUp.startVerse!,
            armedAt: active.armedAt,
            updatedAt: timestamp,
            awaitingFirstVerse: false,
          );
          if (!isWithinDedupWindow(followUp.formatted) &&
              seenRefs.add(followUp.formatted)) {
            _recentEmissions[followUp.formatted] = timestamp;
            suggestions.add(ScriptureSuggestion(
              kind: isPromotion
                  ? ScriptureMatchKind.exactReference
                  : ScriptureMatchKind.contextualFollowUp,
              reference: followUp.formatted,
              confidence: isPromotion ? 0.95 : 0.85,
              band: ScriptureConfidenceBand.confident,
              previewText: _lookupVersePreview(followUp),
            ));
          }
        } else if (active.awaitingFirstVerse) {
          active.nonVerseUtterancesRemaining--;
          if (active.nonVerseUtterancesRemaining <= 0) {
            active.awaitingFirstVerse = false;
          }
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

    // Update rolling tail (last ~12 words) for next utterance.
    // Clear tail after a chapter-only announcement so the auto-disarming
    // pending chapter context (not raw text stitching) governs follow-up verses.
    if (emittedChapterOnlyThisTurn) {
      _previousUtteranceTail = '';
    } else {
      final words = trimmed.split(RegExp(r'\s+'));
      _previousUtteranceTail = words.length > 12
          ? words.sublist(words.length - 12).join(' ')
          : trimmed;
    }
    _previousEmittedRefs = seenRefs;

    return suggestions;
  }

  String? _lookupVersePreview(SpokenScriptureReference ref) {
    final start = ref.startVerse;
    if (start == null) {
      return _verseTextLookup[_lookupKey(ref.book, ref.chapter, 1)];
    }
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
