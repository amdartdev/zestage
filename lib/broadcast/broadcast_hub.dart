import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/models/custom_shader_spec.dart';
import '../domain/models/output_layout_config.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/verse_annotation.dart';
import '../rendering/canvas/virtual_slide_canvas.dart';
import 'models/broadcast_packet.dart';
import 'ndi/ndi_sender_service.dart';
import 'markdown_text_output.dart';
import 'server/local_broadcast_server.dart';

/// Shared typography and formatting state synchronized across the Operator Preview,
/// Projector Output, and NDI Video Stream.
@immutable
class BroadcastTypographySpec {
  final String fontFamily;
  final double fontSize;
  final double outlineThickness;
  final bool isBold;
  final bool isItalic;
  final bool isStrikethrough;
  final TextAlign textAlign;
  final Color? customTextColor;

  static const sanctuaryDefault = BroadcastTypographySpec();

  const BroadcastTypographySpec({
    this.fontFamily = 'Cormorant Garamond',
    this.fontSize = 32.0,
    this.outlineThickness = 2.5,
    this.isBold = false,
    this.isItalic = false,
    this.isStrikethrough = false,
    this.textAlign = TextAlign.center,
    this.customTextColor,
  });

  BroadcastTypographySpec copyWith({
    String? fontFamily,
    double? fontSize,
    double? outlineThickness,
    bool? isBold,
    bool? isItalic,
    bool? isStrikethrough,
    TextAlign? textAlign,
    Color? customTextColor,
    bool clearCustomTextColor = false,
  }) {
    return BroadcastTypographySpec(
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      outlineThickness: outlineThickness ?? this.outlineThickness,
      isBold: isBold ?? this.isBold,
      isItalic: isItalic ?? this.isItalic,
      isStrikethrough: isStrikethrough ?? this.isStrikethrough,
      textAlign: textAlign ?? this.textAlign,
      customTextColor: clearCustomTextColor
          ? null
          : (customTextColor ?? this.customTextColor),
    );
  }

  Map<String, dynamic> toJson() => {
    'fontFamily': fontFamily,
    'fontSize': fontSize,
    'outlineThickness': outlineThickness,
    'isBold': isBold,
    'isItalic': isItalic,
    'isStrikethrough': isStrikethrough,
    'textAlign': textAlign.name,
    'customTextColor': customTextColor?.toARGB32(),
  };

  factory BroadcastTypographySpec.fromJson(Map<String, dynamic> json) {
    TextAlign parseAlign(String? str) {
      if (str == null) return TextAlign.center;
      for (final a in TextAlign.values) {
        if (a.name == str) return a;
      }
      return TextAlign.center;
    }

    return BroadcastTypographySpec(
      fontFamily: json['fontFamily'] as String? ?? 'Cormorant Garamond',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 32.0,
      outlineThickness: (json['outlineThickness'] as num?)?.toDouble() ?? 2.5,
      isBold: json['isBold'] as bool? ?? false,
      isItalic: json['isItalic'] as bool? ?? false,
      isStrikethrough: json['isStrikethrough'] as bool? ?? false,
      textAlign: parseAlign(json['textAlign'] as String?),
      customTextColor: json['customTextColor'] != null
          ? Color(json['customTextColor'] as int)
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BroadcastTypographySpec &&
        other.fontFamily == fontFamily &&
        other.fontSize == fontSize &&
        other.outlineThickness == outlineThickness &&
        other.isBold == isBold &&
        other.isItalic == isItalic &&
        other.isStrikethrough == isStrikethrough &&
        other.textAlign == textAlign &&
        other.customTextColor == customTextColor;
  }

  @override
  int get hashCode => Object.hash(
    fontFamily,
    fontSize,
    outlineThickness,
    isBold,
    isItalic,
    isStrikethrough,
    textAlign,
    customTextColor,
  );
}

/// Central broadcast state controller driving the Main Projector, Stage View,
/// OBS Browser Source overlay, and NDI output.
class BroadcastHub extends ChangeNotifier {
  ProjectionSlide _liveSlide;
  bool _liveFromDeck = false;
  ProjectionSlide? _nextSlide;
  ({
    ProjectionSlide slide,
    bool fromDeck,
    BroadcastTypographySpec typography,
    OutputLayoutConfig broadcastLayout,
    OutputLayoutConfig overlayLayout,
  })?
  _frozenSnapshot;
  BackgroundSpec _activeBackground;
  BroadcastTypographySpec _typography;
  OutputLayoutConfig _broadcastLayout;
  OutputLayoutConfig _overlayLayout;
  OutputLayoutConfig? _songBroadcastLayout;
  OutputLayoutConfig? _bibleBroadcastLayout;
  OutputLayoutConfig? _songOverlayLayout;
  OutputLayoutConfig? _bibleOverlayLayout;
  List<CustomShaderSpec> _customShaders = CustomShaderSpec.defaultPresets;
  final Set<ScreenDisplayState> _panicModes = {};
  bool _ndiOutputEnabled = false;
  bool _obsServerEnabled = true;
  bool _lowSpecEcoMode = false;
  StageTimerState _timerState = const StageTimerState();
  Timer? _countdownTimer;
  final LocalBroadcastServer _server;
  final NdiSenderService _ndiSender;
  final MarkdownTextOutput markdownOutput = MarkdownTextOutput();

  void configureMarkdownOutput(String? path) {
    if (markdownOutput.configure(path)) _publishMarkdown();
  }

  void configureMarkdownHttp(bool enabled) {
    if (_server.configureMarkdown(enabled) && enabled) _publishMarkdown();
  }

  void _publishMarkdown() {
    if (!markdownOutput.isEnabled && !_server.isMarkdownEnabled) return;
    final snapshot = markdownOverlay(
      projectedSlide,
      projectedBroadcastLayout,
      displayState,
      fromDeck: _frozenSnapshot?.fromDeck ?? _liveFromDeck,
    );
    markdownOutput.publish(snapshot);
    _server.publishMarkdown(snapshot);
  }

  BroadcastHub({
    required ProjectionSlide initialSlide,
    BackgroundSpec? initialBackground,
    BroadcastTypographySpec initialTypography = const BroadcastTypographySpec(),
    OutputLayoutConfig initialBroadcastLayout = OutputLayoutConfig.standard,
    OutputLayoutConfig initialOverlayLayout = OutputLayoutConfig.defaultOverlay,
    LocalBroadcastServer? server,
    NdiSenderService? ndiSender,
  }) : _activeBackground = initialBackground ?? initialSlide.background,
       _typography = initialTypography,
       _broadcastLayout = initialBroadcastLayout,
       _overlayLayout = initialOverlayLayout,
       _liveFromDeck = initialSlide.category == SlideCategory.presentation,
       _liveSlide = initialSlide.category == SlideCategory.presentation
           ? initialSlide
           : initialSlide.copyWith(
               background: initialBackground ?? initialSlide.background,
             ),
       _server = server ?? LocalBroadcastServer(),
       _ndiSender = ndiSender ?? NdiSenderService();

  /// NDI sender service transmitting frames over local network.
  NdiSenderService get ndiSender => _ndiSender;

  /// Active procedural shader or media background applied across all broadcast outputs.
  BackgroundSpec get activeBackground => _activeBackground;

  /// Shared typography & formatting state applied across all broadcast outputs.
  BroadcastTypographySpec get typography => _typography;

  /// Shared layout arrangement for Live View, Display Output, and NDI Output.
  OutputLayoutConfig get broadcastLayout => _broadcastLayout;

  /// Dedicated layout arrangement for OBS Lower-Third Overlay.
  OutputLayoutConfig get overlayLayout => _overlayLayout;

  /// Shader catalog available for lower-third plate backgrounds. Includes
  /// built-in presets plus any saved custom shaders synced from the library.
  List<CustomShaderSpec> get customShaders => _customShaders;

  /// Synchronizes saved custom shaders into the shared output catalog.
  void setCustomShaders(List<CustomShaderSpec> shaders) {
    final byId = <String, CustomShaderSpec>{};
    for (final shader in shaders) {
      byId[shader.id] = shader;
    }
    for (final preset in CustomShaderSpec.defaultPresets) {
      byId.putIfAbsent(preset.id, () => preset);
    }
    final next = List<CustomShaderSpec>.unmodifiable(byId.values);
    if (_sameShaderCatalog(_customShaders, next)) return;
    _customShaders = next;
    if (_overlayLayout.plateBackgroundType == PlateBackgroundType.shader &&
        _server.isRunning &&
        _frozenSnapshot == null) {
      _server.broadcastLayout(
        _overlayLayout,
        plateShader: _resolveOverlayPlateShader(_overlayLayout),
      );
    }
    notifyListeners();
  }

  Map<String, dynamic>? _resolveOverlayPlateShader(OutputLayoutConfig layout) {
    if (layout.plateBackgroundType != PlateBackgroundType.shader) return null;
    final bg = resolvePlateShaderBackground(
      layout.plateShaderId,
      _customShaders,
    );
    if (bg == null) return null;
    return {
      'preset': bg.presetIdOrPath ?? 'aurora',
      'primaryColor': bg.primaryColor.toARGB32(),
      'secondaryColor': bg.secondaryColor.toARGB32(),
      'accentColor': bg.accentColor.toARGB32(),
      'speed': bg.speed,
    };
  }

  static bool _sameShaderCatalog(
    List<CustomShaderSpec> a,
    List<CustomShaderSpec> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Embedded HTTP & WebSocket server instance.
  LocalBroadcastServer get server => _server;
  bool get isServerRunning => _server.isRunning;
  int get serverPort => _server.port;
  int get connectedClientsCount => _server.clientCount;

  /// Starts the embedded local broadcast server.
  Future<bool> startServer({int port = 7777}) async {
    final ok = await _server.start(port: port);
    if (ok) {
      _broadcastCurrentSlide();
      if (_stageAlert.isNotEmpty) {
        _server.broadcastAlert(_stageAlert, ScreenDisplayState.displayed);
      }
      notifyListeners();
    }
    return ok;
  }

  /// Stops the embedded local broadcast server.
  Future<bool> changeServerPort(int port) async {
    if (!_server.isRunning || _server.port == port) return true;
    final previousPort = _server.port;
    await stopServer();
    if (await startServer(port: port)) return true;
    await startServer(port: previousPort);
    return false;
  }

  Future<void> stopServer() async {
    await _server.stop();
    notifyListeners();
  }

  void _broadcastCurrentSlide() {
    if (_server.isRunning) {
      final overlay = projectedOverlayLayout;
      _server.broadcastSlide(
        projectedSlide,
        displayState,
        nextSlide: _nextSlide,
        typography: projectedTypography,
        layout: overlay,
        plateShader: _resolveOverlayPlateShader(overlay),
        timer: _timerState,
        stageSlide: _liveSlide,
      );
    }
  }

  /// The active slide in the operator studio.
  ProjectionSlide get liveSlide => _liveSlide;

  /// Upcoming cue preview for Stage Confidence Monitor.
  ProjectionSlide? get nextSlide => _nextSlide;

  /// Sets upcoming slide for stage preview.
  void setNextSlide(ProjectionSlide? slide) {
    _nextSlide = slide;
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Whether the active live slide originated from a presentation deck.
  bool get isLiveFromDeck => _liveFromDeck;

  /// Whether the currently projected slide (respecting Freeze) originated from
  /// a presentation deck and should render with its own background and layout.
  bool get isProjectedFromDeck => _frozenSnapshot?.fromDeck ?? _liveFromDeck;

  /// The slide actually shown on the live projector (respects Freeze mode).
  ProjectionSlide get projectedSlide => frozenSlide ?? _liveSlide;
  ProjectionSlide? get frozenSlide => _frozenSnapshot?.slide;
  BroadcastTypographySpec get projectedTypography =>
      _frozenSnapshot?.typography ?? _typography;
  OutputLayoutConfig get projectedBroadcastLayout =>
      _frozenSnapshot?.broadcastLayout ??
      (_liveFromDeck ? OutputLayoutConfig.standard : _broadcastLayout);
  OutputLayoutConfig get projectedOverlayLayout =>
      _frozenSnapshot?.overlayLayout ?? _overlayLayout;

  bool isPanicActive(ScreenDisplayState mode) => _panicModes.contains(mode);

  ScreenDisplayState get displayState {
    for (final mode in const [
      ScreenDisplayState.blackScreen,
      ScreenDisplayState.logoScreen,
      ScreenDisplayState.textCleared,
      ScreenDisplayState.frozen,
    ]) {
      if (isPanicActive(mode)) return mode;
    }
    return ScreenDisplayState.displayed;
  }

  bool get ndiOutputEnabled => _ndiOutputEnabled;
  bool get obsServerEnabled => _obsServerEnabled;
  bool get lowSpecEcoMode => _lowSpecEcoMode;

  /// Publishes a new slide to all connected outputs.
  void projectSlide(
    ProjectionSlide slide, {
    ProjectionSlide? nextSlide,
    bool fromDeck = false,
  }) {
    final isDeck = fromDeck || slide.category == SlideCategory.presentation;
    _liveSlide = isDeck
        ? slide
        : slide.copyWith(background: _activeBackground);
    _liveFromDeck = isDeck;
    if (!isDeck) {
      _applyContentLayoutForCategory(slide.category);
    }
    if (nextSlide != null) {
      _nextSlide = nextSlide;
    }
    _panicModes.remove(ScreenDisplayState.blackScreen);
    _panicModes.remove(ScreenDisplayState.logoScreen);
    _publishMarkdown();
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Registers per-content-type output layout templates for Song and Bible
  /// slides. If a non-deck Song or Bible slide is currently live (and not
  /// frozen), any newly assigned template is applied immediately.
  void setContentLayouts({
    OutputLayoutConfig? songBroadcast,
    OutputLayoutConfig? bibleBroadcast,
    OutputLayoutConfig? songOverlay,
    OutputLayoutConfig? bibleOverlay,
  }) {
    _songBroadcastLayout = songBroadcast;
    _bibleBroadcastLayout = bibleBroadcast;
    _songOverlayLayout = songOverlay;
    _bibleOverlayLayout = bibleOverlay;

    if (!_liveFromDeck && _frozenSnapshot == null) {
      final prevBroadcast = _broadcastLayout;
      final prevOverlay = _overlayLayout;
      _applyContentLayoutForCategory(_liveSlide.category);
      final broadcastChanged = _broadcastLayout != prevBroadcast;
      final overlayChanged = _overlayLayout != prevOverlay;
      if (broadcastChanged) {
        _publishMarkdown();
      }
      if (overlayChanged && _server.isRunning) {
        _server.broadcastLayout(
          _overlayLayout,
          plateShader: _resolveOverlayPlateShader(_overlayLayout),
        );
      }
      if (broadcastChanged || overlayChanged) {
        notifyListeners();
      }
    }
  }

  void _applyContentLayoutForCategory(SlideCategory category) {
    if (category != SlideCategory.song && category != SlideCategory.bible) {
      return;
    }
    final assignedBroadcast = category == SlideCategory.song
        ? _songBroadcastLayout
        : _bibleBroadcastLayout;
    final assignedOverlay = category == SlideCategory.song
        ? _songOverlayLayout
        : _bibleOverlayLayout;
    if (assignedBroadcast != null) {
      _broadcastLayout = assignedBroadcast;
    }
    if (assignedOverlay != null) {
      _overlayLayout = assignedOverlay;
    }
  }

  void updateLiveSlide(ProjectionSlide slide, {bool fromDeck = false}) {
    final isDeck = fromDeck || slide.category == SlideCategory.presentation;
    if (_liveSlide.id != slide.id || _liveFromDeck != isDeck) return;
    _liveSlide = isDeck
        ? slide
        : slide.copyWith(background: _liveSlide.background);
    _publishMarkdown();
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Updates private speaker notes on the currently live slide and syncs
  /// exclusively to Stage Confidence Monitors (`/ws/stage`) without
  /// broadcasting to audience projectors, OBS overlays, or markdown output.
  void updateLiveSpeakerNotes(String speakerNotes) {
    if (_liveSlide.speakerNotes == speakerNotes) return;
    _liveSlide = _liveSlide.copyWith(speakerNotes: speakerNotes);
    if (_server.isRunning) {
      _server.broadcastStageSlideOnly(
        _liveSlide,
        nextSlide: _nextSlide,
        typography: projectedTypography,
        timer: _timerState,
      );
    }
    notifyListeners();
  }

  /// Synchronizes the shared typography/formatting configuration across Preview, Projector, and NDI.
  void setTypography(BroadcastTypographySpec typography) {
    if (_typography == typography) return;
    _typography = typography;
    if (_server.isRunning && _frozenSnapshot == null) {
      _server.broadcastTypography(typography);
    }
    notifyListeners();
  }

  /// Sets shared broadcast output layout for Live View, Display Output, and NDI Output.
  void setBroadcastLayout(OutputLayoutConfig layout) {
    if (_broadcastLayout == layout) return;
    _broadcastLayout = layout;
    _publishMarkdown();
    notifyListeners();
  }

  /// Sets dedicated overlay layout and syncs to OBS Browser Source over WebSocket.
  void setOverlayLayout(OutputLayoutConfig layout) {
    if (_overlayLayout == layout) return;
    _overlayLayout = layout;
    if (_server.isRunning && _frozenSnapshot == null) {
      _server.broadcastLayout(
        layout,
        plateShader: _resolveOverlayPlateShader(layout),
      );
    }
    notifyListeners();
  }

  /// Synchronizes Eco Mode state across outputs.
  void setEcoMode(bool enabled) {
    if (_lowSpecEcoMode == enabled) return;
    _lowSpecEcoMode = enabled;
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
    _publishMarkdown();
    if (_server.isRunning && _frozenSnapshot == null) {
      _server.broadcastAnnotationDelta(updated, displayState);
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
    _publishMarkdown();
    if (_server.isRunning && _frozenSnapshot == null) {
      _server.broadcastAnnotationDelta(updated, displayState);
    }
    notifyListeners();
  }

  void replaceLiveAnnotations(List<VerseAnnotation> annotations) {
    _liveSlide = _liveSlide.copyWith(
      annotations: List.unmodifiable(annotations),
    );
    _publishMarkdown();
    if (_server.isRunning) {
      if (_frozenSnapshot == null) {
        _server.broadcastAnnotationDelta(annotations, displayState);
      }
      _server.broadcastStageAnnotations(annotations);
    }
    notifyListeners();
  }

  /// Clears all live interactive annotations from the currently projected verse.
  void clearAnnotations() {
    if (_liveSlide.annotations.isEmpty) return;
    _liveSlide = _liveSlide.copyWith(annotations: const []);
    _publishMarkdown();
    if (_server.isRunning && _frozenSnapshot == null) {
      _server.broadcastAnnotationDelta(const [], displayState);
    }
    notifyListeners();
  }

  /// Broadcasts an alert message to stage displays (e.g. "Nursery Alert 402").
  String _stageAlert = '';
  String get stageAlert => _stageAlert;

  void broadcastStageAlert(String message) {
    _stageAlert = message;
    if (_server.isRunning) {
      _server.broadcastAlert(message, ScreenDisplayState.displayed);
    }
    notifyListeners();
  }

  /// Toggles inline musician chord display on the slide canvas.
  void toggleShowChords() {
    _liveSlide = _liveSlide.copyWith(showChords: !_liveSlide.showChords);
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Transposes inline song chords by [deltaSemitones] (`-1` or `+1`).
  void transposeChords(int deltaSemitones) {
    final next = (_liveSlide.chordTransposeSemitones + deltaSemitones).clamp(
      -11,
      11,
    );
    _liveSlide = _liveSlide.copyWith(
      showChords: true,
      chordTransposeSemitones: next,
    );
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Changes the background preset across the broadcast (Preview, Projector, and NDI).
  void setBackground(BackgroundSpec background) {
    _activeBackground = background;
    if (!_liveFromDeck) {
      _liveSlide = _liveSlide.copyWith(background: background);
    }
    _broadcastCurrentSlide();
    notifyListeners();
  }

  /// Sets the live screen panic/display state (Displayed, Clear Text, Blackout, Logo, Frozen).
  void setDisplayState(ScreenDisplayState state) {
    if (state == ScreenDisplayState.displayed) {
      _panicModes.clear();
      _frozenSnapshot = null;
    } else if (_panicModes.remove(state)) {
      if (state == ScreenDisplayState.frozen) _frozenSnapshot = null;
    } else {
      switch (state) {
        case ScreenDisplayState.blackScreen:
          _panicModes.remove(ScreenDisplayState.logoScreen);
          break;
        case ScreenDisplayState.logoScreen:
          _panicModes.remove(ScreenDisplayState.blackScreen);
          break;
        case ScreenDisplayState.frozen:
          _frozenSnapshot = (
            slide: _liveSlide.copyWith(
              annotations: List.unmodifiable(_liveSlide.annotations),
              bullets: List.unmodifiable(_liveSlide.bullets),
            ),
            fromDeck: _liveFromDeck,
            typography: _typography,
            broadcastLayout: _liveFromDeck
                ? OutputLayoutConfig.standard
                : _broadcastLayout,
            overlayLayout: _overlayLayout,
          );
          break;
        case ScreenDisplayState.displayed:
        case ScreenDisplayState.textCleared:
          break;
      }
      _panicModes.add(state);
    }
    _publishMarkdown();
    _broadcastCurrentSlide();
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
      final ok = await _ndiSender.start(sourceName: sourceName, config: config);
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

  void toggleObsServer({int port = 7777}) {
    _obsServerEnabled = !_obsServerEnabled;
    if (_obsServerEnabled) {
      startServer(port: port);
    } else {
      stopServer();
    }
    notifyListeners();
  }

  void toggleEcoMode() {
    _lowSpecEcoMode = !_lowSpecEcoMode;
    notifyListeners();
  }

  /// Current synchronized state of the segment countdown timer.
  StageTimerState get timerState => _timerState;

  /// Starts or resumes the segment timer with 1-second periodic updates.
  /// Supports Countdown, Count-Up (Stopwatch), and Count-to-Time modes.
  void startTimer() {
    if (_timerState.isRunning) return;
    _timerState = _timerState.copyWith(isRunning: true);
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tickTimer();
    });
    _broadcastTimer();
    notifyListeners();
  }

  void _tickTimer() {
    if (_timerState.isCountToTime) {
      final target = DateTime.tryParse(_timerState.targetTimeIso!);
      if (target != null) {
        final diff = target.difference(DateTime.now()).inSeconds;
        if (!_timerState.allowOvertime && diff <= 0) {
          _countdownTimer?.cancel();
          _countdownTimer = null;
          _timerState = _timerState.copyWith(
            remainingSeconds: 0,
            isRunning: false,
          );
        } else {
          _timerState = _timerState.copyWith(remainingSeconds: diff);
        }
        _broadcastTimer();
        notifyListeners();
        return;
      }
    }

    if (_timerState.countUp) {
      _timerState = _timerState.copyWith(
        remainingSeconds: _timerState.remainingSeconds + 1,
      );
    } else {
      final next = _timerState.remainingSeconds - 1;
      if (!_timerState.allowOvertime && next <= 0) {
        _countdownTimer?.cancel();
        _countdownTimer = null;
        _timerState = _timerState.copyWith(
          remainingSeconds: 0,
          isRunning: false,
        );
      } else {
        _timerState = _timerState.copyWith(remainingSeconds: next);
      }
    }
    _broadcastTimer();
    notifyListeners();
  }

  /// Pauses the running segment countdown timer.
  void pauseTimer() {
    if (!_timerState.isRunning) return;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _timerState = _timerState.copyWith(isRunning: false);
    _broadcastTimer();
    notifyListeners();
  }

  /// Resets the timer back to its total duration (or 0 in stopwatch mode).
  void resetTimer({int? seconds}) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_timerState.countUp) {
      _timerState = _timerState.copyWith(
        remainingSeconds: seconds ?? 0,
        isRunning: false,
        clearTargetTime: true,
      );
    } else {
      final target = seconds ?? _timerState.totalSeconds;
      _timerState = _timerState.copyWith(
        totalSeconds: target,
        remainingSeconds: target,
        isRunning: false,
        clearTargetTime: true,
      );
    }
    _broadcastTimer();
    notifyListeners();
  }

  /// Sets one of the standard segment timer presets (e.g. 5m, 15m, 30m, 45m).
  void setTimerPreset(int minutes, {String? label}) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final totalSec = (minutes.clamp(1, 360)) * 60;
    _timerState = StageTimerState(
      label: label ?? _timerState.label,
      totalSeconds: totalSec,
      remainingSeconds: totalSec,
      isRunning: false,
      warningThresholdSeconds: _timerState.warningThresholdSeconds,
      criticalThresholdSeconds: _timerState.criticalThresholdSeconds,
      countUp: false,
      allowOvertime: _timerState.allowOvertime,
    );
    _broadcastTimer();
    notifyListeners();
  }

  /// Switches between Countdown and Count-Up (Stopwatch) timer modes.
  void setTimerMode({required bool countUp, String? label}) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final nextLabel = label ?? _timerState.label;
    _timerState = _timerState.copyWith(
      label: nextLabel,
      countUp: countUp,
      remainingSeconds: countUp ? 0 : _timerState.totalSeconds,
      isRunning: false,
      clearTargetTime: true,
    );
    _broadcastTimer();
    notifyListeners();
  }

  /// Configures a "Count to Clock Time" timer targeting [targetTime] (e.g. 11:30 AM).
  void setCountToTime(
    DateTime targetTime, {
    String? label,
    bool autoStart = true,
  }) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    final remaining = targetTime.difference(DateTime.now()).inSeconds;
    final total = remaining > 0 ? remaining : 60;
    _timerState = StageTimerState(
      label: label ?? _timerState.label,
      totalSeconds: total,
      remainingSeconds: remaining,
      isRunning: false,
      warningThresholdSeconds: _timerState.warningThresholdSeconds,
      criticalThresholdSeconds: _timerState.criticalThresholdSeconds,
      countUp: false,
      allowOvertime: _timerState.allowOvertime,
      targetTimeIso: targetTime.toIso8601String(),
    );
    if (autoStart) {
      startTimer();
    } else {
      _broadcastTimer();
      notifyListeners();
    }
  }

  /// Updates the timer label (e.g. "Sermon", "Worship", "Offering").
  void setTimerLabel(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty || trimmed == _timerState.label) return;
    _timerState = _timerState.copyWith(label: trimmed);
    _broadcastTimer();
    notifyListeners();
  }

  /// Updates warning/critical thresholds and overtime policy.
  void setTimerConfig({
    int? warningThresholdSeconds,
    int? criticalThresholdSeconds,
    bool? allowOvertime,
  }) {
    _timerState = _timerState.copyWith(
      warningThresholdSeconds: warningThresholdSeconds,
      criticalThresholdSeconds: criticalThresholdSeconds,
      allowOvertime: allowOvertime,
    );
    _broadcastTimer();
    notifyListeners();
  }

  /// Increments or decrements remaining timer seconds by [deltaSeconds].
  void adjustTimer(int deltaSeconds) {
    var nextRemaining = _timerState.remainingSeconds + deltaSeconds;
    if (_timerState.countUp && nextRemaining < 0) {
      nextRemaining = 0;
    }
    var nextTotal = _timerState.totalSeconds;
    if (!_timerState.countUp && nextRemaining > nextTotal) {
      nextTotal = nextRemaining;
    }
    _timerState = _timerState.copyWith(
      totalSeconds: nextTotal,
      remainingSeconds: nextRemaining,
      clearTargetTime: true,
    );
    _broadcastTimer();
    notifyListeners();
  }

  /// Replaces timer state directly.
  void setTimerState(StageTimerState newState) {
    _timerState = newState;
    if (!newState.isRunning) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
    _broadcastTimer();
    notifyListeners();
  }

  void _broadcastTimer() {
    if (_server.isRunning) {
      _server.broadcastTimer(_timerState);
    }
  }

  @override
  void dispose() {
    markdownOutput.dispose();
    _countdownTimer?.cancel();
    _server.stop();
    _ndiSender.dispose();
    super.dispose();
  }
}
