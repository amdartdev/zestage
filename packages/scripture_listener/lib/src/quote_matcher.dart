import 'dart:math';

/// Minimal Bible verse record used by [IndirectQuoteMatcher].
class IndexedBibleVerse {
  final String book;
  final int chapter;
  final int verse;
  final String text;

  const IndexedBibleVerse({
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  String get reference => '$book $chapter:$verse';
}

/// Ranked match returned when spoken text quotes or paraphrases a verse.
class IndirectQuoteMatch {
  final IndexedBibleVerse verse;
  final double confidence;
  final List<String> matchedTerms;

  const IndirectQuoteMatch({
    required this.verse,
    required this.confidence,
    required this.matchedTerms,
  });
}

/// Pure-Dart, zero-dependency lexical + phrase-overlap matcher for indirect
/// Bible quotes and paraphrases (e.g. *"valley of the shadow of death"* ->
/// `Psalms 23:4`, *"substance of things hoped for"* -> `Hebrews 11:1`).
class IndirectQuoteMatcher {
  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'that', 'with', 'this', 'from', 'unto', 'into',
    'shall', 'will', 'have', 'has', 'had', 'were', 'was', 'are', 'but',
    'not', 'you', 'your', 'they', 'them', 'their', 'his', 'her', 'him',
    'she', 'who', 'whom', 'which', 'what', 'when', 'where', 'there',
    'here', 'then', 'than', 'also', 'all', 'our', 'out', 'about', 'just',
    'like', 'says', 'said', 'bible', 'scripture', 'verse', 'chapter',
  };

  final List<_IndexedEntry> _entries = [];
  final Map<String, List<int>> _invertedIndex = {};
  final Map<String, double> _idf = {};

  IndirectQuoteMatcher(Iterable<IndexedBibleVerse> verses) {
    final docFreq = <String, int>{};
    for (final verse in verses) {
      final tokens = _tokenize(verse.text);
      final unique = tokens.toSet();
      final idx = _entries.length;
      _entries.add(_IndexedEntry(
        verse: verse,
        tokens: tokens,
        uniqueTokens: unique,
        bigrams: _bigrams(tokens),
      ));
      for (final token in unique) {
        docFreq[token] = (docFreq[token] ?? 0) + 1;
        (_invertedIndex[token] ??= <int>[]).add(idx);
      }
    }

    final totalDocs = max(1, _entries.length);
    for (final entry in docFreq.entries) {
      _idf[entry.key] = log((totalDocs + 1) / (entry.value + 1)) + 1.0;
    }
  }

  /// Searches the indexed Bible corpus for indirect quotes matching [transcript].
  List<IndirectQuoteMatch> matchTranscript(
    String transcript, {
    int maxResults = 3,
    double minConfidence = 0.42,
    int windowWords = 18,
  }) {
    final allTokens = _tokenize(transcript);
    if (allTokens.length < 3) return const [];

    // Focus on the most recent sliding window of spoken content words.
    final window = allTokens.length > windowWords
        ? allTokens.sublist(allTokens.length - windowWords)
        : allTokens;
    final queryUnique = window.toSet();
    final queryBigrams = _bigrams(window);

    final candidateIds = <int>{};
    for (final token in queryUnique) {
      final postings = _invertedIndex[token];
      if (postings != null) candidateIds.addAll(postings);
    }
    if (candidateIds.isEmpty) return const [];

    final scored = <IndirectQuoteMatch>[];
    for (final id in candidateIds) {
      final entry = _entries[id];
      final matchedTerms = <String>[];
      var matchedIdf = 0.0;
      for (final token in queryUnique) {
        if (entry.uniqueTokens.contains(token)) {
          matchedTerms.add(token);
          matchedIdf += _idf[token] ?? 1.0;
        }
      }
      if (matchedTerms.length < 3) continue;

      var verseTotalIdf = 0.0;
      for (final token in entry.uniqueTokens) {
        verseTotalIdf += _idf[token] ?? 1.0;
      }
      var queryTotalIdf = 0.0;
      for (final token in queryUnique) {
        queryTotalIdf += _idf[token] ?? 1.0;
      }

      // Asymmetric recall/precision blend favoring strong phrase overlap
      final verseCoverage = verseTotalIdf > 0 ? matchedIdf / verseTotalIdf : 0.0;
      final queryCoverage = queryTotalIdf > 0 ? matchedIdf / queryTotalIdf : 0.0;

      var bigramHits = 0;
      for (final bg in queryBigrams) {
        if (entry.bigrams.contains(bg)) bigramHits++;
      }
      final bigramBonus = queryBigrams.isEmpty
          ? 0.0
          : (bigramHits / min(queryBigrams.length, max(1, entry.bigrams.length)))
                .clamp(0.0, 1.0) *
            0.35;

      final score = (0.45 * verseCoverage + 0.40 * queryCoverage + bigramBonus)
          .clamp(0.0, 0.99);
      if (score >= minConfidence) {
        scored.add(IndirectQuoteMatch(
          verse: entry.verse,
          confidence: score,
          matchedTerms: matchedTerms,
        ));
      }
    }

    scored.sort((a, b) => b.confidence.compareTo(a.confidence));
    return scored.take(maxResults).toList();
  }

  static List<String> _tokenize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll("'", ''))
        .where((t) => t.length >= 3 && !_stopWords.contains(t))
        .toList();
  }

  static Set<String> _bigrams(List<String> tokens) {
    final set = <String>{};
    for (var i = 0; i + 1 < tokens.length; i++) {
      set.add('${tokens[i]} ${tokens[i + 1]}');
    }
    return set;
  }
}

class _IndexedEntry {
  final IndexedBibleVerse verse;
  final List<String> tokens;
  final Set<String> uniqueTokens;
  final Set<String> bigrams;

  const _IndexedEntry({
    required this.verse,
    required this.tokens,
    required this.uniqueTokens,
    required this.bigrams,
  });
}
