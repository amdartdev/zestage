import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Abstract local speech-to-text transcriber consuming 16 kHz mono `f32`
/// utterances produced by the Rust VAD segmenter.
abstract class SpeechTranscriber {
  Future<String> transcribe(Float32List mono16kSamples);
}

/// Computes Whisper's dynamic `audio_ctx` Mel encoder frame count for a clip
/// of [numSamples] at [sampleRate] Hz:
/// `min(1500, ceil(secs / 30.0 * 1500) + 64)` (5x-10x faster on short clips
/// than Whisper's default 30-second 1500-frame encoder window).
int computeDynamicAudioCtx(int numSamples, {int sampleRate = 16000}) {
  const maxAudioCtx = 1500;
  const padFrames = 64; // ~1.28s margin
  final secs = numSamples / sampleRate;
  final rawFrames = ((secs / 30.0) * maxAudioCtx).ceil();
  return (rawFrames + padFrames).clamp(padFrames, maxAudioCtx);
}

/// Checks whether a Whisper transcript is a known non-sermon hallucination or
/// decoder repetition loop. Returns the rejection reason, or `null` if clean.
String? detectWhisperHallucination(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 'empty';

  final lower = trimmed.toLowerCase();
  const exactArtifacts = {
    'thank you.',
    'thank you',
    'thanks.',
    'bye.',
    'you',
    'amen.',
    'chapter.',
    'chapter',
    'verse.',
    'chapter, verse.',
    'chapter, verse',
    'bible scripture references.',
  };
  if (exactArtifacts.contains(lower)) {
    return 'short silence artifact';
  }

  const adMarkers = [
    'subscribe',
    'click the link',
    'sponsored',
    'promo code',
    'download the app',
    'brought to you by',
    'thanks for watching',
    'thank you for watching',
    'like and subscribe',
    'www.',
    '.com',
  ];
  for (final marker in adMarkers) {
    if (lower.contains(marker)) {
      return 'non-sermon ad/outro hallucination';
    }
  }

  // Repetitive token-loop guard (4+ consecutive identical words)
  final words = lower.split(RegExp(r'\s+'));
  if (words.length >= 4) {
    var run = 1;
    for (var i = 1; i < words.length; i++) {
      if (words[i] == words[i - 1]) {
        run++;
        if (run >= 4) {
          return 'repetitive token loop';
        }
      } else {
        run = 1;
      }
    }
  }
  return null;
}

/// Model tier descriptor for hardware-adaptive local Whisper selection.
class WhisperModelTier {
  final String id;
  final String filename;
  final String label;
  final int sizeMb;
  final String accuracyNote;

  const WhisperModelTier({
    required this.id,
    required this.filename,
    required this.label,
    required this.sizeMb,
    required this.accuracyNote,
  });

  static const List<WhisperModelTier> catalog = [
    WhisperModelTier(
      id: 'large-v3-turbo-q5_0',
      filename: 'ggml-large-v3-turbo-q5_0.bin',
      label: 'Whisper Large v3 Turbo (Q5_0)',
      sizeMb: 574,
      accuracyNote: 'Highest accuracy — recommended for Vulkan/CUDA GPU',
    ),
    WhisperModelTier(
      id: 'medium.en-q5_0',
      filename: 'ggml-medium.en-q5_0.bin',
      label: 'Whisper Medium EN (Q5_0)',
      sizeMb: 539,
      accuracyNote: 'High English accuracy — fast GPU / strong CPU',
    ),
    WhisperModelTier(
      id: 'small.en-q5_1',
      filename: 'ggml-small.en-q5_1.bin',
      label: 'Whisper Small EN (Q5_1)',
      sizeMb: 190,
      accuracyNote: 'Balanced accuracy & speed — recommended CPU tier',
    ),
    WhisperModelTier(
      id: 'base.en-q5_1',
      filename: 'ggml-base.en-q5_1.bin',
      label: 'Whisper Base EN (Q5_1)',
      sizeMb: 60,
      accuracyNote: 'Lightweight — low-power CPU fallback',
    ),
    WhisperModelTier(
      id: 'tiny.en',
      filename: 'ggml-tiny.en.bin',
      label: 'Whisper Tiny EN',
      sizeMb: 75,
      accuracyNote: 'Ultra-fast speculative partials',
    ),
  ];
}

/// Result of a 4-second real-time factor (RTF) benchmark for a local model.
class WhisperSelfTestResult {
  final double clipSeconds;
  final int elapsedMs;
  final double realTimeFactor;
  final bool passed;

  const WhisperSelfTestResult({
    required this.clipSeconds,
    required this.elapsedMs,
    required this.realTimeFactor,
    required this.passed,
  });

  @override
  String toString() =>
      'RTF=${realTimeFactor.toStringAsFixed(2)}x (${elapsedMs}ms for '
      '${clipSeconds.toStringAsFixed(1)}s clip) -> ${passed ? "PASS" : "TOO SLOW"}';
}

/// Benchmarks a [SpeechTranscriber] on a 4.0-second test clip and certifies
/// whether it runs within the live real-time budget (`RTF <= 0.5x` by default).
Future<WhisperSelfTestResult> runWhisperSelfTest(
  SpeechTranscriber transcriber, {
  double clipSeconds = 4.0,
  double maxRealTimeFactor = 0.5,
}) async {
  final sampleCount = (clipSeconds * 16000).round();
  final testClip = Float32List(sampleCount);
  final sw = Stopwatch()..start();
  await transcriber.transcribe(testClip);
  sw.stop();

  final rtf = (sw.elapsedMilliseconds / 1000.0) / clipSeconds;
  return WhisperSelfTestResult(
    clipSeconds: clipSeconds,
    elapsedMs: sw.elapsedMilliseconds,
    realTimeFactor: rtf,
    passed: rtf <= maxRealTimeFactor,
  );
}

/// Encodes 16 kHz mono `f32` samples (`[-1.0, 1.0]`) into a standard RIFF
/// PCM16 WAV byte buffer suitable for `whisper-cli`, `whisper-server`, or
/// saving debug utterances.
Uint8List encodeMono16kWav(Float32List samples, {int sampleRate = 16000}) {
  final numSamples = samples.length;
  final dataByteLength = numSamples * 2;
  final buffer = ByteData(44 + dataByteLength);

  void writeAscii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      buffer.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataByteLength, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little); // PCM chunk size
  buffer.setUint16(20, 1, Endian.little); // PCM format
  buffer.setUint16(22, 1, Endian.little); // Mono
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
  buffer.setUint16(32, 2, Endian.little); // Block align
  buffer.setUint16(34, 16, Endian.little); // Bits per sample
  writeAscii(36, 'data');
  buffer.setUint32(40, dataByteLength, Endian.little);

  for (var i = 0; i < numSamples; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    final pcm16 = (clamped * 32767.0).round().clamp(-32768, 32767);
    buffer.setInt16(44 + i * 2, pcm16, Endian.little);
  }
  return buffer.buffer.asUint8List();
}

/// Local `whisper.cpp` (`whisper-cli`) transcriber runner with dynamic
/// `audio_ctx` sizing and an initial 66-book biblical hotword prompt.
class WhisperCliTranscriber implements SpeechTranscriber {
  static const String defaultBiblePrompt =
      'Genesis, Exodus, Leviticus, Numbers, Deuteronomy, Joshua, Judges, Ruth, '
      '1 Samuel, 2 Samuel, 1 Kings, 2 Kings, 1 Chronicles, 2 Chronicles, Ezra, '
      'Nehemiah, Esther, Job, Psalms, Proverbs, Ecclesiastes, Song of Solomon, '
      'Isaiah, Jeremiah, Lamentations, Ezekiel, Daniel, Hosea, Joel, Amos, '
      'Obadiah, Jonah, Micah, Nahum, Habakkuk, Zephaniah, Haggai, Zechariah, '
      'Malachi, Matthew, Mark, Luke, John, Acts, Romans, 1 Corinthians, '
      '2 Corinthians, Galatians, Ephesians, Philippians, Colossians, '
      '1 Thessalonians, 2 Thessalonians, 1 Timothy, 2 Timothy, Titus, Philemon, '
      'Hebrews, James, 1 Peter, 2 Peter, 1 John, 2 John, 3 John, Jude, Revelation.';

  final String executablePath;
  final String modelPath;
  final String initialPrompt;
  final int threads;

  const WhisperCliTranscriber({
    required this.executablePath,
    required this.modelPath,
    this.initialPrompt = defaultBiblePrompt,
    this.threads = 4,
  });

  @override
  Future<String> transcribe(Float32List mono16kSamples) async {
    if (mono16kSamples.isEmpty) return '';
    final audioCtx = computeDynamicAudioCtx(mono16kSamples.length);
    final tempDir = await Directory.systemTemp.createTemp('zestage_stt_');
    final wavFile = File('${tempDir.path}${Platform.pathSeparator}utterance.wav');
    try {
      await wavFile.writeAsBytes(encodeMono16kWav(mono16kSamples), flush: true);
      final result = await Process.run(executablePath, [
        '-m',
        modelPath,
        '-f',
        wavFile.path,
        '-t',
        '$threads',
        '-l',
        'en',
        '-bo',
        '1',
        '-ac',
        '$audioCtx',
        '-sns',
        '-nth',
        '0.60',
        '-et',
        '2.40',
        '-lpt',
        '-1.00',
        '--no-timestamps',
        '--prompt',
        initialPrompt,
      ]);
      if (result.exitCode != 0) {
        throw ProcessException(
          executablePath,
          const [],
          result.stderr.toString(),
          result.exitCode,
        );
      }
      final cleaned = WhisperServerTranscriber.cleanWhisperTranscript(
        result.stdout.toString(),
      );
      return detectWhisperHallucination(cleaned) == null ? cleaned : '';
    } finally {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  }
}

/// Persistent local `whisper-server.exe` transcriber that keeps the Whisper
/// model warm in RAM and serves `/inference` over localhost with scaled
/// `audio_ctx` (default `256` = ~5.1s window -> ~5.8x faster encoder on short
/// utterances), greedy `best-of=1`, `suppress-nst`, and hallucination filtering.
class WhisperServerTranscriber implements SpeechTranscriber {
  final String executablePath;
  final String modelPath;
  final String initialPrompt;
  final int threads;
  final int audioCtx;
  final String host;
  final int port;
  final bool carryRollingContext;

  Process? _process;
  int _boundPort = 0;
  String _recentContext = '';
  final HttpClient _http = HttpClient();

  WhisperServerTranscriber({
    required this.executablePath,
    required this.modelPath,
    this.initialPrompt = WhisperCliTranscriber.defaultBiblePrompt,
    this.threads = 4,
    this.audioCtx = 256, // ~5.1s Mel window (5.8x faster than default 1500)
    this.host = '127.0.0.1',
    this.port = 0,
    this.carryRollingContext = true,
  });

  bool get isRunning => _process != null;
  int get activePort => _boundPort;

  /// Starts `whisper-server` and waits until the HTTP server accepts requests.
  Future<void> start({Duration startupTimeout = const Duration(seconds: 30)}) async {
    if (_process != null) return;

    if (port == 0) {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _boundPort = probe.port;
      await probe.close();
    } else {
      _boundPort = port;
    }

    _process = await Process.start(
      executablePath,
      [
        '--host',
        host,
        '--port',
        '$_boundPort',
        '-m',
        modelPath,
        '-t',
        '$threads',
        '--language',
        'en',
        '--best-of',
        '1',
        '--audio-ctx',
        '$audioCtx',
        '--suppress-nst',
        '--no-speech-thold',
        '0.60',
        '--entropy-thold',
        '2.40',
        '--logprob-thold',
        '-1.00',
        '--flash-attn',
        '--no-timestamps',
        '--prompt',
        initialPrompt,
        '--carry-initial-prompt',
      ],
      runInShell: false,
    );

    // Drain stdout/stderr so the child process never blocks on full pipe buffers
    _process!.stdout.listen((_) {});
    _process!.stderr.listen((_) {});

    final deadline = DateTime.now().add(startupTimeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        final req = await _http
            .getUrl(Uri.http('$host:$_boundPort', '/'))
            .timeout(const Duration(milliseconds: 500));
        final res = await req.close().timeout(const Duration(milliseconds: 500));
        await res.drain<void>();
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }

    await dispose();
    throw TimeoutException(
      'whisper-server did not become ready within ${startupTimeout.inSeconds}s.',
    );
  }

  @override
  Future<String> transcribe(Float32List mono16kSamples) async {
    if (mono16kSamples.isEmpty) return '';
    if (_process == null) {
      await start();
    }

    final wavBytes = encodeMono16kWav(mono16kSamples);
    final boundary = '----ZestageWhisper${DateTime.now().microsecondsSinceEpoch}';
    final effectivePrompt = (carryRollingContext && _recentContext.isNotEmpty)
        ? '$initialPrompt $_recentContext'
        : initialPrompt;

    void addField(BytesBuilder b, String name, String value) {
      b
        ..add(utf8.encode('--$boundary\r\n'))
        ..add(
          utf8.encode('Content-Disposition: form-data; name="$name"\r\n\r\n'),
        )
        ..add(utf8.encode('$value\r\n'));
    }

    final bodyBuilder = BytesBuilder(copy: false)
      ..add(utf8.encode('--$boundary\r\n'))
      ..add(
        utf8.encode(
          'Content-Disposition: form-data; name="file"; filename="utterance.wav"\r\n'
          'Content-Type: audio/wav\r\n\r\n',
        ),
      )
      ..add(wavBytes)
      ..add(utf8.encode('\r\n'));
    addField(bodyBuilder, 'response_format', 'json');
    addField(bodyBuilder, 'temperature', '0.0');
    addField(bodyBuilder, 'temperature_inc', '0.2');
    addField(bodyBuilder, 'prompt', effectivePrompt);
    bodyBuilder.add(utf8.encode('--$boundary--\r\n'));

    final payload = bodyBuilder.takeBytes();
    final req = await _http.postUrl(
      Uri.http('$host:$_boundPort', '/inference'),
    );
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/form-data; boundary=$boundary',
    );
    req.contentLength = payload.length;
    req.add(payload);

    final res = await req.close();
    final responseText = await utf8.decodeStream(res);
    if (res.statusCode != HttpStatus.ok) {
      throw HttpException(
        'whisper-server /inference returned HTTP ${res.statusCode}: $responseText',
      );
    }

    final decoded = jsonDecode(responseText);
    if (decoded is Map<String, dynamic> && decoded['text'] is String) {
      final cleaned = cleanWhisperTranscript(decoded['text'] as String);
      if (detectWhisperHallucination(cleaned) != null) {
        return '';
      }
      if (carryRollingContext && cleaned.isNotEmpty) {
        final words = cleaned.split(RegExp(r'\s+'));
        _recentContext = words.length > 20
            ? words.sublist(words.length - 20).join(' ')
            : cleaned;
      }
      return cleaned;
    }
    return '';
  }

  /// Strips common Whisper non-speech hallucination markers (`[BLANK_AUDIO]`,
  /// `[Music]`, `(applause)`, etc.) and collapses whitespace.
  static String cleanWhisperTranscript(String raw) {
    final withoutTags = raw
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(
          RegExp(
            r'\((?:music|applause|laughter|silence|cheering|singing|inaudible)[^)]*\)',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return withoutTags;
  }

  Future<void> dispose() async {
    final proc = _process;
    _process = null;
    if (proc != null) {
      proc.kill();
      await proc.exitCode.timeout(
        const Duration(seconds: 3),
        onTimeout: () => -1,
      );
    }
    _http.close(force: true);
  }
}
