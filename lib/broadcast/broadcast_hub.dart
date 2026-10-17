import 'package:flutter/foundation.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/verse_annotation.dart';

/// Central broadcast state controller driving the Main Projector, Stage View,
/// OBS Browser Source overlay, and NDI output.
class BroadcastHub extends ChangeNotifier {
  ProjectionSlide _liveSlide;
  ProjectionSlide? _frozenSnapshot;
  ScreenDisplayState _displayState = ScreenDisplayState.displayed;
  bool _ndiOutputEnabled = false;
  bool _obsServerEnabled = true;
  bool _lowSpecEcoMode = false;

  BroadcastHub({required ProjectionSlide initialSlide})
      : _liveSlide = initialSlide;

  /// The active slide in the operator studio.
  ProjectionSlide get liveSlide => _liveSlide;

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
  void projectSlide(ProjectionSlide slide) {
    _liveSlide = slide;
    if (_displayState == ScreenDisplayState.blackScreen ||
        _displayState == ScreenDisplayState.textCleared ||
        _displayState == ScreenDisplayState.logoScreen) {
      _displayState = ScreenDisplayState.displayed;
    }
    notifyListeners();
  }

  /// Applies or updates a live non-destructive [VerseAnnotation] on the active slide.
  void addOrUpdateAnnotation(VerseAnnotation annotation) {
    final updated = List<VerseAnnotation>.from(_liveSlide.annotations)
      ..add(annotation);
    _liveSlide = _liveSlide.copyWith(annotations: updated);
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
    notifyListeners();
  }

  /// Clears all live interactive annotations from the currently projected verse.
  void clearAnnotations() {
    if (_liveSlide.annotations.isEmpty) return;
    _liveSlide = _liveSlide.copyWith(annotations: const []);
    notifyListeners();
  }

  /// Toggles inline musician chord display on the slide canvas.
  void toggleShowChords() {
    _liveSlide = _liveSlide.copyWith(showChords: !_liveSlide.showChords);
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
    notifyListeners();
  }

  /// Changes the background preset of the currently active slide.
  void setBackground(BackgroundSpec background) {
    _liveSlide = _liveSlide.copyWith(background: background);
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
    notifyListeners();
  }

  void toggleNdiOutput() {
    _ndiOutputEnabled = !_ndiOutputEnabled;
    notifyListeners();
  }

  void toggleObsServer() {
    _obsServerEnabled = !_obsServerEnabled;
    notifyListeners();
  }

  void toggleEcoMode() {
    _lowSpecEcoMode = !_lowSpecEcoMode;
    notifyListeners();
  }
}
