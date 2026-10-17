import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../domain/models/bible_models.dart';

/// Manages physical Bible files on disk, following the VideoPsalm design
/// where verse contents reside in dedicated files rather than the database.
class BibleService extends ChangeNotifier {
  final List<BibleVersion> _installedVersions = [];
  BibleVersion? _activeVersion;
  Directory? _biblesDir;

  List<BibleVersion> get installedVersions => List.unmodifiable(_installedVersions);
  BibleVersion? get activeVersion => _activeVersion;

  /// Initializes the Bible file service and loads all available physical Bible files.
  Future<void> initialize({Directory? customDirectory}) async {
    if (customDirectory != null) {
      _biblesDir = customDirectory;
    } else {
      try {
        final docDir = await getApplicationSupportDirectory();
        _biblesDir = Directory(p.join(docDir.path, 'bibles'));
      } catch (_) {
        // Fallback for tests or environments without path_provider
        _biblesDir = Directory(p.join(Directory.current.path, '.zestage_bibles'));
      }
    }

    if (!_biblesDir!.existsSync()) {
      _biblesDir!.createSync(recursive: true);
    }

    await _scanAndLoadBibleFiles();

    // If no physical Bibles exist yet, seed the default KJV physical file
    if (_installedVersions.isEmpty) {
      final seededKjv = _createSeedKjvBible();
      await saveBibleVersion(seededKjv);
    }

    if (_installedVersions.isNotEmpty) {
      _activeVersion = _installedVersions.first;
    }
    notifyListeners();
  }

  void setActiveVersion(String versionId) {
    final found = _installedVersions.firstWhere(
      (v) => v.id == versionId,
      orElse: () => _installedVersions.first,
    );
    if (_activeVersion?.id != found.id) {
      _activeVersion = found;
      notifyListeners();
    }
  }

  /// Scans the physical `bibles/` directory for `.json` Bible files.
  Future<void> _scanAndLoadBibleFiles() async {
    _installedVersions.clear();
    if (_biblesDir == null || !_biblesDir!.existsSync()) return;

    final files = _biblesDir!.listSync().whereType<File>();
    for (final file in files) {
      if (file.path.endsWith('.json')) {
        try {
          final content = await file.readAsString();
          final version = BibleVersion.fromRawJson(content, filePath: file.path);
          _installedVersions.add(version);
        } catch (e) {
          debugPrint('Error loading Bible file ${file.path}: $e');
        }
      }
    }
  }

  /// Saves a Bible version as a physical `.json` file on disk.
  Future<BibleVersion> saveBibleVersion(BibleVersion version) async {
    final fileName = '${version.abbreviation.toLowerCase().replaceAll(' ', '_')}.json';
    final targetFile = File(p.join(_biblesDir!.path, fileName));
    final rawJson = version.toRawJson();
    await targetFile.writeAsString(rawJson);

    final updatedVersion = BibleVersion(
      id: version.id,
      abbreviation: version.abbreviation,
      name: version.name,
      language: version.language,
      copyright: version.copyright,
      filePath: targetFile.path,
      books: version.books,
    );

    final idx = _installedVersions.indexWhere((v) => v.id == version.id);
    if (idx >= 0) {
      _installedVersions[idx] = updatedVersion;
    } else {
      _installedVersions.add(updatedVersion);
    }

    if (_activeVersion == null || _activeVersion?.id == version.id) {
      _activeVersion = updatedVersion;
    }
    notifyListeners();
    return updatedVersion;
  }

  /// Fast instant verse lookup from the active physical Bible file.
  BibleVerseItem? getVerse(int bookNumber, int chapter, int verse) {
    return _activeVersion?.getVerse(bookNumber, chapter, verse);
  }

  /// Multi-verse range lookup (e.g. John 3:16-18) from the physical Bible file.
  List<BibleVerseItem> getVerseRange(
    int bookNumber,
    int chapter,
    int startVerse,
    int endVerse,
  ) {
    return _activeVersion?.getVerseRange(bookNumber, chapter, startVerse, endVerse) ?? [];
  }

  /// Searches verses in the active Bible version file.
  List<BibleVerseItem> searchVerses(String query, {int limit = 50}) {
    if (_activeVersion == null) return [];
    return _activeVersion!.searchVerses(query, limit: limit);
  }

  /// Creates a seed KJV Bible containing complete celebrated chapters and key scriptures.
  BibleVersion _createSeedKjvBible() {
    return BibleVersion(
      id: 'kjv',
      abbreviation: 'KJV',
      name: 'King James Version',
      language: 'en',
      copyright: 'Public Domain',
      books: [
        BibleBookData(
          bookNumber: 1,
          name: 'Genesis',
          abbreviation: 'Gen',
          chapters: {
            1: {
              1: 'In the beginning God created the heaven and the earth.',
              2: 'And the earth was without form, and void; and darkness was upon the face of the deep. And the Spirit of God moved upon the face of the waters.',
              3: 'And God said, Let there be light: and there was light.',
              4: 'And God saw the light, that it was good: and God divided the light from the darkness.',
              5: 'And God called the light Day, and the darkness he called Night. And the evening and the morning were the first day.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 19,
          name: 'Psalms',
          abbreviation: 'Psa',
          chapters: {
            23: {
              1: 'The LORD is my shepherd; I shall not want.',
              2: 'He maketh me to lie down in green pastures: he leadeth me beside the still waters.',
              3: 'He restoreth my soul: he leadeth me in the paths of righteousness for his name\'s sake.',
              4: 'Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.',
              5: 'Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.',
              6: 'Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.',
            },
            100: {
              1: 'Make a joyful noise unto the LORD, all ye lands.',
              2: 'Serve the LORD with gladness: come before his presence with singing.',
              3: 'Know ye that the LORD he is God: it is he that hath made us, and not we ourselves; we are his people, and the sheep of his pasture.',
              4: 'Enter into his gates with thanksgiving, and into his courts with praise: be thankful unto him, and bless his name.',
              5: 'For the LORD is good; his mercy is everlasting; and his truth endureth to all generations.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 23,
          name: 'Isaiah',
          abbreviation: 'Isa',
          chapters: {
            40: {
              28: 'Hast thou not known? hast thou not heard, that the everlasting God, the LORD, the Creator of the ends of the earth, fainteth not, neither is weary? there is no searching of his understanding.',
              29: 'He giveth power to the faint; and to them that have no might he increaseth strength.',
              30: 'Even the youths shall faint and be weary, and the young men shall utterly fall:',
              31: 'But they that wait upon the LORD shall renew their strength; they shall mount up with wings as eagles; they shall run, and not be weary; and they shall walk, and not faint.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 43,
          name: 'John',
          abbreviation: 'Jhn',
          chapters: {
            1: {
              1: 'In the beginning was the Word, and the Word was with God, and the Word was God.',
              2: 'The same was in the beginning with God.',
              3: 'All things were made by him; and without him was not any thing made that was made.',
              4: 'In him was life; and the life was the light of men.',
              5: 'And the light shineth in darkness; and the darkness comprehended it not.',
              14: 'And the Word was made flesh, and dwelt among us, (and we beheld his glory, the glory as of the only begotten of the Father,) full of grace and truth.',
            },
            3: {
              16: 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
              17: 'For God sent not his Son into the world to condemn the world; but that the world through him might be saved.',
              18: 'He that believeth on him is not condemned: but he that believeth not is condemned already, because he hath not believed in the name of the only begotten Son of God.',
            },
            14: {
              1: 'Let not your heart be troubled: ye believe in God, believe also in me.',
              6: 'Jesus saith unto him, I am the way, the truth, and the life: no man cometh unto the Father, but by me.',
              27: 'Peace I leave with you, my peace I give unto you: not as the world giveth, give I unto you. Let not your heart be troubled, neither let it be afraid.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 45,
          name: 'Romans',
          abbreviation: 'Rom',
          chapters: {
            8: {
              28: 'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.',
              31: 'What shall we then say to these things? If God be for us, who can be against us?',
              38: 'For I am persuaded, that neither death, nor life, nor angels, nor principalities, nor powers, nor things present, nor things to come,',
              39: 'Nor height, nor depth, nor any other creature, shall be able to separate us from the love of God, which is in Christ Jesus our Lord.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 46,
          name: '1 Corinthians',
          abbreviation: '1Co',
          chapters: {
            13: {
              1: 'Though I speak with the tongues of men and of angels, and have not charity, I am become as sounding brass, or a tinkling cymbal.',
              4: 'Charity suffereth long, and is kind; charity envieth not; charity vaunteth not itself, is not puffed up,',
              7: 'Beareth all things, believeth all things, hopeth all things, endureth all things.',
              8: 'Charity never faileth: but whether there be prophecies, they shall fail; whether there be tongues, they shall cease; whether there be knowledge, it shall vanish away.',
              13: 'And now abideth faith, hope, charity, these three; but the greatest of these is charity.',
            },
          },
        ),
        BibleBookData(
          bookNumber: 66,
          name: 'Revelation',
          abbreviation: 'Rev',
          chapters: {
            21: {
              1: 'And I saw a new heaven and a new earth: for the first heaven and the first earth were passed away; and there was no more sea.',
              4: 'And God shall wipe away all tears from their eyes; and there shall be no more death, neither sorrow, nor crying, neither shall there be any more pain: for the former things are passed away.',
            },
          },
        ),
      ],
    );
  }
}
