import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/deterministic_bible_autocomplete.dart';

void main() {
  group('DeterministicBibleAutocomplete Unit Tests', () {
    test('Prefix normalizer handles word ordinals, Roman numerals, and unspaced numbers', () {
      expect(DeterministicBibleAutocomplete.normalizePrefix('first chron'), equals('1 chron'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('1st chron'), equals('1 chron'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('1chron'), equals('1 chron'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('1ch'), equals('1 ch'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('second cor'), equals('2 cor'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('2nd cor'), equals('2 cor'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('2co'), equals('2 co'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('third john'), equals('3 john'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('3rd j'), equals('3 j'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('3j'), equals('3 j'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('ii tim'), equals('2 tim'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('i sam'), equals('1 sam'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('Joh'), equals('joh'));
      expect(DeterministicBibleAutocomplete.normalizePrefix('Song of Sol'), equals('song of sol'));
    });

    test('User typing "Joh" autocompletes to "John "', () {
      final res = DeterministicBibleAutocomplete.tryAutocomplete('Joh');
      expect(res, equals('John '));
    });

    test('Ambiguous prefixes do NOT autocomplete', () {
      // 'j' matches 8 books (Joshua, Judges, Job, Jonah, Joel, John, James, Jude)
      expect(DeterministicBibleAutocomplete.tryAutocomplete('j'), isNull);
      // 'jo' matches 5 books (Joshua, Joel, Job, Jonah, John)
      expect(DeterministicBibleAutocomplete.tryAutocomplete('jo'), isNull);
      // '1' matches 8 books
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1'), isNull);
      // '1c' matches 1 Chronicles and 1 Corinthians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1c'), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1 c'), isNull);
      // '2c' matches 2 Chronicles and 2 Corinthians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2c'), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2 c'), isNull);
      // '1t' matches 1 Thessalonians and 1 Timothy
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1t'), isNull);
      // 'ez' matches Ezra and Ezekiel (both start with 'ez')
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ez'), isNull);
      // 'ph' matches Philippians and Philemon
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ph'), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('phil'), isNull);
      // 'ze' matches Zephaniah and Zechariah
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ze'), isNull);
      // 'ha' matches Habakkuk and Haggai
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ha'), isNull);
      // 'ju' matches Judges and Jude
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ju'), isNull);
      // Non-scripture string
      expect(DeterministicBibleAutocomplete.tryAutocomplete('amazing grace'), isNull);
    });

    test('Unambiguous single-match books autocomplete correctly', () {
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Job'), equals('Job '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Jon'), equals('Jonah '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Jos'), equals('Joshua '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Joe'), equals('Joel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Judg'), equals('Judges '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Jude'), equals('Jude '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Ja'), equals('James '));

      // Genesis vs Galatians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ge'), equals('Genesis '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ga'), equals('Galatians '));

      // Exodus vs Ezekiel vs Ezra vs Esther vs Ecclesiastes vs Ephesians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('exo'), equals('Exodus '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('eze'), equals('Ezekiel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ezr'), equals('Ezra '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('es'), equals('Esther '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ec'), equals('Ecclesiastes '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ep'), equals('Ephesians '));

      // Philippians vs Philemon
      expect(DeterministicBibleAutocomplete.tryAutocomplete('phili'), equals('Philippians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('phile'), equals('Philemon '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('php'), equals('Philippians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('phm'), equals('Philemon '));

      // Zephaniah vs Zechariah
      expect(DeterministicBibleAutocomplete.tryAutocomplete('zep'), equals('Zephaniah '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('zec'), equals('Zechariah '));

      // Habakkuk vs Haggai
      expect(DeterministicBibleAutocomplete.tryAutocomplete('hab'), equals('Habakkuk '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('hag'), equals('Haggai '));

      // Romans, Ruth, Revelation
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ro'), equals('Romans '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ru'), equals('Ruth '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('re'), equals('Revelation '));

      // Psalms, Proverbs
      expect(DeterministicBibleAutocomplete.tryAutocomplete('ps'), equals('Psalms '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('pr'), equals('Proverbs '));
    });

    test('Numbered books autocomplete with digits, ordinals, and Roman numerals', () {
      // 1 Chronicles
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1ch'), equals('1 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1 ch'), equals('1 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first chron'), equals('1 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1st chron'), equals('1 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first ch'), equals('1 Chronicles '));

      // 2 Chronicles
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2ch'), equals('2 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2 ch'), equals('2 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('second chron'), equals('2 Chronicles '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2nd chron'), equals('2 Chronicles '));

      // 1 Corinthians & 2 Corinthians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1co'), equals('1 Corinthians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1 co'), equals('1 Corinthians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first cor'), equals('1 Corinthians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2co'), equals('2 Corinthians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2 co'), equals('2 Corinthians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('second cor'), equals('2 Corinthians '));

      // 1 & 2 Samuel
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1s'), equals('1 Samuel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1sam'), equals('1 Samuel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first samuel'), equals('1 Samuel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2s'), equals('2 Samuel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2sam'), equals('2 Samuel '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('second samuel'), equals('2 Samuel '));

      // 1 & 2 Kings
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1k'), equals('1 Kings '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1kings'), equals('1 Kings '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first kings'), equals('1 Kings '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2k'), equals('2 Kings '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2kings'), equals('2 Kings '));

      // 1 & 2 Thessalonians
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1th'), equals('1 Thessalonians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first thess'), equals('1 Thessalonians '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2th'), equals('2 Thessalonians '));

      // 1 & 2 Timothy
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1ti'), equals('1 Timothy '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first tim'), equals('1 Timothy '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2ti'), equals('2 Timothy '));

      // 1 & 2 Peter
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1p'), equals('1 Peter '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first pet'), equals('1 Peter '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2p'), equals('2 Peter '));

      // 1, 2, 3 John
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1j'), equals('1 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1jn'), equals('1 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('first jn'), equals('1 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2j'), equals('2 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('2jn'), equals('2 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('3j'), equals('3 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('third j'), equals('3 John '));
      expect(DeterministicBibleAutocomplete.tryAutocomplete('3rd jn'), equals('3 John '));
    });

    test('Preserves trailing chapter and verse content', () {
      expect(
        DeterministicBibleAutocomplete.tryAutocomplete('Joh 3:16'),
        equals('John 3:16'),
      );
      expect(
        DeterministicBibleAutocomplete.tryAutocomplete('joh3:16'),
        equals('John 3:16'),
      );
      expect(
        DeterministicBibleAutocomplete.tryAutocomplete('1ch 29:11'),
        equals('1 Chronicles 29:11'),
      );
      expect(
        DeterministicBibleAutocomplete.tryAutocomplete('1ch29'),
        equals('1 Chronicles 29'),
      );
      expect(
        DeterministicBibleAutocomplete.tryAutocomplete('first cor 13:4-8'),
        equals('1 Corinthians 13:4-8'),
      );
    });

    test('Does not re-autocomplete when prefix is already canonical book name with space or content', () {
      expect(DeterministicBibleAutocomplete.tryAutocomplete('John '), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Job '), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('Job 1:1'), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('John 3:16'), isNull);
      expect(DeterministicBibleAutocomplete.tryAutocomplete('1 Chronicles 29'), isNull);
    });

    test('Backspace deletion guard prevents trapping the user', () {
      // User types 'Joh' -> autocompletes to 'John '
      final step1 = DeterministicBibleAutocomplete.tryAutocomplete('Joh', previousInput: 'Jo');
      expect(step1, equals('John '));

      // User presses Backspace to delete the trailing space -> 'John'
      final step2 = DeterministicBibleAutocomplete.tryAutocomplete('John', previousInput: 'John ');
      expect(step2, isNull);

      // User presses Backspace again -> 'Joh'
      final step3 = DeterministicBibleAutocomplete.tryAutocomplete('Joh', previousInput: 'John');
      expect(step3, isNull);

      // User presses Backspace again -> 'Jo'
      final step4 = DeterministicBibleAutocomplete.tryAutocomplete('Jo', previousInput: 'Joh');
      expect(step4, isNull);

      // User types forward 'b' -> 'Job'
      final step5 = DeterministicBibleAutocomplete.tryAutocomplete('Job', previousInput: 'Jo');
      expect(step5, equals('Job '));
    });
  });
}

