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
///
/// Optimized for full 31,102-verse Bible corpora using inverted-index hit
/// counting and precomputed verse IDF norms (< 2 ms per utterance).
class IndirectQuoteMatcher {
  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'that', 'with', 'this', 'from', 'unto', 'into',
    'shall', 'will', 'have', 'has', 'had', 'were', 'was', 'are', 'but',
    'not', 'you', 'your', 'they', 'them', 'their', 'his', 'her', 'him',
    'she', 'who', 'whom', 'which', 'what', 'when', 'where', 'there',
    'here', 'then', 'than', 'also', 'all', 'our', 'out', 'about', 'just',
    'like', 'says', 'said', 'bible', 'scripture', 'verse', 'chapter',
    'because', 'would', 'should', 'could', 'being', 'been', 'does', 'did',
    'upon', 'over', 'under', 'through', 'even', 'only', 'very', 'more',
    'now', 'come', 'came', 'went', 'going', 'know', 'want', 'make', 'made',
    'let', 'may', 'can', 'one', 'two', 'three', 'today', 'right',
  };

  static const Map<String, String> _archaicToModern = {
    'whosoever': 'whoever',
    'whatsoever': 'whatever',
    'wherefore': 'therefore',
    'hath': 'has',
    'doth': 'does',
    'didst': 'did',
    'shalt': 'shall',
    'wilt': 'will',
    'art': 'are',
    'wast': 'was',
    'wert': 'were',
    'saith': 'says',
    'sayeth': 'says',
    'spake': 'spoke',
    'thou': 'you',
    'thee': 'you',
    'thy': 'your',
    'thine': 'your',
    'ye': 'you',
    'unto': 'to',
    'yea': 'yes',
    'nay': 'no',
    'behold': 'look',
    'brethren': 'brothers',
    'believeth': 'believe',
    'loveth': 'love',
    'walketh': 'walk',
    'worketh': 'work',
    'heareth': 'hear',
    'speaketh': 'speak',
    'giveth': 'give',
    'liveth': 'live',
    'maketh': 'make',
    'leadeth': 'lead',
    'restoreth': 'restore',
    'preparest': 'prepare',
    'anointest': 'anoint',
    'runneth': 'run',
    'feareth': 'fear',
    'trusteth': 'trust',
    'delighteth': 'delight',
    'abideth': 'abide',
    'seeketh': 'seek',
    'findeth': 'find',
    'asketh': 'ask',
    'knocketh': 'knock',
  };

  static final RegExp _bracketGlossRegex = RegExp(r'\[[^\]]*\]');
  static final RegExp _nonWordRegex = RegExp(r"[^a-z0-9'\s]");
  static final RegExp _whitespaceRegex = RegExp(r'\s+');

  final List<_IndexedEntry> _entries = [];
  final Map<String, List<int>> _invertedIndex = {};
  final Map<String, double> _idf = {};

  int get verseCount => _entries.length;

  IndirectQuoteMatcher(Iterable<IndexedBibleVerse> verses) {
    final docFreq = <String, int>{};
    final rawEntries = <_RawEntry>[];

    for (final verse in verses) {
      // Strip optional Amplified Bible bracket glosses for cleaner lexical matching
      final indexableText = verse.text.contains('[')
          ? verse.text.replaceAll(_bracketGlossRegex, ' ')
          : verse.text;
      final tokens = _tokenize(indexableText);
      final unique = tokens.toSet();
      final idx = rawEntries.length;
      rawEntries.add(_RawEntry(
        verse: verse,
        uniqueTokens: unique,
        bigrams: _bigrams(tokens),
      ));
      for (final token in unique) {
        docFreq[token] = (docFreq[token] ?? 0) + 1;
        (_invertedIndex[token] ??= <int>[]).add(idx);
      }
    }

    final totalDocs = max(1, rawEntries.length);
    for (final entry in docFreq.entries) {
      _idf[entry.key] = log((totalDocs + 1) / (entry.value + 1)) + 1.0;
    }

    for (final raw in rawEntries) {
      var totalIdf = 0.0;
      for (final token in raw.uniqueTokens) {
        totalIdf += _idf[token] ?? 1.0;
      }
      _entries.add(_IndexedEntry(
        verse: raw.verse,
        uniqueTokens: raw.uniqueTokens,
        bigrams: raw.bigrams,
        totalIdf: totalIdf,
      ));
    }
  }

  /// Searches the indexed Bible corpus for indirect quotes matching [transcript].
  List<IndirectQuoteMatch> matchTranscript(
    String transcript, {
    int maxResults = 3,
    double minConfidence = 0.45,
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

    // Count overlapping tokens per candidate verse via inverted index so we
    // only score verses that share >= 3 distinct content words.
    final hitCounts = <int, int>{};
    for (final token in queryUnique) {
      final postings = _invertedIndex[token];
      if (postings == null) continue;
      for (var i = 0; i < postings.length; i++) {
        final id = postings[i];
        hitCounts[id] = (hitCounts[id] ?? 0) + 1;
      }
    }
    if (hitCounts.isEmpty) return const [];

    var queryTotalIdf = 0.0;
    for (final token in queryUnique) {
      queryTotalIdf += _idf[token] ?? 1.0;
    }

    final scored = <IndirectQuoteMatch>[];
    for (final hit in hitCounts.entries) {
      if (hit.value < 3) continue;
      final entry = _entries[hit.key];

      var bigramHits = 0;
      for (final bg in queryBigrams) {
        if (entry.bigrams.contains(bg)) bigramHits++;
      }

      // On full 31,102-verse corpora, require either >= 4 overlapping content
      // words or >= 3 content words with at least one exact phrase bigram to
      // suppress accidental matches on ordinary sermon speech.
      if (hit.value < 4 && bigramHits == 0) continue;

      final matchedTerms = <String>[];
      var matchedIdf = 0.0;
      for (final token in queryUnique) {
        if (entry.uniqueTokens.contains(token)) {
          matchedTerms.add(token);
          matchedIdf += _idf[token] ?? 1.0;
        }
      }

      final verseCoverage =
          entry.totalIdf > 0 ? matchedIdf / entry.totalIdf : 0.0;
      final queryCoverage =
          queryTotalIdf > 0 ? matchedIdf / queryTotalIdf : 0.0;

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
    final normalized = text
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', ' ')
        .replaceAll('”', ' ')
        .replaceAll(_nonWordRegex, ' ');

    final out = <String>[];
    for (final raw in normalized.split(_whitespaceRegex)) {
      if (raw.isEmpty) continue;
      var token = raw.replaceAll("'", '');
      token = _archaicToModern[token] ?? token;
      // Strip archaic -eth suffix on longer verbs (e.g. "abideth" -> "abide")
      if (token.length >= 6 && token.endsWith('eth')) {
        token = token.substring(0, token.length - 3);
      }
      if (token.length < 3 || _stopWords.contains(token)) continue;
      out.add(token);
    }
    return out;
  }

  static Set<String> _bigrams(List<String> tokens) {
    final set = <String>{};
    for (var i = 0; i + 1 < tokens.length; i++) {
      set.add('${tokens[i]} ${tokens[i + 1]}');
    }
    return set;
  }
}

class _RawEntry {
  final IndexedBibleVerse verse;
  final Set<String> uniqueTokens;
  final Set<String> bigrams;

  const _RawEntry({
    required this.verse,
    required this.uniqueTokens,
    required this.bigrams,
  });
}

class _IndexedEntry {
  final IndexedBibleVerse verse;
  final Set<String> uniqueTokens;
  final Set<String> bigrams;
  final double totalIdf;

  const _IndexedEntry({
    required this.verse,
    required this.uniqueTokens,
    required this.bigrams,
    required this.totalIdf,
  });
}
