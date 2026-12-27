import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/verse_annotation.dart';
import '../broadcast_hub.dart';

/// Wire protocol packet type for real-time broadcast sync.
enum BroadcastPacketType {
  slideUpdate,
  annotationDelta,
  alert,
  heartbeat,
  typographyUpdate,
  layoutUpdate,
  timerUpdate,
}

/// Extension to map packet types to standardized wire protocol names.
extension BroadcastPacketTypeWire on BroadcastPacketType {
  String get wireName {
    switch (this) {
      case BroadcastPacketType.slideUpdate:
        return 'SLIDE_UPDATE';
      case BroadcastPacketType.annotationDelta:
        return 'ANNOTATION_DELTA';
      case BroadcastPacketType.alert:
        return 'ALERT';
      case BroadcastPacketType.heartbeat:
        return 'HEARTBEAT';
      case BroadcastPacketType.typographyUpdate:
        return 'TYPOGRAPHY_UPDATE';
      case BroadcastPacketType.layoutUpdate:
        return 'LAYOUT_UPDATE';
      case BroadcastPacketType.timerUpdate:
        return 'TIMER_UPDATE';
    }
  }

  static BroadcastPacketType fromWire(String? str) {
    if (str == null) return BroadcastPacketType.slideUpdate;
    final normalized = str.toUpperCase().replaceAll('_', '');
    for (final val in BroadcastPacketType.values) {
      if (val.wireName.replaceAll('_', '') == normalized ||
          val.name.toUpperCase() == normalized) {
        return val;
      }
    }
    return BroadcastPacketType.slideUpdate;
  }
}

/// Unified real-time wire envelope broadcast to OBS Browser Source (/overlay)
/// and Stage Confidence Monitors (/stage) over WebSockets.
class LiveBroadcastPacket {
  final BroadcastPacketType type;
  final int sequence;
  final int timestamp;
  final ScreenDisplayState screenState;
  final ProjectionSlide? slide;
  final ProjectionSlide? nextSlide;
  final List<VerseAnnotation> annotations;
  final String? alertMessage;
  final BroadcastTypographySpec? typography;
  final OutputLayoutConfig? layout;
  final Map<String, dynamic>? plateShader;
  final StageTimerState? timer;

  const LiveBroadcastPacket({
    required this.type,
    required this.sequence,
    required this.timestamp,
    required this.screenState,
    this.slide,
    this.nextSlide,
    this.annotations = const [],
    this.alertMessage,
    this.typography,
    this.layout,
    this.plateShader,
    this.timer,
  });

  /// Creates a [LiveBroadcastPacket] for full slide transitions.
  factory LiveBroadcastPacket.slideUpdate({
    required int sequence,
    required ProjectionSlide slide,
    required ScreenDisplayState screenState,
    ProjectionSlide? nextSlide,
    BroadcastTypographySpec? typography,
    OutputLayoutConfig? layout,
    Map<String, dynamic>? plateShader,
    StageTimerState? timer,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.slideUpdate,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      slide: slide,
      nextSlide: nextSlide,
      annotations: slide.annotations,
      typography: typography,
      layout: layout,
      plateShader: plateShader,
      timer: timer,
    );
  }

  /// Creates an ultra-compact [LiveBroadcastPacket] containing only annotation updates.
  factory LiveBroadcastPacket.annotationDelta({
    required int sequence,
    required List<VerseAnnotation> annotations,
    required ScreenDisplayState screenState,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.annotationDelta,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      annotations: annotations,
    );
  }

  /// Creates an alert broadcast packet for stage confidence monitors.
  factory LiveBroadcastPacket.alert({
    required int sequence,
    required String message,
    required ScreenDisplayState screenState,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.alert,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      alertMessage: message,
    );
  }

  /// Creates a real-time typography update packet.
  factory LiveBroadcastPacket.typographyUpdate({
    required int sequence,
    required BroadcastTypographySpec typography,
    required ScreenDisplayState screenState,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.typographyUpdate,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      typography: typography,
    );
  }

  /// Creates a real-time layout configuration update packet.
  factory LiveBroadcastPacket.layoutUpdate({
    required int sequence,
    required OutputLayoutConfig layout,
    required ScreenDisplayState screenState,
    Map<String, dynamic>? plateShader,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.layoutUpdate,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      layout: layout,
      plateShader: plateShader,
    );
  }

  /// Creates a [LiveBroadcastPacket] for segment countdown timer updates.
  factory LiveBroadcastPacket.timerUpdate({
    required int sequence,
    required StageTimerState timer,
    ScreenDisplayState screenState = ScreenDisplayState.displayed,
  }) {
    return LiveBroadcastPacket(
      type: BroadcastPacketType.timerUpdate,
      sequence: sequence,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      screenState: screenState,
      timer: timer,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type.wireName,
      'sequence': sequence,
      'timestamp': timestamp,
      'screenState': screenState.name.toUpperCase(),
      if (slide != null) 'slide': _slideToJson(slide!),
      if (nextSlide != null) 'nextSlide': _slideToJson(nextSlide!),
      'annotations': annotations.map(_annotationToJson).toList(),
      if (alertMessage != null) 'alert': alertMessage,
      if (typography != null) 'typography': typography!.toJson(),
      if (layout != null) 'layout': layout!.toJson(),
      if (plateShader != null) 'plateShader': plateShader,
      if (timer != null) 'timer': timer!.toJson(),
    };
  }

  String toJsonString() => jsonEncode(toJson());

  factory LiveBroadcastPacket.fromJson(Map<String, dynamic> json) {
    final type = BroadcastPacketTypeWire.fromWire(json['type'] as String?);

    final stateStr = (json['screenState'] as String?)?.toLowerCase().replaceAll('_', '') ?? 'displayed';
    final screenState = ScreenDisplayState.values.firstWhere(
      (e) => e.name.toLowerCase() == stateStr,
      orElse: () => ScreenDisplayState.displayed,
    );

    final annotationsList = (json['annotations'] as List<dynamic>?)
            ?.map((e) => _annotationFromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    return LiveBroadcastPacket(
      type: type,
      sequence: (json['sequence'] as num?)?.toInt() ?? 0,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
      screenState: screenState,
      slide: json['slide'] != null
          ? _slideFromJson(json['slide'] as Map<String, dynamic>)
          : null,
      nextSlide: json['nextSlide'] != null
          ? _slideFromJson(json['nextSlide'] as Map<String, dynamic>)
          : null,
      annotations: annotationsList,
      alertMessage: json['alert'] as String?,
      typography: json['typography'] != null
          ? BroadcastTypographySpec.fromJson(
              json['typography'] as Map<String, dynamic>,
            )
          : null,
      layout: json['layout'] != null
          ? OutputLayoutConfig.fromJson(
              json['layout'] as Map<String, dynamic>,
            )
          : null,
      plateShader: json['plateShader'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(
              json['plateShader'] as Map<String, dynamic>,
            )
          : null,
      timer: json['timer'] != null
          ? StageTimerState.fromJson(json['timer'] as Map<String, dynamic>)
          : null,
    );
  }

  static Map<String, dynamic> _slideToJson(ProjectionSlide s) {
    return {
      'id': s.id,
      'category': s.category.name.toUpperCase(),
      'template': s.template.id,
      'header': s.header,
      if (s.subHeader != null && s.subHeader!.isNotEmpty)
        'subHeader': s.subHeader,
      'body': s.body,
      if (s.secondaryBody != null && s.secondaryBody!.isNotEmpty)
        'secondaryBody': s.secondaryBody,
      'footer': s.footer,
      'speakerNotes': s.speakerNotes,
      'bullets': s.bullets,
      'visibleStep': s.visibleStep,
      'totalSteps': s.totalSteps,
      'isProgressiveReveal': s.isProgressiveReveal,
      'numberedBullets': s.numberedBullets,
      'dimPreviousBullets': s.dimPreviousBullets,
      if (s.verseNumber != null) 'verseNumber': s.verseNumber,
      if (s.stanzaTag != null) 'stanzaTag': s.stanzaTag,
      'showChords': s.showChords,
      'chordTransposeSemitones': s.chordTransposeSemitones,
      'background': {
        'type': s.background.type.name,
        'presetIdOrPath': s.background.presetIdOrPath,
        if (s.background.customShaderId != null)
          'customShaderId': s.background.customShaderId,
        'primaryColor': s.background.primaryColor.toARGB32(),
        'secondaryColor': s.background.secondaryColor.toARGB32(),
      },
    };
  }

  static ProjectionSlide _slideFromJson(Map<String, dynamic> m) {
    final catStr = (m['category'] as String?)?.toLowerCase() ?? 'custom';
    final category = SlideCategory.values.firstWhere(
      (e) => e.name.toLowerCase() == catStr,
      orElse: () => SlideCategory.custom,
    );

    final bulletsRaw = (m['bullets'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    final templateRaw = m['template'] as String?;
    final template = templateRaw != null
        ? SlideTemplate.fromId(templateRaw)
        : (bulletsRaw.isNotEmpty
            ? SlideTemplate.headingBullets
            : SlideTemplate.titleSubtitle);

    final bgMap = m['background'] as Map<String, dynamic>?;
    final primaryColor = bgMap?['primaryColor'] != null
        ? Color((bgMap!['primaryColor'] as num).toInt())
        : const Color(0xFF0F172A);
    final secondaryColor = bgMap?['secondaryColor'] != null
        ? Color((bgMap!['secondaryColor'] as num).toInt())
        : const Color(0xFF1E1B4B);

    return ProjectionSlide(
      id: m['id'] as String? ?? 'slide',
      category: category,
      template: template,
      header: m['header'] as String? ?? '',
      subHeader: m['subHeader'] as String?,
      body: m['body'] as String? ?? '',
      secondaryBody: m['secondaryBody'] as String?,
      footer: m['footer'] as String? ?? '',
      speakerNotes: m['speakerNotes'] as String? ?? '',
      bullets: bulletsRaw,
      visibleStep: (m['visibleStep'] as num?)?.toInt() ??
          (bulletsRaw.isNotEmpty ? 1 : 0),
      totalSteps: (m['totalSteps'] as num?)?.toInt() ?? bulletsRaw.length,
      isProgressiveReveal:
          (m['isProgressiveReveal'] as bool?) ?? (bulletsRaw.length > 1),
      verseNumber: (m['verseNumber'] as num?)?.toInt(),
      stanzaTag: m['stanzaTag'] as String?,
      showChords: m['showChords'] as bool? ?? false,
      chordTransposeSemitones:
          (m['chordTransposeSemitones'] as num?)?.toInt() ?? 0,
      background: BackgroundSpec(
        type: BackgroundType.values.firstWhere(
          (t) => t.name == bgMap?['type'],
          orElse: () => BackgroundType.gradient,
        ),
        presetIdOrPath: bgMap?['presetIdOrPath'] as String?,
        customShaderId: bgMap?['customShaderId'] as String?,
        primaryColor: primaryColor,
        secondaryColor: secondaryColor,
      ),
    );
  }

  static Map<String, dynamic> _annotationToJson(VerseAnnotation a) {
    return {
      'id': a.id,
      'startOffset': a.startOffset,
      'endOffset': a.endOffset,
      'types': a.types.map((t) => t.name).toList(),
      if (a.customTextColorArgb != null)
        'customTextColorArgb': a.customTextColorArgb,
      if (a.customHighlightColorArgb != null)
        'customHighlightColorArgb': a.customHighlightColorArgb,
    };
  }

  static VerseAnnotation _annotationFromJson(Map<String, dynamic> m) {
    final typesList = (m['types'] as List<dynamic>?)
            ?.map((e) => EmphasisType.values.firstWhere(
                  (t) => t.name == e,
                  orElse: () => EmphasisType.markerHighlight,
                ))
            .toSet() ??
        <EmphasisType>{};

    return VerseAnnotation(
      id: m['id'] as String? ?? 'ann',
      startOffset: (m['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (m['endOffset'] as num?)?.toInt() ?? 0,
      types: typesList,
      customTextColorArgb: (m['customTextColorArgb'] as num?)?.toInt(),
      customHighlightColorArgb: (m['customHighlightColorArgb'] as num?)?.toInt(),
      createdAt: DateTime.now(),
    );
  }
}

/// Represents the live state of a segment countdown timer synced across
/// the Operator Console and the Stage Confidence Monitor.
@immutable
class StageTimerState {
  final String label;
  final int totalSeconds;
  final int remainingSeconds;
  final bool isRunning;
  final int warningThresholdSeconds;
  final int criticalThresholdSeconds;
  final bool countUp;
  final bool allowOvertime;
  final String? targetTimeIso;

  const StageTimerState({
    this.label = 'Sermon',
    this.totalSeconds = 1800,
    this.remainingSeconds = 1800,
    this.isRunning = false,
    this.warningThresholdSeconds = 300,
    this.criticalThresholdSeconds = 60,
    this.countUp = false,
    this.allowOvertime = true,
    this.targetTimeIso,
  });

  bool get isCountToTime => targetTimeIso != null && targetTimeIso!.isNotEmpty;

  bool get isWarning =>
      !countUp &&
      remainingSeconds <= warningThresholdSeconds &&
      remainingSeconds > criticalThresholdSeconds;

  bool get isCritical =>
      !countUp &&
      remainingSeconds <= criticalThresholdSeconds &&
      remainingSeconds > 0;

  bool get isOvertime => !countUp && remainingSeconds <= 0;

  /// Remaining fraction in `[0.0, 1.0]` for progress bar rendering.
  double get remainingFraction {
    if (totalSeconds <= 0) return 0.0;
    if (countUp) {
      return (remainingSeconds / totalSeconds).clamp(0.0, 1.0);
    }
    return (remainingSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  StageTimerState copyWith({
    String? label,
    int? totalSeconds,
    int? remainingSeconds,
    bool? isRunning,
    int? warningThresholdSeconds,
    int? criticalThresholdSeconds,
    bool? countUp,
    bool? allowOvertime,
    String? targetTimeIso,
    bool clearTargetTime = false,
  }) {
    return StageTimerState(
      label: label ?? this.label,
      totalSeconds: totalSeconds ?? this.totalSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isRunning: isRunning ?? this.isRunning,
      warningThresholdSeconds:
          warningThresholdSeconds ?? this.warningThresholdSeconds,
      criticalThresholdSeconds:
          criticalThresholdSeconds ?? this.criticalThresholdSeconds,
      countUp: countUp ?? this.countUp,
      allowOvertime: allowOvertime ?? this.allowOvertime,
      targetTimeIso: clearTargetTime
          ? null
          : (targetTimeIso ?? this.targetTimeIso),
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'totalSeconds': totalSeconds,
        'remainingSeconds': remainingSeconds,
        'isRunning': isRunning,
        'warningThresholdSeconds': warningThresholdSeconds,
        'criticalThresholdSeconds': criticalThresholdSeconds,
        'isOvertime': isOvertime,
        'countUp': countUp,
        'allowOvertime': allowOvertime,
        if (targetTimeIso != null) 'targetTimeIso': targetTimeIso,
      };

  factory StageTimerState.fromJson(Map<String, dynamic> json) =>
      StageTimerState(
        label: json['label'] as String? ?? 'Sermon',
        totalSeconds: (json['totalSeconds'] as num?)?.toInt() ?? 1800,
        remainingSeconds: (json['remainingSeconds'] as num?)?.toInt() ?? 1800,
        isRunning: json['isRunning'] as bool? ?? false,
        warningThresholdSeconds:
            (json['warningThresholdSeconds'] as num?)?.toInt() ?? 300,
        criticalThresholdSeconds:
            (json['criticalThresholdSeconds'] as num?)?.toInt() ?? 60,
        countUp: json['countUp'] as bool? ?? false,
        allowOvertime: json['allowOvertime'] as bool? ?? true,
        targetTimeIso: json['targetTimeIso'] as String?,
      );
}
