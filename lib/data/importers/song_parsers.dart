import 'dart:convert';

import '../../domain/models/song_models.dart';

/// Pure-Dart parser for ChordPro (`.cho`, `.pro`, `.chopro`, `.crd`) song files.
abstract final class ChordProParser {
  static final RegExp _directiveRegex = RegExp(r'^\{([^:}]+)(?::\s*(.*))?\}$');

  static bool looksLikeChordPro(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    return RegExp(
      r'^\s*\{(?:title|t|artist|author|key|ccli|copyright|start_of_|so[vcb])\b',
      caseSensitive: false,
      multiLine: true,
    ).hasMatch(trimmed);
  }

  static SongItem parse(String content, {String? fallbackTitle}) {
    final lines = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');

    String title = fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : 'Untitled Song';
    String author = 'Unknown';
    String copyright = 'Public Domain';
    String? ccli;
    String musicalKey = 'G';

    final verses = <SongVerseItem>[];
    String currentTag = 'V1';
    String currentLabel = 'Verse 1';
    final currentLines = <String>[];
    int verseCount = 0;
    int chorusCount = 0;
    int bridgeCount = 0;
    bool inSection = false;

    void flushSection() {
      final text = currentLines.join('\n').trim();
      currentLines.clear();
      if (text.isEmpty) return;
      verses.add(
        SongVerseItem(
          id: 'v_${verses.length}',
          tag: currentTag,
          label: currentLabel,
          rawLyrics: text,
        ),
      );
    }

    void startSection(String kind, [String? explicitLabel]) {
      flushSection();
      inSection = true;
      final normalized = kind.toLowerCase();
      if (normalized.contains('chorus')) {
        chorusCount++;
        currentTag = chorusCount == 1 ? 'C' : 'C$chorusCount';
        currentLabel = explicitLabel?.isNotEmpty == true
            ? explicitLabel!
            : (chorusCount == 1 ? 'Chorus' : 'Chorus $chorusCount');
      } else if (normalized.contains('bridge')) {
        bridgeCount++;
        currentTag = bridgeCount == 1 ? 'B' : 'B$bridgeCount';
        currentLabel = explicitLabel?.isNotEmpty == true
            ? explicitLabel!
            : (bridgeCount == 1 ? 'Bridge' : 'Bridge $bridgeCount');
      } else if (normalized.contains('pre')) {
        currentTag = 'P';
        currentLabel = explicitLabel?.isNotEmpty == true
            ? explicitLabel!
            : 'Pre-Chorus';
      } else {
        verseCount++;
        currentTag = 'V$verseCount';
        currentLabel = explicitLabel?.isNotEmpty == true
            ? explicitLabel!
            : 'Verse $verseCount';
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.startsWith('#')) continue;

      if (line.isEmpty) {
        if (!inSection && currentLines.isNotEmpty) {
          if (verseCount == 0 && verses.isEmpty) {
            verseCount = 1;
            currentTag = 'V1';
            currentLabel = 'Verse 1';
          }
          flushSection();
          verseCount++;
          currentTag = 'V$verseCount';
          currentLabel = 'Verse $verseCount';
        }
        continue;
      }

      final match = _directiveRegex.firstMatch(line);
      if (match != null) {
        final name = match.group(1)!.trim().toLowerCase();
        final value = (match.group(2) ?? '').trim();

        switch (name) {
          case 'title':
          case 't':
            if (value.isNotEmpty) title = value;
            break;
          case 'artist':
          case 'author':
          case 'composer':
          case 'lyricist':
            if (value.isNotEmpty) {
              author = author == 'Unknown' ? value : '$author, $value';
            }
            break;
          case 'copyright':
            if (value.isNotEmpty) copyright = value;
            break;
          case 'ccli':
          case 'ccli_song_number':
            if (value.isNotEmpty) ccli = value;
            break;
          case 'key':
            if (value.isNotEmpty) musicalKey = value;
            break;
          case 'start_of_verse':
          case 'sov':
            startSection('verse', value);
            break;
          case 'start_of_chorus':
          case 'soc':
            startSection('chorus', value);
            break;
          case 'start_of_bridge':
          case 'sob':
            startSection('bridge', value);
            break;
          case 'end_of_verse':
          case 'eov':
          case 'end_of_chorus':
          case 'eoc':
          case 'end_of_bridge':
          case 'eob':
            flushSection();
            inSection = false;
            break;
          case 'comment':
          case 'c':
          case 'comment_italic':
          case 'ci':
            if (RegExp(
              r'^(verse|chorus|bridge|pre-?chorus|tag|outro|intro)',
              caseSensitive: false,
            ).hasMatch(value)) {
              startSection(value, value);
            }
            break;
          default:
            break;
        }
        continue;
      }

      if (verses.isEmpty &&
          currentLines.isEmpty &&
          !inSection &&
          verseCount == 0) {
        verseCount = 1;
        currentTag = 'V1';
        currentLabel = 'Verse 1';
      }
      currentLines.add(line);
    }

    flushSection();

    if (verses.isEmpty) {
      verses.add(
        const SongVerseItem(
          id: 'v_0',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics: '',
        ),
      );
    }

    return SongItem(
      id: 'cho_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      author: author,
      copyright: copyright,
      ccliNumber: ccli,
      musicalKey: musicalKey,
      verses: verses,
    );
  }
}

/// Pure-Dart parser for OpenLyrics XML (`.xml`, OpenLyrics 0.8/0.9 standard).
abstract final class OpenLyricsParser {
  static bool looksLikeOpenLyrics(String content) {
    final trimmed = content.trim();
    return trimmed.contains('<song') && trimmed.contains('<lyrics');
  }

  static SongItem parse(String xmlContent, {String? fallbackTitle}) {
    final titleMatch = RegExp(
      r'<title(?:\s[^>]*)?>(.*?)</title>',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(xmlContent);
    final title = _decodeXmlEntities(
      titleMatch?.group(1)?.trim() ??
          (fallbackTitle?.trim().isNotEmpty == true
              ? fallbackTitle!.trim()
              : 'Untitled Song'),
    );

    final authorMatches = RegExp(
      r'<author(?:\s[^>]*)?>(.*?)</author>',
      dotAll: true,
      caseSensitive: false,
    ).allMatches(xmlContent);
    final authors = authorMatches
        .map((m) => _decodeXmlEntities(m.group(1)!.trim()))
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList();
    final author = authors.isNotEmpty ? authors.join(', ') : 'Unknown';

    final copyMatch = RegExp(
      r'<copyright[^>]*>(.*?)</copyright>',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(xmlContent);
    final copyright = _decodeXmlEntities(
      copyMatch?.group(1)?.trim() ?? 'Public Domain',
    );

    final ccliMatch = RegExp(
      r'<ccliNo[^>]*>(.*?)</ccliNo>',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(xmlContent);
    final ccliRaw = _decodeXmlEntities(ccliMatch?.group(1)?.trim() ?? '');
    final ccli = ccliRaw.isNotEmpty ? ccliRaw : null;

    final keyMatch = RegExp(
      r'<key[^>]*>(.*?)</key>',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(xmlContent);
    final musicalKey = _decodeXmlEntities(keyMatch?.group(1)?.trim() ?? 'G');

    final verseRegex = RegExp(
      r'<verse\s+[^>]*name\s*=\s*"([^"]+)"[^>]*>(.*?)</verse>',
      dotAll: true,
      caseSensitive: false,
    );
    final verses = <SongVerseItem>[];
    for (final match in verseRegex.allMatches(xmlContent)) {
      final rawName = match.group(1)!.trim().toUpperCase();
      final inner = match.group(2)!;
      final linesMatches = RegExp(
        r'<lines[^>]*>(.*?)</lines>',
        dotAll: true,
        caseSensitive: false,
      ).allMatches(inner);

      final lineBlocks = <String>[];
      for (final lm in linesMatches) {
        var block = lm.group(1)!;
        // Convert OpenLyrics <chord name="G"/> tags into inline [G] chords!
        block = block.replaceAllMapped(
          RegExp(
            r'<chord\s+[^>]*name\s*=\s*"([^"]+)"[^>]*/?>',
            caseSensitive: false,
          ),
          (cm) => '[${cm.group(1)!.trim()}]',
        );
        block = block.replaceAll(
          RegExp(r'<br\s*/?>', caseSensitive: false),
          '\n',
        );
        block = block.replaceAll(RegExp(r'<[^>]+>'), '');
        block = _decodeXmlEntities(block);
        final cleanedLines = block
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .join('\n');
        if (cleanedLines.isNotEmpty) {
          lineBlocks.add(cleanedLines);
        }
      }

      final lyrics = lineBlocks.join('\n\n').trim();
      if (lyrics.isNotEmpty) {
        verses.add(
          SongVerseItem(
            id: 'ol_${verses.length}',
            tag: rawName,
            label: SongVerseItem.labelForTag(rawName),
            rawLyrics: lyrics,
          ),
        );
      }
    }

    if (verses.isEmpty) {
      verses.add(
        const SongVerseItem(
          id: 'ol_0',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics: '',
        ),
      );
    }

    return SongItem(
      id: 'ol_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      author: author,
      copyright: copyright,
      ccliNumber: ccli,
      musicalKey: musicalKey.isEmpty ? 'G' : musicalKey,
      verses: verses,
    );
  }

  static String _decodeXmlEntities(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
  }
}

/// Pure-Dart parser for CCLI SongSelect (`.txt`/`.usr`) and plain-text lyrics.
abstract final class PlainTextSongParser {
  static final RegExp _sectionHeaderRegex = RegExp(
    r'^\[?(Verse|Chorus|Bridge|Pre-?Chorus|Tag|Outro|Intro|Ending|Refrain|V|C|B|P)(\s*\d*)\]?:?$',
    caseSensitive: false,
  );

  static SongItem parse(String content, {String? fallbackTitle}) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    // Handle SongSelect .usr INI format if detected
    if (normalized.contains('[File]') && normalized.contains('Fields=')) {
      return _parseSongSelectUsr(normalized, fallbackTitle: fallbackTitle);
    }

    final lines = normalized.split('\n');
    String title = fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : '';
    String author = 'Unknown';
    String copyright = 'Public Domain';
    String? ccli;
    String musicalKey = 'G';

    final verses = <SongVerseItem>[];
    String? currentTag;
    String? currentLabel;
    final currentLines = <String>[];
    int autoVerse = 0;

    void flushStanza() {
      final text = currentLines.join('\n').trim();
      currentLines.clear();
      if (text.isEmpty) return;
      final tag = currentTag ?? 'V${++autoVerse}';
      final label = currentLabel ?? SongVerseItem.labelForTag(tag);
      verses.add(
        SongVerseItem(
          id: 'txt_${verses.length}',
          tag: tag,
          label: label,
          rawLyrics: text,
        ),
      );
      currentTag = null;
      currentLabel = null;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();

      if (line.isEmpty) {
        flushStanza();
        continue;
      }

      // Metadata lines (SongSelect / plain headers)
      final ccliMatch = RegExp(
        r'^CCLI\s+Song\s*#?\s*:?\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(line);
      if (ccliMatch != null) {
        ccli = ccliMatch.group(1)!.trim();
        continue;
      }

      final metaMatch = RegExp(
        r'^(Title|Author|Authors|Artist|Words|Key|Copyright)\s*:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (metaMatch != null && verses.isEmpty && currentLines.isEmpty) {
        final key = metaMatch.group(1)!.toLowerCase();
        final value = metaMatch.group(2)!.trim();
        if (key == 'title') {
          title = value;
        } else if (key == 'author' ||
            key == 'authors' ||
            key == 'artist' ||
            key == 'words') {
          author = value;
        } else if (key == 'key') {
          musicalKey = value;
        } else if (key == 'copyright') {
          copyright = value;
        }
        continue;
      }

      if (line.startsWith('©') || line.toLowerCase().startsWith('(c)')) {
        copyright = line;
        continue;
      }

      // Section header line (e.g. "Verse 1", "[Chorus]", "Bridge:")
      final secMatch = _sectionHeaderRegex.firstMatch(line);
      if (secMatch != null) {
        flushStanza();
        final kind = secMatch.group(1)!.toLowerCase();
        final num = secMatch.group(2)!.trim();
        currentTag = _tagFromKind(kind, num, () => ++autoVerse);
        currentLabel = SongVerseItem.labelForTag(currentTag!);
        continue;
      }

      // First standalone line before a blank line often acts as Title in SongSelect .txt
      if (title.isEmpty &&
          verses.isEmpty &&
          currentLines.isEmpty &&
          currentTag == null &&
          i + 1 < lines.length &&
          lines[i + 1].trim().isEmpty) {
        title = line;
        continue;
      }

      currentLines.add(line);
    }

    flushStanza();

    if (title.isEmpty) {
      title = verses.isNotEmpty
          ? verses.first.cleanLyrics.split('\n').first.trim()
          : 'Untitled Song';
    }
    if (verses.isEmpty) {
      verses.add(
        const SongVerseItem(
          id: 'txt_0',
          tag: 'V1',
          label: 'Verse 1',
          rawLyrics: '',
        ),
      );
    }

    return SongItem(
      id: 'txt_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      author: author,
      copyright: copyright,
      ccliNumber: ccli,
      musicalKey: musicalKey,
      verses: verses,
    );
  }

  static SongItem _parseSongSelectUsr(String content, {String? fallbackTitle}) {
    String field(String key) {
      final m = RegExp('^$key=(.*)\$', multiLine: true).firstMatch(content);
      return m?.group(1)?.trim() ?? '';
    }

    final title = field('Title').isNotEmpty
        ? field('Title')
        : (fallbackTitle ?? 'Untitled Song');
    final author = field('Author').isNotEmpty
        ? field('Author').replaceAll('|', ', ')
        : 'Unknown';
    final copyright = field('Copyright').isNotEmpty
        ? field('Copyright')
        : 'Public Domain';
    final ccli = field('CCLI').isNotEmpty ? field('CCLI') : null;
    final key = field('Keys').isNotEmpty ? field('Keys') : 'G';

    final rawFields = field('Fields').split('/t');
    final rawTypes = field('Type').split('/t');
    final verses = <SongVerseItem>[];
    for (var i = 0; i < rawFields.length; i++) {
      final lyrics = rawFields[i].replaceAll('/n', '\n').trim();
      if (lyrics.isEmpty) continue;
      final type = i < rawTypes.length ? rawTypes[i].trim() : 'V${i + 1}';
      final tag = type.isNotEmpty ? type : 'V${i + 1}';
      verses.add(
        SongVerseItem(
          id: 'usr_$i',
          tag: tag,
          label: SongVerseItem.labelForTag(tag),
          rawLyrics: lyrics,
        ),
      );
    }

    return SongItem(
      id: 'usr_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      author: author,
      copyright: copyright,
      ccliNumber: ccli,
      musicalKey: key,
      verses: verses.isEmpty
          ? const [
              SongVerseItem(
                id: 'usr_0',
                tag: 'V1',
                label: 'Verse 1',
                rawLyrics: '',
              ),
            ]
          : verses,
    );
  }

  static String _tagFromKind(
    String kind,
    String num,
    int Function() nextVerse,
  ) {
    if (kind == 'v' || kind == 'verse') {
      return 'V${num.isNotEmpty ? num : nextVerse()}';
    }
    if (kind == 'c' || kind == 'chorus' || kind == 'refrain') {
      return 'C$num';
    }
    if (kind == 'b' || kind == 'bridge') {
      return 'B$num';
    }
    if (kind == 'p' || kind.startsWith('pre')) {
      return 'P$num';
    }
    if (kind == 'tag') return 'T$num';
    if (kind == 'outro' || kind == 'ending') return 'O$num';
    if (kind == 'intro') return 'I$num';
    return 'V${nextVerse()}';
  }
}

/// Open Zestage Songbook / Single-Song JSON & ChordPro encoder/decoder.
abstract final class ZestageSongFormat {
  static SongBookCollection parseJson(
    String jsonContent, {
    String? fallbackTitle,
  }) {
    final decoded = jsonDecode(jsonContent);
    if (decoded is List<dynamic>) {
      final songs = <SongItem>[];
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is Map<String, dynamic>) {
          songs.add(SongItem.fromJson(item, index: i));
        }
      }
      final title = fallbackTitle?.trim().isNotEmpty == true
          ? fallbackTitle!.trim()
          : 'Imported Songs';
      return SongBookCollection(
        id: 'sb_${DateTime.now().microsecondsSinceEpoch}',
        abbreviation: _abbrev(title),
        title: title,
        songs: songs,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object or array of songs');
    }

    // Collection format: { songs: [...] } or { Songs: [...] }
    if (decoded.containsKey('songs') || decoded.containsKey('Songs')) {
      return SongBookCollection.fromJson(decoded);
    }

    // Single song format: { title: ..., verses: [...] }
    final song = SongItem.fromJson(decoded);
    final title = fallbackTitle?.trim().isNotEmpty == true
        ? fallbackTitle!.trim()
        : 'My Songs';
    return SongBookCollection(
      id: 'sb_${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
      abbreviation: _abbrev(title),
      title: title,
      songs: [song],
    );
  }

  static String encodeCollection(SongBookCollection collection) {
    return const JsonEncoder.withIndent('  ').convert(collection.toJson());
  }

  static String encodeSingleSong(SongItem song) {
    return const JsonEncoder.withIndent('  ')
        .convert(song.toJson(includeFormat: true));
  }

  static String encodeChordPro(SongItem song) {
    final buf = StringBuffer()..writeln('{title: ${song.title}}');
    if (song.author.isNotEmpty && song.author != 'Unknown') {
      buf.writeln('{artist: ${song.author}}');
    }
    if (song.musicalKey.isNotEmpty) {
      buf.writeln('{key: ${song.musicalKey}}');
    }
    if (song.ccliNumber != null && song.ccliNumber!.isNotEmpty) {
      buf.writeln('{ccli: ${song.ccliNumber}}');
    }
    if (song.copyright.isNotEmpty) {
      buf.writeln('{copyright: ${song.copyright}}');
    }
    buf.writeln();

    for (final verse in song.verses) {
      final tagUpper = verse.tag.toUpperCase();
      if (tagUpper.startsWith('C')) {
        buf.writeln('{start_of_chorus: ${verse.label}}');
        buf.writeln(verse.rawLyrics.trim());
        buf.writeln('{end_of_chorus}');
      } else if (tagUpper.startsWith('B')) {
        buf.writeln('{start_of_bridge: ${verse.label}}');
        buf.writeln(verse.rawLyrics.trim());
        buf.writeln('{end_of_bridge}');
      } else {
        buf.writeln('{start_of_verse: ${verse.label}}');
        buf.writeln(verse.rawLyrics.trim());
        buf.writeln('{end_of_verse}');
      }
      buf.writeln();
    }
    return buf.toString().trimRight();
  }

  static String _abbrev(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'SB';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length.clamp(1, 4))
          .toUpperCase();
    }
    return parts.take(4).map((p) => p[0].toUpperCase()).join();
  }
}
