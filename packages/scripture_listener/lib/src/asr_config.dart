/// Configurable speech-to-text engine modes for Zestage Scripture Listener.
enum AsrEngineMode {
  /// Cloud Deepgram Nova-3 primary with automatic zero-drop local failover
  /// (falls back to local Parakeet or Streaming Zipformer when offline or when
  /// no Deepgram API key is configured).
  autoHybrid('auto'),

  /// Cloud Deepgram Nova-3 streaming only (lowest latency & highest global
  /// accent accuracy; requires internet + API key).
  deepgramCloud('deepgram'),

  /// 100% offline NVIDIA Parakeet-TDT-0.6B-v2 (INT8 via sherpa-onnx).
  /// High accuracy with native casing & punctuation on CPU.
  localParakeet('parakeet'),

  /// 100% offline Streaming Zipformer EN (INT8 via sherpa-onnx).
  /// Ultra-low latency (~50ms word-by-word partials) on any CPU.
  localStreamingZipformer('zipformer'),

  /// 100% offline local `whisper-server.exe`.
  localWhisper('whisper');

  final String id;
  const AsrEngineMode(this.id);

  static AsrEngineMode fromId(String? raw) {
    final norm = raw?.trim().toLowerCase() ?? '';
    for (final mode in values) {
      if (mode.id == norm || mode.name.toLowerCase() == norm) {
        return mode;
      }
    }
    return AsrEngineMode.localParakeet;
  }
}

/// Serializable ASR settings model ready for Zestage's Settings UI.
class AsrEngineConfig {
  final AsrEngineMode mode;

  /// ID of the user's preferred local model (used in local mode AND as the
  /// automatic local failover target when [mode] is [AsrEngineMode.autoHybrid]).
  final String defaultLocalModelId;

  /// Optional Deepgram API key (used in [AsrEngineMode.autoHybrid] and
  /// [AsrEngineMode.deepgramCloud]).
  final String? deepgramApiKey;

  /// Deepgram model identifier (default: `nova-3`).
  final String deepgramModel;

  /// Deepgram endpointing silence duration in milliseconds (default: `75`).
  final int deepgramEndpointingMs;

  /// Deepgram utterance end timeout in milliseconds (default: `1000`).
  final int deepgramUtteranceEndMs;

  /// Path to extracted `sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8` folder.
  final String? parakeetModelDir;

  /// Path to extracted `sherpa-onnx-streaming-zipformer-en-...` folder.
  final String? zipformerModelDir;

  /// Optional `whisper-server.exe` path for [AsrEngineMode.localWhisper].
  final String? whisperExecutablePath;

  /// Optional Whisper `.bin` model path for [AsrEngineMode.localWhisper].
  final String? whisperModelPath;

  /// CPU thread count for local ONNX / Whisper inference.
  final int numThreads;

  const AsrEngineConfig({
    this.mode = AsrEngineMode.localParakeet,
    this.defaultLocalModelId = 'parakeet-tdt-0.6b-v2-int8',
    this.deepgramApiKey,
    this.deepgramModel = 'nova-3',
    this.deepgramEndpointingMs = 75,
    this.deepgramUtteranceEndMs = 1000,
    this.parakeetModelDir,
    this.zipformerModelDir,
    this.whisperExecutablePath,
    this.whisperModelPath,
    this.numThreads = 4,
  });

  bool get hasDeepgramKey =>
      deepgramApiKey != null && deepgramApiKey!.trim().isNotEmpty;

  AsrEngineConfig copyWith({
    AsrEngineMode? mode,
    String? defaultLocalModelId,
    String? deepgramApiKey,
    String? deepgramModel,
    int? deepgramEndpointingMs,
    int? deepgramUtteranceEndMs,
    String? parakeetModelDir,
    String? zipformerModelDir,
    String? whisperExecutablePath,
    String? whisperModelPath,
    int? numThreads,
  }) =>
      AsrEngineConfig(
        mode: mode ?? this.mode,
        defaultLocalModelId: defaultLocalModelId ?? this.defaultLocalModelId,
        deepgramApiKey: deepgramApiKey ?? this.deepgramApiKey,
        deepgramModel: deepgramModel ?? this.deepgramModel,
        deepgramEndpointingMs:
            deepgramEndpointingMs ?? this.deepgramEndpointingMs,
        deepgramUtteranceEndMs:
            deepgramUtteranceEndMs ?? this.deepgramUtteranceEndMs,
        parakeetModelDir: parakeetModelDir ?? this.parakeetModelDir,
        zipformerModelDir: zipformerModelDir ?? this.zipformerModelDir,
        whisperExecutablePath:
            whisperExecutablePath ?? this.whisperExecutablePath,
        whisperModelPath: whisperModelPath ?? this.whisperModelPath,
        numThreads: numThreads ?? this.numThreads,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.id,
        'defaultLocalModelId': defaultLocalModelId,
        'deepgramModel': deepgramModel,
        'deepgramEndpointingMs': deepgramEndpointingMs,
        'deepgramUtteranceEndMs': deepgramUtteranceEndMs,
        if (parakeetModelDir != null) 'parakeetModelDir': parakeetModelDir,
        if (zipformerModelDir != null) 'zipformerModelDir': zipformerModelDir,
        if (whisperExecutablePath != null)
          'whisperExecutablePath': whisperExecutablePath,
        if (whisperModelPath != null) 'whisperModelPath': whisperModelPath,
        'numThreads': numThreads,
      };

  factory AsrEngineConfig.fromJson(
    Map<String, dynamic> json, {
    String? deepgramApiKey,
  }) =>
      AsrEngineConfig(
        mode: AsrEngineMode.fromId(json['mode']?.toString()),
        defaultLocalModelId: json['defaultLocalModelId']?.toString() ??
            'parakeet-tdt-0.6b-v2-int8',
        deepgramApiKey: deepgramApiKey,
        deepgramModel: json['deepgramModel']?.toString() ?? 'nova-3',
        deepgramEndpointingMs:
            (json['deepgramEndpointingMs'] as num?)?.toInt() ?? 75,
        deepgramUtteranceEndMs:
            (json['deepgramUtteranceEndMs'] as num?)?.toInt() ?? 1000,
        parakeetModelDir: json['parakeetModelDir']?.toString(),
        zipformerModelDir: json['zipformerModelDir']?.toString(),
        whisperExecutablePath: json['whisperExecutablePath']?.toString(),
        whisperModelPath: json['whisperModelPath']?.toString(),
        numThreads: (json['numThreads'] as num?)?.toInt() ?? 4,
      );
}
