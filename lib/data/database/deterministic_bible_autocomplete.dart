import '../../domain/models/bible_models.dart';

/// Unambiguous, deterministic Bible book autocomplete engine.
///
/// Because the canonical 66 Protestant Bible books form a finite, deterministic set,
/// any typed book prefix can be evaluated for its exact candidate match count.
/// When `matchCount == 1`, the book is undoubtedly determined, allowing immediate
/// auto-completion in the search field (e.g. typing "Joh" auto-completes to "John ",
/// "1ch" to "1 Chronicles ", "first chron" to "1 Chronicles ").
abstract final class DeterministicBibleAutocomplete {
  static final RegExp _prefixSplitRegex = RegExp(
    r'^((?:(?:1st|2nd|3rd|first|second|third|three|two|one|[1-3]|i{1,3})\s*)?[a-zA-Z]+(?:\s+of\s+[a-zA-Z]+)?)(.*)$',
    caseSensitive: false,
  );

  /// Normalizes word ordinals, Roman numerals, and spaced/unspaced numbered books.
  ///
  /// Examples:
  /// - `first chron` -> `1 chron`
  /// - `1stch` -> `1 ch`
  /// - `1ch` -> `1 ch`
  /// - `second cor` -> `2 cor`
  /// - `third j` -> `3 j`
  /// - `ii tim` -> `2 tim`
  /// - `i sam` -> `1 sam`
  static String normalizePrefix(String raw) {
    var s = raw.trim().toLowerCase().replaceAll('.', '');

    // Replace word ordinals at the beginning
    s = s.replaceFirst(RegExp(r'^(?:first|1st|one)\s*'), '1 ');
    s = s.replaceFirst(RegExp(r'^(?:second|2nd|two)\s*'), '2 ');
    s = s.replaceFirst(RegExp(r'^(?:third|3rd|three)\s*'), '3 ');

    // Replace Roman numerals at the beginning
    s = s.replaceFirst(RegExp(r'^iii\s+'), '3 ');
    s = s.replaceFirst(RegExp(r'^ii\s+'), '2 ');
    s = s.replaceFirst(RegExp(r'^i\s+'), '1 ');

    // Normalize unspaced number + letters (e.g. '1ch' -> '1 ch')
    s = s.replaceFirstMapped(
      RegExp(r'^([1-3])([a-z])'),
      (m) => '${m[1]} ${m[2]}',
    );

    return s;
  }

  /// Finds all canonical books matching [normalizedPrefix].
  static List<CanonicalBookInfo> findMatches(String normalizedPrefix) {
    final norm = normalizedPrefix.trim().toLowerCase();
    if (norm.length < 2) return const [];

    final normNoSpace = norm.replaceAll(' ', '');
    final matches = <CanonicalBookInfo>[];

    for (final book in CanonicalBibleBooks.allBooks) {
      final nameNorm = normalizePrefix(book.name);
      final nameNoSpace = nameNorm.replaceAll(' ', '');
      final abbrevNorm = normalizePrefix(book.abbrev);
      final abbrevNoSpace = abbrevNorm.replaceAll(' ', '');

      bool isMatch = false;

      // 1. Check canonical name prefix
      if (nameNorm.startsWith(norm) || nameNoSpace.startsWith(normNoSpace)) {
        isMatch = true;
      }
      // 2. Check canonical abbreviation prefix
      else if (abbrevNorm.startsWith(norm) ||
          abbrevNoSpace.startsWith(normNoSpace)) {
        isMatch = true;
      }
      // 3. Check aliases
      else {
        for (final alias in book.aliases) {
          final aliasNorm = normalizePrefix(alias);
          final aliasNoSpace = aliasNorm.replaceAll(' ', '');
          if (aliasNorm.startsWith(norm) ||
              aliasNoSpace.startsWith(normNoSpace)) {
            isMatch = true;
            break;
          }
        }
      }

      if (isMatch) {
        matches.add(book);
      }
    }

    return matches;
  }

  /// Attempts to deterministically auto-complete [input].
  ///
  /// Returns the replacement text string (with canonical book name and trailing
  /// space or chapter/verse preserved) if exactly one match is undoubtedly determined.
  ///
  /// Returns `null` if:
  /// - [previousInput] indicates user deletion / backspacing (prevents user-trapping).
  /// - The input prefix matches 0 or multiple canonical books (ambiguous).
  /// - The input prefix is already the exact canonical book name (already completed).
  static String? tryAutocomplete(String input, {String? previousInput}) {
    final trimmedInput = input.trimLeft();
    if (trimmedInput.isEmpty) return null;

    // Guard against deletion/backspacing:
    // If the previous input starts with the current input and was longer,
    // the user is deleting/backspacing. Never auto-complete during deletion.
    if (previousInput != null &&
        previousInput.length > input.length &&
        previousInput.toLowerCase().startsWith(input.toLowerCase())) {
      return null;
    }

    final match = _prefixSplitRegex.firstMatch(trimmedInput);
    if (match == null) return null;

    final rawPrefix = match.group(1)!;
    final trailing = match.group(2) ?? '';

    final norm = normalizePrefix(rawPrefix);
    final candidateBooks = findMatches(norm);

    // Only auto-complete if undoubtedly exactly ONE book matches
    if (candidateBooks.length != 1) return null;

    final matchedBook = candidateBooks.first;

    // Guard: If the prefix is already the full canonical book name with trailing space or content
    final isExactBookName = rawPrefix.trim().toLowerCase() == matchedBook.name.toLowerCase();
    if (isExactBookName) {
      if (trailing.startsWith(' ') || trailing.isNotEmpty || input.endsWith(' ')) {
        return null;
      }
    }

    // Format completed text
    final bookName = matchedBook.name;
    if (trailing.isEmpty) {
      return '$bookName ';
    } else if (trailing.startsWith(' ')) {
      return '$bookName$trailing';
    } else if (RegExp(r'^\d').hasMatch(trailing)) {
      // If trailing starts with digits (e.g. chapter '3:16'), separate with a space
      return '$bookName $trailing';
    } else {
      return '$bookName $trailing';
    }
  }
}
