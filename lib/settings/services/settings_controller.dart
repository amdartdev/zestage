import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../broadcast/display_manager.dart';
import '../../broadcast/server/broadcast_address.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/songbook_catalog.dart';
import '../models/app_settings.dart';

/// Reactive coordinator for persistent user preferences and engine fine-tuning.
class SettingsController extends ChangeNotifier {
  AppSettings _settings;
  File? _storageFile;
  DisplayManager? _displayManager;
  final Future<List<String>> Function() _discoverAddresses;
  List<String> _broadcastAddresses = const [];
  Future<void>? _addressRefresh;
  bool _disposed = false;

  SettingsController({
    AppSettings initialSettings = AppSettings.defaults,
    DisplayManager? displayManager,
    Future<List<String>> Function()? broadcastAddressDiscovery,
  }) : _settings = initialSettings,
       _discoverAddresses =
           broadcastAddressDiscovery ?? discoverBroadcastAddresses {
    _displayManager = displayManager;
  }

  AppSettings get settings => _settings;
  bool get isEcoMode => _settings.lowSpecEcoMode;
  OverscanMargins get overscanMargins => _settings.overscanMargins;
  String get themeMode => _settings.themeMode;
  bool get isDarkMode => _settings.isDarkMode;
  bool get isLightMode => _settings.isLightMode;

  List<String> get broadcastAddresses => _broadcastAddresses;

  String get automaticBroadcastHost =>
      _broadcastAddresses.firstOrNull ?? 'localhost';

  String resolveBroadcastHost([AppSettings? settings]) {
    final host = normalizeBroadcastHost((settings ?? _settings).broadcastHost);
    return host == null || host.isEmpty ? automaticBroadcastHost : host;
  }

  String broadcastUrl(String path, {AppSettings? settings}) {
    final current = settings ?? _settings;
    return broadcastEndpoint(
      resolveBroadcastHost(current),
      current.broadcastPort,
      path,
    ).toString();
  }

  /// Refreshes the detected addresses without changing a saved host override.
  Future<void> refreshBroadcastAddresses() => _addressRefresh ??=
      _refreshBroadcastAddresses().whenComplete(() => _addressRefresh = null);

  Future<void> _refreshBroadcastAddresses() async {
    if (kIsWeb) return;
    List<String> addresses;
    try {
      addresses = await _discoverAddresses();
    } on SocketException {
      addresses = const [];
    } on UnsupportedError {
      addresses = const [];
    }
    if (_disposed || listEquals(_broadcastAddresses, addresses)) return;
    _broadcastAddresses = List.unmodifiable(addresses);
    notifyListeners();
  }

  Future<bool> setBroadcastHost(String input) async {
    final host = normalizeBroadcastHost(input);
    if (host == null) return false;
    if (host != _settings.broadcastHost) {
      await updateSettings(_settings.copyWith(broadcastHost: host));
    }
    return true;
  }

  String? get markdownOutputDestination {
    final path = _settings.markdownOutputPath;
    return _isMarkdownDestination(path) ? path : null;
  }

  bool _isMarkdownDestination(String? path) =>
      path != null &&
      p.isAbsolute(path) &&
      p.extension(path).toLowerCase() == '.md';

  Future<void> setMarkdownOutput({bool? enabled, String? path}) {
    final destination = path ?? _settings.markdownOutputPath;
    if (!_isMarkdownDestination(destination)) return Future.value();
    return updateSettings(
      _settings.copyWith(
        markdownOutputPath: destination,
        markdownOutputEnabled: enabled,
      ),
    );
  }

  ThemeMode get flutterThemeMode {
    switch (_settings.themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  void attachDisplayManager(DisplayManager displayManager) {
    _displayManager = displayManager;
    _syncWithDisplayManager();
  }

  /// Initializes the settings service, loading from the local app configuration file.
  Future<void> initialize({Directory? customDirectory}) async {
    try {
      Directory configDir;
      if (customDirectory != null) {
        configDir = customDirectory;
      } else if (!kIsWeb) {
        configDir = await getApplicationSupportDirectory();
      } else {
        return;
      }

      if (!configDir.existsSync()) {
        configDir.createSync(recursive: true);
      }

      _storageFile = File(p.join(configDir.path, 'zestage_settings.json'));
      if (_storageFile!.existsSync()) {
        final content = await _storageFile!.readAsString();
        _settings = AppSettings.fromRawJson(content);
      } else {
        await _saveToDisk();
      }

      _syncWithDisplayManager();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[SettingsController] Failed to initialize settings file: $e',
        );
      }
    }
    await refreshBroadcastAddresses();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _syncWithDisplayManager() {
    if (_displayManager == null) return;
    _displayManager!.setOverscanMargins(_settings.overscanMargins);
    _displayManager!.selectProjectorDisplay(_settings.targetProjectorDisplayId);
  }

  Future<void> _pendingSave = Future.value();
  bool _applyingBroadcastPort = false;

  bool get isApplyingBroadcastPort => _applyingBroadcastPort;

  /// Saves a port only when the broadcast server accepts the change.
  Future<bool> applyBroadcastPort(
    int port,
    Future<bool> Function(int) changeServerPort,
  ) async {
    if (_applyingBroadcastPort || port < 1024 || port > 65535) return false;
    if (port == _settings.broadcastPort) return true;
    _applyingBroadcastPort = true;
    notifyListeners();
    try {
      if (!await changeServerPort(port)) return false;
      await updateSettings(_settings.copyWith(broadcastPort: port));
      return true;
    } finally {
      _applyingBroadcastPort = false;
      notifyListeners();
    }
  }

  /// Updates settings and persists to disk.
  Future<void> updateSettings(AppSettings newSettings) async {
    _settings = newSettings;
    _syncWithDisplayManager();
    notifyListeners();
    if (_storageFile == null) return;
    _pendingSave = _pendingSave.then((_) => _saveToDisk());
    await _pendingSave;
  }

  /// Toggles Eco / Low-Spec Mode (Milestone 4).
  Future<void> toggleEcoMode() async {
    await updateSettings(
      _settings.copyWith(lowSpecEcoMode: !_settings.lowSpecEcoMode),
    );
  }

  /// Updates overscan offsets and applies immediately to live projector window.
  Future<void> setOverscanMargins(OverscanMargins margins) async {
    await updateSettings(
      _settings.copyWith(
        overscanLeft: margins.left,
        overscanTop: margins.top,
        overscanRight: margins.right,
        overscanBottom: margins.bottom,
      ),
    );
  }

  /// Sets default target display ID for sanctuary projection.
  Future<void> setTargetProjectorDisplay(String? displayId) async {
    await updateSettings(
      _settings.copyWith(
        targetProjectorDisplayId: displayId,
        clearTargetProjectorDisplayId: displayId == null,
      ),
    );
  }

  /// Sets studio theme mode ('dark', 'light', or 'system') and persists.
  Future<void> setThemeMode(String mode) async {
    await updateSettings(_settings.copyWith(themeMode: mode));
  }

  /// Toggles between dark and light theme modes.
  Future<void> toggleThemeMode() async {
    final next = _settings.themeMode == 'dark' ? 'light' : 'dark';
    await setThemeMode(next);
  }

  /// Toggles NDI output stream.
  Future<void> toggleNdiOutput() async {
    await updateSettings(_settings.copyWith(ndiEnabled: !_settings.ndiEnabled));
  }

  /// Updates NDI broadcast settings.
  Future<void> setNdiConfig({
    bool? enabled,
    String? sourceName,
    String? outputMode,
    int? resolutionWidth,
    int? resolutionHeight,
    int? frameRate,
  }) async {
    await updateSettings(
      _settings.copyWith(
        ndiEnabled: enabled,
        ndiSourceName: sourceName,
        ndiOutputMode: outputMode,
        ndiResolutionWidth: resolutionWidth,
        ndiResolutionHeight: resolutionHeight,
        ndiFrameRate: frameRate,
      ),
    );
  }

  /// Sets shared broadcast output layout (Live View, Display Output, NDI Output).
  Future<void> setBroadcastLayout(OutputLayoutConfig layout) async {
    await updateSettings(_settings.copyWith(broadcastLayout: layout));
  }

  /// Sets dedicated OBS Lower-Third overlay layout.
  Future<void> setOverlayLayout(OutputLayoutConfig layout) async {
    await updateSettings(_settings.copyWith(overlayLayout: layout));
  }

  /// Creates or updates a user-saved [OutputLayoutConfig] template by ID.
  Future<void> saveLayoutTemplate(OutputLayoutConfig template) async {
    final next = List<OutputLayoutConfig>.from(_settings.savedLayoutTemplates);
    final idx = next.indexWhere((t) => t.id == template.id);
    if (idx >= 0) {
      next[idx] = template;
    } else {
      next.add(template);
    }
    await updateSettings(_settings.copyWith(savedLayoutTemplates: next));
  }

  /// Deletes a user-saved layout template by [templateId] and clears any
  /// Song/Bible layout assignments referencing it.
  Future<void> deleteLayoutTemplate(String templateId) async {
    final next = _settings.savedLayoutTemplates
        .where((t) => t.id != templateId)
        .toList();
    await updateSettings(
      _settings.copyWith(
        savedLayoutTemplates: next,
        clearSongBroadcastLayoutId:
            _settings.songBroadcastLayoutId == templateId,
        clearBibleBroadcastLayoutId:
            _settings.bibleBroadcastLayoutId == templateId,
        clearSongOverlayLayoutId: _settings.songOverlayLayoutId == templateId,
        clearBibleOverlayLayoutId: _settings.bibleOverlayLayoutId == templateId,
      ),
    );
  }

  /// Assigns (or clears when [templateId] is null) a layout template for
  /// [SlideCategory.song] or [SlideCategory.bible].
  Future<void> assignContentLayout({
    required SlideCategory category,
    required String? templateId,
    bool overlay = false,
  }) async {
    final normalizedId = (templateId != null && templateId.trim().isNotEmpty)
        ? templateId.trim()
        : null;
    if (category == SlideCategory.song) {
      await updateSettings(
        overlay
            ? _settings.copyWith(
                songOverlayLayoutId: normalizedId,
                clearSongOverlayLayoutId: normalizedId == null,
              )
            : _settings.copyWith(
                songBroadcastLayoutId: normalizedId,
                clearSongBroadcastLayoutId: normalizedId == null,
              ),
      );
    } else if (category == SlideCategory.bible) {
      await updateSettings(
        overlay
            ? _settings.copyWith(
                bibleOverlayLayoutId: normalizedId,
                clearBibleOverlayLayoutId: normalizedId == null,
              )
            : _settings.copyWith(
                bibleBroadcastLayoutId: normalizedId,
                clearBibleBroadcastLayoutId: normalizedId == null,
              ),
      );
    }
  }

  /// Sets the song slide footer format (`'titleOnly'` or `'titleAndAuthor'`).
  Future<void> setSongFooterFormat(String format) async {
    final normalized = format == AppSettings.songFooterTitleAndAuthor
        ? AppSettings.songFooterTitleAndAuthor
        : AppSettings.songFooterTitleOnly;
    await updateSettings(_settings.copyWith(songFooterFormat: normalized));
  }

  /// Sets default typography font family.
  Future<void> setDefaultFontFamily(String family) async {
    await updateSettings(_settings.copyWith(defaultFontFamily: family));
  }

  /// Updates custom keyboard shortcuts mapping.
  Future<void> updateCustomShortcuts(String? shortcutsJson) async {
    await updateSettings(
      _settings.copyWith(
        customShortcutsJson: shortcutsJson,
        clearCustomShortcuts: shortcutsJson == null,
      ),
    );
  }

  /// Adds a custom Songbook catalog feed source.
  Future<void> addCustomSongbookFeed(SongbookFeedSource feed) async {
    final next = [
      ..._settings.customSongbookFeeds.where((f) => f.id != feed.id),
      feed,
    ];
    await updateSettings(_settings.copyWith(customSongbookFeeds: next));
  }

  /// Removes a custom Songbook catalog feed source by [feedId].
  Future<void> removeCustomSongbookFeed(String feedId) async {
    final next = _settings.customSongbookFeeds
        .where((f) => f.id != feedId)
        .toList();
    await updateSettings(_settings.copyWith(customSongbookFeeds: next));
  }

  /// Enables or disables a custom Songbook catalog feed source.
  Future<void> toggleCustomSongbookFeed(String feedId, bool enabled) async {
    final next = _settings.customSongbookFeeds
        .map((f) => f.id == feedId ? f.copyWith(enabled: enabled) : f)
        .toList();
    await updateSettings(_settings.copyWith(customSongbookFeeds: next));
  }

  /// Records the installed catalog version for [songbookId].
  Future<void> recordInstalledSongbookVersion(
    String songbookId,
    String version,
  ) async {
    await recordInstalledSongbookVersions({songbookId: version});
  }

  /// Batch-records installed catalog versions in a single disk write and notification.
  Future<void> recordInstalledSongbookVersions(
    Map<String, String> versions,
  ) async {
    if (versions.isEmpty) return;
    final next = Map<String, String>.from(
      _settings.installedSongbookCatalogVersions,
    )..addAll(versions);
    await updateSettings(
      _settings.copyWith(installedSongbookCatalogVersions: next),
    );
  }

  /// Removes the installed catalog version tracking for [songbookId].
  Future<void> removeInstalledSongbookVersion(String songbookId) async {
    final next = Map<String, String>.from(
      _settings.installedSongbookCatalogVersions,
    )..remove(songbookId);
    await updateSettings(
      _settings.copyWith(installedSongbookCatalogVersions: next),
    );
  }

  /// Resets all settings to factory defaults.
  Future<void> resetToDefaults() async {
    await updateSettings(AppSettings.defaults);
  }

  Future<void> _saveToDisk() async {
    if (_storageFile == null) return;
    try {
      await _storageFile!.writeAsString(_settings.toRawJson());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SettingsController] Failed to persist settings: $e');
      }
    }
  }
}
