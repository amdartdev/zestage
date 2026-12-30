import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;

import 'sherpa_streaming_transcriber.dart';
import 'transcriber.dart';

/// High-accuracy 100% offline English ASR powered by NVIDIA
/// `Parakeet-TDT-0.6B-v2` (INT8) via `sherpa-onnx` (`OfflineRecognizer`).
///
/// Produces punctuated, properly cased transcripts with strong accuracy across
/// global English accents while running faster than real time on standard CPUs.
class ParakeetOfflineTranscriber implements SpeechTranscriber {
  final sherpa_onnx.OfflineRecognizer _recognizer;
  bool _disposed = false;

  ParakeetOfflineTranscriber._(this._recognizer);

  /// Opens a `sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8` model directory.
  ///
  /// Automatically locates `encoder*.onnx`, `decoder*.onnx`, `joiner*.onnx`,
  /// and `tokens.txt` (preferring `.int8.onnx` when [preferInt8] is true).
  static ParakeetOfflineTranscriber open({
    required String modelDir,
    int numThreads = 4,
    bool preferInt8 = true,
  }) {
    SherpaStreamingTranscriber.ensureBindingsInitialized();

    final dir = Directory(modelDir);
    if (!dir.existsSync()) {
      throw FileSystemException(
        'Parakeet-TDT model directory not found',
        modelDir,
      );
    }

    final files = dir.listSync().whereType<File>().toList();

    String? findFile(String prefix) {
      final matching = files.where((f) {
        final name = f.uri.pathSegments.last.toLowerCase();
        return name.startsWith(prefix) && name.endsWith('.onnx');
      }).toList();
      if (matching.isEmpty) return null;
      if (preferInt8) {
        final int8 = matching.where(
          (f) => f.uri.pathSegments.last.toLowerCase().contains('.int8.'),
        );
        if (int8.isNotEmpty) return int8.first.absolute.path;
      }
      return matching.first.absolute.path;
    }

    final encoder = findFile('encoder');
    final decoder = findFile('decoder');
    final joiner = findFile('joiner');
    final tokensFile =
        File('${dir.absolute.path}${Platform.pathSeparator}tokens.txt');

    if (encoder == null ||
        decoder == null ||
        joiner == null ||
        !tokensFile.existsSync()) {
      throw StateError(
        'Incomplete Parakeet-TDT model directory ($modelDir): '
        'expected encoder*.onnx, decoder*.onnx, joiner*.onnx, and tokens.txt.',
      );
    }

    final config = sherpa_onnx.OfflineRecognizerConfig(
      feat: const sherpa_onnx.FeatureConfig(sampleRate: 16000, featureDim: 80),
      model: sherpa_onnx.OfflineModelConfig(
        transducer: sherpa_onnx.OfflineTransducerModelConfig(
          encoder: encoder,
          decoder: decoder,
          joiner: joiner,
        ),
        tokens: tokensFile.absolute.path,
        modelType: 'nemo_transducer',
        numThreads: numThreads,
        provider: 'cpu',
        debug: false,
      ),
      decodingMethod: 'greedy_search',
    );

    final recognizer = sherpa_onnx.OfflineRecognizer(config);
    return ParakeetOfflineTranscriber._(recognizer);
  }

  /// Synchronously transcribes a 16 kHz mono float utterance (`[-1.0, 1.0]`).
  String transcribeSync(Float32List mono16kSamples) {
    if (_disposed || mono16kSamples.isEmpty) return '';
    final stream = _recognizer.createStream();
    try {
      stream.acceptWaveform(samples: mono16kSamples, sampleRate: 16000);
      _recognizer.decode(stream);
      return _recognizer.getResult(stream).text.trim();
    } finally {
      stream.free();
    }
  }

  @override
  Future<String> transcribe(Float32List mono16kSamples) async =>
      transcribeSync(mono16kSamples);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _recognizer.free();
  }
}

/// Non-blocking background [Isolate] wrapper around [ParakeetOfflineTranscriber].
///
/// Keeps both the 650 MB ONNX model load (~2–5s) AND per-utterance CPU
/// inference (~0.5–1.5s) completely off Flutter's main UI thread so Zestage's
/// Studio interface stays 60 FPS even on laptops without a dedicated GPU.
class ParakeetIsolateWorker implements SpeechTranscriber {
  final Isolate _isolate;
  final SendPort _commandPort;
  final ReceivePort _responsePort;
  final Map<int, Completer<String>> _pending = {};
  int _nextId = 1;
  bool _disposed = false;

  ParakeetIsolateWorker._(
    this._isolate,
    this._commandPort,
    this._responsePort,
  ) {
    _responsePort.listen((message) {
      if (message is! List || message.length < 2) return;
      final id = message[0] as int;
      final completer = _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      if (message.length >= 3 && message[2] != null) {
        completer.completeError(StateError(message[2].toString()));
      } else {
        completer.complete(message[1]?.toString() ?? '');
      }
    });
  }

  /// Spawns a dedicated worker isolate and loads the Parakeet-TDT model off
  /// the calling isolate.
  static Future<ParakeetIsolateWorker> open({
    required String modelDir,
    int numThreads = 4,
    bool preferInt8 = true,
  }) async {
    final initPort = ReceivePort();
    final responsePort = ReceivePort();

    final isolate = await Isolate.spawn(
      _workerEntry,
      [
        initPort.sendPort,
        responsePort.sendPort,
        modelDir,
        numThreads,
        preferInt8,
      ],
      debugName: 'ZestageParakeetWorker',
    );

    final initResult = await initPort.first;
    initPort.close();

    if (initResult is String) {
      responsePort.close();
      isolate.kill(priority: Isolate.immediate);
      throw StateError(initResult);
    }

    return ParakeetIsolateWorker._(
      isolate,
      initResult as SendPort,
      responsePort,
    );
  }

  @override
  Future<String> transcribe(Float32List mono16kSamples) {
    if (_disposed || mono16kSamples.isEmpty) {
      return Future.value('');
    }
    final id = _nextId++;
    final completer = Completer<String>();
    _pending[id] = completer;

    // Transfer raw audio bytes with zero-copy semantics across isolates
    final transferable = TransferableTypedData.fromList([mono16kSamples]);
    _commandPort.send([id, transferable]);
    return completer.future;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete('');
    }
    _pending.clear();
    try {
      _commandPort.send(null);
    } catch (_) {}
    _responsePort.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
  }

  static void _workerEntry(List<Object?> args) {
    final initSend = args[0] as SendPort;
    final responseSend = args[1] as SendPort;
    final modelDir = args[2] as String;
    final numThreads = args[3] as int;
    final preferInt8 = args[4] as bool;

    ParakeetOfflineTranscriber transcriber;
    try {
      transcriber = ParakeetOfflineTranscriber.open(
        modelDir: modelDir,
        numThreads: numThreads,
        preferInt8: preferInt8,
      );
    } catch (e) {
      initSend.send('Failed to initialize Parakeet worker: $e');
      return;
    }

    final commandPort = ReceivePort();
    initSend.send(commandPort.sendPort);

    commandPort.listen((message) {
      if (message == null) {
        transcriber.dispose();
        commandPort.close();
        return;
      }
      if (message is List && message.length == 2) {
        final id = message[0] as int;
        final transferable = message[1] as TransferableTypedData;
        try {
          final samples = transferable.materialize().asFloat32List();
          final text = transcriber.transcribeSync(samples);
          responseSend.send([id, text, null]);
        } catch (e) {
          responseSend.send([id, '', e.toString()]);
        }
      }
    });
  }
}
