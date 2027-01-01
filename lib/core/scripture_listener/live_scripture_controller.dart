import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:scripture_listener/scripture_listener.dart';

import '../../data/database/bible_service.dart';
import '../../domain/models/bible_models.dart';
import '../../settings/services/settings_controller.dart';
import '../../studio_ui/components/scripture_listener/scripture_suggestion_card.dart';

/// Timestamped transcript line displayed in the Live Scripture panel.
class LiveTranscriptLine {
  final String text;
  final String source;
  final DateTime timestamp;

  const LiveTranscriptLine({
    required this.text,
    required this.source,
    required this.timestamp,
  });
}

/// Studio coordinator for live audio capture, local/hybrid ASR transcription,
/// full-Bible scripture matching, and confidence-gated Auto-Project.
class LiveScriptureController extends ChangeNotifier {
  static const Duration autoProjectCooldown = Duration(seconds: 3);

  final SettingsController settingsController;
  final BibleService bibleService;
  final bool Function() isScreenBlanked;
  final void Function(String reference) onAutoProjectReference;
  final SpeechModelManager? modelManagerOverride;

  SpeechModelManager? _modelManager;
  NativeAudioPipelineBridge? _bridge;
  HybridAsrSwitchboard? _hybridSwitchboard;
  ParakeetIsolateWorker? _parakeetWorker;
  ScriptureListenerEngine? _engine;
  String? _indexedTranslationKey;

  Timer? _pollTimer;
  StreamSubscription<LiveTranscriptEvent>? _eventSub;
  StreamSubscription<String>? _statusSub;

  List<NativeAudioDevice> _devices = const [];
  bool _isStarting = false;
  bool _isListening = false;
  bool _transcribingSegment = false;
  String _activeEngineBadge = 'IDLE';
  String? _statusMessage;
  String? _errorMessage;
  SpeechModelSpec? _missingModelSpec;
  SpeechModelDownloadProgress? _downloadProgress;

  double _currentRms = 0.0;
  int _droppedSamples = 0;
  String _livePartialTranscript = '';

  /// Full chronological transcript history kept for the entire open session
  /// until the app is closed (survives stop/start listening cycles).
  final List<LiveTranscriptLine> _sessionTranscripts = [];
  final List<LiveScriptureCandidate> _suggestions = [];
  DateTime? _lastAutoProjectAt;
  int _candidateSeq = 0;
  bool _disposed = false;

  LiveScriptureController({
    required this.settingsController,
    required this.bibleService,
    required this.isScreenBlanked,
    required this.onAutoProjectReference,
    this.modelManagerOverride,
  });

  List<NativeAudioDevice> get devices => List.unmodifiable(_devices);
  bool get isStarting => _isStarting;
  bool get isListening => _isListening;
  String get activeEngineBadge => _activeEngineBadge;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  SpeechModelSpec? get missingModelSpec => _missingModelSpec;
  SpeechModelDownloadProgress? get downloadProgress => _downloadProgress;
  double get currentRms => _currentRms;
  int get droppedSamples => _droppedSamples;
  String get livePartialTranscript => _livePartialTranscript;

  /// Full chronological transcript history for the entire open session
  /// (oldest first, ideal for reading and creating sermon notes).
  List<LiveTranscriptLine> get sessionTranscripts =>
      List.unmodifiable(_sessionTranscripts);

  /// Most recent transcripts (newest first).
  List<LiveTranscriptLine> get recentTranscripts =>
      List.unmodifiable(_sessionTranscripts.reversed);

  List<LiveScriptureCandidate> get suggestions =>
      List.unmodifiable(_suggestions);

  /// Searches the full open-session transcript history.
  ///
  /// Matches lines containing all whitespace-separated query terms
  /// (case-insensitive), preserving chronological order.
  List<LiveTranscriptLine> searchTranscripts(String query) {
    final terms = query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (terms.isEmpty) return sessionTranscripts;
    return _sessionTranscripts.where((line) {
      final lower = line.text.toLowerCase();
      for (final term in terms) {
        if (!lower.contains(term)) return false;
      }
      return true;
    }).toList();
  }

  /// Formats the session transcript (or filtered search results) as clean
  /// timestamped lines ready to paste into Sermon Notes or Slide Studio.
  String formatTranscriptForNotes({
    String? filterQuery,
    bool includeTimestamps = true,
  }) {
    final lines = (filterQuery != null && filterQuery.trim().isNotEmpty)
        ? searchTranscripts(filterQuery)
        : _sessionTranscripts;
    if (lines.isEmpty) return '';
    return lines
        .map((line) {
          if (!includeTimestamps) return line.text;
          final hh = line.timestamp.hour.toString().padLeft(2, '0');
          final mm = line.timestamp.minute.toString().padLeft(2, '0');
          final ss = line.timestamp.second.toString().padLeft(2, '0');
          return '[$hh:$mm:$ss] ${line.text}';
        })
        .join('\n');
  }

  /// Explicitly clears the session transcript history if requested by operator.
  void clearSessionTranscripts() {
    _sessionTranscripts.clear();
    _safeNotify();
  }

  bool get isHybridMode {
    final mode = AsrEngineMode.fromId(settingsController.settings.asrEngineMode);
    return mode == AsrEngineMode.autoHybrid ||
        mode == AsrEngineMode.deepgramCloud;
  }

  /// Evaluates whether [suggestion] is permitted to auto-project right now.
  ///
  /// Enforces:
  /// 1. Explicit opt-in (`scriptureListenerAutoProject == true`)
  /// 2. Screen not in Blackout / Clear / Logo mode
  /// 3. For `contextualFollowUp`, requires `scriptureListenerAutoProjectFollowUps == true`;
  ///    for all other kinds (including `chapterReference`), requires
  ///    `suggestion.confidence >= scriptureListenerAutoProjectConfidence` (90% default)
  /// 4. Minimum 3-second cooldown between automatic projections
  bool shouldAutoProject(
    ScriptureSuggestion suggestion, {
    required bool screenBlanked,
    DateTime? now,
  }) {
    final s = settingsController.settings;
    if (!s.scriptureListenerAutoProject) return false;
    if (screenBlanked) return false;
    if (suggestion.kind == ScriptureMatchKind.contextualFollowUp) {
      if (!s.scriptureListenerAutoProjectFollowUps) return false;
    } else if (suggestion.confidence <
        s.scriptureListenerAutoProjectConfidence) {
      return false;
    }
    final ts = now ?? DateTime.now();
    if (_lastAutoProjectAt != null &&
        ts.difference(_lastAutoProjectAt!) < autoProjectCooldown) {
      return false;
    }
    return true;
  }

  Future<SpeechModelManager> _ensureModelManager() async {
    if (_modelManager != null) return _modelManager!;
    if (modelManagerOverride != null) {
      _modelManager = modelManagerOverride;
      return _modelManager!;
    }
    try {
      final supportDir = await getApplicationSupportDirectory();
      _modelManager = SpeechModelManager(
        modelsDirectory: Directory(p.join(supportDir.path, 'speech_models')),
      );
    } catch (_) {
      _modelManager = SpeechModelManager(
        modelsDirectory: Directory(
          p.join(Directory.current.path, '.zestage_speech_models'),
        ),
      );
    }
    return _modelManager!;
  }

  /// Resolves `scripture_listener_native.dll` (installed bundle first, then
  /// local `packages/scripture_listener/native/target/release/` during dev).
  static String? resolveNativeLibraryPath() {
    final libName = Platform.isWindows
        ? 'scripture_listener_native.dll'
        : Platform.isMacOS
        ? 'libscripture_listener_native.dylib'
        : 'libscripture_listener_native.so';
    final candidates = [
      p.join(File(Platform.resolvedExecutable).parent.path, libName),
      p.join(
        Directory.current.path,
        'packages',
        'scripture_listener',
        'native',
        'target',
        'release',
        libName,
      ),
      p.join(Directory.current.path, libName),
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
    }
    return null;
  }

  /// Refreshes available microphone & Windows WASAPI loopback devices.
  void refreshDevices() {
    try {
      final dllPath = resolveNativeLibraryPath();
      if (dllPath == null) {
        _errorMessage =
            'Native audio library not found. Build packages/scripture_listener/native first.';
        _safeNotify();
        return;
      }
      final tempBridge = _bridge ??
          NativeAudioPipelineBridge.open(libraryPath: dllPath);
      _devices = tempBridge.listDevices(includeLoopback: true);
      if (_bridge == null) {
        tempBridge.dispose();
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Could not enumerate audio devices: $e';
    }
    _safeNotify();
  }

  /// Switches between Local Only and Hybrid (Deepgram + Local Failover).
  Future<void> setHybridMode(bool hybrid) async {
    final s = settingsController.settings;
    final defaultSpec =
        SpeechModelManager.findById(s.defaultLocalSpeechModelId);
    final nextMode = hybrid
        ? AsrEngineMode.autoHybrid.id
        : (defaultSpec?.engineMode ?? AsrEngineMode.localParakeet).id;
    await settingsController.updateSettings(s.copyWith(asrEngineMode: nextMode));
    if (_isListening) {
      await stopListening();
      await startListening();
    } else {
      _safeNotify();
    }
  }

  /// Updates the chosen audio input / loopback source.
  Future<void> selectAudioSource({
    String? deviceName,
    required bool loopback,
  }) async {
    final s = settingsController.settings;
    await settingsController.updateSettings(
      deviceName == null
          ? s.copyWith(
              clearScriptureListenerDeviceName: true,
              scriptureListenerUseLoopback: loopback,
            )
          : s.copyWith(
              scriptureListenerDeviceName: deviceName,
              scriptureListenerUseLoopback: loopback,
            ),
    );
    if (_isListening) {
      await stopListening();
      await startListening();
    } else {
      _safeNotify();
    }
  }

  /// Downloads the missing default local model directly from the Live panel
  /// and automatically starts listening once complete.
  Future<void> downloadMissingModelAndStart() async {
    final spec = _missingModelSpec;
    if (spec == null || _downloadProgress != null) return;
    final manager = await _ensureModelManager();
    _errorMessage = null;
    _downloadProgress = SpeechModelDownloadProgress(
      modelId: spec.id,
      phase: SpeechModelDownloadPhase.downloading,
      receivedBytes: 0,
      totalBytes: spec.approxSizeMb * 1024 * 1024,
    );
    _safeNotify();

    try {
      await manager.downloadModel(
        spec.id,
        onProgress: (p) {
          _downloadProgress = p;
          _safeNotify();
        },
      );
      _downloadProgress = null;
      _missingModelSpec = null;
      _safeNotify();
      await startListening();
    } catch (e) {
      _downloadProgress = null;
      _errorMessage = 'Download failed: $e';
      _safeNotify();
    }
  }

  /// Starts live audio capture + transcription + Bible matching.
  Future<void> startListening() async {
    if (_isListening || _isStarting) return;
    _isStarting = true;
    _errorMessage = null;
    _missingModelSpec = null;
    _statusMessage = 'Initializing audio & Bible index...';
    _safeNotify();

    try {
      final dllPath = resolveNativeLibraryPath();
      if (dllPath == null) {
        throw StateError(
          'scripture_listener_native library not found beside app executable.',
        );
      }

      final manager = await _ensureModelManager();
      final s = settingsController.settings;
      final defaultSpec =
          SpeechModelManager.findById(s.defaultLocalSpeechModelId) ??
          SpeechModelManager.catalog.first;

      // Also check prototype `.models/` fallback during local development
      final devModelsDir = Directory(
        p.join(
          Directory.current.path,
          'packages',
          'scripture_listener',
          '.models',
        ),
      );
      final effectiveManager =
          (!manager.isInstalled(defaultSpec.id) &&
              devModelsDir.existsSync() &&
              SpeechModelManager(modelsDirectory: devModelsDir)
                  .isInstalled(defaultSpec.id))
          ? SpeechModelManager(modelsDirectory: devModelsDir)
          : manager;

      final requestedMode = isHybridMode
          ? AsrEngineMode.autoHybrid
          : defaultSpec.engineMode;

      if (!isHybridMode && !effectiveManager.isInstalled(defaultSpec.id)) {
        _missingModelSpec = defaultSpec;
        _isStarting = false;
        _statusMessage = null;
        _safeNotify();
        return;
      }

      final config = effectiveManager.buildConfig(
        mode: requestedMode,
        defaultLocalModelId: defaultSpec.id,
        deepgramApiKey: s.deepgramApiKey,
      );

      // 1. Build full-Bible index off the UI thread (cached across stop/start for active translation)
      _statusMessage = 'Indexing active Bible translation...';
      _safeNotify();
      _engine = await _ensureBibleEngineAsync();

      // 2. Open Rust zero-drop capture bridge
      _bridge = NativeAudioPipelineBridge.open(libraryPath: dllPath);
      _devices = _bridge!.listDevices(includeLoopback: true);

      // 3. Start ASR engine off the UI thread (Parakeet background isolate OR Deepgram Hybrid)
      if (!isHybridMode &&
          defaultSpec.engineMode == AsrEngineMode.localParakeet &&
          config.parakeetModelDir != null) {
        _statusMessage = 'Loading ${defaultSpec.name} in background...';
        _safeNotify();
        _parakeetWorker = await ParakeetIsolateWorker.open(
          modelDir: config.parakeetModelDir!,
          numThreads: config.numThreads,
        );
        _activeEngineBadge = 'PARAKEET';
      } else {
        _statusMessage = isHybridMode
            ? 'Connecting Deepgram Nova-3 (failover: ${defaultSpec.name})...'
            : 'Loading ${defaultSpec.name}...';
        _safeNotify();
        _hybridSwitchboard = await HybridAsrSwitchboard.start(config);
        _activeEngineBadge =
            _hybridSwitchboard!.state == AsrFailoverState.cloudPrimary
            ? 'DEEPGRAM'
            : _hybridSwitchboard!.activeLocalBackendName.toUpperCase();
        _eventSub = _hybridSwitchboard!.events.listen((event) {
          handleTranscript(
            event.text,
            isFinal: event.isFinal,
            source: event.source,
          );
        });
        _statusSub = _hybridSwitchboard!.statusLog.listen((msg) {
          _statusMessage = msg;
          if (_hybridSwitchboard != null) {
            _activeEngineBadge =
                _hybridSwitchboard!.state == AsrFailoverState.cloudPrimary
                ? 'DEEPGRAM'
                : 'FAILOVER';
          }
          _safeNotify();
        });
      }

      // 4. Start OS audio capture (selected mic, specific output loopback, or Windows Process Loopback)
      final started = _bridge!.startCapture(
        deviceName: s.scriptureListenerDeviceName,
        loopback: s.scriptureListenerUseLoopback,
      );
      if (!started) {
        throw StateError('Failed to open selected audio device.');
      }

      // 5. Start polling loop
      if (_hybridSwitchboard != null) {
        _pollTimer = Timer.periodic(const Duration(milliseconds: 60), (_) {
          final bridge = _bridge;
          final sw = _hybridSwitchboard;
          if (bridge == null || sw == null) return;
          final chunk = bridge.readAudioChunk(maxSamples: 4096);
          final stats = bridge.stats();
          _currentRms = stats.lastRms;
          _droppedSamples = stats.droppedSamples;
          if (chunk.isNotEmpty) {
            sw.feedAudio(chunk);
          }
          _safeNotify();
        });
      } else if (_parakeetWorker != null) {
        _pollTimer = Timer.periodic(const Duration(milliseconds: 120), (_) async {
          final bridge = _bridge;
          final parakeet = _parakeetWorker;
          if (bridge == null || parakeet == null || _transcribingSegment) {
            return;
          }
          final segment = bridge.pollSegment();
          final stats = bridge.stats();
          _currentRms = stats.lastRms;
          _droppedSamples = stats.droppedSamples;
          if (segment == null) {
            _safeNotify();
            return;
          }
          _transcribingSegment = true;
          try {
            final text = await parakeet.transcribe(segment);
            if (text.isNotEmpty) {
              handleTranscript(text, isFinal: true, source: 'parakeet');
            }
          } finally {
            _transcribingSegment = false;
            _safeNotify();
          }
        });
      }

      _isListening = true;
      _isStarting = false;
      _statusMessage = null;
      _safeNotify();
    } catch (e) {
      await stopListening();
      _isStarting = false;
      _errorMessage = e.toString();
      _safeNotify();
    }
  }

  /// Processes a live partial or finalized transcript, updates UI state,
  /// and triggers Auto-Project only when enabled & confidence passes the gate.
  @visibleForTesting
  void handleTranscript(
    String text, {
    required bool isFinal,
    required String source,
    ScriptureListenerEngine? engineOverride,
    DateTime? now,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final engine = engineOverride ?? _engine;
    final ts = now ?? DateTime.now();

    if (!isFinal) {
      _livePartialTranscript = trimmed;
      if (engine != null) {
        final fastExact = engine.processTranscript(
          trimmed,
          maxIndirectMatches: 0,
          now: ts,
        );
        _ingestSuggestions(fastExact, now: ts);
      }
      _safeNotify();
      return;
    }

    _livePartialTranscript = '';
    final previous =
        _sessionTranscripts.isNotEmpty ? _sessionTranscripts.last : null;
    final stitched = TranscriptStitcher.stitch(
      previousText: previous?.text,
      incomingText: trimmed,
      elapsedSincePrevious:
          previous == null ? null : ts.difference(previous.timestamp),
    );
    if (stitched.text.isEmpty) {
      _safeNotify();
      return;
    }

    if (stitched.shouldMergeWithPrevious && _sessionTranscripts.isNotEmpty) {
      // Update the open incomplete sentence in-place for a smooth, complete transcript
      _sessionTranscripts[_sessionTranscripts.length - 1] = LiveTranscriptLine(
        text: stitched.text,
        source: source,
        timestamp: previous!.timestamp,
      );
    } else {
      _sessionTranscripts.add(
        LiveTranscriptLine(text: stitched.text, source: source, timestamp: ts),
      );
    }

    if (engine != null) {
      // Evaluate the clean, seam-stitched sentence for higher scripture match accuracy
      final matches = engine.processTranscript(stitched.text, now: ts);
      _ingestSuggestions(matches, now: ts);
    }
    _safeNotify();
  }

  void _ingestSuggestions(
    List<ScriptureSuggestion> matches, {
    required DateTime now,
  }) {
    for (final m in matches) {
      var autoProjected = false;
      if (shouldAutoProject(
        m,
        screenBlanked: isScreenBlanked(),
        now: now,
      )) {
        _lastAutoProjectAt = now;
        autoProjected = true;
        onAutoProjectReference(m.reference);
      }
      _candidateSeq++;
      _suggestions.insert(
        0,
        LiveScriptureCandidate(
          id: 'cand_$_candidateSeq',
          reference: m.reference,
          kind: m.kind,
          band: m.band,
          confidence: m.confidence,
          previewText: m.previewText,
          detectedAt: now,
          wasAutoProjected: autoProjected,
        ),
      );
    }
  }

  void clearSuggestions() {
    _suggestions.clear();
    _safeNotify();
  }

  Future<ScriptureListenerEngine> _ensureBibleEngineAsync() async {
    final activeKey =
        bibleService.activeVersion?.id ??
        settingsController.settings.defaultBibleVersion;
    if (_engine != null && _indexedTranslationKey == activeKey) {
      return _engine!;
    }

    final verses = <IndexedBibleVerse>[];
    for (final book in CanonicalBibleBooks.allBooks) {
      for (var ch = 1; ch <= book.chapterCount; ch++) {
        final chapterVerses = bibleService.getChapterVerses(book.number, ch);
        for (final v in chapterVerses) {
          verses.add(IndexedBibleVerse(
            book: book.name,
            chapter: v.chapter,
            verse: v.verse,
            text: v.text,
          ));
        }
      }
    }

    final builtEngine = verses.isNotEmpty
        ? await Isolate.run(() => ScriptureListenerEngine(verses))
        : await Isolate.run(() {
            final discovered = BibleCorpusLoader.discoverInstalledBibleFiles();
            if (discovered.isNotEmpty) {
              return ScriptureListenerEngine(
                BibleCorpusLoader.loadFromFile(discovered.first.path).verses,
              );
            }
            return ScriptureListenerEngine(const []);
          });

    _indexedTranslationKey = activeKey;
    return builtEngine;
  }

  Future<void> stopListening() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    await _eventSub?.cancel();
    _eventSub = null;
    await _statusSub?.cancel();
    _statusSub = null;
    await _hybridSwitchboard?.dispose();
    _hybridSwitchboard = null;
    await _parakeetWorker?.dispose();
    _parakeetWorker = null;
    _bridge?.dispose();
    _bridge = null;
    _isListening = false;
    _isStarting = false;
    _transcribingSegment = false;
    _currentRms = 0.0;
    _livePartialTranscript = '';
    _activeEngineBadge = 'IDLE';
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _eventSub?.cancel();
    _statusSub?.cancel();
    _hybridSwitchboard?.dispose();
    _parakeetWorker?.dispose();
    _bridge?.dispose();
    super.dispose();
  }
}
