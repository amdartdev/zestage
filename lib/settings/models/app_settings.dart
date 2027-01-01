import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../broadcast/display_manager.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/songbook_catalog.dart';

/// Comprehensive persistent settings for Zestage Studio.
@immutable
class AppSettings {
  // General
  final String churchName;
  final String operatorName;
  final bool autoSaveService;

  // Performance & Eco Mode (Milestone 4)
  final bool lowSpecEcoMode;
  final int previewThrottleFps;
  final bool hardwareVideoDecoding;

  // Display & Multi-Monitor Projection (Milestone 3)
  final double overscanLeft;
  final double overscanTop;
  final double overscanRight;
  final double overscanBottom;
  final String? targetProjectorDisplayId;
  final bool autoLaunchProjectorOnStartup;

  // Broadcast & Streaming Hub (Milestone 3)
  final int broadcastPort;
  /// Empty means automatically use the host machine's current IPv4 address.
  final String broadcastHost;
  final String? markdownOutputPath;
  final bool markdownOutputEnabled;
  final bool markdownHttpEnabled;
  final bool autoStartBroadcastServer;
  final bool ndiEnabled;
  final String ndiSourceName;
  final String ndiOutputMode; // 'fullScreen' or 'transparentLowerThird'
  final int ndiResolutionWidth;
  final int ndiResolutionHeight;
  final int ndiFrameRate;

  // Presentation & Typography Defaults (Milestone 1 & 2)
  final String defaultFontFamily;
  final double defaultFontSize;
  final double outlineThickness;
  final String defaultShaderPreset;
  final String? defaultCustomShaderId;
  final String defaultBibleVersion;
  final String themeMode; // 'dark', 'light', 'system'

  // Customizable Output Layouts (Milestone 7)
  final OutputLayoutConfig
  broadcastLayout; // Shared across Live View, Display Output, and NDI Output
  final OutputLayoutConfig
  overlayLayout; // Dedicated for OBS Lower-Third Overlay
  final List<OutputLayoutConfig> savedLayoutTemplates;
  final String? songBroadcastLayoutId;
  final String? bibleBroadcastLayoutId;
  final String? songOverlayLayoutId;
  final String? bibleOverlayLayoutId;
  final String songFooterFormat; // 'titleOnly' or 'titleAndAuthor'

  // Service Plan Management (Milestone 9)
  final String? lastActiveServicePlanId;

  // Dynamic Keyboard Shortcuts (Milestone 11)
  final String? customShortcutsJson;
  final List<String> pinnedBibleVersions;
  final String? stageDisplayId;

  // Songbook Catalog & Custom Feeds
  final List<SongbookFeedSource> customSongbookFeeds;
  final Map<String, String> installedSongbookCatalogVersions;

  // Live Transcription & AI Scripture Listener
  /// Recognition engine mode: `'parakeet'` (default local), `'auto'` (Deepgram
  /// + automatic local failover), `'deepgram'`, `'zipformer'`, `'whisper'`.
  final String asrEngineMode;

  /// ID of the default local speech model (used in local mode AND as the
  /// automatic failover target when using Deepgram hybrid mode).
  final String defaultLocalSpeechModelId;

  /// Optional Deepgram API key for cloud / hybrid failover transcription.
  final String? deepgramApiKey;

  /// Whether detected scriptures should auto-project to Live (default: false —
  /// never auto-project unless explicitly enabled by the operator).
  final bool scriptureListenerAutoProject;

  /// Minimum confidence required before a match auto-projects (0.60..1.00,
  /// default: 0.90 = 90%).
  final double scriptureListenerAutoProjectConfidence;

  /// Whether contextual follow-up verses (e.g. "verse 16", "next verse")
  /// within the currently active passage should auto-project when Auto-Project
  /// is enabled (default: false).
  final bool scriptureListenerAutoProjectFollowUps;

  /// Last selected audio device name for Live Scripture Listener (`null` = system default).
  final String? scriptureListenerDeviceName;

  /// Whether to capture Windows system audio (WASAPI Process Loopback) instead of mic.
  final bool scriptureListenerUseLoopback;

  const AppSettings({
    this.churchName = 'Grace Sanctuary',
    this.operatorName = 'Media Team',
    this.autoSaveService = true,
    this.lowSpecEcoMode = false,
    this.previewThrottleFps = 20,
    this.hardwareVideoDecoding = true,
    this.overscanLeft = 0.0,
    this.overscanTop = 0.0,
    this.overscanRight = 0.0,
    this.overscanBottom = 0.0,
    this.targetProjectorDisplayId,
    this.autoLaunchProjectorOnStartup = false,
    this.broadcastPort = 7777,
    this.broadcastHost = '',
    this.markdownOutputPath,
    this.markdownOutputEnabled = false,
    this.markdownHttpEnabled = false,
    this.autoStartBroadcastServer = true,
    this.ndiEnabled = false,
    this.ndiSourceName = 'Zestage (Live Output)',
    this.ndiOutputMode = 'fullScreen',
    this.ndiResolutionWidth = 1920,
    this.ndiResolutionHeight = 1080,
    this.ndiFrameRate = 60,
    this.defaultFontFamily = 'Cormorant Garamond',
    this.defaultFontSize = 32.0,
    this.outlineThickness = 2.5,
    this.defaultShaderPreset = 'aurora',
    this.defaultCustomShaderId,
    this.defaultBibleVersion = 'kjv',
    this.themeMode = 'dark',
    this.broadcastLayout = OutputLayoutConfig.standard,
    this.overlayLayout = OutputLayoutConfig.defaultOverlay,
    this.savedLayoutTemplates = const [],
    this.songBroadcastLayoutId,
    this.bibleBroadcastLayoutId,
    this.songOverlayLayoutId,
    this.bibleOverlayLayoutId,
    this.songFooterFormat = songFooterTitleOnly,
    this.lastActiveServicePlanId,
    this.customShortcutsJson,
    this.pinnedBibleVersions = const [],
    this.stageDisplayId,
    this.customSongbookFeeds = const [],
    this.installedSongbookCatalogVersions = const {},
    this.asrEngineMode = 'parakeet',
    this.defaultLocalSpeechModelId = 'parakeet-tdt-0.6b-v2-int8',
    this.deepgramApiKey,
    this.scriptureListenerAutoProject = false,
    this.scriptureListenerAutoProjectConfidence = 0.90,
    this.scriptureListenerAutoProjectFollowUps = false,
    this.scriptureListenerDeviceName,
    this.scriptureListenerUseLoopback = false,
  });

  static const AppSettings defaults = AppSettings();

  static const String songFooterTitleOnly = 'titleOnly';
  static const String songFooterTitleAndAuthor = 'titleAndAuthor';

  /// Built-in output layout presets available in the Output Layout Designer.
  static const List<OutputLayoutConfig> builtInLayoutPresets = [
    OutputLayoutConfig.standard,
    OutputLayoutConfig.lyricsCentered,
    OutputLayoutConfig.scriptureClassic,
    OutputLayoutConfig.titleBottom,
    OutputLayoutConfig.defaultOverlay,
  ];

  /// Formats the song slide footer according to [format] (`'titleOnly'` or
  /// `'titleAndAuthor'`).
  static String formatSongFooter(String title, String author, String format) {
    final cleanTitle = title.trim();
    final cleanAuthor = author.trim();
    if (format == songFooterTitleOnly || cleanAuthor.isEmpty) {
      return cleanTitle;
    }
    if (cleanTitle.isEmpty) return cleanAuthor;
    return '$cleanTitle · $cleanAuthor';
  }

  /// Returns user-saved custom templates scoped to broadcast (`overlay: false`)
  /// or lower-third overlay (`overlay: true`).
  List<OutputLayoutConfig> customTemplatesFor({required bool overlay}) =>
      savedLayoutTemplates.where((t) => t.isLowerThird == overlay).toList();

  /// Returns built-in presets (adapted for [overlay]) followed by custom
  /// user-saved templates for [overlay].
  List<OutputLayoutConfig> allLayoutTemplates({required bool overlay}) => [
    for (final preset in builtInLayoutPresets)
      preset.copyWith(isLowerThird: overlay),
    ...customTemplatesFor(overlay: overlay),
  ];

  /// Looks up a built-in preset or user-saved template by [id] for [overlay].
  OutputLayoutConfig? findLayoutTemplateById(
    String? id, {
    required bool overlay,
  }) {
    if (id == null || id.trim().isEmpty) return null;
    for (final custom in customTemplatesFor(overlay: overlay)) {
      if (custom.id == id) return custom;
    }
    for (final preset in allLayoutTemplates(overlay: overlay)) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// Resolves the effective layout for [category], falling back to the active
  /// broadcast or overlay layout when unassigned.
  OutputLayoutConfig resolveLayoutForCategory(
    SlideCategory category, {
    required bool overlay,
  }) {
    final assignedId = switch (category) {
      SlideCategory.song =>
        overlay ? songOverlayLayoutId : songBroadcastLayoutId,
      SlideCategory.bible =>
        overlay ? bibleOverlayLayoutId : bibleBroadcastLayoutId,
      _ => null,
    };
    return findLayoutTemplateById(assignedId, overlay: overlay) ??
        (overlay ? overlayLayout : broadcastLayout);
  }

  OverscanMargins get overscanMargins => OverscanMargins(
    left: overscanLeft,
    top: overscanTop,
    right: overscanRight,
    bottom: overscanBottom,
  );

  bool get isDarkMode => themeMode == 'dark';
  bool get isLightMode => themeMode == 'light';
  bool get isSystemMode => themeMode == 'system';

  AppSettings copyWith({
    String? churchName,
    String? operatorName,
    bool? autoSaveService,
    bool? lowSpecEcoMode,
    int? previewThrottleFps,
    bool? hardwareVideoDecoding,
    double? overscanLeft,
    double? overscanTop,
    double? overscanRight,
    double? overscanBottom,
    String? targetProjectorDisplayId,
    bool clearTargetProjectorDisplayId = false,
    bool? autoLaunchProjectorOnStartup,
    int? broadcastPort,
    String? broadcastHost,
    String? markdownOutputPath,
    bool? markdownOutputEnabled,
    bool? markdownHttpEnabled,
    bool? autoStartBroadcastServer,
    bool? ndiEnabled,
    String? ndiSourceName,
    String? ndiOutputMode,
    int? ndiResolutionWidth,
    int? ndiResolutionHeight,
    int? ndiFrameRate,
    String? defaultFontFamily,
    double? defaultFontSize,
    double? outlineThickness,
    String? defaultShaderPreset,
    String? defaultCustomShaderId,
    String? defaultBibleVersion,
    String? themeMode,
    OutputLayoutConfig? broadcastLayout,
    OutputLayoutConfig? overlayLayout,
    List<OutputLayoutConfig>? savedLayoutTemplates,
    String? songBroadcastLayoutId,
    bool clearSongBroadcastLayoutId = false,
    String? bibleBroadcastLayoutId,
    bool clearBibleBroadcastLayoutId = false,
    String? songOverlayLayoutId,
    bool clearSongOverlayLayoutId = false,
    String? bibleOverlayLayoutId,
    bool clearBibleOverlayLayoutId = false,
    String? songFooterFormat,
    String? lastActiveServicePlanId,
    bool clearLastActiveServicePlanId = false,
    String? customShortcutsJson,
    List<String>? pinnedBibleVersions,
    String? stageDisplayId,
    bool clearStageDisplayId = false,
    bool clearCustomShortcuts = false,
    List<SongbookFeedSource>? customSongbookFeeds,
    Map<String, String>? installedSongbookCatalogVersions,
    String? asrEngineMode,
    String? defaultLocalSpeechModelId,
    String? deepgramApiKey,
    bool clearDeepgramApiKey = false,
    bool? scriptureListenerAutoProject,
    double? scriptureListenerAutoProjectConfidence,
    bool? scriptureListenerAutoProjectFollowUps,
    String? scriptureListenerDeviceName,
    bool clearScriptureListenerDeviceName = false,
    bool? scriptureListenerUseLoopback,
  }) {
    return AppSettings(
      churchName: churchName ?? this.churchName,
      operatorName: operatorName ?? this.operatorName,
      autoSaveService: autoSaveService ?? this.autoSaveService,
      lowSpecEcoMode: lowSpecEcoMode ?? this.lowSpecEcoMode,
      previewThrottleFps: previewThrottleFps ?? this.previewThrottleFps,
      hardwareVideoDecoding:
          hardwareVideoDecoding ?? this.hardwareVideoDecoding,
      overscanLeft: overscanLeft ?? this.overscanLeft,
      overscanTop: overscanTop ?? this.overscanTop,
      overscanRight: overscanRight ?? this.overscanRight,
      overscanBottom: overscanBottom ?? this.overscanBottom,
      targetProjectorDisplayId: clearTargetProjectorDisplayId
          ? null
          : targetProjectorDisplayId ?? this.targetProjectorDisplayId,
      autoLaunchProjectorOnStartup:
          autoLaunchProjectorOnStartup ?? this.autoLaunchProjectorOnStartup,
      broadcastPort: broadcastPort ?? this.broadcastPort,
      broadcastHost: broadcastHost ?? this.broadcastHost,
      markdownOutputPath: markdownOutputPath ?? this.markdownOutputPath,
      markdownOutputEnabled:
          markdownOutputEnabled ?? this.markdownOutputEnabled,
      markdownHttpEnabled: markdownHttpEnabled ?? this.markdownHttpEnabled,
      autoStartBroadcastServer:
          autoStartBroadcastServer ?? this.autoStartBroadcastServer,
      ndiEnabled: ndiEnabled ?? this.ndiEnabled,
      ndiSourceName: ndiSourceName ?? this.ndiSourceName,
      ndiOutputMode: ndiOutputMode ?? this.ndiOutputMode,
      ndiResolutionWidth: ndiResolutionWidth ?? this.ndiResolutionWidth,
      ndiResolutionHeight: ndiResolutionHeight ?? this.ndiResolutionHeight,
      ndiFrameRate: ndiFrameRate ?? this.ndiFrameRate,
      defaultFontFamily: defaultFontFamily ?? this.defaultFontFamily,
      defaultFontSize: defaultFontSize ?? this.defaultFontSize,
      outlineThickness: outlineThickness ?? this.outlineThickness,
      defaultShaderPreset: defaultShaderPreset ?? this.defaultShaderPreset,
      defaultCustomShaderId:
          defaultCustomShaderId ??
          (defaultShaderPreset == null ? this.defaultCustomShaderId : null),
      defaultBibleVersion: defaultBibleVersion ?? this.defaultBibleVersion,
      themeMode: themeMode ?? this.themeMode,
      broadcastLayout: broadcastLayout ?? this.broadcastLayout,
      overlayLayout: overlayLayout ?? this.overlayLayout,
      savedLayoutTemplates: savedLayoutTemplates != null
          ? List.unmodifiable(savedLayoutTemplates)
          : this.savedLayoutTemplates,
      songBroadcastLayoutId: clearSongBroadcastLayoutId
          ? null
          : (songBroadcastLayoutId ?? this.songBroadcastLayoutId),
      bibleBroadcastLayoutId: clearBibleBroadcastLayoutId
          ? null
          : (bibleBroadcastLayoutId ?? this.bibleBroadcastLayoutId),
      songOverlayLayoutId: clearSongOverlayLayoutId
          ? null
          : (songOverlayLayoutId ?? this.songOverlayLayoutId),
      bibleOverlayLayoutId: clearBibleOverlayLayoutId
          ? null
          : (bibleOverlayLayoutId ?? this.bibleOverlayLayoutId),
      songFooterFormat: songFooterFormat ?? this.songFooterFormat,
      lastActiveServicePlanId: clearLastActiveServicePlanId
          ? null
          : (lastActiveServicePlanId ?? this.lastActiveServicePlanId),
      pinnedBibleVersions: pinnedBibleVersions == null
          ? this.pinnedBibleVersions
          : List.unmodifiable(pinnedBibleVersions.take(3)),
      stageDisplayId: clearStageDisplayId
          ? null
          : stageDisplayId ?? this.stageDisplayId,
      customShortcutsJson: clearCustomShortcuts
          ? null
          : (customShortcutsJson ?? this.customShortcutsJson),
      customSongbookFeeds: customSongbookFeeds != null
          ? List.unmodifiable(customSongbookFeeds)
          : this.customSongbookFeeds,
      installedSongbookCatalogVersions: installedSongbookCatalogVersions != null
          ? Map.unmodifiable(installedSongbookCatalogVersions)
          : this.installedSongbookCatalogVersions,
      asrEngineMode: asrEngineMode ?? this.asrEngineMode,
      defaultLocalSpeechModelId:
          defaultLocalSpeechModelId ?? this.defaultLocalSpeechModelId,
      deepgramApiKey: clearDeepgramApiKey
          ? null
          : (deepgramApiKey ?? this.deepgramApiKey),
      scriptureListenerAutoProject:
          scriptureListenerAutoProject ?? this.scriptureListenerAutoProject,
      scriptureListenerAutoProjectConfidence:
          (scriptureListenerAutoProjectConfidence ??
                  this.scriptureListenerAutoProjectConfidence)
              .clamp(0.60, 1.00),
      scriptureListenerAutoProjectFollowUps:
          scriptureListenerAutoProjectFollowUps ??
          this.scriptureListenerAutoProjectFollowUps,
      scriptureListenerDeviceName: clearScriptureListenerDeviceName
          ? null
          : (scriptureListenerDeviceName ?? this.scriptureListenerDeviceName),
      scriptureListenerUseLoopback:
          scriptureListenerUseLoopback ?? this.scriptureListenerUseLoopback,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'churchName': churchName,
      'operatorName': operatorName,
      'autoSaveService': autoSaveService,
      'lowSpecEcoMode': lowSpecEcoMode,
      'previewThrottleFps': previewThrottleFps,
      'hardwareVideoDecoding': hardwareVideoDecoding,
      'overscanLeft': overscanLeft,
      'overscanTop': overscanTop,
      'overscanRight': overscanRight,
      'overscanBottom': overscanBottom,
      'targetProjectorDisplayId': targetProjectorDisplayId,
      'autoLaunchProjectorOnStartup': autoLaunchProjectorOnStartup,
      'broadcastPort': broadcastPort,
      'broadcastHost': broadcastHost,
      'markdownOutputPath': markdownOutputPath,
      'markdownOutputEnabled': markdownOutputEnabled,
      'markdownHttpEnabled': markdownHttpEnabled,
      'autoStartBroadcastServer': autoStartBroadcastServer,
      'ndiEnabled': ndiEnabled,
      'ndiSourceName': ndiSourceName,
      'ndiOutputMode': ndiOutputMode,
      'ndiResolutionWidth': ndiResolutionWidth,
      'ndiResolutionHeight': ndiResolutionHeight,
      'ndiFrameRate': ndiFrameRate,
      'defaultFontFamily': defaultFontFamily,
      'defaultFontSize': defaultFontSize,
      'outlineThickness': outlineThickness,
      'defaultShaderPreset': defaultShaderPreset,
      if (defaultCustomShaderId != null)
        'defaultCustomShaderId': defaultCustomShaderId,
      'defaultBibleVersion': defaultBibleVersion,
      'themeMode': themeMode,
      'broadcastLayout': broadcastLayout.toJson(),
      'overlayLayout': overlayLayout.toJson(),
      'savedLayoutTemplates': savedLayoutTemplates
          .map((t) => t.toJson())
          .toList(),
      'songBroadcastLayoutId': songBroadcastLayoutId,
      'bibleBroadcastLayoutId': bibleBroadcastLayoutId,
      'songOverlayLayoutId': songOverlayLayoutId,
      'bibleOverlayLayoutId': bibleOverlayLayoutId,
      'songFooterFormat': songFooterFormat,
      'lastActiveServicePlanId': lastActiveServicePlanId,
      'pinnedBibleVersions': pinnedBibleVersions,
      'stageDisplayId': stageDisplayId,
      'customShortcutsJson': customShortcutsJson,
      'customSongbookFeeds': customSongbookFeeds.map((f) => f.toJson()).toList(),
      'installedSongbookCatalogVersions': installedSongbookCatalogVersions,
      'asrEngineMode': asrEngineMode,
      'defaultLocalSpeechModelId': defaultLocalSpeechModelId,
      if (deepgramApiKey != null && deepgramApiKey!.isNotEmpty)
        'deepgramApiKey': deepgramApiKey,
      'scriptureListenerAutoProject': scriptureListenerAutoProject,
      'scriptureListenerAutoProjectConfidence':
          scriptureListenerAutoProjectConfidence,
      'scriptureListenerAutoProjectFollowUps':
          scriptureListenerAutoProjectFollowUps,
      if (scriptureListenerDeviceName != null)
        'scriptureListenerDeviceName': scriptureListenerDeviceName,
      'scriptureListenerUseLoopback': scriptureListenerUseLoopback,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      churchName: json['churchName'] as String? ?? 'Grace Sanctuary',
      operatorName: json['operatorName'] as String? ?? 'Media Team',
      autoSaveService: json['autoSaveService'] as bool? ?? true,
      lowSpecEcoMode: json['lowSpecEcoMode'] as bool? ?? false,
      previewThrottleFps: json['previewThrottleFps'] as int? ?? 20,
      hardwareVideoDecoding: json['hardwareVideoDecoding'] as bool? ?? true,
      overscanLeft: (json['overscanLeft'] as num?)?.toDouble() ?? 0.0,
      overscanTop: (json['overscanTop'] as num?)?.toDouble() ?? 0.0,
      overscanRight: (json['overscanRight'] as num?)?.toDouble() ?? 0.0,
      overscanBottom: (json['overscanBottom'] as num?)?.toDouble() ?? 0.0,
      targetProjectorDisplayId: json['targetProjectorDisplayId'] as String?,
      autoLaunchProjectorOnStartup:
          json['autoLaunchProjectorOnStartup'] as bool? ?? false,
      broadcastPort: json['broadcastPort'] as int? ?? 7777,
      broadcastHost: json['broadcastHost'] as String? ?? '',
      markdownOutputPath: json['markdownOutputPath'] as String?,
      markdownOutputEnabled: json['markdownOutputEnabled'] as bool? ?? false,
      markdownHttpEnabled: json['markdownHttpEnabled'] as bool? ?? false,
      autoStartBroadcastServer:
          json['autoStartBroadcastServer'] as bool? ?? true,
      ndiEnabled: json['ndiEnabled'] as bool? ?? false,
      ndiSourceName:
          json['ndiSourceName'] as String? ?? 'Zestage (Live Output)',
      ndiOutputMode: json['ndiOutputMode'] as String? ?? 'fullScreen',
      ndiResolutionWidth: json['ndiResolutionWidth'] as int? ?? 1920,
      ndiResolutionHeight: json['ndiResolutionHeight'] as int? ?? 1080,
      ndiFrameRate: json['ndiFrameRate'] as int? ?? 60,
      defaultFontFamily:
          json['defaultFontFamily'] as String? ?? 'Cormorant Garamond',
      defaultFontSize: (json['defaultFontSize'] as num?)?.toDouble() ?? 32.0,
      outlineThickness: ((json['outlineThickness'] as num?)?.toDouble() ?? 2.5)
          .clamp(1.0, 4.0),
      defaultShaderPreset: json['defaultShaderPreset'] as String? ?? 'aurora',
      defaultCustomShaderId: json['defaultCustomShaderId'] as String?,
      defaultBibleVersion: json['defaultBibleVersion'] as String? ?? 'kjv',
      themeMode: json['themeMode'] as String? ?? 'dark',
      broadcastLayout: json['broadcastLayout'] != null
          ? OutputLayoutConfig.fromJson(
              json['broadcastLayout'] as Map<String, dynamic>,
            )
          : OutputLayoutConfig.standard,
      overlayLayout: json['overlayLayout'] != null
          ? OutputLayoutConfig.fromJson(
              json['overlayLayout'] as Map<String, dynamic>,
            )
          : OutputLayoutConfig.defaultOverlay,
      savedLayoutTemplates: List.unmodifiable(
        (json['savedLayoutTemplates'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OutputLayoutConfig.fromJson),
      ),
      songBroadcastLayoutId: json['songBroadcastLayoutId'] as String?,
      bibleBroadcastLayoutId: json['bibleBroadcastLayoutId'] as String?,
      songOverlayLayoutId: json['songOverlayLayoutId'] as String?,
      bibleOverlayLayoutId: json['bibleOverlayLayoutId'] as String?,
      songFooterFormat:
          (json['songFooterFormat'] as String?) == songFooterTitleAndAuthor
          ? songFooterTitleAndAuthor
          : songFooterTitleOnly,
      lastActiveServicePlanId: json['lastActiveServicePlanId'] as String?,
      pinnedBibleVersions: List.unmodifiable(
        (json['pinnedBibleVersions'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toSet()
            .take(3),
      ),
      stageDisplayId: json['stageDisplayId'] as String?,
      customShortcutsJson: json['customShortcutsJson'] as String?,
      customSongbookFeeds: List.unmodifiable(
        (json['customSongbookFeeds'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SongbookFeedSource.fromJson),
      ),
      installedSongbookCatalogVersions: Map.unmodifiable(
        (json['installedSongbookCatalogVersions'] as Map<String, dynamic>? ??
                const {})
            .map((k, v) => MapEntry(k, v.toString())),
      ),
      asrEngineMode: json['asrEngineMode'] as String? ?? 'parakeet',
      defaultLocalSpeechModelId:
          json['defaultLocalSpeechModelId'] as String? ??
          'parakeet-tdt-0.6b-v2-int8',
      deepgramApiKey: json['deepgramApiKey'] as String?,
      scriptureListenerAutoProject:
          json['scriptureListenerAutoProject'] as bool? ?? false,
      scriptureListenerAutoProjectConfidence:
          ((json['scriptureListenerAutoProjectConfidence'] as num?)
                      ?.toDouble() ??
                  0.90)
              .clamp(0.60, 1.00),
      scriptureListenerAutoProjectFollowUps:
          json['scriptureListenerAutoProjectFollowUps'] as bool? ?? false,
      scriptureListenerDeviceName:
          json['scriptureListenerDeviceName'] as String?,
      scriptureListenerUseLoopback:
          json['scriptureListenerUseLoopback'] as bool? ?? false,
    );
  }

  String toRawJson() => jsonEncode(toJson());

  factory AppSettings.fromRawJson(String source) =>
      AppSettings.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
