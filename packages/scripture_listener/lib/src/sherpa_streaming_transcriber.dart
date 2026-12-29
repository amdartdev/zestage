import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

/// Result returned from each incremental streaming feed into
/// [SherpaStreamingTranscriber].
class SherpaStreamUpdate {
  /// Current live partial transcript for the in-progress utterance.
  final String partialText;

  /// Non-null when sherpa-onnx detects an endpoint (natural pause) and commits
  /// the utterance.
  final String? finalizedText;

  /// Decode time in milliseconds for this incremental audio chunk.
  final int decodeMs;

  const SherpaStreamUpdate({
    required this.partialText,
    required this.finalizedText,
    required this.decodeMs,
  });
}

/// True incremental streaming CPU/GPU speech recognizer powered by
/// `sherpa-onnx` (`OnlineRecognizer` + Streaming Zipformer Transducer).
///
/// Unlike batch Whisper, audio is fed continuously in 60-100ms chunks directly
/// from the Rust wait-free ring buffer — producing word-by-word live partials
/// in ~15-50ms on standard laptops with zero chunk-boundary drops.
class SherpaStreamingTranscriber {
  static bool _bindingsInitialized = false;

  /// Ensures `sherpa_onnx` native FFI bindings are initialized once per isolate,
  /// preloading `sherpa_onnx_windows`'s bundled `onnxruntime.dll` on Windows so
  /// an older `C:\Windows\System32\onnxruntime.dll` never shadows it.
  static void ensureBindingsInitialized() {
    if (_bindingsInitialized) return;
    if (Platform.isWindows) {
      _preloadBundledOnnxRuntimeOnWindows();
    }
    sherpa_onnx.initBindings();
    _bindingsInitialized = true;
  }

  /// Canonical Bible book hotwords (boosted in `modified_beam_search` when
  /// a BPE model / hotwords file is supported by the transducer).
  static const List<String> bibleBookHotwords = [
    'GENESIS',
    'EXODUS',
    'LEVITICUS',
    'NUMBERS',
    'DEUTERONOMY',
    'JOSHUA',
    'JUDGES',
    'RUTH',
    'SAMUEL',
    'KINGS',
    'CHRONICLES',
    'EZRA',
    'NEHEMIAH',
    'ESTHER',
    'JOB',
    'PSALMS',
    'PSALM',
    'PROVERBS',
    'ECCLESIASTES',
    'ISAIAH',
    'JEREMIAH',
    'LAMENTATIONS',
    'EZEKIEL',
    'DANIEL',
    'HOSEA',
    'JOEL',
    'AMOS',
    'OBADIAH',
    'JONAH',
    'MICAH',
    'NAHUM',
    'HABAKKUK',
    'ZEPHANIAH',
    'HAGGAI',
    'ZECHARIAH',
    'MALACHI',
    'MATTHEW',
    'MARK',
    'LUKE',
    'JOHN',
    'ACTS',
    'ROMANS',
    'CORINTHIANS',
    'GALATIANS',
    'EPHESIANS',
    'PHILIPPIANS',
    'COLOSSIANS',
    'THESSALONIANS',
    'TIMOTHY',
    'TITUS',
    'PHILEMON',
    'HEBREWS',
    'JAMES',
    'PETER',
    'JUDE',
    'REVELATION',
  ];

  final sherpa_onnx.OnlineRecognizer _recognizer;
  final sherpa_onnx.OnlineStream _stream;
  final File? _tempHotwordsFile;
  bool _disposed = false;

  SherpaStreamingTranscriber._(
    this._recognizer,
    this._stream,
    this._tempHotwordsFile,
  );

  /// Initializes a streaming Zipformer recognizer from [modelDir].
  ///
  /// Automatically discovers `encoder*.int8.onnx` (or `encoder*.onnx`),
  /// `decoder*.onnx`, `joiner*.int8.onnx` (or `joiner*.onnx`), `tokens.txt`,
  /// and optional `bpe.model` inside [modelDir].
  static SherpaStreamingTranscriber open({
    required String modelDir,
    int numThreads = 4,
    bool preferInt8 = true,
    bool enableBibleHotwords = true,
    double hotwordsScore = 1.5,
    double rule1MinTrailingSilence = 2.0,
    double rule2MinTrailingSilence = 0.9,
    double rule3MinUtteranceLength = 15.0,
  }) {
    ensureBindingsInitialized();

    final dir = Directory(modelDir);
    if (!dir.existsSync()) {
      throw FileSystemException('Sherpa-ONNX model directory not found', modelDir);
    }

    final files = dir.listSync().whereType<File>().toList();

    String? findFile(String prefix, {required bool preferQuantized}) {
      final matching = files.where((f) {
        final name = f.uri.pathSegments.last.toLowerCase();
        return name.startsWith(prefix) && name.endsWith('.onnx');
      }).toList();
      if (matching.isEmpty) return null;
      if (preferQuantized) {
        final int8 = matching.where(
          (f) => f.uri.pathSegments.last.toLowerCase().contains('.int8.'),
        );
        if (int8.isNotEmpty) return int8.first.absolute.path;
      }
      final fp32 = matching.where(
        (f) => !f.uri.pathSegments.last.toLowerCase().contains('.int8.'),
      );
      return (fp32.isNotEmpty ? fp32.first : matching.first).absolute.path;
    }

    final encoder = findFile('encoder', preferQuantized: preferInt8);
    // Decoder is tiny (~2MB) and FP32 gives best accuracy with negligible CPU cost
    final decoder = findFile('decoder', preferQuantized: false);
    final joiner = findFile('joiner', preferQuantized: preferInt8);
    final tokensFile = File('${dir.absolute.path}${Platform.pathSeparator}tokens.txt');
    final bpeVocabFile = File('${dir.absolute.path}${Platform.pathSeparator}bpe.vocab');

    if (encoder == null || decoder == null || joiner == null || !tokensFile.existsSync()) {
      throw StateError(
        'Incomplete Sherpa-ONNX Zipformer model directory ($modelDir): '
        'expected encoder*.onnx, decoder*.onnx, joiner*.onnx, and tokens.txt.',
      );
    }

    // Hotwords require modified_beam_search + text bpe.vocab (not binary bpe.model).
    File? hotwordsFile;
    var decodingMethod = 'greedy_search';
    var modelingUnit = '';
    var bpeVocab = '';
    if (enableBibleHotwords && bpeVocabFile.existsSync()) {
      hotwordsFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}zestage_bible_hotwords.txt',
      );
      hotwordsFile.writeAsStringSync(bibleBookHotwords.join('\n'));
      decodingMethod = 'modified_beam_search';
      modelingUnit = 'bpe';
      bpeVocab = bpeVocabFile.absolute.path;
    }

    final config = sherpa_onnx.OnlineRecognizerConfig(
      feat: const sherpa_onnx.FeatureConfig(sampleRate: 16000, featureDim: 80),
      model: sherpa_onnx.OnlineModelConfig(
        transducer: sherpa_onnx.OnlineTransducerModelConfig(
          encoder: encoder,
          decoder: decoder,
          joiner: joiner,
        ),
        tokens: tokensFile.absolute.path,
        numThreads: numThreads,
        provider: 'cpu',
        debug: false,
        modelingUnit: modelingUnit,
        bpeVocab: bpeVocab,
      ),
      decodingMethod: decodingMethod,
      maxActivePaths: 4,
      enableEndpoint: true,
      rule1MinTrailingSilence: rule1MinTrailingSilence,
      rule2MinTrailingSilence: rule2MinTrailingSilence,
      rule3MinUtteranceLength: rule3MinUtteranceLength,
      hotwordsFile: hotwordsFile?.path ?? '',
      hotwordsScore: hotwordsScore,
    );

    final recognizer = sherpa_onnx.OnlineRecognizer(config);
    final stream = recognizer.createStream();
    return SherpaStreamingTranscriber._(recognizer, stream, hotwordsFile);
  }

  /// Feeds a continuous chunk of 16 kHz mono float samples (`[-1.0, 1.0]`)
  /// into the streaming recognizer and returns live partial + finalized text.
  SherpaStreamUpdate feedAudio(Float32List mono16kSamples) {
    if (_disposed || mono16kSamples.isEmpty) {
      return const SherpaStreamUpdate(
        partialText: '',
        finalizedText: null,
        decodeMs: 0,
      );
    }

    final sw = Stopwatch()..start();
    _stream.acceptWaveform(samples: mono16kSamples, sampleRate: 16000);
    while (_recognizer.isReady(_stream)) {
      _recognizer.decode(_stream);
    }

    final text = _recognizer.getResult(_stream).text.trim();
    String? finalized;
    if (_recognizer.isEndpoint(_stream)) {
      if (text.isNotEmpty) {
        finalized = text;
      }
      _recognizer.reset(_stream);
    }
    sw.stop();

    return SherpaStreamUpdate(
      partialText: finalized == null ? text : '',
      finalizedText: finalized,
      decodeMs: sw.elapsedMilliseconds,
    );
  }

  /// Resets the streaming state (e.g. when switching audio source).
  void reset() {
    if (!_disposed) {
      _recognizer.reset(_stream);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _stream.free();
    _recognizer.free();
    try {
      final hw = _tempHotwordsFile;
      if (hw != null && hw.existsSync()) {
        hw.deleteSync();
      }
    } catch (_) {}
  }

  /// On Windows, `C:\Windows\System32\onnxruntime.dll` (an older inbox build
  /// such as ORT 1.17.1) can shadow `sherpa_onnx_windows`'s bundled
  /// `onnxruntime.dll` when `sherpa-onnx-c-api.dll` is loaded. Preloading the
  /// bundled `onnxruntime.dll` by absolute path ensures Windows binds to the
  /// matching ORT version.
  static void _preloadBundledOnnxRuntimeOnWindows() {
    final candidates = <String>[
      '${File(Platform.resolvedExecutable).parent.path}\\onnxruntime.dll',
    ];

    // Discover `sherpa_onnx_windows` from `.dart_tool/package_config.json` (CLI / tests)
    var dir = Directory.current;
    for (var depth = 0; depth < 4; depth++) {
      final cfg = File('${dir.path}\\.dart_tool\\package_config.json');
      if (cfg.existsSync()) {
        try {
          final parsed = jsonDecode(cfg.readAsStringSync());
          final packages = parsed is Map ? parsed['packages'] : null;
          if (packages is List) {
            for (final pkg in packages) {
              if (pkg is Map && pkg['name'] == 'sherpa_onnx_windows') {
                final rootUri = pkg['rootUri']?.toString();
                if (rootUri != null && rootUri.isNotEmpty) {
                  final pkgDir = Directory.fromUri(
                    cfg.uri.resolve(rootUri.endsWith('/') ? rootUri : '$rootUri/'),
                  );
                  candidates.add('${pkgDir.path}\\windows\\onnxruntime.dll');
                }
              }
            }
          }
        } catch (_) {}
        break;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }

    for (final path in candidates) {
      if (File(path).existsSync()) {
        try {
          DynamicLibrary.open(path);
          return;
        } catch (_) {}
      }
    }
  }
}
