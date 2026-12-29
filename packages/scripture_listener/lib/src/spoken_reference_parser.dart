/// Exact Bible passage reference extracted from spoken or written text.
class SpokenScriptureReference {
  final String book;
  final int chapter;
  final int startVerse;
  final int? endVerse;
  final String matchedText;

  const SpokenScriptureReference({
    required this.book,
    required this.chapter,
    required this.startVerse,
    this.endVerse,
    required this.matchedText,
  });

  String get formatted => endVerse != null && endVerse != startVerse
      ? '$book $chapter:$startVerse-$endVerse'
      : '$book $chapter:$startVerse';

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

/// Normalizes spoken speech-to-text transcripts (e.g. `"first corinthians
/// chapter thirteen verses four to seven"`, `"john 3 verse 16"`, `"songs
/// twenty three verse one"`) and extracts exact Bible references.
class SpokenReferenceParser {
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

  static const Map<String, String> _bookOrdinals = {
    'first': '1', '1st': '1',
    'second': '2', '2nd': '2',
    'third': '3', '3rd': '3',
  };

  static final RegExp _bookPattern = () {
    final sortedKeys = _bookAliases.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final alternation = sortedKeys.map(RegExp.escape).join('|');
    return RegExp(
      r'\b(' +
          alternation +
          r')\s+(?:chapter\s+)?(\d{1,3})\s*(?:[:.,]\s*|\s+(?:verse|verses|v\.?)\s+|\s+)(\d{1,3})(?:\s*(?:-|to|through|thru)\s*(\d{1,3}))?\b',
      caseSensitive: false,
    );
  }();

  /// Converts spoken numbers and ordinals in [transcript] into numeric tokens
  /// while preserving punctuation and book names.
  static String normalizeSpokenText(String transcript) {
    final cleaned = transcript
        .toLowerCase()
        .replaceAll(RegExp(r'[,;!?]'), ' ')
        .replaceAll('-', ' ');
    final rawTokens = cleaned
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    final out = <String>[];
    var i = 0;
    while (i < rawTokens.length) {
      final token = rawTokens[i];
      if (_bookOrdinals.containsKey(token)) {
        out.add(_bookOrdinals[token]!);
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
      if (i < tokens.length && _smallNumbers.containsKey(tokens[i])) {
        final unit = _smallNumbers[tokens[i]]!;
        if (unit < 10) {
          total += unit;
          i++;
        }
      }
    } else if (i < tokens.length && _smallNumbers.containsKey(tokens[i])) {
      total += _smallNumbers[tokens[i]]!;
      i++;
      matched = true;
    }

    return matched ? (value: total, nextIndex: i) : null;
  }

  /// Extracts all exact Bible references found in [transcript].
  static List<SpokenScriptureReference> extractReferences(String transcript) {
    final normalized = normalizeSpokenText(transcript);
    final results = <SpokenScriptureReference>[];
    final seen = <SpokenScriptureReference>{};

    for (final match in _bookPattern.allMatches(normalized)) {
      final rawBook = match.group(1)!.toLowerCase().trim();
      final canonicalBook = _bookAliases[rawBook];
      if (canonicalBook == null) continue;

      final chapter = int.tryParse(match.group(2) ?? '');
      final startVerse = int.tryParse(match.group(3) ?? '');
      final endVerse = match.group(4) != null
          ? int.tryParse(match.group(4)!)
          : null;
      if (chapter == null || chapter <= 0 || startVerse == null || startVerse <= 0) {
        continue;
      }

      final ref = SpokenScriptureReference(
        book: canonicalBook,
        chapter: chapter,
        startVerse: startVerse,
        endVerse: (endVerse != null && endVerse >= startVerse) ? endVerse : null,
        matchedText: match.group(0)!,
      );
      if (seen.add(ref)) {
        results.add(ref);
      }
    }
    return results;
  }
}
