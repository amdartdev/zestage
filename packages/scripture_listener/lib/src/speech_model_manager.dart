import 'dart:async';
import 'dart:io';

import 'asr_config.dart';

/// Phase of an on-demand local speech model download.
enum SpeechModelDownloadPhase { downloading, extracting, completed }

/// Progress snapshot emitted while downloading/extracting a local speech model.
class SpeechModelDownloadProgress {
  final String modelId;
  final SpeechModelDownloadPhase phase;
  final int receivedBytes;
  final int totalBytes;

  const SpeechModelDownloadProgress({
    required this.modelId,
    required this.phase,
    required this.receivedBytes,
    required this.totalBytes,
  });

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;
}

/// Descriptor for a downloadable local speech-to-text model managed by Zestage.
class SpeechModelSpec {
  final String id;
  final String name;
  final String subtitle;
  final AsrEngineMode engineMode;
  final int approxSizeMb;
  final String downloadUrl;

  /// Relative directory or filename created inside `modelsDirectory`.
  final String localEntryName;

  /// Whether [downloadUrl] is a `.tar.bz2` archive (true) or a single `.bin` file (false).
  final bool isTarBz2Archive;

  /// Marker file inside [localEntryName] (for archives) that proves extraction succeeded.
  final String? verificationFileName;

  final bool isRecommended;

  const SpeechModelSpec({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.engineMode,
    required this.approxSizeMb,
    required this.downloadUrl,
    required this.localEntryName,
    required this.isTarBz2Archive,
    this.verificationFileName,
    this.isRecommended = false,
  });
}

/// Manages on-demand downloading, extraction, verification, and removal of
/// local speech recognition models so the core Zestage installer stays small.
class SpeechModelManager {
  static const String defaultModelId = 'parakeet-tdt-0.6b-v2-int8';

  static const List<SpeechModelSpec> catalog = [
    SpeechModelSpec(
      id: 'parakeet-tdt-0.6b-v2-int8',
      name: 'NVIDIA Parakeet-TDT 0.6B v2 (INT8)',
      subtitle:
          'Recommended default — 4x faster than real time on CPU with native punctuation, casing, and strong global accent accuracy.',
      engineMode: AsrEngineMode.localParakeet,
      approxSizeMb: 460,
      downloadUrl:
          'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8.tar.bz2',
      localEntryName: 'sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8',
      isTarBz2Archive: true,
      verificationFileName: 'tokens.txt',
      isRecommended: true,
    ),
    SpeechModelSpec(
      id: 'zipformer-en-2023-06-26',
      name: 'Sherpa-ONNX Streaming Zipformer EN (INT8)',
      subtitle:
          'Ultra-low latency (~50ms word-by-word live partials) and tiny memory footprint on older CPUs.',
      engineMode: AsrEngineMode.localStreamingZipformer,
      approxSizeMb: 296,
      downloadUrl:
          'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-streaming-zipformer-en-2023-06-26.tar.bz2',
      localEntryName: 'sherpa-onnx-streaming-zipformer-en-2023-06-26',
      isTarBz2Archive: true,
      verificationFileName: 'tokens.txt',
    ),
    SpeechModelSpec(
      id: 'whisper-small-en-q5_1',
      name: 'Whisper Small EN (Q5_1)',
      subtitle:
          'Quantized Whisper model — best paired with GPU acceleration or fast desktop CPUs.',
      engineMode: AsrEngineMode.localWhisper,
      approxSizeMb: 190,
      downloadUrl:
          'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en-q5_1.bin',
      localEntryName: 'ggml-small.en-q5_1.bin',
      isTarBz2Archive: false,
    ),
    SpeechModelSpec(
      id: 'whisper-base-en',
      name: 'Whisper Base EN',
      subtitle: 'Compact Whisper model for basic offline transcription.',
      engineMode: AsrEngineMode.localWhisper,
      approxSizeMb: 148,
      downloadUrl:
          'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin',
      localEntryName: 'ggml-base.en.bin',
      isTarBz2Archive: false,
    ),
  ];

  final Directory modelsDirectory;

  SpeechModelManager({required this.modelsDirectory});

  static SpeechModelSpec? findById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final spec in catalog) {
      if (spec.id == id) return spec;
    }
    return null;
  }

  /// Resolves the filesystem path for [spec] inside [modelsDirectory].
  String localPathFor(SpeechModelSpec spec) =>
      '${modelsDirectory.path}${Platform.pathSeparator}${spec.localEntryName}';

  /// Returns true if [modelId] is downloaded and passes integrity checks.
  bool isInstalled(String modelId) {
    final spec = findById(modelId);
    if (spec == null) return false;
    final targetPath = localPathFor(spec);
    if (spec.isTarBz2Archive) {
      final dir = Directory(targetPath);
      if (!dir.existsSync()) return false;
      final marker = spec.verificationFileName;
      if (marker != null &&
          !File('$targetPath${Platform.pathSeparator}$marker').existsSync()) {
        return false;
      }
      return true;
    }
    final file = File(targetPath);
    return file.existsSync() && file.lengthSync() > 1024 * 1024;
  }

  /// Returns all currently installed model specs in catalog order.
  List<SpeechModelSpec> installedModels() =>
      catalog.where((s) => isInstalled(s.id)).toList();

  /// Returns total disk usage in bytes for an installed model, or `0` if absent.
  int installedSizeBytes(String modelId) {
    final spec = findById(modelId);
    if (spec == null || !isInstalled(modelId)) return 0;
    final targetPath = localPathFor(spec);
    if (!spec.isTarBz2Archive) {
      return File(targetPath).lengthSync();
    }
    var total = 0;
    for (final entity
        in Directory(targetPath).listSync(recursive: true, followLinks: false)) {
      if (entity is File) {
        total += entity.lengthSync();
      }
    }
    return total;
  }

  /// Builds an [AsrEngineConfig] populated with installed local paths for the
  /// user's chosen [mode], [defaultLocalModelId], and optional [deepgramApiKey].
  AsrEngineConfig buildConfig({
    required AsrEngineMode mode,
    required String defaultLocalModelId,
    String? deepgramApiKey,
    String? whisperExecutablePath,
    int numThreads = 4,
  }) {
    final parakeetSpec = findById('parakeet-tdt-0.6b-v2-int8')!;
    final zipformerSpec = findById('zipformer-en-2023-06-26')!;
    final activeSpec = findById(defaultLocalModelId);

    String? whisperModelPath;
    if (activeSpec != null &&
        activeSpec.engineMode == AsrEngineMode.localWhisper &&
        isInstalled(activeSpec.id)) {
      whisperModelPath = localPathFor(activeSpec);
    }

    return AsrEngineConfig(
      mode: mode,
      defaultLocalModelId: defaultLocalModelId,
      deepgramApiKey: deepgramApiKey,
      parakeetModelDir:
          isInstalled(parakeetSpec.id) ? localPathFor(parakeetSpec) : null,
      zipformerModelDir:
          isInstalled(zipformerSpec.id) ? localPathFor(zipformerSpec) : null,
      whisperExecutablePath: whisperExecutablePath,
      whisperModelPath: whisperModelPath,
      numThreads: numThreads,
    );
  }

  /// Downloads (and extracts if `.tar.bz2`) [modelId] into [modelsDirectory].
  Future<String> downloadModel(
    String modelId, {
    void Function(SpeechModelDownloadProgress progress)? onProgress,
  }) async {
    final spec = findById(modelId);
    if (spec == null) {
      throw ArgumentError('Unknown speech model id: $modelId');
    }

    if (!modelsDirectory.existsSync()) {
      await modelsDirectory.create(recursive: true);
    }

    final targetPath = localPathFor(spec);
    final tempFile = File(
      '${modelsDirectory.path}${Platform.pathSeparator}.${spec.id}.download.tmp',
    );
    if (tempFile.existsSync()) {
      await tempFile.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(spec.downloadUrl));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Model download failed (HTTP ${response.statusCode})',
          uri: Uri.parse(spec.downloadUrl),
        );
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : spec.approxSizeMb * 1024 * 1024;
      var received = 0;
      var lastEmitMs = 0;
      final sw = Stopwatch()..start();

      final sink = tempFile.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (onProgress != null && sw.elapsedMilliseconds - lastEmitMs >= 150) {
            lastEmitMs = sw.elapsedMilliseconds;
            onProgress(SpeechModelDownloadProgress(
              modelId: modelId,
              phase: SpeechModelDownloadPhase.downloading,
              receivedBytes: received,
              totalBytes: totalBytes,
            ));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      onProgress?.call(SpeechModelDownloadProgress(
        modelId: modelId,
        phase: spec.isTarBz2Archive
            ? SpeechModelDownloadPhase.extracting
            : SpeechModelDownloadPhase.completed,
        receivedBytes: received,
        totalBytes: totalBytes,
      ));

      if (spec.isTarBz2Archive) {
        final existingDir = Directory(targetPath);
        if (existingDir.existsSync()) {
          await existingDir.delete(recursive: true);
        }
        final result = await Process.run(
          'tar',
          ['-xjf', tempFile.path, '-C', modelsDirectory.path],
          runInShell: false,
        );
        if (result.exitCode != 0) {
          throw ProcessException(
            'tar',
            ['-xjf', tempFile.path],
            result.stderr.toString(),
            result.exitCode,
          );
        }
        await tempFile.delete();
      } else {
        final existingFile = File(targetPath);
        if (existingFile.existsSync()) {
          await existingFile.delete();
        }
        await tempFile.rename(targetPath);
      }

      if (!isInstalled(modelId)) {
        throw StateError('Downloaded model failed verification at $targetPath');
      }

      onProgress?.call(SpeechModelDownloadProgress(
        modelId: modelId,
        phase: SpeechModelDownloadPhase.completed,
        receivedBytes: totalBytes,
        totalBytes: totalBytes,
      ));
      return targetPath;
    } catch (_) {
      if (tempFile.existsSync()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// Removes a downloaded model from disk to reclaim storage.
  Future<bool> removeModel(String modelId) async {
    final spec = findById(modelId);
    if (spec == null) return false;
    final targetPath = localPathFor(spec);
    if (spec.isTarBz2Archive) {
      final dir = Directory(targetPath);
      if (!dir.existsSync()) return false;
      await dir.delete(recursive: true);
      return true;
    } else {
      final file = File(targetPath);
      if (!file.existsSync()) return false;
      await file.delete();
      return true;
    }
  }
}
