import 'package:flutter/foundation.dart';

/// Represents a parsed segment of a lyric line with an optional inline chord
/// (e.g. `[G]Amazing ` -> chord: 'G', text: 'Amazing ').
@immutable
class LyricChordSegment {
  final String? chord;
  final String text;

  const LyricChordSegment({this.chord, required this.text});
}

/// 12-tone chromatic scale transposition utility & inline `[Chord]` parser.
abstract final class ChordParser {
  static const List<String> _sharpScale = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
  ];
  static const List<String> _flatScale = [
    'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'
  ];

  /// Strips all inline `[Chord]` brackets from [rawLyrics] for congregation
  /// projection or FTS5 indexing.
  static String stripChords(String rawLyrics) {
    return rawLyrics.replaceAll(RegExp(r'\[([^\]]+)\]'), '');
  }

  /// Parses a single line of lyrics containing inline `[Chord]` tags into segments.
  static List<LyricChordSegment> parseLine(
    String rawLine, {
    int transposeSemitones = 0,
  }) {
    final regex = RegExp(r'\[([^\]]+)\]([^\[]*)');
    final matches = regex.allMatches(rawLine).toList();
    if (matches.isEmpty) {
      return [LyricChordSegment(text: rawLine)];
    }

    final segments = <LyricChordSegment>[];
    if (matches.first.start > 0) {
      segments.add(
        LyricChordSegment(text: rawLine.substring(0, matches.first.start)),
      );
    }

    for (final match in matches) {
      final rawChord = match.group(1) ?? '';
      final textPart = match.group(2) ?? '';
      segments.add(
        LyricChordSegment(
          chord: transposeChord(rawChord, transposeSemitones),
          text: textPart,
        ),
      );
    }
    return segments;
  }

  /// Transposes a musical chord (including slash chords like `D/F#` or `Gm7`)
  /// by [semitones] along the 12-tone scale.
  static String transposeChord(String chord, int semitones) {
    if (semitones == 0 || chord.isEmpty) return chord;
    if (chord.contains('/')) {
      return chord
          .split('/')
          .map((part) => transposeChord(part, semitones))
          .join('/');
    }

    final match = RegExp(r'^([A-G][#b]?)(.*)$').firstMatch(chord.trim());
    if (match == null) return chord;

    final root = match.group(1)!;
    final suffix = match.group(2)!;

    var index = _sharpScale.indexOf(root);
    final useFlats = root.endsWith('b');
    if (index == -1) {
      index = _flatScale.indexOf(root);
    }
    if (index == -1) return chord;

    final transposedIndex = (index + (semitones % 12) + 12) % 12;
    final newRoot =
        useFlats ? _flatScale[transposedIndex] : _sharpScale[transposedIndex];
    return '$newRoot$suffix';
  }
}

/// Policy for resolving duplicate song titles in the same Songbook during import.
enum DuplicateSongPolicy {
  update,
  skip,
  keepBoth;

  String get label => switch (this) {
    DuplicateSongPolicy.update => 'Update Existing',
    DuplicateSongPolicy.skip => 'Skip Duplicates',
    DuplicateSongPolicy.keepBoth => 'Keep Both',
  };
}

/// Represents a stanza (Verse, Chorus, Bridge) within a [SongItem].
@immutable
class SongVerseItem {
  final String id;
  final String tag; // e.g., 'V1', 'C', 'V2', 'B'
  final String label; // e.g., 'Verse 1', 'Chorus', 'Bridge'
  final String rawLyrics; // May include inline [G] chords

  const SongVerseItem({
    required this.id,
    required this.tag,
    required this.label,
    required this.rawLyrics,
  });

  String get cleanLyrics => ChordParser.stripChords(rawLyrics);

  SongVerseItem copyWith({
    String? id,
    String? tag,
    String? label,
    String? rawLyrics,
  }) {
    return SongVerseItem(
      id: id ?? this.id,
      tag: tag ?? this.tag,
      label: label ?? this.label,
      rawLyrics: rawLyrics ?? this.rawLyrics,
    );
  }

  /// Derives a friendly stanza label from a compact tag (e.g. `V1` -> `Verse 1`, `C` -> `Chorus`).
  static String labelForTag(String rawTag) {
    final trimmed = rawTag.trim();
    if (trimmed.isEmpty) return 'Verse';
    final upper = trimmed.toUpperCase();
    final match = RegExp(r'^([A-Z]+)(\d*)$').firstMatch(upper);
    if (match == null) return trimmed;
    final prefix = match.group(1)!;
    final num = match.group(2)!;
    final suffix = num.isNotEmpty ? ' $num' : '';
    return switch (prefix) {
      'V' => 'Verse$suffix',
      'C' => 'Chorus$suffix',
      'B' => 'Bridge$suffix',
      'P' || 'PC' => 'Pre-Chorus$suffix',
      'T' => 'Tag$suffix',
      'O' || 'E' => 'Outro$suffix',
      'I' => 'Intro$suffix',
      'R' => 'Refrain$suffix',
      _ => trimmed,
    };
  }

  /// Resolves the lyric section label to display on a Cue Panel card for a song
  /// slide (e.g. `Verse 1`, `Chorus`, `Bridge`) instead of repeating the song title.
  ///
  /// Handles:
  /// 1. Explicit [stanzaTag] (expanding compact codes like `V1`, `C`, `B`, `PC`).
  /// 2. Legacy saved song slides where [stanzaTag] is null and [header] follows
  ///    the `Song Title - Verse 1` pattern.
  /// 3. Fallback `Verse <slideIndex + 1>` when neither is available.
  static String resolveCueLabel({
    String? stanzaTag,
    required String header,
    required int slideIndex,
  }) {
    final tag = stanzaTag?.trim() ?? '';
    if (tag.isNotEmpty) {
      return labelForTag(tag);
    }
    final sepIndex = header.lastIndexOf(' - ');
    if (sepIndex >= 0 && sepIndex + 3 < header.length) {
      final trailing = header.substring(sepIndex + 3).trim();
      if (trailing.isNotEmpty) {
        return labelForTag(trailing);
      }
    }
    return 'Verse ${slideIndex + 1}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tag': tag,
    'label': label,
    'rawLyrics': rawLyrics,
  };

  factory SongVerseItem.fromJson(Map<String, dynamic> json, {int index = 0}) {
    final tag = (json['tag'] ?? json['Tag'] ?? 'V${index + 1}').toString();
    final label = (json['label'] ?? json['Label'])?.toString();
    final rawLyrics = (json['rawLyrics'] ??
            json['lyrics'] ??
            json['Lyrics'] ??
            json['text'] ??
            json['Text'] ??
            '')
        .toString();
    return SongVerseItem(
      id: (json['id'] ?? 'v_$index').toString(),
      tag: tag,
      label: (label != null && label.isNotEmpty) ? label : labelForTag(tag),
      rawLyrics: rawLyrics,
    );
  }
}

/// Represents a worship song / hymn in a Songbook.
@immutable
class SongItem {
  static const String zsongFormat = 'zestage.song.v1';

  final String id;
  final int? dbId;
  final String? songbookId;
  final int? number;
  final String title;
  final String author;
  final String copyright;
  final String? ccliNumber;
  final String musicalKey;
  final List<SongVerseItem> verses;

  const SongItem({
    required this.id,
    this.dbId,
    this.songbookId,
    this.number,
    required this.title,
    required this.author,
    required this.copyright,
    this.ccliNumber,
    this.musicalKey = 'G',
    required this.verses,
  });

  SongItem copyWith({
    String? id,
    int? dbId,
    String? songbookId,
    int? number,
    bool clearNumber = false,
    String? title,
    String? author,
    String? copyright,
    String? ccliNumber,
    bool clearCcli = false,
    String? musicalKey,
    List<SongVerseItem>? verses,
  }) {
    return SongItem(
      id: id ?? this.id,
      dbId: dbId ?? this.dbId,
      songbookId: songbookId ?? this.songbookId,
      number: clearNumber ? null : (number ?? this.number),
      title: title ?? this.title,
      author: author ?? this.author,
      copyright: copyright ?? this.copyright,
      ccliNumber: clearCcli ? null : (ccliNumber ?? this.ccliNumber),
      musicalKey: musicalKey ?? this.musicalKey,
      verses: verses ?? this.verses,
    );
  }

  Map<String, dynamic> toJson({bool includeFormat = false}) => {
    if (includeFormat) 'format': zsongFormat,
    'id': id,
    if (number != null) 'number': number,
    'title': title,
    'author': author,
    'copyright': copyright,
    if (ccliNumber != null && ccliNumber!.isNotEmpty) 'ccliNumber': ccliNumber,
    'musicalKey': musicalKey,
    'verses': verses.map((v) => v.toJson()).toList(),
  };

  factory SongItem.fromJson(Map<String, dynamic> json, {int index = 0}) {
    final rawVerses = (json['verses'] ??
            json['Verses'] ??
            json['songSlides'] ??
            json['SongSlides'] ??
            const <dynamic>[]) as List<dynamic>;
    final verses = <SongVerseItem>[];
    for (var i = 0; i < rawVerses.length; i++) {
      final item = rawVerses[i];
      if (item is Map<String, dynamic>) {
        verses.add(SongVerseItem.fromJson(item, index: i));
      }
    }
    final rawAuthors = json['authors'] ?? json['Authors'];
    final authorStr = (json['author'] ?? json['Author'])?.toString() ??
        (rawAuthors is List && rawAuthors.isNotEmpty
            ? rawAuthors.map((a) => a.toString()).join(', ')
            : 'Unknown');
    return SongItem(
      id: (json['id'] ?? 'song_$index').toString(),
      songbookId: json['songbookId'] as String?,
      number: (json['number'] ?? json['Number']) is int
          ? (json['number'] ?? json['Number']) as int
          : int.tryParse((json['number'] ?? '').toString()),
      title: (json['title'] ?? json['Title'] ?? 'Untitled Song').toString(),
      author: authorStr,
      copyright:
          (json['copyright'] ?? json['Copyright'] ?? 'Public Domain')
              .toString(),
      ccliNumber: (json['ccliNumber'] ?? json['ccli'] ?? json['CCLI'])
          ?.toString(),
      musicalKey:
          (json['musicalKey'] ?? json['key'] ?? json['Tonality'] ?? 'G')
              .toString(),
      verses: verses,
    );
  }
}

/// Summary metadata for a Songbook / Collection stored in SQLite.
@immutable
class SongBookSummary {
  final String id;
  final String abbreviation;
  final String title;
  final String? author;
  final String? copyright;
  final int songCount;
  final DateTime updatedAt;

  const SongBookSummary({
    required this.id,
    required this.abbreviation,
    required this.title,
    this.author,
    this.copyright,
    required this.songCount,
    required this.updatedAt,
  });
}

/// Open, portable Zestage Songbook Collection model (`.zsongs` / `.json`).
@immutable
class SongBookCollection {
  static const String zsongsFormat = 'zestage.songbook.v1';

  final String id;
  final String abbreviation;
  final String title;
  final String? author;
  final String? copyright;
  final List<SongItem> songs;

  const SongBookCollection({
    required this.id,
    required this.abbreviation,
    required this.title,
    this.author,
    this.copyright,
    required this.songs,
  });

  Map<String, dynamic> toJson() => {
    'format': zsongsFormat,
    'id': id,
    'abbreviation': abbreviation,
    'title': title,
    if (author != null && author!.isNotEmpty) 'author': author,
    if (copyright != null && copyright!.isNotEmpty) 'copyright': copyright,
    'songs': songs.map((s) => s.toJson()).toList(),
  };

  factory SongBookCollection.fromJson(Map<String, dynamic> json) {
    final title = (json['title'] ?? json['Title'] ?? 'Imported Songbook')
        .toString();
    final abbrev = (json['abbreviation'] ??
            json['Abbreviation'] ??
            title.split(' ').first)
        .toString();
    final id = (json['id'] ??
            json['Guid'] ??
            'sb_${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}')
        .toString();
    final rawSongs =
        (json['songs'] ?? json['Songs'] ?? const <dynamic>[]) as List<dynamic>;
    final songs = <SongItem>[];
    for (var i = 0; i < rawSongs.length; i++) {
      final item = rawSongs[i];
      if (item is Map<String, dynamic>) {
        songs.add(SongItem.fromJson(item, index: i));
      }
    }
    return SongBookCollection(
      id: id,
      abbreviation: abbrev,
      title: title,
      author: (json['author'] ?? json['Author'])?.toString(),
      copyright: (json['copyright'] ?? json['Copyright'])?.toString(),
      songs: songs,
    );
  }
}
