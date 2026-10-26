import 'package:flutter/foundation.dart';

import '../domain/models/projection_slide.dart';
import '../domain/models/verse_annotation.dart';
import 'ndi/ndi_sender_service.dart';
import 'server/local_broadcast_server.dart';

/// Central broadcast state controller driving the Main Projector, Stage View,
/// OBS Browser Source overlay, and NDI output.
class BroadcastHub extends ChangeNotifier {
  ProjectionSlide _liveSlide;
  ProjectionSlide? _nextSlide;
  ProjectionSlide? _frozenSnapshot;
  ScreenDisplayState _displayState = ScreenDisplayState.displayed;
  bool _ndiOutputEnabled = false;
  bool _obsServerEnabled = true;
  bool _lowSpecEcoMode = false;
  final LocalBroadcastServer _server;
  final NdiSenderService _ndiSender;

  BroadcastHub({
    required ProjectionSlide initialSlide,
    LocalBroadcastServer? server,
    NdiSenderService? ndiSender,
  })  : _liveSlide = initialSlide,
        _server = server ?? LocalBroadcastServer(),
        _ndiSender = ndiSender ?? NdiSenderService();

  /// NDI sender service transmitting frames over local network.
  NdiSenderService get ndiSender => _ndiSender;

  /// Embedded HTTP & WebSocket server instance.
  LocalBroadcastServer get server => _server;
  bool get isServerRunning => _server.isRunning;
  int get serverPort => _server.port;
  int get connectedClientsCount => _server.clientCount;

  /// Starts the embedded local broadcast server.
  Future<bool> startServer({int port = 7777}) async {
    final ok = await _server.start(port: port);
    if (ok) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
      notifyListeners();
    }
    return ok;
  }

  /// Stops the embedded local broadcast server.
  Future<void> stopServer() async {
    await _server.stop();
    notifyListeners();
  }

  /// The active slide in the operator studio.
  ProjectionSlide get liveSlide => _liveSlide;

  /// Upcoming cue preview for Stage Confidence Monitor.
  ProjectionSlide? get nextSlide => _nextSlide;

  /// Sets upcoming slide for stage preview.
  void setNextSlide(ProjectionSlide? slide) {
    _nextSlide = slide;
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// The slide actually shown on the live projector (respects Freeze mode).
  ProjectionSlide get projectedSlide =>
      (_displayState == ScreenDisplayState.frozen && _frozenSnapshot != null)
          ? _frozenSnapshot!
          : _liveSlide;

  ScreenDisplayState get displayState => _displayState;
  bool get ndiOutputEnabled => _ndiOutputEnabled;
  bool get obsServerEnabled => _obsServerEnabled;
  bool get lowSpecEcoMode => _lowSpecEcoMode;

  /// Publishes a new slide to all connected outputs.
  void projectSlide(ProjectionSlide slide, {ProjectionSlide? nextSlide}) {
    _liveSlide = slide;
    if (nextSlide != null) {
      _nextSlide = nextSlide;
    }
    if (_displayState == ScreenDisplayState.blackScreen ||
        _displayState == ScreenDisplayState.textCleared ||
        _displayState == ScreenDisplayState.logoScreen) {
      _displayState = ScreenDisplayState.displayed;
    }
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// Applies or updates a live non-destructive [VerseAnnotation] on the active slide,
  /// threading formatting changes together.
  void addOrUpdateAnnotation(VerseAnnotation annotation) {
    final updated = threadFormattingOnRange(
      annotations: _liveSlide.annotations,
      startOffset: annotation.startOffset,
      endOffset: annotation.endOffset,
      addTypes: annotation.types,
      setTextColorArgb: annotation.customTextColorArgb,
      setHighlightColorArgb: annotation.customHighlightColorArgb,
    );
    _liveSlide = _liveSlide.copyWith(annotations: updated);
    if (_server.isRunning) {
      _server.broadcastAnnotationDelta(updated, _displayState);
    }
    notifyListeners();
  }

  /// Toggles Pastor Spotlight mode ("Dim Others") on all active annotations.
  void toggleSpotlightOnActiveAnnotations() {
    if (_liveSlide.annotations.isEmpty) return;
    final currentlySpotlit = _liveSlide.annotations.any(
      (a) => a.types.contains(EmphasisType.spotlightDim),
    );

    final updated = _liveSlide.annotations.map((a) {
      final newTypes = Set<EmphasisType>.from(a.types);
      if (currentlySpotlit) {
        newTypes.remove(EmphasisType.spotlightDim);
      } else {
        newTypes.add(EmphasisType.spotlightDim);
      }
      return VerseAnnotation(
        id: a.id,
        startOffset: a.startOffset,
        endOffset: a.endOffset,
        types: newTypes,
        customTextColorArgb: a.customTextColorArgb,
        customHighlightColorArgb: a.customHighlightColorArgb,
        createdAt: a.createdAt,
      );
    }).toList();

    _liveSlide = _liveSlide.copyWith(annotations: updated);
    if (_server.isRunning) {
      _server.broadcastAnnotationDelta(updated, _displayState);
    }
    notifyListeners();
  }

  /// Clears all live interactive annotations from the currently projected verse.
  void clearAnnotations() {
    if (_liveSlide.annotations.isEmpty) return;
    _liveSlide = _liveSlide.copyWith(annotations: const []);
    if (_server.isRunning) {
      _server.broadcastAnnotationDelta(const [], _displayState);
    }
    notifyListeners();
  }

  /// Broadcasts an alert message to stage displays (e.g. "Nursery Alert 402").
  void broadcastStageAlert(String message) {
    if (_server.isRunning) {
      _server.broadcastAlert(message, _displayState);
    }
  }

  /// Toggles inline musician chord display on the slide canvas.
  void toggleShowChords() {
    _liveSlide = _liveSlide.copyWith(showChords: !_liveSlide.showChords);
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// Transposes inline song chords by [deltaSemitones] (`-1` or `+1`).
  void transposeChords(int deltaSemitones) {
    final next =
        (_liveSlide.chordTransposeSemitones + deltaSemitones).clamp(-11, 11);
    _liveSlide = _liveSlide.copyWith(
      showChords: true,
      chordTransposeSemitones: next,
    );
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// Changes the background preset of the currently active slide.
  void setBackground(BackgroundSpec background) {
    _liveSlide = _liveSlide.copyWith(background: background);
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// Sets the live screen panic/display state (Displayed, Clear Text, Blackout, Logo, Frozen).
  void setDisplayState(ScreenDisplayState state) {
    if (_displayState == state && state != ScreenDisplayState.displayed) {
      _displayState = ScreenDisplayState.displayed;
      _frozenSnapshot = null;
    } else {
      if (state == ScreenDisplayState.frozen) {
        _frozenSnapshot = _liveSlide;
      } else {
        _frozenSnapshot = null;
      }
      _displayState = state;
    }
    if (_server.isRunning) {
      _server.broadcastSlide(projectedSlide, _displayState, nextSlide: _nextSlide);
    }
    notifyListeners();
  }

  /// Enables or disables the live NDI video output stream.
  Future<bool> setNdiOutputEnabled(
    bool enabled, {
    String? sourceName,
    NdiVideoConfig? config,
  }) async {
    _ndiOutputEnabled = enabled;
    if (enabled) {
      final ok = await _ndiSender.start(
        sourceName: sourceName,
        config: config,
      );
      notifyListeners();
      return ok;
    } else {
      await _ndiSender.stop();
      notifyListeners();
      return true;
    }
  }

  /// Toggles NDI video broadcast on/off.
  Future<void> toggleNdiOutput({
    String? sourceName,
    NdiVideoConfig? config,
  }) async {
    await setNdiOutputEnabled(
      !_ndiOutputEnabled,
      sourceName: sourceName,
      config: config,
    );
  }

  void toggleObsServer() {
    _obsServerEnabled = !_obsServerEnabled;
    if (_obsServerEnabled) {
      startServer();
    } else {
      stopServer();
    }
    notifyListeners();
  }

  void toggleEcoMode() {
    _lowSpecEcoMode = !_lowSpecEcoMode;
    notifyListeners();
  }

  @override
  void dispose() {
    _server.stop();
    _ndiSender.dispose();
    super.dispose();
  }
}

