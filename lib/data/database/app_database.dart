import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/config/app_branding.dart';
import '../../domain/models/bible_models.dart';
import '../../domain/models/custom_shader_spec.dart';
import '../../domain/models/media_item.dart';
import '../../domain/models/presentation_deck.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/service_playlist.dart';
import '../../domain/models/service_plan.dart';
import '../../domain/models/song_models.dart';
import '../../rendering/shaders/procedural_shader_manager.dart';
import 'bible_service.dart';

/// Relational & FTS5 Database Engine for Zestage.
///
/// NOTE (Architectural Decision): Per VideoPsalm specifications and user requirements,
/// Bible verse contents are NOT stored in this database. Each Bible version resides
/// in a physical file managed by [BibleService]. The database holds the Bible
/// catalog/metadata, Songbooks, Songs, Stanzas, and the FTS5 song search index.
class AppDatabase {
  final Database _db;
  PreparedStatement? _ftsSearchStmt;
  PreparedStatement? _songNumberStmt;

  AppDatabase._(this._db) {
    _createTables();
    _migrateTables();
  }

  PreparedStatement get ftsSearchStmt => _ftsSearchStmt ??= _db.prepare(
        '''
        SELECT s.id, s.songbook_id, s.song_number, s.title, s.author, s.copyright, s.ccli_number, s.tonality
        FROM (
          SELECT rowid FROM fts_songs WHERE fts_songs MATCH ? ORDER BY rank LIMIT ?
        ) f
        JOIN songs s ON s.id = f.rowid;
        ''',
      );

  PreparedStatement get songNumberStmt => _songNumberStmt ??= _db.prepare(
        '''
        SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
        FROM songs WHERE song_number = ? LIMIT ?;
        ''',
      );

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
    _ftsSearchStmt?.close();
    _songNumberStmt?.close();
    _db.close();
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
          language_name TEXT DEFAULT 'English',
          copyright TEXT,
          publisher TEXT,
          file_path TEXT,
          file_hash TEXT,
          file_size INTEGER DEFAULT 0,
          verse_count INTEGER DEFAULT 0,
          is_installed INTEGER DEFAULT 0,
          download_url TEXT,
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

      -- Custom Procedural Shaders Table (Milestone 8)
      CREATE TABLE IF NOT EXISTS custom_shaders (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          base_preset TEXT NOT NULL,
          primary_color INTEGER NOT NULL,
          secondary_color INTEGER NOT NULL,
          accent_color INTEGER NOT NULL,
          highlight_color INTEGER,
          speed REAL NOT NULL DEFAULT 1.0,
          noise_scale REAL NOT NULL DEFAULT 1.0,
          frequency REAL NOT NULL DEFAULT 1.0,
          intensity REAL NOT NULL DEFAULT 1.0,
          custom_glsl TEXT,
          is_built_in INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
      );

      -- Saved Service Plans (Milestone 9)
      CREATE TABLE IF NOT EXISTS service_plans (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          service_date INTEGER,
          notes TEXT NOT NULL DEFAULT '',
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS service_plan_items (
          id TEXT NOT NULL,
          plan_id TEXT NOT NULL REFERENCES service_plans(id) ON DELETE CASCADE,
          sequence_index INTEGER NOT NULL,
          category TEXT NOT NULL,
          title TEXT NOT NULL,
          subtitle TEXT,
          payload_json TEXT NOT NULL,
          PRIMARY KEY (plan_id, sequence_index)
      );

      CREATE INDEX IF NOT EXISTS idx_service_plan_items_plan
          ON service_plan_items(plan_id, sequence_index);

      -- Saved Presentation Decks (Milestone 10)
      CREATE TABLE IF NOT EXISTS presentations (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          speaker TEXT NOT NULL DEFAULT '',
          description TEXT NOT NULL DEFAULT '',
          tags TEXT NOT NULL DEFAULT '',
          default_background_json TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS presentation_slides (
          id TEXT NOT NULL,
          presentation_id TEXT NOT NULL REFERENCES presentations(id) ON DELETE CASCADE,
          sequence_index INTEGER NOT NULL,
          payload_json TEXT NOT NULL,
          PRIMARY KEY (presentation_id, sequence_index)
      );

      CREATE INDEX IF NOT EXISTS idx_presentation_slides_deck
          ON presentation_slides(presentation_id, sequence_index);

      -- Uploaded Media Assets (Media Manager)
      CREATE TABLE IF NOT EXISTS uploaded_media (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          file_path TEXT NOT NULL,
          media_type TEXT NOT NULL,
          file_size INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_uploaded_media_type
          ON uploaded_media(media_type);
    ''');
  }

  void _migrateTables() {
    try {
      final info = _db.select('PRAGMA table_info(bibles);');
      final colNames = info.map((r) => r['name'] as String).toSet();
      if (!colNames.contains('language_name')) {
        _db.execute(
            'ALTER TABLE bibles ADD COLUMN language_name TEXT DEFAULT \'English\';');
      }
      if (!colNames.contains('publisher')) {
        _db.execute('ALTER TABLE bibles ADD COLUMN publisher TEXT;');
      }
      if (!colNames.contains('file_hash')) {
        _db.execute('ALTER TABLE bibles ADD COLUMN file_hash TEXT;');
      }
      if (!colNames.contains('file_size')) {
        _db.execute(
            'ALTER TABLE bibles ADD COLUMN file_size INTEGER DEFAULT 0;');
      }
      if (!colNames.contains('is_installed')) {
        _db.execute(
            'ALTER TABLE bibles ADD COLUMN is_installed INTEGER DEFAULT 0;');
      }
      if (!colNames.contains('download_url')) {
        _db.execute('ALTER TABLE bibles ADD COLUMN download_url TEXT;');
      }

      // Clean up any legacy auto-seeded dummy songbook ('sb_default') and partial KJV seed
      _db.execute(
        "DELETE FROM song_verses WHERE song_id IN (SELECT id FROM songs WHERE songbook_id = 'sb_default');",
      );
      _db.execute("DELETE FROM songs WHERE songbook_id = 'sb_default';");
      _db.execute("DELETE FROM songbooks WHERE id = 'sb_default';");
      _db.execute(
        "DELETE FROM bibles WHERE id = 'kjv' AND verse_count > 0 AND verse_count <= 200;",
      );
    } catch (e) {
      debugPrint('Error migrating bibles table: $e');
    }
  }

  /// Returns all Bible metadata entries in the catalog (installed and remote).
  List<BibleMetadata> getAllBibles() {
    final rows = _db.select(
      '''
      SELECT id, abbreviation, name, language, language_name, copyright, publisher,
             file_path, file_hash, file_size, verse_count, is_installed, download_url, updated_at
      FROM bibles
      ORDER BY language ASC, name ASC;
      ''',
    );
    return rows.map(_hydrateBibleMetadata).toList();
  }

  /// Returns all currently downloaded/installed Bible metadata entries.
  List<BibleMetadata> getInstalledBibles() {
    final rows = _db.select(
      '''
      SELECT id, abbreviation, name, language, language_name, copyright, publisher,
             file_path, file_hash, file_size, verse_count, is_installed, download_url, updated_at
      FROM bibles
      WHERE is_installed = 1
      ORDER BY abbreviation ASC;
      ''',
    );
    return rows.map(_hydrateBibleMetadata).toList();
  }

  /// Retrieves metadata for a specific Bible ID.
  BibleMetadata? getBibleById(String id) {
    final rows = _db.select(
      '''
      SELECT id, abbreviation, name, language, language_name, copyright, publisher,
             file_path, file_hash, file_size, verse_count, is_installed, download_url, updated_at
      FROM bibles
      WHERE id = ? LIMIT 1;
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    return _hydrateBibleMetadata(rows.first);
  }

  /// Inserts or updates Bible catalog metadata in the database.
  void upsertBibleMetadata(BibleMetadata metadata) {
    _db.execute(
      '''
      INSERT INTO bibles (
        id, abbreviation, name, language, language_name, copyright, publisher,
        file_path, file_hash, file_size, verse_count, is_installed, download_url, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        abbreviation = excluded.abbreviation,
        name = excluded.name,
        language = excluded.language,
        language_name = excluded.language_name,
        copyright = excluded.copyright,
        publisher = excluded.publisher,
        file_path = COALESCE(excluded.file_path, bibles.file_path),
        file_hash = COALESCE(excluded.file_hash, bibles.file_hash),
        file_size = CASE WHEN excluded.file_size > 0 THEN excluded.file_size ELSE bibles.file_size END,
        verse_count = CASE WHEN excluded.verse_count > 0 THEN excluded.verse_count ELSE bibles.verse_count END,
        is_installed = excluded.is_installed,
        download_url = COALESCE(excluded.download_url, bibles.download_url),
        updated_at = excluded.updated_at;
      ''',
      [
        metadata.id,
        metadata.abbreviation,
        metadata.name,
        metadata.language,
        metadata.languageName,
        metadata.copyright,
        metadata.publisher,
        metadata.filePath,
        metadata.fileHash,
        metadata.fileSize,
        metadata.verseCount,
        metadata.isInstalled ? 1 : 0,
        metadata.downloadUrl,
        metadata.updatedAt.millisecondsSinceEpoch,
      ],
    );
  }

  /// Batch-upserts multiple Bible catalog metadata entries inside a single SQLite transaction.
  void upsertBibleMetadataBatch(List<BibleMetadata> items) {
    if (items.isEmpty) return;
    _db.execute('BEGIN TRANSACTION;');
    try {
      for (final metadata in items) {
        upsertBibleMetadata(metadata);
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Marks a Bible version as installed on disk.
  void markBibleInstalled(
    String id, {
    required String filePath,
    required String fileHash,
    required int fileSize,
    required int verseCount,
  }) {
    _db.execute(
      '''
      UPDATE bibles
      SET file_path = ?, file_hash = ?, file_size = ?, verse_count = ?, is_installed = 1, updated_at = ?
      WHERE id = ?;
      ''',
      [
        filePath,
        fileHash,
        fileSize,
        verseCount,
        DateTime.now().millisecondsSinceEpoch,
        id,
      ],
    );
  }

  /// Marks a Bible version as uninstalled (file deleted, but metadata kept in catalog if desired).
  void markBibleUninstalled(String id) {
    _db.execute(
      '''
      UPDATE bibles
      SET file_path = NULL, is_installed = 0, updated_at = ?
      WHERE id = ?;
      ''',
      [DateTime.now().millisecondsSinceEpoch, id],
    );
  }

  /// Completely removes a Bible version entry from the database.
  void deleteBible(String id) {
    _db.execute('DELETE FROM bibles WHERE id = ?;', [id]);
  }

  BibleMetadata _hydrateBibleMetadata(Row row) {
    return BibleMetadata(
      id: row['id'] as String,
      abbreviation: row['abbreviation'] as String,
      name: row['name'] as String,
      language: row['language'] as String? ?? 'en',
      languageName: row['language_name'] as String? ?? 'English',
      copyright: row['copyright'] as String? ?? 'Public Domain',
      publisher: row['publisher'] as String? ?? '',
      filePath: row['file_path'] as String?,
      fileHash: row['file_hash'] as String?,
      fileSize: row['file_size'] as int? ?? 0,
      verseCount: row['verse_count'] as int? ?? 0,
      isInstalled: (row['is_installed'] as int? ?? 0) == 1,
      downloadUrl: row['download_url'] as String?,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int? ?? 0,
      ),
    );
  }

  /// Backward-compatible method to sync Bible version metadata.
  void registerBibleMetadata(BibleVersion bible) {
    upsertBibleMetadata(bible.metadata);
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

      insertSongStmt.close();
      insertVerseStmt.close();
      _db.execute('COMMIT;');
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Creates or updates a SongBook metadata row without clearing existing songs.
  void upsertSongBook({
    required String id,
    required String abbreviation,
    required String title,
    String? description,
    String? author,
    String? copyright,
    String? sourceFile,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = _db.select(
      'SELECT id FROM songbooks WHERE id = ? LIMIT 1;',
      [id],
    );
    if (existing.isEmpty) {
      _db.execute(
        '''
        INSERT INTO songbooks (id, abbreviation, title, description, author, copyright, source_file, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        ''',
        [id, abbreviation, title, description, author, copyright, sourceFile, now],
      );
    } else {
      _db.execute(
        '''
        UPDATE songbooks
        SET abbreviation = ?, title = ?, description = COALESCE(?, description),
            author = COALESCE(?, author), copyright = COALESCE(?, copyright),
            source_file = COALESCE(?, source_file), updated_at = ?
        WHERE id = ?;
        ''',
        [abbreviation, title, description, author, copyright, sourceFile, now, id],
      );
    }
  }

  /// Lists all Songbooks / Collections with their song counts.
  List<SongBookSummary> listSongBooks() {
    final rows = _db.select(
      '''
      SELECT sb.id, sb.abbreviation, sb.title, sb.author, sb.copyright, sb.updated_at,
             COUNT(s.id) AS song_count
      FROM songbooks sb
      LEFT JOIN songs s ON s.songbook_id = sb.id
      GROUP BY sb.id
      ORDER BY sb.title COLLATE NOCASE ASC;
      ''',
    );
    return [
      for (final row in rows)
        SongBookSummary(
          id: row['id'] as String,
          abbreviation: row['abbreviation'] as String? ?? 'SB',
          title: row['title'] as String? ?? 'Songbook',
          author: row['author'] as String?,
          copyright: row['copyright'] as String?,
          songCount: (row['song_count'] as int?) ?? 0,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            (row['updated_at'] as int?) ?? 0,
          ),
        ),
    ];
  }

  /// Inserts or updates a single [SongItem] inside [songbookId] and replaces
  /// its stanzas atomically. Returns the SQLite `songs.id` rowid (or `-1` if
  /// skipped due to [DuplicateSongPolicy.skip]).
  int upsertSong({
    required String songbookId,
    required SongItem song,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  }) {
    final flatLyrics = song.verses.map((v) => v.cleanLyrics).join('\n\n');
    final now = DateTime.now().millisecondsSinceEpoch;

    _db.execute('BEGIN IMMEDIATE;');
    try {
      // Ensure target songbook exists
      final sbExists = _db.select(
        'SELECT id FROM songbooks WHERE id = ? LIMIT 1;',
        [songbookId],
      );
      if (sbExists.isEmpty) {
        _db.execute(
          '''
          INSERT INTO songbooks (id, abbreviation, title, updated_at)
          VALUES (?, ?, ?, ?);
          ''',
          [songbookId, 'MY', 'My Songs', now],
        );
      }

      int? targetDbId = song.dbId;
      if (targetDbId == null && duplicatePolicy != DuplicateSongPolicy.keepBoth) {
        final dup = _db.select(
          'SELECT id FROM songs WHERE songbook_id = ? AND LOWER(title) = LOWER(?) LIMIT 1;',
          [songbookId, song.title.trim()],
        );
        if (dup.isNotEmpty) {
          if (duplicatePolicy == DuplicateSongPolicy.skip) {
            _db.execute('COMMIT;');
            return -1;
          }
          targetDbId = dup.first['id'] as int;
        }
      }

      late final int songId;
      if (targetDbId != null) {
        _db.execute(
          '''
          UPDATE songs
          SET songbook_id = ?, song_number = ?, title = ?, author = ?,
              copyright = ?, ccli_number = ?, tonality = ?, search_lyrics_flat = ?
          WHERE id = ?;
          ''',
          [
            songbookId,
            song.number,
            song.title.trim(),
            song.author,
            song.copyright,
            song.ccliNumber,
            song.musicalKey,
            flatLyrics,
            targetDbId,
          ],
        );
        _db.execute('DELETE FROM song_verses WHERE song_id = ?;', [targetDbId]);
        songId = targetDbId;
      } else {
        _db.execute(
          '''
          INSERT INTO songs (
            songbook_id, song_number, title, alias, author, composer, copyright, ccli_number,
            tonality, capo, transposition, tempo, time_signature, verse_order, search_lyrics_flat
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            songbookId,
            song.number,
            song.title.trim(),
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
          ],
        );
        songId = _db.lastInsertRowId;
      }

      final insertVerseStmt = _db.prepare(
        '''
        INSERT INTO song_verses (
          song_id, sequence_index, tag_type, tag_number, raw_lyrics, custom_header, custom_footer
        ) VALUES (?, ?, ?, ?, ?, ?, ?);
        ''',
      );
      for (var i = 0; i < song.verses.length; i++) {
        final v = song.verses[i];
        insertVerseStmt.execute([
          songId,
          i,
          v.tag,
          i + 1,
          v.rawLyrics,
          null,
          null,
        ]);
      }
      insertVerseStmt.close();

      _db.execute(
        'UPDATE songbooks SET updated_at = ? WHERE id = ?;',
        [now, songbookId],
      );
      _db.execute('COMMIT;');
      return songId;
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Atomically creates/updates a SongBook metadata row and upserts all [songs]
  /// (and their verses) inside a single SQLite `BEGIN IMMEDIATE ... COMMIT`
  /// transaction.
  SongBatchUpsertResult upsertSongsBatch({
    required String songbookId,
    required String abbreviation,
    required String title,
    String? description,
    String? author,
    String? copyright,
    String? sourceFile,
    required List<SongItem> songs,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
    bool updateExistingSongbookMetadata = true,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    int imported = 0;
    int skipped = 0;

    _db.execute('BEGIN IMMEDIATE;');
    PreparedStatement? findDupStmt;
    PreparedStatement? updateSongStmt;
    PreparedStatement? deleteVersesStmt;
    PreparedStatement? insertSongStmt;
    PreparedStatement? insertVerseStmt;
    try {
      final sbExists = _db.select(
        'SELECT id FROM songbooks WHERE id = ? LIMIT 1;',
        [songbookId],
      );
      if (sbExists.isEmpty) {
        _db.execute(
          '''
          INSERT INTO songbooks (id, abbreviation, title, description, author, copyright, source_file, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?);
          ''',
          [
            songbookId,
            abbreviation,
            title,
            description,
            author,
            copyright,
            sourceFile,
            now,
          ],
        );
      } else if (updateExistingSongbookMetadata) {
        _db.execute(
          '''
          UPDATE songbooks
          SET abbreviation = ?, title = ?, description = COALESCE(?, description),
              author = COALESCE(?, author), copyright = COALESCE(?, copyright),
              source_file = COALESCE(?, source_file), updated_at = ?
          WHERE id = ?;
          ''',
          [
            abbreviation,
            title,
            description,
            author,
            copyright,
            sourceFile,
            now,
            songbookId,
          ],
        );
      } else {
        _db.execute(
          'UPDATE songbooks SET updated_at = ? WHERE id = ?;',
          [now, songbookId],
        );
      }

      findDupStmt = _db.prepare(
        'SELECT id FROM songs WHERE songbook_id = ? AND LOWER(title) = LOWER(?) LIMIT 1;',
      );
      updateSongStmt = _db.prepare(
        '''
        UPDATE songs
        SET songbook_id = ?, song_number = ?, title = ?, author = ?,
            copyright = ?, ccli_number = ?, tonality = ?, search_lyrics_flat = ?
        WHERE id = ?;
        ''',
      );
      deleteVersesStmt = _db.prepare(
        'DELETE FROM song_verses WHERE song_id = ?;',
      );
      insertSongStmt = _db.prepare(
        '''
        INSERT INTO songs (
          songbook_id, song_number, title, alias, author, composer, copyright, ccli_number,
          tonality, capo, transposition, tempo, time_signature, verse_order, search_lyrics_flat
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        ''',
      );
      insertVerseStmt = _db.prepare(
        '''
        INSERT INTO song_verses (
          song_id, sequence_index, tag_type, tag_number, raw_lyrics, custom_header, custom_footer
        ) VALUES (?, ?, ?, ?, ?, ?, ?);
        ''',
      );

      for (final song in songs) {
        final flatLyrics = song.verses.map((v) => v.cleanLyrics).join('\n\n');
        int? targetDbId = song.dbId;
        if (targetDbId == null &&
            duplicatePolicy != DuplicateSongPolicy.keepBoth) {
          final dup = findDupStmt.select([songbookId, song.title.trim()]);
          if (dup.isNotEmpty) {
            if (duplicatePolicy == DuplicateSongPolicy.skip) {
              skipped++;
              continue;
            }
            targetDbId = dup.first['id'] as int;
          }
        }

        late final int songId;
        if (targetDbId != null) {
          updateSongStmt.execute([
            songbookId,
            song.number,
            song.title.trim(),
            song.author,
            song.copyright,
            song.ccliNumber,
            song.musicalKey,
            flatLyrics,
            targetDbId,
          ]);
          deleteVersesStmt.execute([targetDbId]);
          songId = targetDbId;
        } else {
          insertSongStmt.execute([
            songbookId,
            song.number,
            song.title.trim(),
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
          songId = _db.lastInsertRowId;
        }

        for (var i = 0; i < song.verses.length; i++) {
          final v = song.verses[i];
          insertVerseStmt.execute([
            songId,
            i,
            v.tag,
            i + 1,
            v.rawLyrics,
            null,
            null,
          ]);
        }
        imported++;
      }

      _db.execute('COMMIT;');
      return SongBatchUpsertResult(
        importedCount: imported,
        skippedCount: skipped,
      );
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    } finally {
      findDupStmt?.close();
      updateSongStmt?.close();
      deleteVersesStmt?.close();
      insertSongStmt?.close();
      insertVerseStmt?.close();
    }
  }

  /// Deletes a single song by its SQLite row id (FTS5 + song_verses cascade).
  bool deleteSong(int songDbId) {
    _db.execute('DELETE FROM songs WHERE id = ?;', [songDbId]);
    return _db.updatedRows > 0;
  }

  /// Deletes an entire Songbook / Collection and all its songs.
  bool deleteSongBook(String songbookId) {
    _db.execute('DELETE FROM songbooks WHERE id = ?;', [songbookId]);
    return _db.updatedRows > 0;
  }

  /// Returns a single song by its SQLite primary key, or `null` if not found.
  SongItem? getSongById(int dbId, {bool loadVerses = true}) {
    final rows = _db.select(
      '''
      SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
      FROM songs
      WHERE id = ?
      LIMIT 1;
      ''',
      [dbId],
    );
    final songs = _hydrateSongs(rows, loadVerses: loadVerses);
    return songs.isEmpty ? null : songs.first;
  }

  /// Returns all songs belonging to [songbookId], ordered by song_number then title.
  List<SongItem> getSongsInBook(String songbookId, {bool loadVerses = true}) {
    final rows = _db.select(
      '''
      SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
      FROM songs
      WHERE songbook_id = ?
      ORDER BY CASE WHEN song_number IS NULL THEN 1 ELSE 0 END, song_number ASC, title COLLATE NOCASE ASC;
      ''',
      [songbookId],
    );
    return _hydrateSongs(rows, loadVerses: loadVerses);
  }

  /// Instant <2ms song search using FTS5 BM25 ranking or song number lookup.
  List<SongItem> searchSongs(
    String query, {
    int limit = 50,
    bool loadVerses = true,
    String? songbookId,
  }) {
    final q = query.trim();

    List<SongItem> filterBook(List<SongItem> items) {
      if (songbookId == null || songbookId.isEmpty) return items;
      return items.where((s) => s.songbookId == songbookId).toList();
    }

    // 1. Song Number Shortcut (#12 or 12)
    final numMatch = RegExp(r'^#?(\d+)$').firstMatch(q);
    if (numMatch != null) {
      final songNum = int.tryParse(numMatch.group(1)!);
      if (songNum != null) {
        final rows = songNumberStmt.select([songNum, limit]);
        return filterBook(_hydrateSongs(rows, loadVerses: loadVerses));
      }
    }

    // 2. Empty query: return songs (optionally filtered by songbook)
    if (q.isEmpty) {
      final rows = (songbookId != null && songbookId.isNotEmpty)
          ? _db.select(
              '''
              SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
              FROM songs WHERE songbook_id = ? ORDER BY id ASC LIMIT ?;
              ''',
              [songbookId, limit],
            )
          : _db.select(
              '''
              SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
              FROM songs ORDER BY id ASC LIMIT ?;
              ''',
              [limit],
            );
      return _hydrateSongs(rows, loadVerses: loadVerses);
    }

    // 3. FTS5 Prefix/Phrase Query with BM25 Ranking
    const stopWords = {
      'and', 'the', 'or', 'of', 'to', 'in', 'a', 'is', 'it', 'for', 'on', 'with', 'at', 'by'
    };
    final tokens = q
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map((t) => stopWords.contains(t.toLowerCase()) || t.length <= 2 ? t : '$t*')
        .join(' AND ');

    if (tokens.isNotEmpty) {
      try {
        final rows = ftsSearchStmt.select([tokens, limit]);
        return filterBook(_hydrateSongs(rows, loadVerses: loadVerses));
      } catch (e) {
        debugPrint('FTS5 query failed, falling back to LIKE: $e');
      }
    }

    // 4. Fallback LIKE search
    final likePattern = '%$q%';
    final fallbackRows = _db.select(
      '''
      SELECT id, songbook_id, song_number, title, author, copyright, ccli_number, tonality
      FROM songs
      WHERE title LIKE ? OR author LIKE ? OR search_lyrics_flat LIKE ?
      ORDER BY id ASC LIMIT ?;
      ''',
      [likePattern, likePattern, likePattern, limit],
    );
    return filterBook(_hydrateSongs(fallbackRows, loadVerses: loadVerses));
  }

  List<SongItem> _hydrateSongs(ResultSet rows, {bool loadVerses = true}) {
    if (rows.isEmpty) return [];

    final songIds = rows.map((r) => r['id'] as int).toList();
    final versesBySongId = <int, List<SongVerseItem>>{
      for (final id in songIds) id: [],
    };

    if (loadVerses && songIds.isNotEmpty) {
      final placeholders = List.filled(songIds.length, '?').join(',');
      final verseRows = _db.select(
        '''
        SELECT id, song_id, tag_type, raw_lyrics
        FROM song_verses
        WHERE song_id IN ($placeholders)
        ORDER BY song_id, sequence_index ASC;
        ''',
        songIds,
      );

      for (final vRow in verseRows) {
        final songId = vRow['song_id'] as int;
        final tag = vRow['tag_type'] as String;
        versesBySongId[songId]?.add(
          SongVerseItem(
            id: '${vRow['id']}',
            tag: tag,
            label: SongVerseItem.labelForTag(tag),
            rawLyrics: vRow['raw_lyrics'] as String,
          ),
        );
      }
    }

    final songs = <SongItem>[];
    for (final row in rows) {
      final songId = row['id'] as int;
      songs.add(
        SongItem(
          id: songId.toString(),
          dbId: songId,
          songbookId: rows.columnNames.contains('songbook_id')
              ? row['songbook_id'] as String?
              : null,
          number: row['song_number'] as int?,
          title: row['title'] as String,
          author: row['author'] as String? ?? 'Unknown',
          copyright: row['copyright'] as String? ?? 'Public Domain',
          ccliNumber: row['ccli_number'] as String?,
          musicalKey: row['tonality'] as String? ?? 'G',
          verses: versesBySongId[songId] ?? const [],
        ),
      );
    }

    return songs;
  }

  /// Counts total songs in database.
  int get songCount {
    final result = _db.select('SELECT COUNT(*) as cnt FROM songs;');
    return result.first['cnt'] as int;
  }

  // ==========================================
  // Custom Shaders (Milestone 8)
  // ==========================================

  /// Retrieves all custom shaders from SQLite, ordered by newest first.
  List<CustomShaderSpec> getAllCustomShaders() {
    final rows = _db.select(
      '''
      SELECT id, name, base_preset, primary_color, secondary_color, accent_color,
             highlight_color, speed, noise_scale, frequency, intensity,
             custom_glsl, is_built_in, created_at, updated_at
      FROM custom_shaders
      ORDER BY updated_at DESC;
      ''',
    );

    return rows.map((r) {
      return CustomShaderSpec(
        id: r['id'] as String,
        name: r['name'] as String,
        basePreset: ShaderPreset.fromId(r['base_preset'] as String?),
        primaryColor: Color(r['primary_color'] as int),
        secondaryColor: Color(r['secondary_color'] as int),
        accentColor: Color(r['accent_color'] as int),
        highlightColor: r['highlight_color'] != null
            ? Color(r['highlight_color'] as int)
            : null,
        speed: (r['speed'] as num?)?.toDouble() ?? 1.0,
        noiseScale: (r['noise_scale'] as num?)?.toDouble() ?? 1.0,
        frequency: (r['frequency'] as num?)?.toDouble() ?? 1.0,
        intensity: (r['intensity'] as num?)?.toDouble() ?? 1.0,
        customGlslCode: r['custom_glsl'] as String?,
        isBuiltIn: (r['is_built_in'] as int? ?? 0) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
      );
    }).toList();
  }

  /// Inserts or updates a [CustomShaderSpec] in SQLite.
  void upsertCustomShader(CustomShaderSpec shader) {
    _db.execute(
      '''
      INSERT INTO custom_shaders (
        id, name, base_preset, primary_color, secondary_color, accent_color,
        highlight_color, speed, noise_scale, frequency, intensity,
        custom_glsl, is_built_in, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        base_preset = excluded.base_preset,
        primary_color = excluded.primary_color,
        secondary_color = excluded.secondary_color,
        accent_color = excluded.accent_color,
        highlight_color = excluded.highlight_color,
        speed = excluded.speed,
        noise_scale = excluded.noise_scale,
        frequency = excluded.frequency,
        intensity = excluded.intensity,
        custom_glsl = excluded.custom_glsl,
        is_built_in = excluded.is_built_in,
        updated_at = excluded.updated_at;
      ''',
      [
        shader.id,
        shader.name,
        shader.basePreset.id,
        shader.primaryColor.toARGB32(),
        shader.secondaryColor.toARGB32(),
        shader.accentColor.toARGB32(),
        shader.highlightColor?.toARGB32(),
        shader.speed,
        shader.noiseScale,
        shader.frequency,
        shader.intensity,
        shader.customGlslCode,
        shader.isBuiltIn ? 1 : 0,
        shader.createdAt.millisecondsSinceEpoch,
        shader.updatedAt.millisecondsSinceEpoch,
      ],
    );
  }

  /// Deletes a custom shader by its [id].
  void deleteCustomShader(String id) {
    _db.execute('DELETE FROM custom_shaders WHERE id = ?;', [id]);
  }

  /// Retrieves a specific custom shader by [id], or null if not found.
  CustomShaderSpec? getCustomShaderById(String id) {
    final rows = _db.select(
      '''
      SELECT id, name, base_preset, primary_color, secondary_color, accent_color,
             highlight_color, speed, noise_scale, frequency, intensity,
             custom_glsl, is_built_in, created_at, updated_at
      FROM custom_shaders WHERE id = ? LIMIT 1;
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return CustomShaderSpec(
      id: r['id'] as String,
      name: r['name'] as String,
      basePreset: ShaderPreset.fromId(r['base_preset'] as String?),
      primaryColor: Color(r['primary_color'] as int),
      secondaryColor: Color(r['secondary_color'] as int),
      accentColor: Color(r['accent_color'] as int),
      highlightColor: r['highlight_color'] != null
          ? Color(r['highlight_color'] as int)
          : null,
      speed: (r['speed'] as num?)?.toDouble() ?? 1.0,
      noiseScale: (r['noise_scale'] as num?)?.toDouble() ?? 1.0,
      frequency: (r['frequency'] as num?)?.toDouble() ?? 1.0,
      intensity: (r['intensity'] as num?)?.toDouble() ?? 1.0,
      customGlslCode: r['custom_glsl'] as String?,
      isBuiltIn: (r['is_built_in'] as int? ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
    );
  }

  // ==========================================
  // Service Plans (Milestone 9)
  // ==========================================

  /// Inserts or replaces a [ServicePlan] and its ordered items atomically.
  void upsertServicePlan(ServicePlan plan) {
    _db.execute('BEGIN;');
    try {
      _db.execute(
        '''
        INSERT INTO service_plans (id, title, service_date, notes, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          title = excluded.title,
          service_date = excluded.service_date,
          notes = excluded.notes,
          updated_at = excluded.updated_at;
        ''',
        [
          plan.id,
          plan.title,
          plan.serviceDate?.millisecondsSinceEpoch,
          plan.notes,
          plan.createdAt.millisecondsSinceEpoch,
          plan.updatedAt.millisecondsSinceEpoch,
        ],
      );
      _db.execute('DELETE FROM service_plan_items WHERE plan_id = ?;', [plan.id]);
      final stmt = _db.prepare(
        '''
        INSERT INTO service_plan_items
          (id, plan_id, sequence_index, category, title, subtitle, payload_json)
        VALUES (?, ?, ?, ?, ?, ?, ?);
        ''',
      );
      try {
        for (var i = 0; i < plan.items.length; i++) {
          final item = plan.items[i];
          stmt.execute([
            item.id,
            plan.id,
            i,
            item.category.name,
            item.title,
            item.subtitle,
            jsonEncode(item.toJson()),
          ]);
        }
      } finally {
        stmt.close();
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Lightweight plan summaries (no items), newest first.
  List<ServicePlanSummary> listServicePlans() {
    final rows = _db.select(
      '''
      SELECT p.id, p.title, p.service_date, p.updated_at,
             (SELECT COUNT(*) FROM service_plan_items i WHERE i.plan_id = p.id) AS item_count
      FROM service_plans p
      ORDER BY p.updated_at DESC;
      ''',
    );
    return rows
        .map(
          (r) => ServicePlanSummary(
            id: r['id'] as String,
            title: r['title'] as String,
            serviceDate: r['service_date'] != null
                ? DateTime.fromMillisecondsSinceEpoch(r['service_date'] as int)
                : null,
            itemCount: r['item_count'] as int,
            updatedAt:
                DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
          ),
        )
        .toList();
  }

  /// Loads a full [ServicePlan] with ordered items, or null if missing.
  ServicePlan? getServicePlanById(String id) {
    final rows = _db.select(
      '''
      SELECT id, title, service_date, notes, created_at, updated_at
      FROM service_plans WHERE id = ? LIMIT 1;
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final itemRows = _db.select(
      '''
      SELECT payload_json FROM service_plan_items
      WHERE plan_id = ? ORDER BY sequence_index ASC;
      ''',
      [id],
    );
    return ServicePlan(
      id: r['id'] as String,
      title: r['title'] as String,
      serviceDate: r['service_date'] != null
          ? DateTime.fromMillisecondsSinceEpoch(r['service_date'] as int)
          : null,
      notes: r['notes'] as String? ?? '',
      items: itemRows
          .map(
            (ir) => PlaylistItem.fromJson(
              jsonDecode(ir['payload_json'] as String) as Map<String, dynamic>,
            ),
          )
          .toList(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
    );
  }

  void deleteServicePlan(String id) {
    _db.execute('DELETE FROM service_plan_items WHERE plan_id = ?;', [id]);
    _db.execute('DELETE FROM service_plans WHERE id = ?;', [id]);
  }

  void upsertPresentation(PresentationDeck deck) {
    _db.execute('BEGIN;');
    try {
      _db.execute(
        '''
        INSERT INTO presentations (id, title, speaker, description, tags, default_background_json, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          title = excluded.title,
          speaker = excluded.speaker,
          description = excluded.description,
          tags = excluded.tags,
          default_background_json = excluded.default_background_json,
          updated_at = excluded.updated_at;
        ''',
        [
          deck.id,
          deck.title,
          deck.speaker,
          deck.description,
          jsonEncode(deck.tags),
          deck.defaultBackground != null
              ? jsonEncode(deck.defaultBackground!.toJson())
              : null,
          deck.createdAt.millisecondsSinceEpoch,
          deck.updatedAt.millisecondsSinceEpoch,
        ],
      );

      _db.execute(
        'DELETE FROM presentation_slides WHERE presentation_id = ?;',
        [deck.id],
      );

      final stmt = _db.prepare(
        '''
        INSERT INTO presentation_slides (id, presentation_id, sequence_index, payload_json)
        VALUES (?, ?, ?, ?);
        ''',
      );
      try {
        for (var i = 0; i < deck.slides.length; i++) {
          final slide = deck.slides[i];
          stmt.execute([
            slide.id,
            deck.id,
            i,
            jsonEncode(slide.toJson()),
          ]);
        }
      } finally {
        stmt.close();
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<PresentationSummary> listPresentations({String? query}) {
    final sql = (query != null && query.trim().isNotEmpty)
        ? '''
          SELECT p.id, p.title, p.speaker, p.description, p.tags, p.updated_at,
                 (SELECT COUNT(*) FROM presentation_slides s WHERE s.presentation_id = p.id) AS slide_count
          FROM presentations p
          WHERE p.title LIKE ? OR p.speaker LIKE ? OR p.tags LIKE ?
          ORDER BY p.updated_at DESC;
          '''
        : '''
          SELECT p.id, p.title, p.speaker, p.description, p.tags, p.updated_at,
                 (SELECT COUNT(*) FROM presentation_slides s WHERE s.presentation_id = p.id) AS slide_count
          FROM presentations p
          ORDER BY p.updated_at DESC;
          ''';

    final params = (query != null && query.trim().isNotEmpty)
        ? ['%$query%', '%$query%', '%$query%']
        : const <Object?>[];

    final rows = _db.select(sql, params);
    return rows.map((r) {
      List<String> tagsList = const [];
      try {
        tagsList = (jsonDecode(r['tags'] as String? ?? '[]') as List<dynamic>)
            .map((e) => e.toString())
            .toList();
      } catch (_) {}

      return PresentationSummary(
        id: r['id'] as String,
        title: r['title'] as String,
        speaker: r['speaker'] as String? ?? '',
        description: r['description'] as String? ?? '',
        tags: tagsList,
        slideCount: r['slide_count'] as int,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
      );
    }).toList();
  }

  PresentationDeck? getPresentationById(String id) {
    final rows = _db.select(
      '''
      SELECT id, title, speaker, description, tags, default_background_json, created_at, updated_at
      FROM presentations WHERE id = ? LIMIT 1;
      ''',
      [id],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;

    final slideRows = _db.select(
      '''
      SELECT payload_json FROM presentation_slides
      WHERE presentation_id = ? ORDER BY sequence_index ASC;
      ''',
      [id],
    );

    List<String> tagsList = const [];
    try {
      tagsList = (jsonDecode(r['tags'] as String? ?? '[]') as List<dynamic>)
          .map((e) => e.toString())
          .toList();
    } catch (_) {}

    BackgroundSpec? defaultBg;
    if (r['default_background_json'] != null) {
      try {
        defaultBg = BackgroundSpec.fromJson(
          jsonDecode(r['default_background_json'] as String)
              as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    return PresentationDeck(
      id: r['id'] as String,
      title: r['title'] as String,
      speaker: r['speaker'] as String? ?? '',
      description: r['description'] as String? ?? '',
      tags: tagsList,
      slides: slideRows.map((sr) {
        try {
          return ProjectionSlide.fromJson(
            jsonDecode(sr['payload_json'] as String) as Map<String, dynamic>,
          );
        } catch (_) {
          return null;
        }
      }).whereType<ProjectionSlide>().toList(),
      defaultBackground: defaultBg,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
    );
  }

  void deletePresentation(String id) {
    _db.execute(
      'DELETE FROM presentation_slides WHERE presentation_id = ?;',
      [id],
    );
    _db.execute('DELETE FROM presentations WHERE id = ?;', [id]);
  }

  PresentationDeck? duplicatePresentation(String id, {String? title}) {
    final source = getPresentationById(id);
    if (source == null) return null;
    final now = DateTime.now();
    final copy = source.copyWith(
      id: 'deck_${now.microsecondsSinceEpoch}',
      title: title ?? '${source.title} (Copy)',
      createdAt: now,
      updatedAt: now,
    );
    upsertPresentation(copy);
    return copy;
  }

  // ---------------------------------------------------------------------------
  // Uploaded Media Management
  // ---------------------------------------------------------------------------

  void insertUploadedMedia(UploadedMediaItem item) {
    _db.execute(
      '''
      INSERT OR REPLACE INTO uploaded_media (id, name, file_path, media_type, file_size, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        item.id,
        item.name,
        item.filePath,
        item.mediaType.name,
        item.fileSizeBytes,
        item.createdAt.toIso8601String(),
      ],
    );
  }

  List<UploadedMediaItem> listUploadedMedia({String? query, MediaType? typeFilter}) {
    final conditions = <String>[];
    final params = <Object?>[];

    if (query != null && query.trim().isNotEmpty) {
      conditions.add('name LIKE ?');
      params.add('%${query.trim()}%');
    }

    if (typeFilter != null) {
      conditions.add('media_type = ?');
      params.add(typeFilter.name);
    }

    final whereClause =
        conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : '';
    final sql =
        'SELECT id, name, file_path, media_type, file_size, created_at FROM uploaded_media $whereClause ORDER BY created_at DESC';

    final rows = _db.select(sql, params);
    return rows.map((r) {
      return UploadedMediaItem(
        id: r['id'] as String,
        name: r['name'] as String,
        filePath: r['file_path'] as String,
        mediaType: (r['media_type'] as String) == 'video'
            ? MediaType.video
            : MediaType.image,
        fileSizeBytes: (r['file_size'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(r['created_at'] as String) ?? DateTime.now(),
      );
    }).toList();
  }

  UploadedMediaItem? getUploadedMediaById(String id) {
    final rows = _db.select(
      'SELECT id, name, file_path, media_type, file_size, created_at FROM uploaded_media WHERE id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return UploadedMediaItem(
      id: r['id'] as String,
      name: r['name'] as String,
      filePath: r['file_path'] as String,
      mediaType: (r['media_type'] as String) == 'video'
          ? MediaType.video
          : MediaType.image,
      fileSizeBytes: (r['file_size'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(r['created_at'] as String) ?? DateTime.now(),
    );
  }

  void deleteUploadedMedia(String id) {
    _db.execute('DELETE FROM uploaded_media WHERE id = ?', [id]);
  }
}

/// Result of a single-transaction batch song upsert.
class SongBatchUpsertResult {
  final int importedCount;
  final int skippedCount;

  const SongBatchUpsertResult({
    required this.importedCount,
    required this.skippedCount,
  });
}

/// Summary row for saved Presentation Decks in the Library.
class PresentationSummary {
  final String id;
  final String title;
  final String speaker;
  final String description;
  final List<String> tags;
  final int slideCount;
  final DateTime updatedAt;

  const PresentationSummary({
    required this.id,
    required this.title,
    this.speaker = '',
    this.description = '',
    this.tags = const [],
    required this.slideCount,
    required this.updatedAt,
  });
}

/// Summary row for the Service Plan manager list.
class ServicePlanSummary {
  final String id;
  final String title;
  final DateTime? serviceDate;
  final int itemCount;
  final DateTime updatedAt;

  const ServicePlanSummary({
    required this.id,
    required this.title,
    this.serviceDate,
    required this.itemCount,
    required this.updatedAt,
  });
}

/// Unified Library Repository combining the disk-backed SQLite database
/// (Songs, FTS5) with the physical file Bible engine ([BibleService]).
class LibraryRepository {
  final AppDatabase database;
  final BibleService bibleService;

  LibraryRepository({
    required this.database,
    required this.bibleService,
  });

  List<SongItem> searchSongs(String query, {String? songbookId}) {
    return database.searchSongs(query, songbookId: songbookId);
  }

  List<SongBookSummary> listSongBooks() => database.listSongBooks();

  void upsertSongBook({
    required String id,
    required String abbreviation,
    required String title,
    String? description,
    String? author,
    String? copyright,
    String? sourceFile,
  }) => database.upsertSongBook(
    id: id,
    abbreviation: abbreviation,
    title: title,
    description: description,
    author: author,
    copyright: copyright,
    sourceFile: sourceFile,
  );

  SongBatchUpsertResult upsertSongsBatch({
    required String songbookId,
    required String abbreviation,
    required String title,
    String? description,
    String? author,
    String? copyright,
    String? sourceFile,
    required List<SongItem> songs,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
    bool updateExistingSongbookMetadata = true,
  }) => database.upsertSongsBatch(
    songbookId: songbookId,
    abbreviation: abbreviation,
    title: title,
    description: description,
    author: author,
    copyright: copyright,
    sourceFile: sourceFile,
    songs: songs,
    duplicatePolicy: duplicatePolicy,
    updateExistingSongbookMetadata: updateExistingSongbookMetadata,
  );

  int saveSong({
    required String songbookId,
    required SongItem song,
    DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  }) => database.upsertSong(
    songbookId: songbookId,
    song: song,
    duplicatePolicy: duplicatePolicy,
  );

  bool deleteSong(int songDbId) => database.deleteSong(songDbId);

  bool deleteSongBook(String songbookId) => database.deleteSongBook(songbookId);

  SongItem? getSongById(int dbId) => database.getSongById(dbId);

  List<SongItem> getSongsInBook(String songbookId) =>
      database.getSongsInBook(songbookId);

  List<BibleVerseItem> searchVerses(String query) {
    return bibleService.searchVerses(query);
  }

  List<CustomShaderSpec> getAllCustomShaders() {
    return database.getAllCustomShaders();
  }

  CustomShaderSpec? getCustomShaderById(String id) =>
      database.getCustomShaderById(id);

  void saveCustomShader(CustomShaderSpec shader) {
    database.upsertCustomShader(shader);
  }

  void deleteCustomShader(String id) {
    database.deleteCustomShader(id);
  }

  void saveServicePlan(ServicePlan plan) => database.upsertServicePlan(plan);

  List<ServicePlanSummary> listServicePlans() => database.listServicePlans();

  ServicePlan? loadServicePlan(String id) => database.getServicePlanById(id);

  void deleteServicePlan(String id) => database.deleteServicePlan(id);

  /// Copies a saved plan under a new id and title (used as a template).
  ServicePlan? duplicateServicePlan(String id, {String? title}) {
    final source = database.getServicePlanById(id);
    if (source == null) return null;
    final now = DateTime.now();
    final copy = source.copyWith(
      id: 'plan_${now.microsecondsSinceEpoch}',
      title: title ?? '${source.title} (Copy)',
      createdAt: now,
      updatedAt: now,
    );
    database.upsertServicePlan(copy);
    return copy;
  }

  void savePresentation(PresentationDeck deck) =>
      database.upsertPresentation(deck);

  List<PresentationSummary> listPresentations({String? query}) =>
      database.listPresentations(query: query);

  PresentationDeck? loadPresentation(String id) =>
      database.getPresentationById(id);

  void deletePresentation(String id) => database.deletePresentation(id);

  PresentationDeck? duplicatePresentation(String id, {String? title}) =>
      database.duplicatePresentation(id, title: title);

  void saveUploadedMedia(UploadedMediaItem item) =>
      database.insertUploadedMedia(item);

  List<UploadedMediaItem> getUploadedMedia({String? query, MediaType? typeFilter}) =>
      database.listUploadedMedia(query: query, typeFilter: typeFilter);

  UploadedMediaItem? getUploadedMediaById(String id) =>
      database.getUploadedMediaById(id);

  void deleteUploadedMedia(String id) =>
      database.deleteUploadedMedia(id);
}
