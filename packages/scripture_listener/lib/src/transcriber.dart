import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Abstract local speech-to-text transcriber consuming 16 kHz mono `f32`
/// utterances produced by the Rust VAD segmenter.
abstract class SpeechTranscriber {
  Future<String> transcribe(Float32List mono16kSamples);
}

/// Encodes 16 kHz mono `f32` samples (`[-1.0, 1.0]`) into a standard RIFF
/// PCM16 WAV byte buffer suitable for `whisper-cli`, `sherpa-onnx`, or saving
/// debug utterances.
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

/// Local `whisper.cpp` (`whisper-cli`) transcriber runner with an initial
/// biblical hotword prompt to boost accuracy on Bible book names.
class WhisperCliTranscriber implements SpeechTranscriber {
  static const String defaultBiblePrompt =
      'Genesis, Exodus, Leviticus, Numbers, Deuteronomy, Joshua, Judges, Ruth, '
      'Samuel, Kings, Chronicles, Ezra, Nehemiah, Esther, Job, Psalms, Proverbs, '
      'Ecclesiastes, Isaiah, Jeremiah, Lamentations, Ezekiel, Daniel, Hosea, '
      'Joel, Amos, Obadiah, Jonah, Micah, Nahum, Habakkuk, Zephaniah, Haggai, '
      'Zechariah, Malachi, Matthew, Mark, Luke, John, Acts, Romans, Corinthians, '
      'Galatians, Ephesians, Philippians, Colossians, Thessalonians, Timothy, '
      'Titus, Philemon, Hebrews, James, Peter, Jude, Revelation, chapter, verse.';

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
      return result.stdout.toString().trim();
    } finally {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  }
}

/// Persistent local `whisper-server.exe` transcriber that keeps the Whisper
/// model warm in RAM and serves `/inference` over localhost, cutting
/// per-utterance latency from ~5s down to sub-second.
class WhisperServerTranscriber implements SpeechTranscriber {
  final String executablePath;
  final String modelPath;
  final String initialPrompt;
  final int threads;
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
    this.host = '127.0.0.1',
    this.port = 0,
    this.carryRollingContext = true,
  });

  bool get isRunning => _process != null;
  int get activePort => _boundPort;

  /// Starts `whisper-server` and waits until the HTTP server accepts requests.
  Future<void> start({Duration startupTimeout = const Duration(seconds: 30)}) async {
    if (_process != null) return;

    // Pick a free ephemeral localhost port when port == 0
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
        .replaceAll(RegExp(r'\((?:music|applause|laughter|silence|cheering|singing|inaudible)[^)]*\)', caseSensitive: false), ' ')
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
