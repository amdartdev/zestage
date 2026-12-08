import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/importers/song_parsers.dart';
import 'package:zestage/data/importers/universal_song_importer.dart';
import 'package:zestage/data/importers/vpc_importer.dart';
import 'package:zestage/domain/models/song_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BibleService bibleService;
  late Directory tempDir;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = BibleService();
    await bibleService.initialize(database: db, connectRepository: false);
    tempDir = await Directory.systemTemp.createTemp('zestage_songs_test_');
  });

  tearDown(() async {
    db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('ChordProParser & ChordPro Export', () {
    test('parses directives, sections, and preserves inline [Chord] tags', () {
      const cho = '''
{title: Amazing Grace}
{artist: John Newton}
{key: G}
{ccli: 22025}
{copyright: Public Domain}

{start_of_verse: Verse 1}
[G]Amazing grace how [C]sweet the [G]sound
That saved a wretch like [D]me
{end_of_verse}

{start_of_chorus}
My [G]chains are gone, I've [C]been set [G]free
{end_of_chorus}
''';

      final song = ChordProParser.parse(cho);
      expect(song.title, equals('Amazing Grace'));
      expect(song.author, equals('John Newton'));
      expect(song.musicalKey, equals('G'));
      expect(song.ccliNumber, equals('22025'));
      expect(song.verses.length, equals(2));
      expect(song.verses[0].tag, equals('V1'));
      expect(song.verses[0].rawLyrics, contains('[G]Amazing grace'));
      expect(song.verses[0].cleanLyrics, contains('Amazing grace'));
      expect(song.verses[1].tag, equals('C'));

      final exported = ZestageSongFormat.encodeChordPro(song);
      expect(exported, contains('{title: Amazing Grace}'));
      expect(exported, contains('{start_of_chorus: Chorus}'));
      expect(exported, contains('[G]Amazing grace'));
    });
  });

  group('OpenLyricsParser', () {
    test('parses OpenLyrics XML metadata, verses, <br/>, and <chord/> tags', () {
      const xml = '''
<?xml version="1.0" encoding="utf-8"?>
<song xmlns="http://openlyrics.info/namespace/2009/song" version="0.8">
  <properties>
    <titles><title>How Great Thou Art</title></titles>
    <authors><author>Carl Boberg</author></authors>
    <copyright>Public Domain</copyright>
    <ccliNo>14181</ccliNo>
    <key>Bb</key>
  </properties>
  <lyrics>
    <verse name="v1">
      <lines><chord name="Bb"/>O Lord my God, when I in awesome wonder<br/>Consider all the worlds Thy hands have made</lines>
    </verse>
    <verse name="c1">
      <lines>Then sings my soul, my Saviour God to Thee</lines>
    </verse>
  </lyrics>
</song>
''';

      final song = OpenLyricsParser.parse(xml);
      expect(song.title, equals('How Great Thou Art'));
      expect(song.author, equals('Carl Boberg'));
      expect(song.ccliNumber, equals('14181'));
      expect(song.musicalKey, equals('Bb'));
      expect(song.verses.length, equals(2));
      expect(song.verses[0].tag, equals('V1'));
      expect(song.verses[0].rawLyrics, contains('[Bb]O Lord my God'));
      expect(song.verses[0].rawLyrics, contains('\nConsider all'));
      expect(song.verses[1].tag, equals('C1'));
      expect(song.verses[1].label, equals('Chorus 1'));
    });
  });

  group('PlainTextSongParser (SongSelect / Plain Text)', () {
    test('parses metadata headers, Verse/Chorus sections, and CCLI number', () {
      const txt = '''
Title: 10,000 Reasons
Author: Matt Redman
Key: G
CCLI Song # 6016351

Chorus
Bless the Lord O my soul
O my soul

Verse 1
The sun comes up
It's a new day dawning
''';

      final song = PlainTextSongParser.parse(txt);
      expect(song.title, equals('10,000 Reasons'));
      expect(song.author, equals('Matt Redman'));
      expect(song.musicalKey, equals('G'));
      expect(song.ccliNumber, equals('6016351'));
      expect(song.verses.length, equals(2));
      expect(song.verses[0].tag, equals('C'));
      expect(song.verses[1].tag, equals('V1'));
    });
  });

  group('UniversalSongImporter, Open Collections & SQLite CRUD', () {
    test('exports and re-imports .zsongs ZIP collection losslessly', () async {
      final collection = SongBookCollection(
        id: 'sb_sunday',
        abbreviation: 'SUN',
        title: 'Sunday Worship',
        songs: const [
          SongItem(
            id: 's1',
            number: 1,
            title: 'Holy Forever',
            author: 'Chris Tomlin',
            copyright: '2022',
            musicalKey: 'Db',
            verses: [
              SongVerseItem(
                id: 'v1',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: '[Db]A thousand generations falling down in worship',
              ),
            ],
          ),
        ],
      );

      final zsongsFile = File(p.join(tempDir.path, 'sunday.zsongs'));
      await UniversalSongImporter.exportCollectionToFile(
        collection: collection,
        targetFile: zsongsFile,
      );
      expect(zsongsFile.existsSync(), isTrue);

      final res = await UniversalSongImporter.importFiles(
        files: [zsongsFile],
        database: db,
        bibleService: bibleService,
      );
      expect(res.success, isTrue);
      expect(res.format, equals(DetectedSongFormat.zestageBundle));
      expect(res.importedCount, equals(1));

      final books = db.listSongBooks();
      expect(books.any((b) => b.title == 'Sunday Worship'), isTrue);

      final found = db.searchSongs('Holy Forever');
      expect(found.length, equals(1));
      expect(found.first.musicalKey, equals('Db'));
      expect(found.first.dbId, isNotNull);
    });

    test('imports batch .zip of mixed .cho and .txt files and honors duplicate policy', () async {
      final archive = Archive()
        ..addFile(
          ArchiveFile(
            'grace.cho',
            utf8.encode('{title: Grace Song}\n[G]Grace abounds').length,
            utf8.encode('{title: Grace Song}\n[G]Grace abounds'),
          ),
        )
        ..addFile(
          ArchiveFile(
            'joy.txt',
            utf8.encode('Title: Joy Song\n\nVerse 1\nJoy to the world').length,
            utf8.encode('Title: Joy Song\n\nVerse 1\nJoy to the world'),
          ),
        );
      final zipFile = File(p.join(tempDir.path, 'worship_pack.zip'));
      await zipFile.writeAsBytes(ZipEncoder().encode(archive));

      final first = await UniversalSongImporter.importFiles(
        files: [zipFile],
        database: db,
        bibleService: bibleService,
        newSongbookTitle: 'Youth Pack',
      );
      expect(first.success, isTrue);
      expect(first.importedCount, equals(2));

      // Re-import with skip policy
      final skipped = await UniversalSongImporter.importFiles(
        files: [zipFile],
        database: db,
        bibleService: bibleService,
        targetSongbookId: first.songbookId,
        duplicatePolicy: DuplicateSongPolicy.skip,
      );
      expect(skipped.importedCount, equals(0));
      expect(skipped.skippedCount, equals(2));
      expect(db.getSongsInBook(first.songbookId).length, equals(2));
    });

    test('imports OpenLP .sqlite database directly', () async {
      final openLpPath = p.join(tempDir.path, 'openlp_songs.sqlite');
      final openLpDb = sqlite3.open(openLpPath);
      openLpDb.execute('''
        CREATE TABLE songs (
          id INTEGER PRIMARY KEY,
          title TEXT,
          lyrics TEXT,
          copyright TEXT,
          ccli_number TEXT
        );
      ''');
      openLpDb.execute('''
        INSERT INTO songs (id, title, lyrics, copyright, ccli_number)
        VALUES (1, 'Be Thou My Vision', '<lyrics><verse name="v1"><lines>Be Thou my vision O Lord of my heart</lines></verse></lyrics>', 'Public Domain', '30639');
      ''');
      openLpDb.close();

      final res = await UniversalSongImporter.importFiles(
        files: [File(openLpPath)],
        database: db,
        bibleService: bibleService,
      );
      expect(res.success, isTrue);
      expect(res.format, equals(DetectedSongFormat.openLpSqlite));
      expect(res.importedCount, equals(1));
      expect(db.searchSongs('Vision').first.title, equals('Be Thou My Vision'));
    });

    test('returns clear error message for password-encrypted .vpc archives', () async {
      // Minimal ZIP local file header with general-purpose bit 0 (encrypted) set
      final fakeEncryptedVpc = File(p.join(tempDir.path, 'locked.vpc'));
      await fakeEncryptedVpc.writeAsBytes([
        0x50, 0x4B, 0x03, 0x04, // PK\x03\x04
        0x14, 0x00, // version
        0x01, 0x00, // general purpose bit flag (bit 0 = encrypted)
        0x00, 0x00,
      ]);

      final res = await VpcImporter.importFile(
        file: fakeEncryptedVpc,
        database: db,
        bibleService: bibleService,
      );
      expect(res.success, isFalse);
      expect(res.errorMessage, contains('password-protected'));
    });

    test('upsertSong and deleteSong keep FTS5 search index synchronized', () {
      db.upsertSongBook(
        id: 'sb_custom',
        abbreviation: 'CUS',
        title: 'Custom Songs',
      );
      final id = db.upsertSong(
        songbookId: 'sb_custom',
        song: const SongItem(
          id: 'new_1',
          title: 'Way Maker',
          author: 'Sinach',
          copyright: '2015',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'C',
              label: 'Chorus',
              rawLyrics: 'Way maker miracle worker promise keeper',
            ),
          ],
        ),
      );
      expect(id, greaterThan(0));
      expect(db.searchSongs('miracle worker').length, equals(1));

      expect(db.deleteSong(id), isTrue);
      expect(db.searchSongs('miracle worker'), isEmpty);
    });
  });
}
