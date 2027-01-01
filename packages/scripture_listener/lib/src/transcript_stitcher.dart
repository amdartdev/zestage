/// Result of stitching a newly transcribed chunk onto the previous line.
class TranscriptStitchResult {
  /// The merged full line text when [shouldMergeWithPrevious] is `true`,
  /// or the cleaned standalone new line text when `false`.
  final String text;

  /// When `true`, the caller should update the previous incomplete line
  /// in-place with [text] instead of creating a fragmented new line.
  final bool shouldMergeWithPrevious;

  const TranscriptStitchResult({
    required this.text,
    required this.shouldMergeWithPrevious,
  });
}

/// Heals overlap-boundary artifacts and coalesces forced-split chunks into
/// clean, complete sermon sentences.
///
/// Handles:
/// 1. **Exact N-gram seam duplicates** (1..5 words):
///    `"The bible says in John that"` + `"that whosoever believes"`
///    -> `"The bible says in John that whosoever believes"`
/// 2. **Clipped mid-word prefix seams**:
///    `"The bible says in John that who"` + `"whosoever believes"`
///    -> `"The bible says in John that whosoever believes"`
/// 3. **Sentence coalescing**:
///    Merges consecutive chunks in-place when the previous line has not ended
///    with terminal punctuation (`.`, `?`, `!`) and occurred within [mergeGap].
class TranscriptStitcher {
  static final RegExp _terminalPunctuation = RegExp(r'[.?!]["”’\x27)\]]*$');
  static final RegExp _wordCleaner = RegExp(r"[^a-z0-9']");

  /// Stitches [incomingText] against [previousText] (if any).
  static TranscriptStitchResult stitch({
    required String? previousText,
    required String incomingText,
    Duration? elapsedSincePrevious,
    Duration mergeGap = const Duration(seconds: 5),
    int maxMergedWords = 38,
  }) {
    final incoming = incomingText.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (incoming.isEmpty) {
      return const TranscriptStitchResult(
        text: '',
        shouldMergeWithPrevious: false,
      );
    }

    final prev = previousText?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    if (prev.isEmpty) {
      return TranscriptStitchResult(
        text: incoming,
        shouldMergeWithPrevious: false,
      );
    }

    final prevWords = prev.split(' ');
    final nextWords = incoming.split(' ');

    // 1. Check exact N-gram overlap (longest match first, up to 5 words)
    final maxOverlap = [5, prevWords.length, nextWords.length].reduce(
      (a, b) => a < b ? a : b,
    );
    var overlapLen = 0;
    for (var k = maxOverlap; k >= 1; k--) {
      var allMatch = true;
      for (var i = 0; i < k; i++) {
        final a = _normWord(prevWords[prevWords.length - k + i]);
        final b = _normWord(nextWords[i]);
        if (a.isEmpty || a != b) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) {
        overlapLen = k;
        break;
      }
    }

    final prevEndsSentence = _terminalPunctuation.hasMatch(prev);
    final withinTimeGap =
        elapsedSincePrevious == null || elapsedSincePrevious <= mergeGap;

    // 2. If no exact N-gram overlap, check for a clipped mid-word prefix at the
    //    seam (e.g. "...that who" + "whosoever believes" -> "...that whosoever believes")
    var clippedPrefixRepair = false;
    if (overlapLen == 0 && !prevEndsSentence) {
      final lastRaw = prevWords.last;
      final firstRaw = nextWords.first;
      final lastNorm = _normWord(lastRaw);
      final firstNorm = _normWord(firstRaw);
      if (lastNorm.length >= 2 &&
          firstNorm.length > lastNorm.length &&
          firstNorm.startsWith(lastNorm)) {
        clippedPrefixRepair = true;
      }
    }

    // Decide whether to coalesce into the previous line or emit a clean new line
    final canMerge =
        (!prevEndsSentence || clippedPrefixRepair) &&
        withinTimeGap &&
        (prevWords.length + nextWords.length - overlapLen) <= maxMergedWords;

    if (canMerge) {
      if (clippedPrefixRepair) {
        final trimmedPrev = prevWords.sublist(0, prevWords.length - 1);
        final merged = [...trimmedPrev, ...nextWords].join(' ');
        return TranscriptStitchResult(
          text: merged,
          shouldMergeWithPrevious: true,
        );
      }

      final remainder = overlapLen > 0
          ? nextWords.sublist(overlapLen)
          : nextWords;
      if (remainder.isEmpty) {
        // Entire incoming chunk was already captured at the tail of prev
        return TranscriptStitchResult(
          text: prev,
          shouldMergeWithPrevious: true,
        );
      }

      // Strip accidental trailing comma/ellipsis before joining if needed
      final merged = '$prev ${remainder.join(' ')}';
      return TranscriptStitchResult(
        text: merged,
        shouldMergeWithPrevious: true,
      );
    }

    // Starting a new line: still strip duplicated leading overlap words so the
    // new line never begins with a stutter from the previous line's overlap tail.
    if (overlapLen > 0 && overlapLen < nextWords.length) {
      final deduped = nextWords.sublist(overlapLen).join(' ');
      return TranscriptStitchResult(
        text: _capitalizeLeading(deduped),
        shouldMergeWithPrevious: false,
      );
    }
    if (overlapLen == nextWords.length) {
      return const TranscriptStitchResult(
        text: '',
        shouldMergeWithPrevious: false,
      );
    }

    return TranscriptStitchResult(
      text: incoming,
      shouldMergeWithPrevious: false,
    );
  }

  static String _normWord(String raw) =>
      raw.toLowerCase().replaceAll(_wordCleaner, '');

  static String _capitalizeLeading(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}
