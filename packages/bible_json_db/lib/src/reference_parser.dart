import 'canonical_books.dart';
import 'models.dart';

/// Parses VideoPsalm-style Scripture references in English or any localized language
/// (e.g., "Jn 3:16-18", "1 Cor 13:4, 6-8", "Johannes 3:16", "Ps 23").
class BibleReferenceParser {
  final Map<String, String> _lookupToCanonical = {};

  BibleReferenceParser({
    Iterable<Map<String, String>> localizedMappings = const [],
  }) {
    for (final book in kCanonicalBooks) {
      _registerAlias(book.name, book.name);
      for (final abbr in book.abbreviations) {
        _registerAlias(abbr, book.name);
      }
      // Also support Roman numerals at the start: I John, II Kings, III John
      if (book.name.startsWith('1 ')) {
        _registerAlias('i ${book.name.substring(2)}', book.name);
        _registerAlias('first ${book.name.substring(2)}', book.name);
      } else if (book.name.startsWith('2 ')) {
        _registerAlias('ii ${book.name.substring(2)}', book.name);
        _registerAlias('second ${book.name.substring(2)}', book.name);
      } else if (book.name.startsWith('3 ')) {
        _registerAlias('iii ${book.name.substring(2)}', book.name);
        _registerAlias('third ${book.name.substring(2)}', book.name);
      }
    }

    for (final mapping in localizedMappings) {
      mapping.forEach((canonical, localized) {
        _registerAlias(localized, canonical);
      });
    }
  }

  void registerLocalizedMapping(Map<String, String> localizedMapping) {
    localizedMapping.forEach((canonical, localized) {
      _registerAlias(localized, canonical);
    });
  }

  void _registerAlias(String alias, String canonicalBook) {
    final norm = _normalizeKey(alias);
    if (norm.isNotEmpty) {
      _lookupToCanonical[norm] = canonicalBook;
    }
    final noSpace = norm.replaceAll(' ', '');
    if (noSpace.isNotEmpty) {
      _lookupToCanonical[noSpace] = canonicalBook;
    }
  }

  static String _normalizeKey(String input) {
    return _stripDiacritics(input)
        .toLowerCase()
        .replaceAll(RegExp(r'[._\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _stripDiacritics(String str) {
    const withDia = 'ÀÁÂÃÄÅàáâãäåÒÓÔÕÕÖØòóôõöøÈÉÊËèéêëðÇçÐÌÍÎÏìíîïÙÚÛÜùúûüÑñŠšŸÿýŽž';
    const withoutDia = 'AAAAAAaaaaaaOOOOOOOooooooEEEEeeeeeCcDIIIIiiiiUUUUuuuuNnSsYyyZz';
    final sb = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      final ch = str[i];
      final idx = withDia.indexOf(ch);
      sb.write(idx != -1 ? withoutDia[idx] : ch);
    }
    return sb.toString();
  }

  /// Resolves a book name or abbreviation (exact or prefix match) to a canonical English book name.
  String? resolveBookName(String rawBookInput) {
    final norm = _normalizeKey(rawBookInput);
    if (norm.isEmpty) return null;

    final exact =
        _lookupToCanonical[norm] ?? _lookupToCanonical[norm.replaceAll(' ', '')];
    if (exact != null) return exact;

    // Prefix match on canonical names first, then registered aliases
    for (final book in kCanonicalBooks) {
      final bNorm = _normalizeKey(book.name);
      if (bNorm.startsWith(norm) ||
          bNorm.replaceAll(' ', '').startsWith(norm.replaceAll(' ', ''))) {
        return book.name;
      }
    }

    for (final entry in _lookupToCanonical.entries) {
      if (entry.key.startsWith(norm)) {
        return entry.value;
      }
    }
    return null;
  }

  /// Parses a full reference string like `"Jn 3:16-18"`, `"1 Cor 13:4, 7"`, or `"Ps 23"`.
  BibleReference? parse(String rawReference) {
    final trimmed = rawReference.trim();
    if (trimmed.isEmpty) return null;

    // Match `<book> <chapter>(:<verses>)?` or `<book> <chapter> <verse>`
    final match = RegExp(
      r'^(.+?)\s+(\d+)(?:\s*[:.\s]\s*([\d,\-\s]+))?$',
      unicode: true,
    ).firstMatch(trimmed);

    if (match == null) return null;

    final bookPart = match.group(1)!.trim();
    final chapter = int.tryParse(match.group(2)!);
    final versePart = match.group(3)?.trim();

    if (chapter == null || chapter < 1) return null;
    final canonicalBook = resolveBookName(bookPart);
    if (canonicalBook == null) return null;

    if (versePart == null || versePart.isEmpty) {
      return BibleReference(canonicalBook: canonicalBook, chapter: chapter);
    }

    // Check if comma-separated or mixed list (e.g., "1, 3, 5-7")
    if (versePart.contains(',')) {
      final verses = <int>[];
      for (final segment in versePart.split(',')) {
        final seg = segment.trim();
        if (seg.isEmpty) continue;
        if (seg.contains('-')) {
          final bounds = seg.split('-');
          final s = int.tryParse(bounds[0].trim());
          final e = int.tryParse(bounds[1].trim());
          if (s != null && e != null && e >= s) {
            for (int v = s; v <= e; v++) {
              verses.add(v);
            }
          }
        } else {
          final v = int.tryParse(seg);
          if (v != null) verses.add(v);
        }
      }
      if (verses.isEmpty) return null;
      return BibleReference(
        canonicalBook: canonicalBook,
        chapter: chapter,
        specificVerses: verses,
      );
    }

    // Single range "16-18"
    if (versePart.contains('-')) {
      final bounds = versePart.split('-');
      final start = int.tryParse(bounds[0].trim());
      final end = int.tryParse(bounds[1].trim());
      if (start == null || end == null || end < start) return null;
      return BibleReference(
        canonicalBook: canonicalBook,
        chapter: chapter,
        startVerse: start,
        endVerse: end,
      );
    }

    final singleVerse = int.tryParse(versePart);
    if (singleVerse == null) return null;
    return BibleReference(
      canonicalBook: canonicalBook,
      chapter: chapter,
      startVerse: singleVerse,
      endVerse: singleVerse,
    );
  }

  /// Returns matching canonical books for live VideoPsalm search-bar autocomplete.
  List<CanonicalBookInfo> suggestBooks(
    String query, {
    bool includeApocrypha = false,
    Map<String, String> localizedBookNames = const {},
  }) {
    final norm = _normalizeKey(query);
    final candidates = includeApocrypha
        ? kCanonicalBooks
        : kCanonicalBooks
            .where((b) => b.testament != BookTestament.apocrypha)
            .toList();

    if (norm.isEmpty) return candidates;

    return candidates.where((b) {
      final enMatch = _normalizeKey(b.name).contains(norm) ||
          b.abbreviations.any((a) => _normalizeKey(a).startsWith(norm));
      if (enMatch) return true;
      final locName = localizedBookNames[b.name];
      if (locName != null && _normalizeKey(locName).contains(norm)) {
        return true;
      }
      return false;
    }).toList();
  }
}
