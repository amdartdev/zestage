import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'license_models.dart';
import 'license_verifier.dart';

/// Reactive controller tracking Zestage's WinRAR-style 40-day evaluation window
/// and optional offline-verified license key.
///
/// Honors portable mode (`portable.dat` next to the executable) and never gates
/// or disables any application feature.
class LicenseController extends ChangeNotifier {
  static const String licenseFileName = 'zestage_license.json';
  static const String purchaseUrl =
      'https://amdartdev.github.io/zestage/license/';

  final LicenseVerifier _verifier;
  final DateTime Function() _clock;
  final int evaluationDays;

  File? _storageFile;
  String? _storedRawKey;
  LicenseState _state;

  LicenseController({
    LicenseVerifier? verifier,
    DateTime Function()? clock,
    this.evaluationDays = LicenseState.defaultEvaluationDays,
    DateTime? initialFirstRunAt,
  }) : _verifier = verifier ?? LicenseVerifier(),
       _clock = clock ?? DateTime.now,
       _state = _computeState(
         firstRunAt: (initialFirstRunAt ?? (clock ?? DateTime.now)()).toUtc(),
         now: (clock ?? DateTime.now)().toUtc(),
         payload: null,
         evaluationDays: evaluationDays,
       );

  LicenseState get state => _state;
  bool get isLicensed => _state.isLicensed;
  String? get storedRawKey => _storedRawKey;

  /// Loads persisted evaluation start date and verifies any saved license key.
  Future<void> initialize({Directory? customDirectory}) async {
    try {
      final configDir = await _resolveStorageDirectory(
        customDirectory: customDirectory,
      );
      if (configDir == null) return;

      if (!configDir.existsSync()) {
        configDir.createSync(recursive: true);
      }

      _storageFile = File(p.join(configDir.path, licenseFileName));
      DateTime firstRunAt = _clock().toUtc();
      String? rawKey;

      if (_storageFile!.existsSync()) {
        try {
          final content = await _storageFile!.readAsString();
          final json = jsonDecode(content);
          if (json is Map<String, dynamic>) {
            final parsedDate = json['firstRunAt'] is String
                ? DateTime.tryParse(json['firstRunAt'] as String)?.toUtc()
                : null;
            if (parsedDate != null) {
              firstRunAt = parsedDate;
            }
            if (json['licenseKey'] is String &&
                (json['licenseKey'] as String).trim().isNotEmpty) {
              rawKey = (json['licenseKey'] as String).trim();
            }
          }
        } catch (_) {
          // Corrupt file: reset cleanly without ever blocking startup.
        }
      } else {
        await _persist(firstRunAt: firstRunAt, rawKey: null);
      }

      LicensePayload? verifiedPayload;
      if (rawKey != null) {
        final result = await _verifier.verifyKey(rawKey);
        if (result.success) {
          verifiedPayload = result.payload;
          _storedRawKey = rawKey;
        }
      }

      _state = _computeState(
        firstRunAt: firstRunAt,
        now: _clock().toUtc(),
        payload: verifiedPayload,
        evaluationDays: evaluationDays,
      );
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[LicenseController] Initialization failed: $e');
      }
    }
  }

  /// Verifies and persists [rawKey] offline.
  Future<LicenseActivationResult> activateKey(String rawKey) async {
    final result = await _verifier.verifyKey(rawKey);
    if (!result.success || result.payload == null) {
      return result;
    }
    if (result.payload!.isExpiredAt(_clock())) {
      return LicenseActivationResult.failure(
        'This license expired on ${_formatDate(result.payload!.expiresAt!)}. '
        'Use the renewal key from your latest receipt.',
      );
    }

    final cleanedKey = rawKey.replaceAll(RegExp(r'\s+'), '').trim();
    _storedRawKey = cleanedKey;
    _state = _computeState(
      firstRunAt: _state.firstRunAt,
      now: _clock().toUtc(),
      payload: result.payload,
      evaluationDays: evaluationDays,
    );
    await _persist(firstRunAt: _state.firstRunAt, rawKey: cleanedKey);
    notifyListeners();
    return result;
  }

  /// Removes the active license key from this machine, returning to evaluation mode.
  Future<void> clearLicense() async {
    _storedRawKey = null;
    _state = _computeState(
      firstRunAt: _state.firstRunAt,
      now: _clock().toUtc(),
      payload: null,
      evaluationDays: evaluationDays,
    );
    await _persist(firstRunAt: _state.firstRunAt, rawKey: null);
    notifyListeners();
  }

  Future<Directory?> _resolveStorageDirectory({
    Directory? customDirectory,
  }) async {
    if (customDirectory != null) return customDirectory;
    if (kIsWeb) return null;

    try {
      final exeDir = File(Platform.resolvedExecutable).parent;
      final portableMarker = File(p.join(exeDir.path, 'portable.dat'));
      if (portableMarker.existsSync()) {
        return exeDir;
      }
    } catch (_) {
      // Fall back to standard application support directory.
    }

    return getApplicationSupportDirectory();
  }

  Future<void> _persist({
    required DateTime firstRunAt,
    required String? rawKey,
  }) async {
    final file = _storageFile;
    if (file == null) return;
    final payload = <String, dynamic>{
      'firstRunAt': firstRunAt.toUtc().toIso8601String(),
      if (rawKey != null && rawKey.isNotEmpty) 'licenseKey': rawKey,
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
  }

  static LicenseState _computeState({
    required DateTime firstRunAt,
    required DateTime now,
    required LicensePayload? payload,
    required int evaluationDays,
  }) {
    final diffDays = now.difference(firstRunAt).inDays;
    final elapsed = diffDays < 0 ? 0 : diffDays;
    final expired = payload != null && payload.isExpiredAt(now);
    final activePayload = expired ? null : payload;
    final EvaluationStatus status;
    if (activePayload != null) {
      status = EvaluationStatus.licensed;
    } else if (elapsed >= evaluationDays) {
      status = EvaluationStatus.evaluationEnded;
    } else {
      status = EvaluationStatus.evaluating;
    }
    return LicenseState(
      status: status,
      payload: activePayload,
      firstRunAt: firstRunAt,
      daysElapsed: elapsed,
      evaluationDays: evaluationDays,
      licenseExpired: expired,
    );
  }

  static String _formatDate(DateTime date) {
    final utc = date.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    final day = utc.day.toString().padLeft(2, '0');
    return '${utc.year}-$month-$day';
  }
}
