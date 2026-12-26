import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Licensing tiers offered under Zestage's WinRAR-style honorware model.
enum LicenseTier {
  church('church', 'Church / Single Booth'),
  multiCampus('multi_campus', 'Multi-Campus / Ministry'),
  supporter('supporter', 'Supporter');

  const LicenseTier(this.id, this.displayName);

  final String id;
  final String displayName;

  static LicenseTier fromId(String? id) {
    for (final tier in values) {
      if (tier.id == id) return tier;
    }
    return LicenseTier.church;
  }
}

/// Verified payload embedded inside an offline-signed Zestage license key.
@immutable
class LicensePayload {
  final int version;
  final String licenseId;
  final String licensee;
  final String email;
  final LicenseTier tier;
  final DateTime issuedAt;

  /// Number of additional campuses for multi-campus licenses.
  /// `null` means a single-site license.
  final int? extraCampuses;

  const LicensePayload({
    this.version = 1,
    required this.licenseId,
    required this.licensee,
    required this.email,
    required this.tier,
    required this.issuedAt,
    this.extraCampuses,
  });

  /// Total campuses covered (1 base campus plus any additional campuses).
  int get campusesCovered => 1 + (extraCampuses ?? 0);

  Map<String, dynamic> toJson() => {
    'v': version,
    'id': licenseId,
    'licensee': licensee,
    'email': email,
    'tier': tier.id,
    'issuedAt': issuedAt.toUtc().toIso8601String(),
    if (extraCampuses != null) 'extraCampuses': extraCampuses,
  };

  /// Deterministic UTF-8 JSON encoding used for Ed25519 signing and verification.
  String toCanonicalJson() => jsonEncode(toJson());

  static LicensePayload? tryFromJson(Map<String, dynamic> json) {
    final version = json['v'];
    final licenseId = json['id'];
    final licensee = json['licensee'];
    final email = json['email'];
    final tier = json['tier'];
    final issuedAtRaw = json['issuedAt'];
    final extraCampusesRaw = json['extraCampuses'];

    if (version is! int || version < 1) return null;
    if (licenseId is! String || licenseId.trim().isEmpty) return null;
    if (licensee is! String || licensee.trim().isEmpty) return null;
    if (email is! String) return null;
    if (issuedAtRaw is! String) return null;
    final issuedAt = DateTime.tryParse(issuedAtRaw)?.toUtc();
    if (issuedAt == null) return null;

    int? extraCampuses;
    if (extraCampusesRaw != null) {
      if (extraCampusesRaw is! int ||
          extraCampusesRaw < 1 ||
          extraCampusesRaw > 50) {
        return null;
      }
      extraCampuses = extraCampusesRaw;
    }

    return LicensePayload(
      version: version,
      licenseId: licenseId.trim(),
      licensee: licensee.trim(),
      email: email.trim(),
      tier: LicenseTier.fromId(tier is String ? tier : null),
      issuedAt: issuedAt,
      extraCampuses: extraCampuses,
    );
  }
}

/// Current evaluation / activation state of this Zestage installation.
///
/// Under the WinRAR honorware model, Zestage never restricts features or adds
/// watermarks in any state.
enum EvaluationStatus {
  /// Valid offline-verified license key is active.
  licensed,

  /// Within the initial 40-day silent evaluation period.
  evaluating,

  /// Past the 40-day evaluation window; shows a dismissible reminder once on startup.
  evaluationEnded,
}

@immutable
class LicenseState {
  static const int defaultEvaluationDays = 40;

  final EvaluationStatus status;
  final LicensePayload? payload;
  final DateTime firstRunAt;
  final int daysElapsed;
  final int evaluationDays;

  const LicenseState({
    required this.status,
    required this.firstRunAt,
    required this.daysElapsed,
    this.payload,
    this.evaluationDays = defaultEvaluationDays,
  });

  bool get isLicensed => status == EvaluationStatus.licensed && payload != null;

  int get daysRemaining =>
      (evaluationDays - daysElapsed).clamp(0, evaluationDays);

  double get evaluationProgress =>
      evaluationDays <= 0 ? 1.0 : (daysElapsed / evaluationDays).clamp(0.0, 1.0);

  /// True only after the 40-day evaluation period ends without an active key.
  bool get shouldPromptOnStartup =>
      status == EvaluationStatus.evaluationEnded && !isLicensed;
}

/// Result returned when attempting to verify or activate a license key.
@immutable
class LicenseActivationResult {
  final bool success;
  final LicensePayload? payload;
  final String? errorMessage;
  final bool isRevoked;

  const LicenseActivationResult._({
    required this.success,
    this.payload,
    this.errorMessage,
    this.isRevoked = false,
  });

  factory LicenseActivationResult.ok(LicensePayload payload) =>
      LicenseActivationResult._(success: true, payload: payload);

  factory LicenseActivationResult.failure(
    String message, {
    bool isRevoked = false,
  }) => LicenseActivationResult._(
    success: false,
    errorMessage: message,
    isRevoked: isRevoked,
  );

  factory LicenseActivationResult.revoked([
    String message = 'This license has been revoked and is no longer valid.',
  ]) => LicenseActivationResult.failure(message, isRevoked: true);
}
