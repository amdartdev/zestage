import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/app_branding.dart';
import 'app_update_models.dart';
import 'app_update_service.dart';

/// Reactive controller managing automatic update checks, user opt-in
/// preferences, download progress, SHA-256 verification, and install handoff.
class AppUpdateController extends ChangeNotifier {
  static const String prefsFileName = 'zestage_update_prefs.json';

  final AppUpdateService _service;
  final String _currentVersion;
  final Future<void> Function()? _exitApp;

  File? _prefsFile;
  AppUpdateState _state;

  AppUpdateController({
    AppUpdateService? service,
    String currentVersion = AppBranding.version,
    Future<void> Function()? exitApp,
  }) : _service = service ?? AppUpdateService(),
       _currentVersion = currentVersion,
       _exitApp = exitApp,
       _state = AppUpdateState(
         phase: UpdatePhase.idle,
         currentVersion: currentVersion,
       );

  AppUpdateState get state => _state;

  /// True when an update is available and the user has not explicitly skipped
  /// this version.
  bool get shouldPromptUser {
    final release = _state.availableRelease;
    if (release == null) return false;
    return _state.skippedVersion != release.version.toString();
  }

  /// Detects whether Zestage is running in portable mode (`portable.dat` next
  /// to the executable).
  static bool isPortableMode() {
    if (kIsWeb) return false;
    try {
      final exeDir = File(Platform.resolvedExecutable).parent;
      return File(p.join(exeDir.path, 'portable.dat')).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Loads persisted update preferences (`autoCheckEnabled`, `skippedVersion`).
  Future<void> initialize({Directory? customDirectory}) async {
    try {
      final dir = await _resolveStorageDirectory(
        customDirectory: customDirectory,
      );
      if (dir == null) return;
      if (!dir.existsSync()) dir.createSync(recursive: true);

      _prefsFile = File(p.join(dir.path, prefsFileName));
      if (_prefsFile!.existsSync()) {
        final raw = await _prefsFile!.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final autoCheck = decoded['autoCheckEnabled'] is bool
              ? decoded['autoCheckEnabled'] as bool
              : true;
          final skipped = decoded['skippedVersion'] is String
              ? (decoded['skippedVersion'] as String).trim()
              : null;
          _state = _state.copyWith(
            autoCheckEnabled: autoCheck,
            skippedVersion: (skipped != null && skipped.isNotEmpty)
                ? skipped
                : null,
          );
          notifyListeners();
        }
      }
    } catch (_) {
      // Never block startup on corrupt or unreadable preferences.
    }
  }

  /// Checks GitHub Releases for a newer version.
  ///
  /// When [silent] is `true` (background startup check), network errors are
  /// swallowed cleanly so offline church booths never see error noise.
  Future<AppReleaseInfo?> checkForUpdates({bool silent = false}) async {
    if (_state.isBusy) return _state.availableRelease;
    if (silent && !_state.autoCheckEnabled) return null;

    if (!silent) {
      _state = _state.copyWith(
        phase: UpdatePhase.checking,
        clearErrorMessage: true,
      );
      notifyListeners();
    }

    try {
      final latest = await _service.fetchLatestRelease();
      final current = SemanticVersion.tryParse(_currentVersion);
      if (latest != null && current != null && latest.version > current) {
        _state = _state.copyWith(
          phase: UpdatePhase.available,
          availableRelease: latest,
          clearErrorMessage: true,
        );
        notifyListeners();
        return latest;
      }

      _state = _state.copyWith(
        phase: silent ? UpdatePhase.idle : UpdatePhase.upToDate,
        clearAvailableRelease: true,
        clearErrorMessage: true,
      );
      notifyListeners();
      return null;
    } catch (e) {
      if (silent) {
        if (_state.phase == UpdatePhase.checking) {
          _state = _state.copyWith(phase: UpdatePhase.idle);
          notifyListeners();
        }
        return null;
      }
      _state = _state.copyWith(
        phase: UpdatePhase.error,
        errorMessage: 'Could not check for updates: $e',
      );
      notifyListeners();
      return null;
    }
  }

  /// Downloads, verifies (SHA-256), and launches the update installer with
  /// explicit user consent.
  Future<bool> downloadAndInstallUpdate({
    bool? portableOverride,
    Directory? downloadDirectory,
  }) async {
    final release = _state.availableRelease;
    if (release == null || _state.phase == UpdatePhase.downloading) {
      return false;
    }

    final portable = portableOverride ?? isPortableMode();
    _state = _state.copyWith(
      phase: UpdatePhase.downloading,
      downloadProgress: 0.0,
      downloadedBytes: 0,
      totalBytes: release.assetForWindows(portableMode: portable)?.sizeBytes ?? 0,
      clearErrorMessage: true,
    );
    notifyListeners();

    try {
      final downloaded = await _service.downloadAndVerifyUpdate(
        release: release,
        portableMode: portable,
        targetDirectory: downloadDirectory,
        onProgress: (received, total) {
          _state = _state.copyWith(
            phase: UpdatePhase.downloading,
            downloadedBytes: received,
            totalBytes: total,
            downloadProgress: total > 0
                ? (received / total).clamp(0.0, 1.0)
                : null,
          );
          notifyListeners();
        },
        onVerifying: () {
          _state = _state.copyWith(
            phase: UpdatePhase.verifying,
            downloadProgress: 1.0,
          );
          notifyListeners();
        },
      );

      _state = _state.copyWith(phase: UpdatePhase.installing);
      notifyListeners();

      final exePath = Platform.resolvedExecutable;
      final installDir = File(exePath).parent.path;
      await _service.launchWindowsUpdate(
        downloadedFile: downloaded,
        portableMode: portable,
        installDir: installDir,
        executablePath: exePath,
      );

      if (_exitApp != null) {
        await _exitApp();
      } else {
        exit(0);
      }
      return true;
    } catch (e) {
      _state = _state.copyWith(
        phase: UpdatePhase.error,
        clearDownloadProgress: true,
        errorMessage: e.toString(),
      );
      notifyListeners();
      return false;
    }
  }

  Future<void> skipVersion(String version) async {
    _state = _state.copyWith(skippedVersion: version);
    await _persist();
    notifyListeners();
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    if (_state.autoCheckEnabled == enabled) return;
    _state = _state.copyWith(autoCheckEnabled: enabled);
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final file = _prefsFile;
    if (file == null) return;
    try {
      final payload = <String, dynamic>{
        'autoCheckEnabled': _state.autoCheckEnabled,
        if (_state.skippedVersion != null)
          'skippedVersion': _state.skippedVersion,
      };
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
        flush: true,
      );
    } catch (_) {
      // Ignore storage write errors.
    }
  }

  Future<Directory?> _resolveStorageDirectory({
    Directory? customDirectory,
  }) async {
    if (customDirectory != null) return customDirectory;
    if (kIsWeb) return null;
    try {
      final exeDir = File(Platform.resolvedExecutable).parent;
      if (File(p.join(exeDir.path, 'portable.dat')).existsSync()) {
        return exeDir;
      }
    } catch (_) {
      // Fall back to application support directory.
    }
    return getApplicationSupportDirectory();
  }
}
