import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'license_config.dart';
import 'license_models.dart';
import 'revoked_licenses.dart';

/// Pure-Dart, 100% offline Ed25519 license key signer and verifier.
///
/// Key format:
/// `ZESTAGE-LIC1.<base64url(payloadJson)>.<base64url(ed25519Signature)>`
///
/// Only the 32-byte Ed25519 **public key** is embedded in the application.
/// The backend keeps the corresponding 32-byte private seed in secret storage.
class LicenseVerifier {
  static const String keyPrefix = 'ZESTAGE-LIC1';

  /// Production Ed25519 public key (32 bytes, base64-encoded).
  static const String defaultPublicKeyBase64 =
      '7Zz1sWKSvkVm3z9cfZ8exV5kT/dwgZQUDjrJPFids/4=';

  final Ed25519 _algorithm;
  final String publicKeyBase64;
  final Set<String> revokedLicenseIdHashes;

  LicenseVerifier({
    String? publicKeyBase64,
    Set<String>? revokedLicenseIdHashes,
    Ed25519? algorithm,
  }) : publicKeyBase64 =
           publicKeyBase64 ?? LicenseConfig.current.publicKeyBase64,
       revokedLicenseIdHashes =
           revokedLicenseIdHashes ?? kRevokedLicenseIdHashes,
       _algorithm = algorithm ?? Ed25519();

  factory LicenseVerifier.production({
    Set<String>? revokedLicenseIdHashes,
    Ed25519? algorithm,
  }) => LicenseVerifier(
    publicKeyBase64: defaultPublicKeyBase64,
    revokedLicenseIdHashes: revokedLicenseIdHashes,
    algorithm: algorithm,
  );

  /// Computes the canonical lowercase hex SHA-256 hash of a trimmed [licenseId]
  /// used for offline revocation matching.
  static Future<String> hashLicenseId(String licenseId) async {
    final hash = await Sha256().hash(utf8.encode(licenseId.trim()));
    final buffer = StringBuffer();
    for (final byte in hash.bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Generates a new Ed25519 keypair and returns base64-encoded `(seed, publicKey)`.
  static Future<({String privateSeedBase64, String publicKeyBase64})>
  generateKeyPair() async {
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPair();
    final seed = await keyPair.extractPrivateKeyBytes();
    final publicKey = await keyPair.extractPublicKey();
    return (
      privateSeedBase64: base64Encode(seed),
      publicKeyBase64: base64Encode(publicKey.bytes),
    );
  }

  /// Signs [payload] with a base64-encoded 32-byte Ed25519 private seed.
  ///
  /// Used by `tool/license_keygen.dart` and automated tests.
  static Future<String> signPayload({
    required LicensePayload payload,
    required String privateSeedBase64,
  }) async {
    final seedBytes = base64Decode(privateSeedBase64.trim());
    if (seedBytes.length != 32) {
      throw ArgumentError.value(
        seedBytes.length,
        'privateSeedBase64',
        'Ed25519 private seed must decode to exactly 32 bytes.',
      );
    }
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPairFromSeed(seedBytes);
    final payloadBytes = utf8.encode(payload.toCanonicalJson());
    final signature = await algorithm.sign(payloadBytes, keyPair: keyPair);

    final encodedPayload = _base64UrlNoPadEncode(payloadBytes);
    final encodedSignature = _base64UrlNoPadEncode(signature.bytes);
    return '$keyPrefix.$encodedPayload.$encodedSignature';
  }

  /// Verifies a pasted or file-loaded Zestage license key completely offline.
  Future<LicenseActivationResult> verifyKey(String rawInput) async {
    final normalized = _normalizeInput(rawInput);
    if (normalized.isEmpty) {
      return LicenseActivationResult.failure('Please enter a license key.');
    }

    final parts = normalized.split('.');
    if (parts.length != 3 || parts[0] != keyPrefix) {
      return LicenseActivationResult.failure(
        'Invalid key format. Keys must start with "$keyPrefix.".',
      );
    }

    late final Uint8List payloadBytes;
    late final Uint8List signatureBytes;
    late final Uint8List publicKeyBytes;
    try {
      payloadBytes = _base64UrlNoPadDecode(parts[1]);
      signatureBytes = _base64UrlNoPadDecode(parts[2]);
      publicKeyBytes = Uint8List.fromList(base64Decode(publicKeyBase64.trim()));
    } catch (_) {
      return LicenseActivationResult.failure(
        'License key could not be decoded. Please check that the full key was copied.',
      );
    }

    if (signatureBytes.length != 64 || publicKeyBytes.length != 32) {
      return LicenseActivationResult.failure(
        'License key signature is malformed.',
      );
    }

    final publicKey = SimplePublicKey(
      publicKeyBytes,
      type: KeyPairType.ed25519,
    );
    final signature = Signature(signatureBytes, publicKey: publicKey);

    final isValid = await _algorithm.verify(payloadBytes, signature: signature);
    if (!isValid) {
      return LicenseActivationResult.failure(
        'License key signature is invalid or does not match this build.',
      );
    }

    try {
      final decoded = jsonDecode(utf8.decode(payloadBytes));
      if (decoded is! Map<String, dynamic>) {
        return LicenseActivationResult.failure('License payload is invalid.');
      }
      final payload = LicensePayload.tryFromJson(decoded);
      if (payload == null) {
        return LicenseActivationResult.failure(
          'License payload is missing required fields.',
        );
      }
      if (revokedLicenseIdHashes.isNotEmpty) {
        final licenseHash = await hashLicenseId(payload.licenseId);
        if (revokedLicenseIdHashes.contains(licenseHash)) {
          return LicenseActivationResult.revoked();
        }
      }
      return LicenseActivationResult.ok(payload);
    } catch (_) {
      return LicenseActivationResult.failure('License payload is corrupted.');
    }
  }

  static String _normalizeInput(String raw) {
    // Allow pasting keys wrapped across multiple lines or surrounded by whitespace.
    return raw.replaceAll(RegExp(r'\s+'), '').trim();
  }

  static String _base64UrlNoPadEncode(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static Uint8List _base64UrlNoPadDecode(String input) {
    final normalized = base64Url.normalize(input);
    return Uint8List.fromList(base64Url.decode(normalized));
  }
}
