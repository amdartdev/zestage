import 'dart:io';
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
