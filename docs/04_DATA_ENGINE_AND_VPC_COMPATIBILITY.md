# Data Engine (SQLite FTS5) & Legacy `.vpc` Compatibility

---

## 1. Storage Philosophy: Zero In-Memory Bloat

Legacy VideoPsalm loads entire `.vpc` / `.json` songbooks and Bibles into RAM as object graphs at startup, leading to slow boot times and 250–500 MB RAM consumption.

Our Next-Gen Data Engine stores all Songbooks, Songs, Stanzas, Bibles, and Verses inside a single unified **SQLite3 database (`vidpsalm_library.db`)** indexed with **SQLite FTS5 (Full-Text Search v5)**:
* **Cold Startup:** `0ms` data loading time (SQLite opens file handles lazily).
* **Search Speed:** `< 2.0ms` full-text search across 10+ Bibles (310,000+ verses) and 50,000+ songs.
* **RAM Overhead:** `< 15 MB` page cache.

---

## 2. Relational & FTS5 Database Schema

### 2.1 Core Bible Tables
```sql
CREATE TABLE bibles (
    id TEXT PRIMARY KEY,              -- e.g., 'kjv', 'esv', 'niv'
    abbreviation TEXT NOT NULL,       -- 'KJV'
    name TEXT NOT NULL,               -- 'King James Version'
    language TEXT NOT NULL DEFAULT 'en',
    copyright TEXT,
    created_at INTEGER NOT NULL
);

CREATE TABLE bible_verses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    bible_id TEXT NOT NULL REFERENCES bibles(id) ON DELETE CASCADE,
    book_number INTEGER NOT NULL,     -- 1 (Genesis) to 66 (Revelation)
    book_name TEXT NOT NULL,          -- 'John'
    chapter INTEGER NOT NULL,         -- 3
    verse INTEGER NOT NULL,           -- 16
    text TEXT NOT NULL                -- Raw plain text of the verse
);

CREATE INDEX idx_bible_lookup ON bible_verses(bible_id, book_number, chapter, verse);

-- Virtual FTS5 Table for <2ms Full-Text Scripture Search
CREATE VIRTUAL TABLE fts_bible_verses USING fts5(
    text,
    book_name,
    content='bible_verses',
    content_rowid='id',
    tokenize='porter unicode61 remove_diacritics 1'
);
```

### 2.2 Core Songbook & Song Tables
Mirrors the domain hierarchy reverse-engineered in [VIDEO_PSALM_ARCHITECTURE.md](../VIDEO_PSALM_ARCHITECTURE.md) (`SongBook` $\rightarrow$ `Song` $\rightarrow$ `SongVerse`):

```sql
CREATE TABLE songbooks (
    id TEXT PRIMARY KEY,              -- UUID / Legacy SongBook Guid
    abbreviation TEXT NOT NULL,
    title TEXT NOT NULL,
    description TEXT,
    author TEXT,
    copyright TEXT,
    source_file TEXT,
    updated_at INTEGER NOT NULL
);

CREATE TABLE songs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    songbook_id TEXT NOT NULL REFERENCES songbooks(id) ON DELETE CASCADE,
    song_number INTEGER,              -- Hymn / Songbook number
    title TEXT NOT NULL,
    alias TEXT,                       -- First line or alternate title
    author TEXT,
    composer TEXT,
    copyright TEXT,
    ccli_number TEXT,
    tonality TEXT,                    -- Musical Key (e.g., 'G', 'Eb')
    capo INTEGER DEFAULT 0,
    transposition INTEGER DEFAULT 0,
    tempo TEXT,
    time_signature TEXT,
    verse_order TEXT,                 -- e.g., 'V1 C V2 C B C'
    search_lyrics_flat TEXT NOT NULL  -- Stripped of [Chords] for fast FTS indexing
);

CREATE TABLE song_verses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    song_id INTEGER NOT NULL REFERENCES songs(id) ON DELETE CASCADE,
    sequence_index INTEGER NOT NULL,
    tag_type TEXT NOT NULL,           -- 'Verse', 'Chorus', 'Bridge', 'PreChorus', 'Intro', 'Outro', 'Tag'
    tag_number INTEGER DEFAULT 1,     -- e.g., 1 for V1
    raw_lyrics TEXT NOT NULL,         -- Includes inline [G] chords if present
    custom_header TEXT,
    custom_footer TEXT
);

CREATE INDEX idx_song_verses_song ON song_verses(song_id, sequence_index);

-- Virtual FTS5 Table for <2ms Song Title, Author, CCLI, & Lyric Search
CREATE VIRTUAL TABLE fts_songs USING fts5(
    title,
    alias,
    search_lyrics_flat,
    author,
    ccli_number,
    content='songs',
    content_rowid='id',
    tokenize='porter unicode61 remove_diacritics 1'
);
```

---

## 3. Smart Reference & Instant Search Parser

The unified search bar in the Operator Studio automatically detects whether the operator is typing a **Scripture Reference**, a **Song Number**, or a **Full-Text Phrase**:

1. **Shorthand Scripture Reference Regex:**
   * Matches patterns like `jn 3 16`, `john 3:16-18`, `1 cor 13:4`, `ps 23`, `rom 8 28`.
   * Resolves abbreviated/fuzzy book names (`jn` $\rightarrow$ Book 43 `John`, `1cor` $\rightarrow$ Book 46 `1 Corinthians`) and queries `idx_bible_lookup` in `< 0.3ms`.
2. **Song Number Lookup:**
   * Matches `#124` or pure integers `124` $\rightarrow$ jumps directly to `songs.song_number = 124`.
3. **FTS5 Phrase & Prefix Query:**
   * Any text input (e.g., `"amazing grace wretch"` or `"shadow of death"`) is transformed into an FTS5 prefix query:
     ```sql
     SELECT bible_verses.*, bm25(fts_bible_verses) AS rank
     FROM fts_bible_verses
     JOIN bible_verses ON bible_verses.id = fts_bible_verses.rowid
     WHERE fts_bible_verses MATCH 'shadow* AND death*'
     ORDER BY rank LIMIT 40;
     ```

---

## 4. Legacy VideoPsalm (`.vpc` / `.json`) Importer Specification

As revealed in Section 4 of [VIDEO_PSALM_ARCHITECTURE.md](../VIDEO_PSALM_ARCHITECTURE.md), VideoPsalm stores songbooks and Bibles in `.vpc` archives (ZIP files created with `Ionic.Zip.Reduced.dll` containing a custom lightly-relaxed JSON file written by `VideoPsalmJSon`).

### 4.1 `.vpc` Import Pipeline (Runs in Background `DbIsolate`)
1. **Archive Inspection:**
   * Check magic bytes (`PK\x03\x04` for ZIP `.vpc`, or `{` for uncompressed `.json`).
   * Extract the inner `.json` stream using Dart's `package:archive` in a background Isolate.
2. **VideoPsalmJSon Normalizer:**
   * Note: Legacy `VideoPsalmJSon` omits quotes around certain property keys (e.g., `{Guid:"...", Text:"...", Songs:[...]}`).
   * Our fast lexer/normalizer converts unquoted keys and multiline strings into strict RFC 8259 JSON before streaming into the parser.
3. **Entity Mapping (`SongBook` $\rightarrow$ SQLite Transaction):**
   * Maps `Abbreviation`, `Text` (Title), `Guid`, `Songs` (`Items`), `Verses`, `ID`, `Tag`, `Tonality`, `Capo`, `CCLI`, and `InvariantVerseOrderString`.
   * Executes a single batched SQLite `BEGIN IMMEDIATE ... COMMIT` transaction—importing a 2,000-song `.vpc` songbook and building its FTS5 index in **under 400 milliseconds**.

### 4.2 Inline Chord & Lyric Run Parser (`[G]Amazing [D/F#]grace`)
When `ViewBracketContentAsChord` is enabled on a song:
* Each line of `raw_lyrics` is parsed into a `List<LyricSegment>`:
  ```dart
  class LyricSegment {
    final String? chord; // e.g., 'G', 'D/F#', transposed dynamically bysong.transposition
    final String text;   // e.g., 'Amazing ', 'grace'
  }
  ```
* **Dynamic Transposition Engine:** Supports shifting any chord string along the 12-tone chromatic scale (`C, C#/Db, D, D#/Eb, E, F, F#/Gb, G, G#/Ab, A, A#/Bb, B`) on the fly without modifying the stored lyrics.
