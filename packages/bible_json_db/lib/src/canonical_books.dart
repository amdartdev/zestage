/// Canonical Bible books (66 Protestant canon + 15 Deuterocanonical / Apocrypha)
/// with standard abbreviations, categories, and chapter counts compatible with VidPsalm.
library;

enum BookTestament {
  oldTestament,
  newTestament,
  apocrypha,
}

enum BibleBookCategory {
  law,
  history,
  poetry,
  majorProphets,
  minorProphets,
  gospels,
  acts,
  epistles,
  revelation,
  apocrypha,
}

class CanonicalBookInfo {
  final int number;
  final String name;
  final String abbrev;
  final BookTestament testament;
  final BibleBookCategory category;
  final int standardChapters;
  final List<String> abbreviations;

  const CanonicalBookInfo({
    required this.number,
    required this.name,
    required this.abbrev,
    required this.testament,
    required this.category,
    required this.standardChapters,
    required this.abbreviations,
  });

  int get chapterCount => standardChapters;
  List<String> get aliases => abbreviations;
}

const Map<String, String> kLocaleLanguageNames = {
  'af': 'Afrikaans',
  'ar': 'Arabic',
  'bar': 'Bavarian',
  'bg': 'Bulgarian',
  'cs': 'Czech',
  'da': 'Danish',
  'de': 'German',
  'el': 'Greek',
  'en': 'English',
  'eo': 'Esperanto',
  'es': 'Spanish',
  'eu': 'Basque',
  'fi': 'Finnish',
  'fr': 'French',
  'he': 'Hebrew',
  'hr': 'Croatian',
  'hu': 'Hungarian',
  'hy': 'Armenian',
  'id': 'Indonesian',
  'it': 'Italian',
  'ko': 'Korean',
  'la': 'Latin',
  'lt': 'Lithuanian',
  'lv': 'Latvian',
  'mi': 'Maori',
  'nl': 'Dutch',
  'no': 'Norwegian',
  'pt': 'Portuguese',
  'ro': 'Romanian',
  'ru': 'Russian',
  'sq': 'Albanian',
  'sv': 'Swedish',
  'sw': 'Swahili',
  'th': 'Thai',
  'tl': 'Tagalog',
  'tr': 'Turkish',
  'uk': 'Ukrainian',
  'und': 'Kabyle / Tamajaq',
  'vi': 'Vietnamese',
  'zh': 'Chinese',
};

const List<CanonicalBookInfo> kCanonicalBooks = [
  // Old Testament (1 - 39)
  CanonicalBookInfo(number: 1, name: 'Genesis', abbrev: 'Gen', testament: BookTestament.oldTestament, category: BibleBookCategory.law, standardChapters: 50, abbreviations: ['gen', 'ge', 'gn']),
  CanonicalBookInfo(number: 2, name: 'Exodus', abbrev: 'Exo', testament: BookTestament.oldTestament, category: BibleBookCategory.law, standardChapters: 40, abbreviations: ['exo', 'ex', 'exod']),
  CanonicalBookInfo(number: 3, name: 'Leviticus', abbrev: 'Lev', testament: BookTestament.oldTestament, category: BibleBookCategory.law, standardChapters: 27, abbreviations: ['lev', 'le', 'lv']),
  CanonicalBookInfo(number: 4, name: 'Numbers', abbrev: 'Num', testament: BookTestament.oldTestament, category: BibleBookCategory.law, standardChapters: 36, abbreviations: ['num', 'nu', 'nm', 'nb']),
  CanonicalBookInfo(number: 5, name: 'Deuteronomy', abbrev: 'Deu', testament: BookTestament.oldTestament, category: BibleBookCategory.law, standardChapters: 34, abbreviations: ['deu', 'deut', 'dt']),
  CanonicalBookInfo(number: 6, name: 'Joshua', abbrev: 'Jos', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 24, abbreviations: ['jos', 'josh', 'jsh']),
  CanonicalBookInfo(number: 7, name: 'Judges', abbrev: 'Jdg', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 21, abbreviations: ['jdg', 'judg', 'jg', 'jdgs']),
  CanonicalBookInfo(number: 8, name: 'Ruth', abbrev: 'Rut', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 4, abbreviations: ['rut', 'rth', 'ru']),
  CanonicalBookInfo(number: 9, name: '1 Samuel', abbrev: '1Sa', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 31, abbreviations: ['1sam', '1sa', '1s', '1 sm']),
  CanonicalBookInfo(number: 10, name: '2 Samuel', abbrev: '2Sa', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 24, abbreviations: ['2sam', '2sa', '2s', '2 sm']),
  CanonicalBookInfo(number: 11, name: '1 Kings', abbrev: '1Ki', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 22, abbreviations: ['1kgs', '1ki', '1k', '1 kgs']),
  CanonicalBookInfo(number: 12, name: '2 Kings', abbrev: '2Ki', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 25, abbreviations: ['2kgs', '2ki', '2k', '2 kgs']),
  CanonicalBookInfo(number: 13, name: '1 Chronicles', abbrev: '1Ch', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 29, abbreviations: ['1chr', '1ch', '1 chron']),
  CanonicalBookInfo(number: 14, name: '2 Chronicles', abbrev: '2Ch', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 36, abbreviations: ['2chr', '2ch', '2 chron']),
  CanonicalBookInfo(number: 15, name: 'Ezra', abbrev: 'Ezr', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 10, abbreviations: ['ezr', 'ez']),
  CanonicalBookInfo(number: 16, name: 'Nehemiah', abbrev: 'Neh', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 13, abbreviations: ['neh', 'ne']),
  CanonicalBookInfo(number: 17, name: 'Esther', abbrev: 'Est', testament: BookTestament.oldTestament, category: BibleBookCategory.history, standardChapters: 10, abbreviations: ['est', 'esth', 'es']),
  CanonicalBookInfo(number: 18, name: 'Job', abbrev: 'Job', testament: BookTestament.oldTestament, category: BibleBookCategory.poetry, standardChapters: 42, abbreviations: ['job', 'jb']),
  CanonicalBookInfo(number: 19, name: 'Psalms', abbrev: 'Psa', testament: BookTestament.oldTestament, category: BibleBookCategory.poetry, standardChapters: 150, abbreviations: ['psa', 'ps', 'psalm', 'pslm', 'pss']),
  CanonicalBookInfo(number: 20, name: 'Proverbs', abbrev: 'Pro', testament: BookTestament.oldTestament, category: BibleBookCategory.poetry, standardChapters: 31, abbreviations: ['pro', 'prov', 'prv', 'pr']),
  CanonicalBookInfo(number: 21, name: 'Ecclesiastes', abbrev: 'Ecc', testament: BookTestament.oldTestament, category: BibleBookCategory.poetry, standardChapters: 12, abbreviations: ['ecc', 'eccl', 'ec', 'qoh']),
  CanonicalBookInfo(number: 22, name: 'Song of Solomon', abbrev: 'Sng', testament: BookTestament.oldTestament, category: BibleBookCategory.poetry, standardChapters: 8, abbreviations: ['sng', 'song', 'sos', 'cant', 'canticles', 'song of songs']),
  CanonicalBookInfo(number: 23, name: 'Isaiah', abbrev: 'Isa', testament: BookTestament.oldTestament, category: BibleBookCategory.majorProphets, standardChapters: 66, abbreviations: ['isa', 'is']),
  CanonicalBookInfo(number: 24, name: 'Jeremiah', abbrev: 'Jer', testament: BookTestament.oldTestament, category: BibleBookCategory.majorProphets, standardChapters: 52, abbreviations: ['jer', 'je', 'jr']),
  CanonicalBookInfo(number: 25, name: 'Lamentations', abbrev: 'Lam', testament: BookTestament.oldTestament, category: BibleBookCategory.majorProphets, standardChapters: 5, abbreviations: ['lam', 'la']),
  CanonicalBookInfo(number: 26, name: 'Ezekiel', abbrev: 'Ezk', testament: BookTestament.oldTestament, category: BibleBookCategory.majorProphets, standardChapters: 48, abbreviations: ['ezk', 'ezek', 'eze']),
  CanonicalBookInfo(number: 27, name: 'Daniel', abbrev: 'Dan', testament: BookTestament.oldTestament, category: BibleBookCategory.majorProphets, standardChapters: 12, abbreviations: ['dan', 'da', 'dn']),
  CanonicalBookInfo(number: 28, name: 'Hosea', abbrev: 'Hos', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 14, abbreviations: ['hos', 'ho']),
  CanonicalBookInfo(number: 29, name: 'Joel', abbrev: 'Jol', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 3, abbreviations: ['jol', 'joel', 'jl']),
  CanonicalBookInfo(number: 30, name: 'Amos', abbrev: 'Amo', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 9, abbreviations: ['amo', 'am']),
  CanonicalBookInfo(number: 31, name: 'Obadiah', abbrev: 'Oba', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 1, abbreviations: ['oba', 'obad', 'ob']),
  CanonicalBookInfo(number: 32, name: 'Jonah', abbrev: 'Jon', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 4, abbreviations: ['jon', 'jnh']),
  CanonicalBookInfo(number: 33, name: 'Micah', abbrev: 'Mic', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 7, abbreviations: ['mic', 'mc']),
  CanonicalBookInfo(number: 34, name: 'Nahum', abbrev: 'Nah', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 3, abbreviations: ['nam', 'nah', 'na']),
  CanonicalBookInfo(number: 35, name: 'Habakkuk', abbrev: 'Hab', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 3, abbreviations: ['hab', 'hb']),
  CanonicalBookInfo(number: 36, name: 'Zephaniah', abbrev: 'Zep', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 3, abbreviations: ['zep', 'zeph', 'zp']),
  CanonicalBookInfo(number: 37, name: 'Haggai', abbrev: 'Hag', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 2, abbreviations: ['hag', 'hg']),
  CanonicalBookInfo(number: 38, name: 'Zechariah', abbrev: 'Zec', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 14, abbreviations: ['zec', 'zech', 'zc']),
  CanonicalBookInfo(number: 39, name: 'Malachi', abbrev: 'Mal', testament: BookTestament.oldTestament, category: BibleBookCategory.minorProphets, standardChapters: 4, abbreviations: ['mal', 'ml']),

  // New Testament (40 - 66)
  CanonicalBookInfo(number: 40, name: 'Matthew', abbrev: 'Mat', testament: BookTestament.newTestament, category: BibleBookCategory.gospels, standardChapters: 28, abbreviations: ['mat', 'matt', 'mt']),
  CanonicalBookInfo(number: 41, name: 'Mark', abbrev: 'Mrk', testament: BookTestament.newTestament, category: BibleBookCategory.gospels, standardChapters: 16, abbreviations: ['mrk', 'mark', 'mk', 'mr']),
  CanonicalBookInfo(number: 42, name: 'Luke', abbrev: 'Luk', testament: BookTestament.newTestament, category: BibleBookCategory.gospels, standardChapters: 24, abbreviations: ['luk', 'luke', 'lk']),
  CanonicalBookInfo(number: 43, name: 'John', abbrev: 'Jhn', testament: BookTestament.newTestament, category: BibleBookCategory.gospels, standardChapters: 21, abbreviations: ['jhn', 'john', 'jn', 'joh']),
  CanonicalBookInfo(number: 44, name: 'Acts', abbrev: 'Act', testament: BookTestament.newTestament, category: BibleBookCategory.acts, standardChapters: 28, abbreviations: ['act', 'acts', 'ac']),
  CanonicalBookInfo(number: 45, name: 'Romans', abbrev: 'Rom', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 16, abbreviations: ['rom', 'ro', 'rm']),
  CanonicalBookInfo(number: 46, name: '1 Corinthians', abbrev: '1Co', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 16, abbreviations: ['1cor', '1co', '1 cor']),
  CanonicalBookInfo(number: 47, name: '2 Corinthians', abbrev: '2Co', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 13, abbreviations: ['2cor', '2co', '2 cor']),
  CanonicalBookInfo(number: 48, name: 'Galatians', abbrev: 'Gal', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 6, abbreviations: ['gal', 'ga']),
  CanonicalBookInfo(number: 49, name: 'Ephesians', abbrev: 'Eph', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 6, abbreviations: ['eph', 'ephes']),
  CanonicalBookInfo(number: 50, name: 'Philippians', abbrev: 'Php', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 4, abbreviations: ['php', 'phil', 'pp']),
  CanonicalBookInfo(number: 51, name: 'Colossians', abbrev: 'Col', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 4, abbreviations: ['col', 'co']),
  CanonicalBookInfo(number: 52, name: '1 Thessalonians', abbrev: '1Th', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 5, abbreviations: ['1thess', '1th', '1 thess', '1thes']),
  CanonicalBookInfo(number: 53, name: '2 Thessalonians', abbrev: '2Th', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 3, abbreviations: ['2thess', '2th', '2 thess', '2thes']),
  CanonicalBookInfo(number: 54, name: '1 Timothy', abbrev: '1Ti', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 6, abbreviations: ['1tim', '1ti', '1 tim', '1tm']),
  CanonicalBookInfo(number: 55, name: '2 Timothy', abbrev: '2Ti', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 4, abbreviations: ['2tim', '2ti', '2 tim', '2tm']),
  CanonicalBookInfo(number: 56, name: 'Titus', abbrev: 'Tit', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 3, abbreviations: ['tit', 'ti']),
  CanonicalBookInfo(number: 57, name: 'Philemon', abbrev: 'Phm', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 1, abbreviations: ['phm', 'phlm', 'philem', 'pm']),
  CanonicalBookInfo(number: 58, name: 'Hebrews', abbrev: 'Heb', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 13, abbreviations: ['heb', 'he']),
  CanonicalBookInfo(number: 59, name: 'James', abbrev: 'Jas', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 5, abbreviations: ['jas', 'jam', 'jm']),
  CanonicalBookInfo(number: 60, name: '1 Peter', abbrev: '1Pe', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 5, abbreviations: ['1pet', '1pe', '1pt', '1p', '1 pet']),
  CanonicalBookInfo(number: 61, name: '2 Peter', abbrev: '2Pe', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 3, abbreviations: ['2pet', '2pe', '2pt', '2p', '2 pet']),
  CanonicalBookInfo(number: 62, name: '1 John', abbrev: '1Jn', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 5, abbreviations: ['1jn', '1jhn', '1jo', '1 john', '1j']),
  CanonicalBookInfo(number: 63, name: '2 John', abbrev: '2Jn', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 1, abbreviations: ['2jn', '2jhn', '2jo', '2 john', '2j']),
  CanonicalBookInfo(number: 64, name: '3 John', abbrev: '3Jn', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 1, abbreviations: ['3jn', '3jhn', '3jo', '3 john', '3j']),
  CanonicalBookInfo(number: 65, name: 'Jude', abbrev: 'Jud', testament: BookTestament.newTestament, category: BibleBookCategory.epistles, standardChapters: 1, abbreviations: ['jud', 'jude', 'jd']),
  CanonicalBookInfo(number: 66, name: 'Revelation', abbrev: 'Rev', testament: BookTestament.newTestament, category: BibleBookCategory.revelation, standardChapters: 22, abbreviations: ['rev', 're', 'rv', 'apoc']),

  // Deuterocanonical / Apocrypha (67 - 81)
  CanonicalBookInfo(number: 67, name: '1 Esdras', abbrev: '1Es', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 9, abbreviations: ['1esd', '1 esd']),
  CanonicalBookInfo(number: 68, name: '2 Esdras', abbrev: '2Es', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 16, abbreviations: ['2esd', '2 esd']),
  CanonicalBookInfo(number: 69, name: 'Tobit', abbrev: 'Tob', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 14, abbreviations: ['tob', 'tb']),
  CanonicalBookInfo(number: 70, name: 'Judith', abbrev: 'Jdt', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 16, abbreviations: ['jdt', 'jth', 'jdth']),
  CanonicalBookInfo(number: 71, name: 'Esther (Greek)', abbrev: 'Esg', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 16, abbreviations: ['esg', 'rest of esther', 'add esth']),
  CanonicalBookInfo(number: 72, name: 'Wisdom of Solomon', abbrev: 'Wis', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 19, abbreviations: ['wis', 'ws', 'wisdom']),
  CanonicalBookInfo(number: 73, name: 'Ecclesiasticus (Sira)', abbrev: 'Sir', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 51, abbreviations: ['sir', 'sirach', 'ecclus', 'ben sira']),
  CanonicalBookInfo(number: 74, name: 'Baruch', abbrev: 'Bar', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 6, abbreviations: ['bar', 'br']),
  CanonicalBookInfo(number: 75, name: 'Epistle of Jeremiah', abbrev: 'EpJ', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 1, abbreviations: ['epjer', 'lje', 'letter of jeremiah']),
  CanonicalBookInfo(number: 76, name: 'Prayer of Azariah', abbrev: 'Aza', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 1, abbreviations: ['aza', 'pr az', 'song of three']),
  CanonicalBookInfo(number: 77, name: 'Susanna', abbrev: 'Sus', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 1, abbreviations: ['sus']),
  CanonicalBookInfo(number: 78, name: 'Bel and the Dragon', abbrev: 'Bel', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 1, abbreviations: ['bel']),
  CanonicalBookInfo(number: 79, name: 'Prayer of Manasseh', abbrev: 'Man', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 1, abbreviations: ['man', 'pr man']),
  CanonicalBookInfo(number: 80, name: '1 Maccabees', abbrev: '1Ma', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 16, abbreviations: ['1mac', '1macc', '1ma', '1 macc']),
  CanonicalBookInfo(number: 81, name: '2 Maccabees', abbrev: '2Ma', testament: BookTestament.apocrypha, category: BibleBookCategory.apocrypha, standardChapters: 15, abbreviations: ['2mac', '2macc', '2ma', '2 macc']),
];

final Map<String, CanonicalBookInfo> kCanonicalBookByName = {
  for (final book in kCanonicalBooks) book.name: book,
};

final Map<int, CanonicalBookInfo> kCanonicalBookByNumber = {
  for (final book in kCanonicalBooks) book.number: book,
};
