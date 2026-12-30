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

class _PendingChapterContext {
  final String book;
  final int chapter;
  final DateTime armedAt;
  int nonVerseUtterancesRemaining = 2;

  _PendingChapterContext({
    required this.book,
    required this.chapter,
    required this.armedAt,
  });
}

class _ConfirmedPassageContext {
  final String book;
  final int chapter;
  final int currentVerse;
  final DateTime updatedAt;

  const _ConfirmedPassageContext({
    required this.book,
    required this.chapter,
    required this.currentVerse,
    required this.updatedAt,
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

  _PendingChapterContext? _pendingChapterContext;
  _ConfirmedPassageContext? _confirmedPassageContext;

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
    _pendingChapterContext = null;
    _confirmedPassageContext = null;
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

    // Expire stale discourse contexts before evaluating the utterance.
    final pendingBefore = _pendingChapterContext;
    if (pendingBefore != null &&
        timestamp.difference(pendingBefore.armedAt) > pendingChapterTtl) {
      _pendingChapterContext = null;
    }
    final confirmedBefore = _confirmedPassageContext;
    if (confirmedBefore != null &&
        timestamp.difference(confirmedBefore.updatedAt) > confirmedPassageTtl) {
      _confirmedPassageContext = null;
    }

    // Disarm pending chapter context immediately if another book is mentioned.
    final mentionedBooks = SpokenReferenceParser.extractBookMentions(trimmed);
    if (_pendingChapterContext != null &&
        mentionedBooks.any((b) => b != _pendingChapterContext!.book)) {
      _pendingChapterContext = null;
    }

    bool isWithinDedupWindow(String reference) {
      final last = _recentEmissions[reference];
      if (last == null) return false;
      return timestamp.difference(last) < dedupWindow;
    }

    var emittedChapterOnlyThisTurn = false;
    var resolvedVerseThisTurn = false;

    void handleExtractedRef(SpokenScriptureReference ref) {
      if (ref.isChapterOnly) {
        // Arm short-lived pending chapter context and clear stale passage
        // context from a different book.
        if (_confirmedPassageContext != null &&
            _confirmedPassageContext!.book != ref.book) {
          _confirmedPassageContext = null;
        }
        _pendingChapterContext = _PendingChapterContext(
          book: ref.book,
          chapter: ref.chapter,
          armedAt: timestamp,
        );
        emittedChapterOnlyThisTurn = true;
        if (isWithinDedupWindow(ref.formatted)) return;
        if (seenRefs.add(ref.formatted)) {
          _recentEmissions[ref.formatted] = timestamp;
          suggestions.add(ScriptureSuggestion(
            kind: ScriptureMatchKind.chapterReference,
            reference: ref.formatted,
            confidence: 0.85,
            band: ScriptureConfidenceBand.confident,
            previewText: _lookupVersePreview(ref),
          ));
        }
      } else {
        resolvedVerseThisTurn = true;
        _pendingChapterContext = null;
        _confirmedPassageContext = _ConfirmedPassageContext(
          book: ref.book,
          chapter: ref.chapter,
          currentVerse: ref.endVerse ?? ref.startVerse!,
          updatedAt: timestamp,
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
        if (_previousEmittedRefs.contains(ref.formatted)) continue;
        if (seenRefs.contains(ref.formatted)) continue;
        handleExtractedRef(ref);
      }
    }

    // 1c. Promote armed pending chapter context if a verse immediately follows
    if (!resolvedVerseThisTurn &&
        !emittedChapterOnlyThisTurn &&
        _pendingChapterContext != null) {
      final pending = _pendingChapterContext!;
      final followUp = SpokenReferenceParser.extractContextualFollowUp(
        trimmed,
        activeBook: pending.book,
        activeChapter: pending.chapter,
      );
      if (followUp != null && !followUp.isChapterOnly) {
        resolvedVerseThisTurn = true;
        _pendingChapterContext = null;
        _confirmedPassageContext = _ConfirmedPassageContext(
          book: followUp.book,
          chapter: followUp.chapter,
          currentVerse: followUp.endVerse ?? followUp.startVerse!,
          updatedAt: timestamp,
        );
        if (!isWithinDedupWindow(followUp.formatted) &&
            seenRefs.add(followUp.formatted)) {
          _recentEmissions[followUp.formatted] = timestamp;
          suggestions.add(ScriptureSuggestion(
            kind: ScriptureMatchKind.exactReference,
            reference: followUp.formatted,
            confidence: 0.95,
            band: ScriptureConfidenceBand.confident,
            previewText: _lookupVersePreview(followUp),
          ));
        }
      } else {
        pending.nonVerseUtterancesRemaining--;
        if (pending.nonVerseUtterancesRemaining <= 0) {
          _pendingChapterContext = null;
        }
      }
    }

    // 1d. Contextual follow-ups against confirmed passage context (3-min TTL)
    if (!resolvedVerseThisTurn &&
        !emittedChapterOnlyThisTurn &&
        _pendingChapterContext == null &&
        _confirmedPassageContext != null &&
        !mentionedBooks.any((b) => b != _confirmedPassageContext!.book)) {
      final confirmed = _confirmedPassageContext!;
      final followUp = SpokenReferenceParser.extractContextualFollowUp(
        trimmed,
        activeBook: confirmed.book,
        activeChapter: confirmed.chapter,
        activeVerse: confirmed.currentVerse,
      );
      if (followUp != null && !followUp.isChapterOnly) {
        _confirmedPassageContext = _ConfirmedPassageContext(
          book: followUp.book,
          chapter: followUp.chapter,
          currentVerse: followUp.endVerse ?? followUp.startVerse!,
          updatedAt: timestamp,
        );
        if (!isWithinDedupWindow(followUp.formatted) &&
            seenRefs.add(followUp.formatted)) {
          _recentEmissions[followUp.formatted] = timestamp;
          suggestions.add(ScriptureSuggestion(
            kind: ScriptureMatchKind.contextualFollowUp,
            reference: followUp.formatted,
            confidence: 0.85,
            band: ScriptureConfidenceBand.confident,
            previewText: _lookupVersePreview(followUp),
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
