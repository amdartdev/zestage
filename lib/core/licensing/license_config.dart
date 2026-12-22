import 'package:flutter/foundation.dart';

import 'license_verifier.dart';

/// Active licensing environment for checkout links and offline verification.
enum LicenseEnvironment { test, live }

/// Centralized, release-safe licensing configuration.
///
/// Safety guarantees:
/// - **Release builds (`kReleaseMode`)** are strictly locked to [LicenseEnvironment.live]:
///   they always point to [liveDocsLicenseUrl] and verify keys only against
///   [LicenseVerifier.defaultPublicKeyBase64]. Any `--dart-define` test
///   overrides are ignored in release builds so test keys/URLs can never ship.
/// - **Dev/debug/profile builds (`!kReleaseMode`)** default to
///   [LicenseEnvironment.test], pointing to [defaultTestCheckoutUrl] and
///   verifying keys against [defaultTestPublicKeyBase64]. Developers can
///   optionally pass `--dart-define=ZESTAGE_LICENSE_ENV=live` (or override the
///   test URL/public key via `ZESTAGE_TEST_CHECKOUT_URL` /
///   `ZESTAGE_TEST_LICENSE_PUBLIC_KEY`) during local development.
class LicenseConfig {
  static const String liveDocsLicenseUrl =
      'https://amdartdev.github.io/zestage/license/';
  static const String liveCheckoutOrigin =
      'https://zestage-license-checkout.smilezmo101.workers.dev';
  static const String defaultTestCheckoutUrl =
      'https://zestage-license-checkout-test.smilezmo101.workers.dev';
  static const String defaultTestPublicKeyBase64 =
      'C8UN56fWuxeivYwQ0NYA7RyVE4ElmWRX3PgYffLs2nM=';

  static const String _envOverride = String.fromEnvironment(
    'ZESTAGE_LICENSE_ENV',
  );
  static const String _testCheckoutUrlOverride = String.fromEnvironment(
    'ZESTAGE_TEST_CHECKOUT_URL',
  );
  static const String _testPublicKeyOverride = String.fromEnvironment(
    'ZESTAGE_TEST_LICENSE_PUBLIC_KEY',
  );

  final LicenseEnvironment environment;
  final String purchaseUrl;
  final String publicKeyBase64;

  const LicenseConfig({
    required this.environment,
    required this.purchaseUrl,
    required this.publicKeyBase64,
  });

  bool get isTestMode => environment == LicenseEnvironment.test;
  bool get isLiveMode => environment == LicenseEnvironment.live;

  static final LicenseConfig current = LicenseConfig.resolve();

  /// Resolves the active [LicenseConfig] for the current build mode.
  ///
  /// Parameters are exposed for deterministic unit testing.
  static LicenseConfig resolve({
    bool isReleaseMode = kReleaseMode,
    String envOverride = _envOverride,
    String testCheckoutUrlOverride = _testCheckoutUrlOverride,
    String testPublicKeyOverride = _testPublicKeyOverride,
  }) {
    if (isReleaseMode) {
      return const LicenseConfig(
        environment: LicenseEnvironment.live,
        purchaseUrl: liveDocsLicenseUrl,
        publicKeyBase64: LicenseVerifier.defaultPublicKeyBase64,
      );
    }

    final normalizedEnv = envOverride.trim().toLowerCase();
    if (normalizedEnv == 'live' || normalizedEnv == 'production') {
      return const LicenseConfig(
        environment: LicenseEnvironment.live,
        purchaseUrl: liveDocsLicenseUrl,
        publicKeyBase64: LicenseVerifier.defaultPublicKeyBase64,
      );
    }

    final trimmedUrl = testCheckoutUrlOverride.trim();
    final trimmedKey = testPublicKeyOverride.trim();

    return LicenseConfig(
      environment: LicenseEnvironment.test,
      purchaseUrl: trimmedUrl.isNotEmpty ? trimmedUrl : defaultTestCheckoutUrl,
      publicKeyBase64: trimmedKey.isNotEmpty
          ? trimmedKey
          : defaultTestPublicKeyBase64,
    );
  }
}
