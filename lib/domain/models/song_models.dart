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

/// Represents a stanza (Verse, Chorus, Bridge) within a [Song].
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
}

/// Represents a worship song / hymn in a Songbook.
@immutable
class SongItem {
  final String id;
  final int? number;
  final String title;
  final String author;
  final String copyright;
  final String? ccliNumber;
  final String musicalKey;
  final List<SongVerseItem> verses;

  const SongItem({
    required this.id,
    this.number,
    required this.title,
    required this.author,
    required this.copyright,
    this.ccliNumber,
    this.musicalKey = 'G',
    required this.verses,
  });
}
