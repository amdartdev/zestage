import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'asr_config.dart';
import 'parakeet_transcriber.dart';
import 'sherpa_streaming_transcriber.dart';
import 'speech_model_manager.dart';

/// Live transcript event emitted by [DeepgramLiveTranscriber] or
/// [HybridAsrSwitchboard].
class LiveTranscriptEvent {
  final String text;
  final bool isFinal;
  final bool speechFinal;
  final String source; // 'deepgram' | 'parakeet' | 'zipformer' | 'whisper'
  final int latencyMs;

  const LiveTranscriptEvent({
    required this.text,
    required this.isFinal,
    this.speechFinal = false,
    required this.source,
    this.latencyMs = 0,
  });

  @override
  String toString() =>
      '[$source ${isFinal ? "FINAL" : "partial"} ${latencyMs}ms] "$text"';
}

/// Failover state of [HybridAsrSwitchboard].
enum AsrFailoverState {
  cloudPrimary,
  cloudReconnectingLocalActive,
  localOnly,
}

/// Real-time Deepgram Nova-3 WebSocket streaming client with Bible book
/// keyterm boosting, `endpointing=75ms`, `utterance_end_ms=1000ms`, periodic
/// `KeepAlive` heartbeats, and 10s stall watchdog.
class DeepgramLiveTranscriber {
  /// High-value biblical terms boosted via Deepgram Nova-3 `keyterm` query params.
  static const List<String> bibleKeyterms = [
    'Genesis',
    'Exodus',
    'Leviticus',
    'Deuteronomy',
    'Psalms',
    'Proverbs',
    'Ecclesiastes',
    'Isaiah',
    'Jeremiah',
    'Ezekiel',
    'Daniel',
    'Habakkuk',
    'Zephaniah',
    'Zechariah',
    'Malachi',
    'Matthew',
    'Corinthians',
    'Galatians',
    'Ephesians',
    'Philippians',
    'Colossians',
    'Thessalonians',
    'Timothy',
    'Philemon',
    'Hebrews',
    'Revelation',
    'Holy Ghost',
    'scripture',
  ];

  final String apiKey;
  final String model;
  final int endpointingMs;
  final int utteranceEndMs;
  final bool enableBibleKeyterms;

  WebSocket? _socket;
  Timer? _keepAliveTimer;
  Timer? _watchdogTimer;
  DateTime _lastAudioSent = DateTime.now();
  DateTime _lastTranscriptAt = DateTime.now();
  bool _hasUnsentSpeechSinceTranscript = false;
  bool _disposed = false;

  final StreamController<LiveTranscriptEvent> _events =
      StreamController<LiveTranscriptEvent>.broadcast();
  final StreamController<String> _connectionErrors =
      StreamController<String>.broadcast();

  DeepgramLiveTranscriber({
    required this.apiKey,
    this.model = 'nova-3',
    this.endpointingMs = 75,
    this.utteranceEndMs = 1000,
    this.enableBibleKeyterms = true,
  });

  bool get isConnected =>
      _socket != null && _socket!.readyState == WebSocket.open;

  Stream<LiveTranscriptEvent> get events => _events.stream;
  Stream<String> get connectionErrors => _connectionErrors.stream;

  /// Builds the Deepgram WebSocket listen URI with Nova-3 parameters and
  /// biblical keyterm boosting.
  Uri buildListenUri() {
    final params = <String>[
      'model=${Uri.encodeQueryComponent(model)}',
      'language=en',
      'encoding=linear16',
      'sample_rate=16000',
      'channels=1',
      'interim_results=true',
      'punctuate=true',
      'smart_format=true',
      'vad_events=true',
      'endpointing=$endpointingMs',
      'utterance_end_ms=$utteranceEndMs',
    ];
    if (enableBibleKeyterms) {
      for (final term in bibleKeyterms) {
        params.add('keyterm=${Uri.encodeQueryComponent(term)}');
      }
    }
    return Uri.parse('wss://api.deepgram.com/v1/listen?${params.join('&')}');
  }

  /// Opens the authenticated Deepgram WebSocket stream.
  Future<void> connect({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_disposed) return;
    await disconnect();

    final uri = buildListenUri();
    _socket = await WebSocket.connect(
      uri.toString(),
      headers: {'Authorization': 'Token ${apiKey.trim()}'},
    ).timeout(timeout);

    _lastAudioSent = DateTime.now();
    _lastTranscriptAt = DateTime.now();
    _hasUnsentSpeechSinceTranscript = false;

    _socket!.listen(
      _handleMessage,
      onError: (Object err) {
        if (!_disposed) {
          _connectionErrors.add('Deepgram socket error: $err');
        }
        _teardownSocket();
      },
      onDone: () {
        if (!_disposed) {
          _connectionErrors.add(
            'Deepgram socket closed (code=${_socket?.closeCode})',
          );
        }
        _teardownSocket();
      },
      cancelOnError: false,
    );

    // Send KeepAlive every 8s when quiet so Deepgram does not time out idle sockets
    _keepAliveTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!isConnected) return;
      if (DateTime.now().difference(_lastAudioSent) >=
          const Duration(seconds: 7)) {
        try {
          _socket!.add('{"type":"KeepAlive"}');
        } catch (_) {}
      }
    });

    // 10s speech-without-transcript stall watchdog
    _watchdogTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!isConnected || !_hasUnsentSpeechSinceTranscript) return;
      if (DateTime.now().difference(_lastTranscriptAt) >=
          const Duration(seconds: 10)) {
        _hasUnsentSpeechSinceTranscript = false;
        _connectionErrors.add('Deepgram 10s transcript stall detected');
        _teardownSocket();
      }
    });
  }

  /// Converts 16 kHz mono float samples (`[-1.0, 1.0]`) to Linear16 PCM bytes
  /// and streams them to Deepgram.
  bool sendFloatAudio(Float32List mono16kSamples) {
    if (!isConnected || mono16kSamples.isEmpty) return false;
    final bytes = float32ToLinear16Bytes(mono16kSamples);
    try {
      _socket!.add(bytes);
      _lastAudioSent = DateTime.now();
      // Mark active speech for watchdog when RMS is clearly above silence
      var sumSq = 0.0;
      for (var i = 0; i < mono16kSamples.length; i++) {
        final s = mono16kSamples[i];
        sumSq += s * s;
      }
      if ((sumSq / mono16kSamples.length) > 0.0004) {
        _hasUnsentSpeechSinceTranscript = true;
      }
      return true;
    } catch (e) {
      _connectionErrors.add('Deepgram send error: $e');
      _teardownSocket();
      return false;
    }
  }

  /// Sends a `Finalize` control frame to flush pending Deepgram buffers.
  void sendFinalize() {
    if (!isConnected) return;
    try {
      _socket!.add('{"type":"Finalize"}');
    } catch (_) {}
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['type'] != 'Results') return;

      final channel = decoded['channel'];
      if (channel is! Map<String, dynamic>) return;
      final alts = channel['alternatives'];
      if (alts is! List || alts.isEmpty) return;
      final first = alts.first;
      if (first is! Map<String, dynamic>) return;

      final transcript = (first['transcript'] as String? ?? '').trim();
      if (transcript.isEmpty) return;

      final isFinal = decoded['is_final'] == true;
      final speechFinal = decoded['speech_final'] == true;
      _lastTranscriptAt = DateTime.now();
      _hasUnsentSpeechSinceTranscript = false;

      if (!_events.isClosed) {
        _events.add(LiveTranscriptEvent(
          text: transcript,
          isFinal: isFinal || speechFinal,
          speechFinal: speechFinal,
          source: 'deepgram',
        ));
      }
    } catch (_) {}
  }

  void _teardownSocket() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    final ws = _socket;
    _socket = null;
    if (ws != null) {
      try {
        ws.close();
      } catch (_) {}
    }
  }

  Future<void> disconnect() async {
    if (isConnected) {
      try {
        _socket!.add('{"type":"CloseStream"}');
      } catch (_) {}
    }
    _teardownSocket();
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _events.close();
    await _connectionErrors.close();
  }

  /// Clamps `f32` samples to `[-1.0, 1.0]` and encodes little-endian PCM16 bytes.
  static Uint8List float32ToLinear16Bytes(Float32List samples) {
    final byteData = ByteData(samples.length * 2);
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final pcm16 = (clamped * 32767.0).round().clamp(-32768, 32767);
      byteData.setInt16(i * 2, pcm16, Endian.little);
    }
    return byteData.buffer.asUint8List();
  }
}

/// Hybrid ASR switchboard combining Deepgram Nova-3 cloud streaming with
/// automatic zero-drop failover to the user's configured default local model
/// (`Parakeet-TDT-0.6B-v2` by default, or `Streaming Zipformer` if configured).
///
/// - When `config.mode == AsrEngineMode.autoHybrid` and a Deepgram API key is
///   provided, streams to Deepgram first and automatically fails over to the
///   default local model if the socket drops or times out, retrying cloud
///   reconnection in the background every 10 seconds.
/// - When offline or in pure local mode, routes directly to the default local model.
class HybridAsrSwitchboard {
  final AsrEngineConfig config;
  final DeepgramLiveTranscriber? _deepgram;
  final ParakeetIsolateWorker? _localParakeet;
  final SherpaStreamingTranscriber? _localZipformer;
  final String _activeLocalBackendName;

  AsrFailoverState _state;
  DateTime? _lastReconnectAttempt;
  bool _reconnecting = false;
  bool _parakeetBusy = false;
  StreamSubscription<LiveTranscriptEvent>? _dgSub;
  StreamSubscription<String>? _dgErrSub;

  // Lightweight VAD utterance buffer used when failing over to offline Parakeet
  final List<double> _parakeetBuffer = [];
  int _parakeetSilentSamples = 0;
  bool _parakeetInSpeech = false;

  final StreamController<LiveTranscriptEvent> _events =
      StreamController<LiveTranscriptEvent>.broadcast();
  final StreamController<String> _statusLog =
      StreamController<String>.broadcast();

  HybridAsrSwitchboard._({
    required this.config,
    DeepgramLiveTranscriber? deepgram,
    ParakeetIsolateWorker? localParakeet,
    SherpaStreamingTranscriber? localZipformer,
    required String activeLocalBackendName,
    required AsrFailoverState initialState,
  })  : _deepgram = deepgram,
        _localParakeet = localParakeet,
        _localZipformer = localZipformer,
        _activeLocalBackendName = activeLocalBackendName,
        _state = initialState {
    if (_deepgram != null) {
      _dgSub = _deepgram!.events.listen((e) {
        if (!_events.isClosed) _events.add(e);
      });
      _dgErrSub = _deepgram!.connectionErrors.listen((err) {
        if (hasLocalFallback && config.mode == AsrEngineMode.autoHybrid) {
          _state = AsrFailoverState.cloudReconnectingLocalActive;
          _resetLocalBuffers();
          if (!_statusLog.isClosed) {
            _statusLog.add(
              '$err -> failed over seamlessly to default local model ($_activeLocalBackendName)',
            );
          }
        } else if (!_statusLog.isClosed) {
          _statusLog.add(err);
        }
      });
    }
  }

  AsrFailoverState get state => _state;
  String get activeLocalBackendName => _activeLocalBackendName;
  bool get hasLocalFallback =>
      _localParakeet != null || _localZipformer != null;
  Stream<LiveTranscriptEvent> get events => _events.stream;
  Stream<String> get statusLog => _statusLog.stream;

  void _resetLocalBuffers() {
    _localZipformer?.reset();
    _parakeetBuffer.clear();
    _parakeetSilentSamples = 0;
    _parakeetInSpeech = false;
  }

  static Future<HybridAsrSwitchboard> start(AsrEngineConfig config) async {
    ParakeetIsolateWorker? localParakeet;
    SherpaStreamingTranscriber? localZipformer;
    var localName = 'none';

    final defaultSpec = SpeechModelManager.findById(config.defaultLocalModelId);
    final preferZipformer =
        config.mode == AsrEngineMode.localStreamingZipformer ||
            defaultSpec?.engineMode == AsrEngineMode.localStreamingZipformer;

    Future<bool> tryOpenParakeet() async {
      if (config.parakeetModelDir != null &&
          Directory(config.parakeetModelDir!).existsSync()) {
        localParakeet = await ParakeetIsolateWorker.open(
          modelDir: config.parakeetModelDir!,
          numThreads: config.numThreads,
        );
        localName = 'parakeet';
        return true;
      }
      return false;
    }

    bool tryOpenZipformer() {
      if (config.zipformerModelDir != null &&
          Directory(config.zipformerModelDir!).existsSync()) {
        localZipformer = SherpaStreamingTranscriber.open(
          modelDir: config.zipformerModelDir!,
          numThreads: config.numThreads,
        );
        localName = 'zipformer';
        return true;
      }
      return false;
    }

    // Load the user's configured default local model first (Parakeet off-thread by default),
    // falling back to whichever other local Sherpa model is installed.
    if (config.mode != AsrEngineMode.deepgramCloud) {
      if (preferZipformer) {
        if (!tryOpenZipformer()) await tryOpenParakeet();
      } else {
        if (!await tryOpenParakeet()) tryOpenZipformer();
      }
    }

    DeepgramLiveTranscriber? deepgram;
    var state = AsrFailoverState.localOnly;

    final wantsCloud = config.mode == AsrEngineMode.autoHybrid ||
        config.mode == AsrEngineMode.deepgramCloud;
    if (wantsCloud && config.hasDeepgramKey) {
      deepgram = DeepgramLiveTranscriber(
        apiKey: config.deepgramApiKey!,
        model: config.deepgramModel,
        endpointingMs: config.deepgramEndpointingMs,
        utteranceEndMs: config.deepgramUtteranceEndMs,
      );
      try {
        await deepgram.connect();
        state = AsrFailoverState.cloudPrimary;
      } catch (_) {
        if (config.mode == AsrEngineMode.deepgramCloud) {
          localParakeet?.dispose();
          localZipformer?.dispose();
          await deepgram.dispose();
          rethrow;
        }
        state = AsrFailoverState.cloudReconnectingLocalActive;
      }
    }

    return HybridAsrSwitchboard._(
      config: config,
      deepgram: deepgram,
      localParakeet: localParakeet,
      localZipformer: localZipformer,
      activeLocalBackendName: localName,
      initialState: state,
    );
  }

  /// Feeds a continuous 16 kHz mono float audio chunk into whichever ASR lane
  /// is currently active (cloud primary or seamless local failover).
  void feedAudio(Float32List mono16kSamples) {
    if (mono16kSamples.isEmpty) return;

    if (_state == AsrFailoverState.cloudPrimary &&
        _deepgram != null &&
        _deepgram!.isConnected) {
      final ok = _deepgram!.sendFloatAudio(mono16kSamples);
      if (ok) return;
      // Immediate zero-drop failover on send error
      if (hasLocalFallback && config.mode == AsrEngineMode.autoHybrid) {
        _state = AsrFailoverState.cloudReconnectingLocalActive;
        _resetLocalBuffers();
      }
    }

    // Local fallback: Parakeet-TDT (default) or Streaming Zipformer
    if (_localParakeet != null) {
      _feedLocalParakeet(mono16kSamples);
    } else if (_localZipformer != null) {
      final u = _localZipformer!.feedAudio(mono16kSamples);
      if (u.finalizedText != null && u.finalizedText!.isNotEmpty) {
        _events.add(LiveTranscriptEvent(
          text: u.finalizedText!,
          isFinal: true,
          speechFinal: true,
          source: 'zipformer',
          latencyMs: u.decodeMs,
        ));
      } else if (u.partialText.isNotEmpty) {
        _events.add(LiveTranscriptEvent(
          text: u.partialText,
          isFinal: false,
          source: 'zipformer',
          latencyMs: u.decodeMs,
        ));
      }
    }

    // Background reconnect attempt every 10s when failed over
    if (_state == AsrFailoverState.cloudReconnectingLocalActive &&
        _deepgram != null &&
        !_reconnecting) {
      final now = DateTime.now();
      if (_lastReconnectAttempt == null ||
          now.difference(_lastReconnectAttempt!) >=
              const Duration(seconds: 10)) {
        _lastReconnectAttempt = now;
        _reconnecting = true;
        _deepgram!.connect().then((_) {
          _state = AsrFailoverState.cloudPrimary;
          _resetLocalBuffers();
          if (!_statusLog.isClosed) {
            _statusLog.add('Deepgram cloud restored -> handed back cleanly');
          }
        }).catchError((_) {
          // Stay on local failover
        }).whenComplete(() {
          _reconnecting = false;
        });
      }
    }
  }

  void _feedLocalParakeet(Float32List chunk) {
    var sumSq = 0.0;
    for (var i = 0; i < chunk.length; i++) {
      final s = chunk[i];
      sumSq += s * s;
    }
    final rms = math.sqrt(sumSq / chunk.length);
    final voiced = rms >= 0.015;

    if (!_parakeetInSpeech) {
      if (voiced) {
        _parakeetInSpeech = true;
        _parakeetSilentSamples = 0;
        _parakeetBuffer.addAll(chunk);
      }
      return;
    }

    _parakeetBuffer.addAll(chunk);
    if (voiced) {
      _parakeetSilentSamples = 0;
    } else {
      _parakeetSilentSamples += chunk.length;
    }

    // Flush on 400ms silence (6400 samples) or 3.0s continuous speech (48000 samples)
    final shouldFlush =
        _parakeetSilentSamples >= 6400 || _parakeetBuffer.length >= 48000;
    if (shouldFlush && _parakeetBuffer.length >= 4800) {
      final samples = Float32List.fromList(_parakeetBuffer);
      final overlap = _parakeetSilentSamples >= 6400
          ? const <double>[]
          : _parakeetBuffer.sublist(math.max(0, _parakeetBuffer.length - 6400));
      _parakeetBuffer
        ..clear()
        ..addAll(overlap);
      _parakeetSilentSamples = 0;
      if (overlap.isEmpty) {
        _parakeetInSpeech = false;
      }

      if (_parakeetBusy) return;
      _parakeetBusy = true;
      final sw = Stopwatch()..start();
      _localParakeet!.transcribe(samples).then((text) {
        sw.stop();
        if (text.isNotEmpty && !_events.isClosed) {
          _events.add(LiveTranscriptEvent(
            text: text,
            isFinal: true,
            speechFinal: true,
            source: 'parakeet',
            latencyMs: sw.elapsedMilliseconds,
          ));
        }
      }).catchError((_) {}).whenComplete(() {
        _parakeetBusy = false;
      });
    }
  }

  Future<void> dispose() async {
    await _dgSub?.cancel();
    await _dgErrSub?.cancel();
    await _deepgram?.dispose();
    await _localParakeet?.dispose();
    _localZipformer?.dispose();
    await _events.close();
    await _statusLog.close();
  }
}
