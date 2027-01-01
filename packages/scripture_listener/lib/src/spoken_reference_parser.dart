/// Exact or chapter-only Bible passage reference extracted from spoken or
/// written text.
class SpokenScriptureReference {
  final String book;
  final int chapter;
  final int? startVerse;
  final int? endVerse;
  final String matchedText;

  const SpokenScriptureReference({
    required this.book,
    required this.chapter,
    this.startVerse,
    this.endVerse,
    required this.matchedText,
  });

  bool get isChapterOnly => startVerse == null;

  String get formatted {
    final start = startVerse;
    if (start == null) return '$book $chapter';
    return endVerse != null && endVerse != start
        ? '$book $chapter:$start-$endVerse'
        : '$book $chapter:$start';
  }

  @override
  bool operator ==(Object other) =>
      other is SpokenScriptureReference &&
      book == other.book &&
      chapter == other.chapter &&
      startVerse == other.startVerse &&
      endVerse == other.endVerse;

  @override
  int get hashCode => Object.hash(book, chapter, startVerse, endVerse);

  @override
  String toString() => formatted;
}

/// Normalizes spoken speech-to-text transcripts (e.g. `"the book of John
/// chapter 3 from verse 12"`, `"first corinthians chapter thirteen verses four
/// to seven"`, `"songs twenty three verse one"`) and extracts Bible references.
class SpokenReferenceParser {
  /// Maximum canonical verse number in any Bible chapter (Psalm 119:176).
  static const int maxCanonicalVerse = 176;

  /// Canonical chapter counts for all 66 Bible books.
  static const Map<String, int> canonicalChapterCounts = {
    'Genesis': 50,
    'Exodus': 40,
    'Leviticus': 27,
    'Numbers': 36,
    'Deuteronomy': 34,
    'Joshua': 24,
    'Judges': 21,
    'Ruth': 4,
    '1 Samuel': 31,
    '2 Samuel': 24,
    '1 Kings': 22,
    '2 Kings': 25,
    '1 Chronicles': 29,
    '2 Chronicles': 36,
    'Ezra': 10,
    'Nehemiah': 13,
    'Esther': 10,
    'Job': 42,
    'Psalms': 150,
    'Proverbs': 31,
    'Ecclesiastes': 12,
    'Song of Solomon': 8,
    'Isaiah': 66,
    'Jeremiah': 52,
    'Lamentations': 5,
    'Ezekiel': 48,
    'Daniel': 12,
    'Hosea': 14,
    'Joel': 3,
    'Amos': 9,
    'Obadiah': 1,
    'Jonah': 4,
    'Micah': 7,
    'Nahum': 3,
    'Habakkuk': 3,
    'Zephaniah': 3,
    'Haggai': 2,
    'Zechariah': 14,
    'Malachi': 4,
    'Matthew': 28,
    'Mark': 16,
    'Luke': 24,
    'John': 21,
    'Acts': 28,
    'Romans': 16,
    '1 Corinthians': 16,
    '2 Corinthians': 13,
    'Galatians': 6,
    'Ephesians': 6,
    'Philippians': 4,
    'Colossians': 4,
    '1 Thessalonians': 5,
    '2 Thessalonians': 3,
    '1 Timothy': 6,
    '2 Timothy': 4,
    'Titus': 3,
    'Philemon': 1,
    'Hebrews': 13,
    'James': 5,
    '1 Peter': 5,
    '2 Peter': 3,
    '1 John': 5,
    '2 John': 1,
    '3 John': 1,
    'Jude': 1,
    'Revelation': 22,
  };

  /// Single-chapter Bible books where speakers commonly omit `"chapter 1"`
  /// (e.g. `"Jude verse 24"`, `"Philemon verse 6"`).
  static const Set<String> singleChapterBooks = {
    'Obadiah',
    'Philemon',
    '2 John',
    '3 John',
    'Jude',
  };

  static const Map<String, String> _bookAliases = {
    'genesis': 'Genesis', 'gen': 'Genesis',
    'exodus': 'Exodus', 'ex': 'Exodus', 'exod': 'Exodus',
    'leviticus': 'Leviticus', 'lev': 'Leviticus',
    'numbers': 'Numbers', 'num': 'Numbers',
    'deuteronomy': 'Deuteronomy', 'deut': 'Deuteronomy',
    'joshua': 'Joshua', 'josh': 'Joshua',
    'judges': 'Judges', 'judg': 'Judges',
    'ruth': 'Ruth',
    '1 samuel': '1 Samuel', '1 sam': '1 Samuel',
    '2 samuel': '2 Samuel', '2 sam': '2 Samuel',
    '1 kings': '1 Kings', '2 kings': '2 Kings',
    '1 chronicles': '1 Chronicles', '2 chronicles': '2 Chronicles',
    'ezra': 'Ezra',
    'nehemiah': 'Nehemiah', 'neh': 'Nehemiah',
    'esther': 'Esther',
    'job': 'Job',
    'psalm': 'Psalms', 'psalms': 'Psalms', 'ps': 'Psalms', 'songs': 'Psalms',
    'proverbs': 'Proverbs', 'proverb': 'Proverbs', 'prov': 'Proverbs',
    'ecclesiastes': 'Ecclesiastes', 'eccl': 'Ecclesiastes',
    'song of solomon': 'Song of Solomon', 'song of songs': 'Song of Solomon',
    'isaiah': 'Isaiah', 'isa': 'Isaiah',
    'jeremiah': 'Jeremiah', 'jer': 'Jeremiah',
    'lamentations': 'Lamentations', 'lam': 'Lamentations',
    'ezekiel': 'Ezekiel', 'ezek': 'Ezekiel',
    'daniel': 'Daniel', 'dan': 'Daniel',
    'hosea': 'Hosea', 'joel': 'Joel', 'amos': 'Amos',
    'obadiah': 'Obadiah', 'jonah': 'Jonah', 'micah': 'Micah',
    'nahum': 'Nahum', 'habakkuk': 'Habakkuk', 'zephaniah': 'Zephaniah',
    'haggai': 'Haggai', 'zechariah': 'Zechariah', 'malachi': 'Malachi',
    'matthew': 'Matthew', 'matt': 'Matthew',
    'mark': 'Mark', 'luke': 'Luke', 'john': 'John',
    'acts': 'Acts', 'axe': 'Acts',
    'romans': 'Romans', 'rom': 'Romans',
    '1 corinthians': '1 Corinthians', '1 cor': '1 Corinthians',
    '2 corinthians': '2 Corinthians', '2 cor': '2 Corinthians',
    'galatians': 'Galatians', 'gal': 'Galatians',
    'ephesians': 'Ephesians', 'eph': 'Ephesians',
    'philippians': 'Philippians', 'phil': 'Philippians',
    'colossians': 'Colossians', 'col': 'Colossians',
    '1 thessalonians': '1 Thessalonians', '1 thess': '1 Thessalonians',
    '2 thessalonians': '2 Thessalonians', '2 thess': '2 Thessalonians',
    '1 timothy': '1 Timothy', '1 tim': '1 Timothy',
    '2 timothy': '2 Timothy', '2 tim': '2 Timothy',
    'titus': 'Titus', 'philemon': 'Philemon',
    'hebrews': 'Hebrews', 'heb': 'Hebrews',
    'james': 'James', 'jas': 'James',
    '1 peter': '1 Peter', '1 pet': '1 Peter',
    '2 peter': '2 Peter', '2 pet': '2 Peter',
    '1 john': '1 John', '2 john': '2 John', '3 john': '3 John',
    'jude': 'Jude',
    'revelation': 'Revelation', 'revelations': 'Revelation', 'rev': 'Revelation',
  };

  static const Map<String, int> _smallNumbers = {
    'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
    'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
    'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14,
    'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18,
    'nineteen': 19,
  };

  static const Map<String, int> _tens = {
    'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50,
    'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
  };

  static const Map<String, int> _wordOrdinals = {
    'first': 1,
    'second': 2,
    'third': 3,
    'fourth': 4,
    'fifth': 5,
    'sixth': 6,
    'seventh': 7,
    'eighth': 8,
    'ninth': 9,
    'tenth': 10,
    'eleventh': 11,
    'twelfth': 12,
    'thirteenth': 13,
    'fourteenth': 14,
    'fifteenth': 15,
    'sixteenth': 16,
    'seventeenth': 17,
    'eighteenth': 18,
    'nineteenth': 19,
    'twentieth': 20,
  };

  static final RegExp _numericOrdinalToken = RegExp(
    r'^(\d{1,3})(?:st|nd|rd|th)$',
  );

  static final RegExp _bookWrapperPrefixes = RegExp(
    r'\b(?:the\s+)?(?:book\s+of|gospel\s+according\s+to|gospel\s+of|epistle\s+to\s+the|epistle\s+of|letter\s+to\s+the|letter\s+of)\b|\bst\.(?=\s|$)|\bsaint\b',
    caseSensitive: false,
  );

  static final String _bookAlternation = () {
    final sortedKeys = _bookAliases.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return sortedKeys.map(RegExp.escape).join('|');
  }();

  static final String _singleChapterAlternation = () {
    final keys = _bookAliases.entries
        .where((e) => singleChapterBooks.contains(e.value))
        .map((e) => e.key)
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return keys.map(RegExp.escape).join('|');
  }();

  static const String _verseBridgeLead =
      r'(?:(?:from|starting\s+(?:at|from)|beginning\s+(?:at|from)|reading\s+(?:from|at)|read\s+(?:with\s+me\s+)?(?:from|at)|let\x27?s\s+read(?:\s+from)?|look\s+(?:down\s+)?at|down\s+at|at|in)\s+)?(?:verse|verses|v\.?)';

  static const String _rangeSuffix =
      r'(?:\s*(?:-|to|through|thru|down\s+to|up\s+to)\s*(?:verse\s+)?(\d{1,3})|\s+to\s+the\s+end)?';

  /// Pattern A: Standard + flexible bridge phrases.
  /// e.g. `"John chapter 3 from verse 12"`, `"Luke chapter 4 read with me from
  /// verse 18"`, `"Romans chapter 8 verses 28 down to 31"`, `"John chapter 3
  /// verse 1 to the end"`.
  static final RegExp _patternA = RegExp(
    r'\b(' +
        _bookAlternation +
        r')\s+(?:chapter\s+)?(\d{1,3})(?:[:.,]\s*|\s+' +
        _verseBridgeLead +
        r'\s+|\s+)(\d{1,3})' +
        _rangeSuffix +
        r'\b',
    caseSensitive: false,
  );

  /// Pattern A2: Gapped reference where the preacher inserts a brief
  /// interjection between `<Book> <Chapter>` and `verse <N>` within the same
  /// utterance (e.g. `"Alright 2 Kings 3 pardon me verse 27."`).
  static final RegExp _patternAGapped = RegExp(
    r'\b(' +
        _bookAlternation +
        r')\s+(?:chapter\s+)?(\d{1,3})[.,]?\s+((?:[a-z0-9\x27]+\s+){1,15}?)(?:verse|verses|v\.?)\s+(\d{1,3})' +
        _rangeSuffix +
        r'\b',
    caseSensitive: false,
  );

  /// Pattern B: Single-chapter books where chapter 1 is omitted.
  /// e.g. `"Jude verse 24"`, `"Philemon from verse 6"`, `"3 John verse 2"`.
  static final RegExp _patternB = RegExp(
    r'\b(' +
        _singleChapterAlternation +
        r')\s+' +
        _verseBridgeLead +
        r'\s+(\d{1,3})' +
        _rangeSuffix +
        r'\b',
    caseSensitive: false,
  );

  /// Pattern C1: Reversed verse-before-book order.
  /// e.g. `"verse 12 of John chapter 3"`, `"verses 12 to 16 in Romans 8"`.
  static final RegExp _patternC1 = RegExp(
    r'\b(?:verse|verses|v\.?)\s+(\d{1,3})' +
        _rangeSuffix +
        r'\s+(?:of|in)\s+(' +
        _bookAlternation +
        r')\s+(?:chapter\s+)?(\d{1,3})\b',
    caseSensitive: false,
  );

  /// Pattern C1b: Reversed verse-before-book for single-chapter books.
  /// e.g. `"verse 24 of Jude"`, `"verse 6 in Philemon"`.
  static final RegExp _patternC1SingleChapter = RegExp(
    r'\b(?:verse|verses|v\.?)\s+(\d{1,3})' +
        _rangeSuffix +
        r'\s+(?:of|in)\s+(' +
        _singleChapterAlternation +
        r')\b',
    caseSensitive: false,
  );

  /// Pattern C2: Chapter-before-book order (with optional verse).
  /// e.g. `"3 chapter of John verse 12"`, `"chapter 3 of John from verse 12"`,
  /// `"chapter 8 of Romans"`.
  static final RegExp _patternC2 = RegExp(
    r'\b(?:chapter\s+(\d{1,3})|(\d{1,3})\s+chapter)\s+of\s+(' +
        _bookAlternation +
        r')(?:(?:[:.,]\s*|\s+' +
        _verseBridgeLead +
        r'\s+)(\d{1,3})' +
        _rangeSuffix +
        r')?\b',
    caseSensitive: false,
  );

  /// Pattern D: Chapter-only announcements.
  /// e.g. `"Romans chapter 8"`, `"Psalm 23"`, `"Alright 2 Kings 3"`.
  static final RegExp _patternDChapterKeyword = RegExp(
    r'\b(' + _bookAlternation + r')\s+chapter\s+(\d{1,3})\b',
    caseSensitive: false,
  );

  /// Full canonical book names (plus common full-word variants) eligible for
  /// bare `<Book> <Chapter>` matching without the word `"chapter"`.
  /// Short abbreviations (`ex`, `gen`, `num`, `rev`, etc.) are intentionally
  /// excluded to avoid false positives in ordinary speech.
  static final RegExp _patternDBareChapter = () {
    final fullNames = canonicalChapterCounts.keys
        .map((k) => k.toLowerCase())
        .toList()
      ..addAll(['psalm', 'revelations', 'proverb', 'song of songs'])
      ..sort((a, b) => b.length.compareTo(a.length));
    return RegExp(
      r'\b(' + fullNames.map(RegExp.escape).join('|') + r')\s+(\d{1,3})\b',
      caseSensitive: false,
    );
  }();

  /// Common English words that are also Bible book names; bare `<Book> <Chapter>`
  /// requires a preceding scripture cue word (e.g. `"in Mark 4"`, `"alright Acts 2"`).
  static const Set<String> _ambiguousBareBookNames = {
    'Job',
    'Mark',
    'Acts',
    'Numbers',
    'Judges',
  };

  static final RegExp _precedingScriptureCue = RegExp(
    r'\b(?:in|to|of|from|read|reading|open|turn|turning|go|going|look|looking|see|alright|all\s+right|okay|ok|now|at|bible|scripture|passage|text|book)\s*$',
    caseSensitive: false,
  );

  static final RegExp _nonScriptureFollowingUnit = RegExp(
    r'^\s*(?:am|pm|o\x27?clock|percent|%|years?|months?|weeks?|days?|hours?|minutes?|seconds?|dollars?|bucks?|cents?|people|persons?|men|women|children|kids|times?|things?|ways?|points?|steps?|miles?|feet|inches?|meters?|chapters?|books?|hundred|thousand|million|billion)\b',
    caseSensitive: false,
  );

  static final RegExp _chapterWordPattern = RegExp(
    r'\bchapter\b',
    caseSensitive: false,
  );

  /// Full-name book mention detector used to disarm pending chapter contexts
  /// when the speaker switches to a different book.
  static final RegExp _bookMentionPattern = () {
    final fullNames = canonicalChapterCounts.keys
        .map((k) => k.toLowerCase())
        .toList()
      ..addAll(['psalm', 'revelations', 'proverb', 'song of songs'])
      ..sort((a, b) => b.length.compareTo(a.length));
    return RegExp(
      r'\b(' + fullNames.map(RegExp.escape).join('|') + r')\b',
      caseSensitive: false,
    );
  }();

  static final RegExp _followUpChapterVerse = RegExp(
    r'\bchapter\s+(\d{1,3})(?:[:.,]\s*|\s+' +
        _verseBridgeLead +
        r'\s+)(\d{1,3})' +
        _rangeSuffix +
        r'\b',
    caseSensitive: false,
  );

  static final RegExp _followUpVerseOnly = RegExp(
    r'\b(?:(?:from|starting\s+(?:at|from)|beginning\s+(?:at|from)|reading\s+(?:from|at)|read\s+(?:with\s+me\s+)?(?:from|at)|let\x27?s\s+read(?:\s+from)?|look\s+(?:down\s+)?at|down\s+at|jump\s+(?:down\s+)?to|go\s+to|read|in|at)\s+)?(?:verse|verses|v\.?)\s+(\d{1,3})' +
        _rangeSuffix +
        r'\b',
    caseSensitive: false,
  );

  static final RegExp _followUpNextVerse = RegExp(
    r'\b(?:the\s+)?next\s+verse\b',
    caseSensitive: false,
  );

  /// Returns whether [chapter] is within the canonical chapter count for [book].
  static bool isValidChapter(String book, int chapter) {
    final maxChapters = canonicalChapterCounts[book];
    if (maxChapters == null) return false;
    return chapter >= 1 && chapter <= maxChapters;
  }

  /// Returns whether [verse] is within plausible canonical verse bounds.
  static bool isValidVerse(int verse) =>
      verse >= 1 && verse <= maxCanonicalVerse;

  /// Converts spoken numbers, ordinals, and book wrapper prefixes in
  /// [transcript] into clean normalized tokens.
  static String normalizeSpokenText(String transcript) {
    final cleaned = transcript
        .toLowerCase()
        .replaceAll(RegExp(r'[,;!?]'), ' ')
        .replaceAll(RegExp(r'(?<!\bv)(?<!\bst)\.(?=\s|$)'), ' ')
        .replaceAll(RegExp(r'(?<=[a-z])-(?=[a-z])'), ' ')
        .replaceAll(_bookWrapperPrefixes, ' ');
    final rawTokens = cleaned
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final out = <String>[];
    var i = 0;
    while (i < rawTokens.length) {
      final token = rawTokens[i];

      final numericOrd = _numericOrdinalToken.firstMatch(token);
      if (numericOrd != null) {
        out.add(numericOrd.group(1)!);
        i++;
        continue;
      }

      if (_wordOrdinals.containsKey(token)) {
        out.add(_wordOrdinals[token]!.toString());
        i++;
        continue;
      }

      final parsed = _tryConsumeSpokenNumber(rawTokens, i);
      if (parsed != null) {
        out.add(parsed.value.toString());
        i = parsed.nextIndex;
        continue;
      }

      out.add(token);
      i++;
    }
    return out.join(' ');
  }

  static ({int value, int nextIndex})? _tryConsumeSpokenNumber(
    List<String> tokens,
    int start,
  ) {
    var i = start;
    var total = 0;
    var matched = false;

    // Handle "one hundred [and] ..." (e.g. Psalm 119 / 150)
    if (i + 1 < tokens.length &&
        _smallNumbers.containsKey(tokens[i]) &&
        tokens[i + 1] == 'hundred') {
      total += _smallNumbers[tokens[i]]! * 100;
      i += 2;
      matched = true;
      if (i < tokens.length && tokens[i] == 'and') i++;
    }

    if (i < tokens.length && _tens.containsKey(tokens[i])) {
      total += _tens[tokens[i]]!;
      i++;
      matched = true;
      if (i < tokens.length) {
        final unit =
            _smallNumbers[tokens[i]] ?? _wordOrdinals[tokens[i]];
        if (unit != null && unit < 10) {
          total += unit;
          i++;
        }
      }
    } else if (i < tokens.length && _smallNumbers.containsKey(tokens[i])) {
      total += _smallNumbers[tokens[i]]!;
      i++;
      matched = true;
    } else if (matched &&
        i < tokens.length &&
        _wordOrdinals.containsKey(tokens[i])) {
      total += _wordOrdinals[tokens[i]]!;
      i++;
    }

    return matched ? (value: total, nextIndex: i) : null;
  }

  /// Extracts canonical Bible book names mentioned in [transcript].
  static Set<String> extractBookMentions(String transcript) {
    final normalized = normalizeSpokenText(transcript);
    final books = <String>{};
    for (final match in _bookMentionPattern.allMatches(normalized)) {
      final canonical = _bookAliases[match.group(1)!.toLowerCase()];
      if (canonical != null) books.add(canonical);
    }
    return books;
  }

  /// Extracts all exact and chapter-only Bible references found in [transcript].
  static List<SpokenScriptureReference> extractReferences(String transcript) {
    final normalized = normalizeSpokenText(transcript);
    final candidates = <({int start, int end, SpokenScriptureReference ref})>[];
    final consumedSpans = <({int start, int end})>[];

    bool overlapsConsumed(int start, int end) {
      for (final span in consumedSpans) {
        if (start < span.end && end > span.start) return true;
      }
      return false;
    }

    void tryAdd({
      required int start,
      required int end,
      required String rawBook,
      required int? chapter,
      int? startVerse,
      int? endVerse,
      required String matchedText,
    }) {
      if (overlapsConsumed(start, end)) return;
      final canonicalBook = _bookAliases[rawBook.toLowerCase().trim()];
      if (canonicalBook == null || chapter == null) return;
      if (!isValidChapter(canonicalBook, chapter)) return;

      int? validEnd;
      if (startVerse != null) {
        if (!isValidVerse(startVerse)) return;
        if (endVerse != null &&
            endVerse >= startVerse &&
            isValidVerse(endVerse)) {
          validEnd = endVerse;
        }
      }

      consumedSpans.add((start: start, end: end));
      candidates.add((
        start: start,
        end: end,
        ref: SpokenScriptureReference(
          book: canonicalBook,
          chapter: chapter,
          startVerse: startVerse,
          endVerse: validEnd,
          matchedText: matchedText,
        ),
      ));
    }

    // Pattern A: Standard + flexible bridge phrases
    for (final m in _patternA.allMatches(normalized)) {
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(1)!,
        chapter: int.tryParse(m.group(2) ?? ''),
        startVerse: int.tryParse(m.group(3) ?? ''),
        endVerse: m.group(4) != null ? int.tryParse(m.group(4)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern A2: Gapped reference ("Alright 2 Kings 3 pardon me verse 27")
    for (final m in _patternAGapped.allMatches(normalized)) {
      final gap = m.group(3) ?? '';
      if (_bookMentionPattern.hasMatch(gap) ||
          _chapterWordPattern.hasMatch(gap)) {
        continue;
      }
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(1)!,
        chapter: int.tryParse(m.group(2) ?? ''),
        startVerse: int.tryParse(m.group(4) ?? ''),
        endVerse: m.group(5) != null ? int.tryParse(m.group(5)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern B: Single-chapter books ("Jude verse 24", "Philemon verse 6")
    for (final m in _patternB.allMatches(normalized)) {
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(1)!,
        chapter: 1,
        startVerse: int.tryParse(m.group(2) ?? ''),
        endVerse: m.group(3) != null ? int.tryParse(m.group(3)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern C1: Reversed order ("verse 12 of John chapter 3")
    for (final m in _patternC1.allMatches(normalized)) {
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(3)!,
        chapter: int.tryParse(m.group(4) ?? ''),
        startVerse: int.tryParse(m.group(1) ?? ''),
        endVerse: m.group(2) != null ? int.tryParse(m.group(2)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern C1b: Reversed order for single-chapter books ("verse 24 of Jude")
    for (final m in _patternC1SingleChapter.allMatches(normalized)) {
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(3)!,
        chapter: 1,
        startVerse: int.tryParse(m.group(1) ?? ''),
        endVerse: m.group(2) != null ? int.tryParse(m.group(2)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern C2: Chapter-before-book ("third chapter of John verse 12", "chapter 8 of Romans")
    for (final m in _patternC2.allMatches(normalized)) {
      final chapterStr = m.group(1) ?? m.group(2);
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(3)!,
        chapter: int.tryParse(chapterStr ?? ''),
        startVerse: m.group(4) != null ? int.tryParse(m.group(4)!) : null,
        endVerse: m.group(5) != null ? int.tryParse(m.group(5)!) : null,
        matchedText: m.group(0)!,
      );
    }

    // Pattern D: Chapter-only announcements ("Romans chapter 8", "Psalm 23", "2 Kings 3")
    for (final m in _patternDChapterKeyword.allMatches(normalized)) {
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: m.group(1)!,
        chapter: int.tryParse(m.group(2) ?? ''),
        matchedText: m.group(0)!,
      );
    }
    for (final m in _patternDBareChapter.allMatches(normalized)) {
      final rawBook = m.group(1)!;
      final canonicalBook = _bookAliases[rawBook.toLowerCase().trim()];
      if (canonicalBook == null) continue;
      final after = normalized.substring(m.end);
      if (RegExp(r'^\s*:\s*\d').hasMatch(after)) continue;
      if (_nonScriptureFollowingUnit.hasMatch(after)) continue;
      if (_ambiguousBareBookNames.contains(canonicalBook)) {
        final before = normalized.substring(0, m.start);
        if (!_precedingScriptureCue.hasMatch(before)) continue;
      }
      tryAdd(
        start: m.start,
        end: m.end,
        rawBook: rawBook,
        chapter: int.tryParse(m.group(2) ?? ''),
        matchedText: m.group(0)!,
      );
    }

    candidates.sort((a, b) => a.start.compareTo(b.start));

    final results = <SpokenScriptureReference>[];
    final seen = <SpokenScriptureReference>{};
    for (final c in candidates) {
      if (seen.add(c.ref)) {
        results.add(c.ref);
      }
    }
    return results;
  }

  /// Resolves a contextual follow-up cue (e.g. `"from verse 12"`, `"look at
  /// verse 16"`, `"chapter 4 verse 1"`, `"the next verse"`) against an active
  /// book/chapter/verse context.
  static SpokenScriptureReference? extractContextualFollowUp(
    String transcript, {
    required String activeBook,
    required int activeChapter,
    int? activeVerse,
  }) {
    final normalized = normalizeSpokenText(transcript);

    // 1. Chapter + verse in the same book ("chapter 4 verse 1")
    final chapVerse = _followUpChapterVerse.firstMatch(normalized);
    if (chapVerse != null) {
      final chapter = int.tryParse(chapVerse.group(1) ?? '');
      final startVerse = int.tryParse(chapVerse.group(2) ?? '');
      final endVerse = chapVerse.group(3) != null
          ? int.tryParse(chapVerse.group(3)!)
          : null;
      if (chapter != null &&
          startVerse != null &&
          isValidChapter(activeBook, chapter) &&
          isValidVerse(startVerse)) {
        return SpokenScriptureReference(
          book: activeBook,
          chapter: chapter,
          startVerse: startVerse,
          endVerse: (endVerse != null &&
                  endVerse >= startVerse &&
                  isValidVerse(endVerse))
              ? endVerse
              : null,
          matchedText: chapVerse.group(0)!,
        );
      }
      return null;
    }

    // 2. Verse-only follow-up ("from verse 12", "look at verse 16", "verses 28 down to 31")
    final verseOnly = _followUpVerseOnly.firstMatch(normalized);
    if (verseOnly != null) {
      final startVerse = int.tryParse(verseOnly.group(1) ?? '');
      final endVerse = verseOnly.group(2) != null
          ? int.tryParse(verseOnly.group(2)!)
          : null;
      if (startVerse != null &&
          isValidChapter(activeBook, activeChapter) &&
          isValidVerse(startVerse)) {
        return SpokenScriptureReference(
          book: activeBook,
          chapter: activeChapter,
          startVerse: startVerse,
          endVerse: (endVerse != null &&
                  endVerse >= startVerse &&
                  isValidVerse(endVerse))
              ? endVerse
              : null,
          matchedText: verseOnly.group(0)!,
        );
      }
      return null;
    }

    // 3. Relative step ("next verse", "the next verse")
    final nextMatch = _followUpNextVerse.firstMatch(normalized);
    if (nextMatch != null && activeVerse != null) {
      final nextVerse = activeVerse + 1;
      if (isValidChapter(activeBook, activeChapter) &&
          isValidVerse(nextVerse)) {
        return SpokenScriptureReference(
          book: activeBook,
          chapter: activeChapter,
          startVerse: nextVerse,
          matchedText: nextMatch.group(0)!,
        );
      }
    }

    return null;
  }
}
