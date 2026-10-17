import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/config/app_branding.dart';
import '../../domain/models/bible_models.dart';
import '../../domain/models/song_models.dart';
import 'bible_service.dart';

/// Relational & FTS5 Database Engine for Zestage.
///
/// NOTE (Architectural Decision): Per VideoPsalm specifications and user requirements,
/// Bible verse contents are NOT stored in this database. Each Bible version resides
/// in a physical file managed by [BibleService]. The database holds the Bible
/// catalog/metadata, Songbooks, Songs, Stanzas, and the FTS5 song search index.
class AppDatabase {
  final Database _db;

  AppDatabase._(this._db) {
    _createTables();
  }

  /// Opens or creates the disk-backed database at the application support path.
  static Future<AppDatabase> openDiskDatabase({String? customPath}) async {
    String dbPath;
    if (customPath != null) {
      dbPath = customPath;
    } else {
      try {
        final supportDir = await getApplicationSupportDirectory();
        final dbDir = Directory(supportDir.path);
        if (!dbDir.existsSync()) dbDir.createSync(recursive: true);
        dbPath = p.join(supportDir.path, AppBranding.databaseFileName);
      } catch (_) {
        dbPath = p.join(Directory.current.path, AppBranding.databaseFileName);
      }
    }

    final db = sqlite3.open(dbPath);
    return AppDatabase._(db);
  }

  /// Opens an in-memory SQLite3 database (ideal for unit testing and benchmarks).
  factory AppDatabase.inMemory() {
    final db = sqlite3.openInMemory();
    return AppDatabase._(db);
  }

  void close() {
    _db.dispose();
  }

  void _createTables() {
    _db.execute('''
      PRAGMA foreign_keys = ON;
      PRAGMA journal_mode = WAL;

      -- Bible Catalog Table (Stores metadata only; verse contents remain in physical files)
      CREATE TABLE IF NOT EXISTS bibles (
          id TEXT PRIMARY KEY,
          abbreviation TEXT NOT NULL,
          name TEXT NOT NULL,
          language TEXT NOT NULL DEFAULT 'en',
          copyright TEXT,
          file_path TEXT NOT NULL,
          verse_count INTEGER DEFAULT 0,
          updated_at INTEGER NOT NULL
      );

      -- Songbooks Table
      CREATE TABLE IF NOT EXISTS songbooks (
          id TEXT PRIMARY KEY,
          abbreviation TEXT NOT NULL,
          title TEXT NOT NULL,
          description TEXT,
          author TEXT,
          copyright TEXT,
          source_file TEXT,
          updated_at INTEGER NOT NULL
      );

      -- Songs Table
      CREATE TABLE IF NOT EXISTS songs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          songbook_id TEXT NOT NULL REFERENCES songbooks(id) ON DELETE CASCADE,
          song_number INTEGER,
          title TEXT NOT NULL,
          alias TEXT,
          author TEXT,
          composer TEXT,
          copyright TEXT,
          ccli_number TEXT,
          tonality TEXT,
          capo INTEGER DEFAULT 0,
          transposition INTEGER DEFAULT 0,
          tempo TEXT,
          time_signature TEXT,
          verse_order TEXT,
          search_lyrics_flat TEXT NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_songs_songbook ON songs(songbook_id);
      CREATE INDEX IF NOT EXISTS idx_songs_number ON songs(song_number);

      -- Song Verses / Stanzas Table
      CREATE TABLE IF NOT EXISTS song_verses (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          song_id INTEGER NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
          sequence_index INTEGER NOT NULL,
          tag_type TEXT NOT NULL,
          tag_number INTEGER DEFAULT 1,
          raw_lyrics TEXT NOT NULL,
          custom_header TEXT,
          custom_footer TEXT
      );

      CREATE INDEX IF NOT EXISTS idx_song_verses_song ON song_verses(song_id, sequence_index);

      -- FTS5 Full-Text Search Virtual Table for Songs (<2ms searches)
      CREATE VIRTUAL TABLE IF NOT EXISTS fts_songs USING fts5(
          title,
          alias,
          search_lyrics_flat,
          author,
          ccli_number,
          content='songs',
          content_rowid='id',
          tokenize='porter unicode61 remove_diacritics 1'
      );

      -- Automated FTS5 synchronization triggers
      CREATE TRIGGER IF NOT EXISTS songs_ai AFTER INSERT ON songs BEGIN
        INSERT INTO fts_songs(rowid, title, alias, search_lyrics_flat, author, ccli_number)
        VALUES (new.id, new.title, new.alias, new.search_lyrics_flat, new.author, new.ccli_number);
      END;

      CREATE TRIGGER IF NOT EXISTS songs_ad AFTER DELETE ON songs BEGIN
        INSERT INTO fts_songs(fts_songs, rowid, title, alias, search_lyrics_flat, author, ccli_number)
        VALUES ('delete', old.id, old.title, old.alias, old.search_lyrics_flat, old.author, old.ccli_number);
      END;

      CREATE TRIGGER IF NOT EXISTS songs_au AFTER UPDATE ON songs BEGIN
        INSERT INTO fts_songs(fts_songs, rowid, title, alias, search_lyrics_flat, author, ccli_number)
        VALUES ('delete', old.id, old.title, old.alias, old.search_lyrics_flat, old.author, old.ccli_number);
        INSERT INTO fts_songs(rowid, title, alias, search_lyrics_flat, author, ccli_number)
        VALUES (new.id, new.title, new.alias, new.search_lyrics_flat, new.author, new.ccli_number);
      END;

      -- Service Schedules / Playlists
      CREATE TABLE IF NOT EXISTS service_schedules (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS service_schedule_items (
          id TEXT PRIMARY KEY,
          schedule_id TEXT NOT NULL REFERENCES service_schedules(id) ON DELETE CASCADE,
          sequence_index INTEGER NOT NULL,
          category TEXT NOT NULL,
          title TEXT NOT NULL,
          subtitle TEXT,
          payload_json TEXT NOT NULL
      );
    ''');
  }

  /// Syncs Bible version metadata into the database catalog.
  void registerBibleMetadata(BibleVersion bible) {
    _db.execute(
      '''
      INSERT INTO bibles (id, abbreviation, name, language, copyright, file_path, verse_count, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        abbreviation = excluded.abbreviation,
        name = excluded.name,
        file_path = excluded.file_path,
        verse_count = excluded.verse_count,
        updated_at = excluded.updated_at;
      ''',
      [
        bible.id,
        bible.abbreviation,
        bible.name,
        bible.language,
        bible.copyright,
        bible.filePath,
        bible.totalVerses,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  /// Batch inserts a SongBook and all of its Songs & Stanzas in a single atomic transaction.
  void insertSongBook({
    required String id,
    required String abbreviation,
    required String title,
    String? description,
    String? author,
    String? copyright,
    String? sourceFile,
    required List<SongItem> songs,
  }) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      _db.execute(
        '''
        INSERT OR REPLACE INTO songbooks (id, abbreviation, title, description, author, copyright, source_file, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [
          id,
          abbreviation,
          title,
          description,
          author,
          copyright,
          sourceFile,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );

      final insertSongStmt = _db.prepare(
        '''
        INSERT INTO songs (
          songbook_id, song_number, title, alias, author, composer, copyright, ccli_number,
          tonality, capo, transposition, tempo, time_signature, verse_order, search_lyrics_flat
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
      );

      final insertVerseStmt = _db.prepare(
        '''
        INSERT INTO song_verses (
          song_id, sequence_index, tag_type, tag_number, raw_lyrics, custom_header, custom_footer
        ) VALUES (?, ?, ?, ?, ?, ?, ?);
        ''',
      );

      for (final song in songs) {
        final flatLyrics = song.verses
            .map((v) => v.cleanLyrics)
            .join('\n\n');

        insertSongStmt.execute([
          id,
          song.number,
          song.title,
          null,
          song.author,
          null,
          song.copyright,
          song.ccliNumber,
          song.musicalKey,
          0,
          0,
          null,
          null,
          null,
          flatLyrics,
        ]);

        final songId = _db.lastInsertRowId;
        for (var i = 0; i < song.verses.length; i++) {
          final v = song.verses[i];
          insertVerseStmt.execute([
            songId,
            i,
            v.tag,
            1,
            v.rawLyrics,
            null,
            null,
          ]);
        }
      }

      insertSongStmt.dispose();
      insertVerseStmt.dispose();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Instant <2ms song search using FTS5 BM25 ranking or song number lookup.
  List<SongItem> searchSongs(String query, {int limit = 50}) {
    final q = query.trim();

    // 1. Song Number Shortcut (#12 or 12)
    final numMatch = RegExp(r'^#?(\d+)$').firstMatch(q);
    if (numMatch != null) {
      final songNum = int.tryParse(numMatch.group(1)!);
      if (songNum != null) {
        final rows = _db.select(
          '''
          SELECT id, song_number, title, author, copyright, ccli_number, tonality
          FROM songs WHERE song_number = ? LIMIT ?;
          ''',
          [songNum, limit],
        );
        return _hydrateSongs(rows);
      }
    }

    // 2. Empty query: return most recent songs
    if (q.isEmpty) {
      final rows = _db.select(
        '''
        SELECT id, song_number, title, author, copyright, ccli_number, tonality
        FROM songs ORDER BY id ASC LIMIT ?;
        ''',
        [limit],
      );
      return _hydrateSongs(rows);
    }

    // 3. FTS5 Prefix/Phrase Query with BM25 Ranking
    try {
      final tokens = q
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .map((t) => '$t*')
          .join(' AND ');

      if (tokens.isNotEmpty) {
        final rows = _db.select(
          '''
          SELECT s.id, s.song_number, s.title, s.author, s.copyright, s.ccli_number, s.tonality,
                 bm25(fts_songs) as rank
          FROM fts_songs
          JOIN songs s ON s.id = fts_songs.rowid
          WHERE fts_songs MATCH ?
          ORDER BY rank
          LIMIT ?;
          ''',
          [tokens, limit],
        );

        if (rows.isNotEmpty) {
          return _hydrateSongs(rows);
        }
      }
    } catch (e) {
      debugPrint('FTS5 query failed, falling back to LIKE: $e');
    }

    // 4. Fallback LIKE search
    final likePattern = '%$q%';
    final fallbackRows = _db.select(
      '''
      SELECT id, song_number, title, author, copyright, ccli_number, tonality
      FROM songs
      WHERE title LIKE ? OR author LIKE ? OR search_lyrics_flat LIKE ?
      ORDER BY id ASC LIMIT ?;
      ''',
      [likePattern, likePattern, likePattern, limit],
    );
    return _hydrateSongs(fallbackRows);
  }

  List<SongItem> _hydrateSongs(ResultSet rows) {
    if (rows.isEmpty) return [];

    final songs = <SongItem>[];
    final verseStmt = _db.prepare(
      '''
      SELECT id, tag_type, raw_lyrics
      FROM song_verses
      WHERE song_id = ?
      ORDER BY sequence_index ASC;
      ''',
    );

    for (final row in rows) {
      final songId = row['id'] as int;
      final verseRows = verseStmt.select([songId]);

      final verses = verseRows.map((vRow) {
        final tag = vRow['tag_type'] as String;
        return SongVerseItem(
          id: '${vRow['id']}',
          tag: tag,
          label: tag.startsWith('V') ? 'Verse ${tag.replaceFirst('V', '')}' : tag,
          rawLyrics: vRow['raw_lyrics'] as String,
        );
      }).toList();

      songs.add(
        SongItem(
          id: songId.toString(),
          number: row['song_number'] as int?,
          title: row['title'] as String,
          author: row['author'] as String? ?? 'Unknown',
          copyright: row['copyright'] as String? ?? 'Public Domain',
          ccliNumber: row['ccli_number'] as String?,
          musicalKey: row['tonality'] as String? ?? 'G',
          verses: verses,
        ),
      );
    }

    verseStmt.dispose();
    return songs;
  }

  /// Counts total songs in database.
  int get songCount {
    final result = _db.select('SELECT COUNT(*) as cnt FROM songs;');
    return result.first['cnt'] as int;
  }
}

/// Unified Library Repository combining the disk-backed SQLite database
/// (Songs, FTS5) with the physical file Bible engine ([BibleService]).
class LibraryRepository {
  final AppDatabase database;
  final BibleService bibleService;

  LibraryRepository({
    required this.database,
    required this.bibleService,
  }) {
    _seedDefaultSongbookIfEmpty();
  }

  void _seedDefaultSongbookIfEmpty() {
    if (database.songCount == 0) {
      database.insertSongBook(
        id: 'sb_default',
        abbreviation: 'Worship',
        title: 'Classic Hymns & Modern Worship',
        author: 'Public Domain & Community',
        copyright: 'Public Domain',
        songs: _sampleSongs,
      );
    }
  }

  List<SongItem> searchSongs(String query) {
    return database.searchSongs(query);
  }

  List<BibleVerseItem> searchVerses(String query) {
    return bibleService.searchVerses(query);
  }

  static final List<SongItem> _sampleSongs = [
    const SongItem(
      id: 'song_amazing_grace',
      number: 1,
      title: 'Amazing Grace',
      author: 'John Newton (1779)',
      copyright: 'Public Domain',
      ccliNumber: '22025',
      musicalKey: 'G',
      verses: [
        SongVerseItem(
          id: 'ag_v1',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics:
              '[G]Amazing [G7]grace! How [C]sweet the [G]sound\nThat saved a wretch like [D]me!\nI [G]once was [G7]lost, but [C]now am [G]found;\nWas [Em]blind, but [D]now I [G]see.',
        ),
        SongVerseItem(
          id: 'ag_v2',
          tag: 'V2',
          label: 'Verse 2',
          rawLyrics:
              '\'Twas [G]grace that [G7]taught my [C]heart to [G]fear,\nAnd grace my fears re[D]lieved;\nHow [G]precious [G7]did that [C]grace ap[G]pear\nThe [Em]hour I [D]first be[G]lieved!',
        ),
        SongVerseItem(
          id: 'ag_v3',
          tag: 'V3',
          label: 'Verse 3',
          rawLyrics:
              'When [G]we\'ve been [G7]there ten [C]thousand [G]years,\nBright shining as the [D]sun,\nWe\'ve [G]no less [G7]days to [C]sing God\'s [G]praise\nThan [Em]when we\'d [D]first be[G]gun.',
        ),
      ],
    ),
    const SongItem(
      id: 'song_be_thou_my_vision',
      number: 2,
      title: 'Be Thou My Vision',
      author: 'Ancient Irish Hymn / Mary E. Byrne',
      copyright: 'Public Domain',
      ccliNumber: '30639',
      musicalKey: 'D',
      verses: [
        SongVerseItem(
          id: 'btmv_v1',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics:
              '[D]Be Thou my [Bm]Vision, O [G]Lord of my [D]heart;\n[A]Naught be all [Bm]else to me, [G]save that Thou [A]art;\n[Bm]Thou my best [G]thought, by [D]day or by [G]night,\n[D]Waking or [Bm]sleeping, Thy [G]presence my [D]light.',
        ),
        SongVerseItem(
          id: 'btmv_v2',
          tag: 'V2',
          label: 'Verse 2',
          rawLyrics:
              '[D]Riches I [Bm]heed not, nor [G]man\'s empty [D]praise,\n[A]Thou mine in[Bm]heritance, [G]now and al[A]ways:\n[Bm]Thou and Thou [G]only, [D]first in my [G]heart,\n[D]High King of [Bm]Heaven, my [G]Treasure Thou [D]art.',
        ),
      ],
    ),
    const SongItem(
      id: 'song_it_is_well',
      number: 3,
      title: 'It Is Well With My Soul',
      author: 'Horatio Spafford (1873)',
      copyright: 'Public Domain',
      ccliNumber: '25376',
      musicalKey: 'C',
      verses: [
        SongVerseItem(
          id: 'iiw_v1',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics:
              'When [C]peace like a [G]river at[F]tendeth my [C]way,\nWhen [Am]sorrows like [D]sea billows [G]roll;\nWhat[C]ever my [F]lot, Thou hast [D]taught me to [G]say,\nIt is [C]well, it is [F]well with my [C]soul.',
        ),
        SongVerseItem(
          id: 'iiw_c',
          tag: 'C',
          label: 'Chorus',
          rawLyrics:
              'It is [C]well with my [G]soul,\nIt is [F]well, it is [G]well with my [C]soul.',
        ),
      ],
    ),
  ];
}
