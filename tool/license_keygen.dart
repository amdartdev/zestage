// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// Developer CLI utility for generating Ed25519 keypairs and signing offline
/// Zestage license keys (`ZESTAGE-LIC1.<payload>.<signature>`).
///
/// Usage:
///   1. Generate a new keypair (keep the private seed SECRET & offline):
///      dart run tool/license_keygen.dart keygen
///
///   2. Sign a license key for a church or ministry:
///      `dart run tool/license_keygen.dart sign --seed <PRIVATE_SEED_BASE64> --licensee "Grace Community Church" --email "media@gracechurch.org" --tier church --out grace_community.zlic`
Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    _printUsage();
    exit(0);
  }

  final command = args.first;
  switch (command) {
    case 'keygen':
      await _runKeygen();
      break;
    case 'sign':
      await _runSign(args.sublist(1));
      break;
    default:
      stderr.writeln('Unknown command: $command');
      _printUsage();
      exit(64);
  }
}

Future<void> _runKeygen() async {
  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPair();
  final seed = await keyPair.extractPrivateKeyBytes();
  final publicKey = await keyPair.extractPublicKey();

  print('=== Zestage Ed25519 License Keypair ===');
  print('');
  print('PRIVATE SEED (KEEP SECRET — NEVER COMMIT TO GIT):');
  print('  ${base64Encode(seed)}');
  print('');
  print('PUBLIC KEY (paste into LicenseVerifier.defaultPublicKeyBase64):');
  print('  ${base64Encode(publicKey.bytes)}');
}

Future<void> _runSign(List<String> args) async {
  final parsed = _parseFlags(args);
  final seedBase64 = parsed['seed'];
  final licensee = parsed['licensee'];
  final email = parsed['email'] ?? '';
  final tier = parsed['tier'] ?? 'church';
  final extraCampuses = parsed['extra-campuses'];
  final licenseId =
      parsed['id'] ??
      'ZST-${DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
  final outPath = parsed['out'];

  if (seedBase64 == null || seedBase64.isEmpty) {
    stderr.writeln('Error: --seed <base64> is required.');
    exit(64);
  }
  if (licensee == null || licensee.trim().isEmpty) {
    stderr.writeln('Error: --licensee "<Church Name>" is required.');
    exit(64);
  }
  if (!const {'church', 'multi_campus', 'supporter'}.contains(tier)) {
    stderr.writeln(
      'Error: --tier must be one of: church, multi_campus, supporter.',
    );
    exit(64);
  }
  int? parsedExtraCampuses;
  if (tier == 'multi_campus') {
    parsedExtraCampuses = int.tryParse(extraCampuses ?? '');
    if (parsedExtraCampuses == null ||
        parsedExtraCampuses < 1 ||
        parsedExtraCampuses > 50) {
      stderr.writeln(
        'Error: --extra-campuses <1-50> is required for multi_campus.',
      );
      exit(64);
    }
  } else if (extraCampuses != null) {
    stderr.writeln(
      'Error: --extra-campuses is only valid with --tier multi_campus.',
    );
    exit(64);
  }

  final seedBytes = base64Decode(seedBase64.trim());
  if (seedBytes.length != 32) {
    stderr.writeln('Error: --seed must decode to exactly 32 bytes.');
    exit(64);
  }

  final payload = <String, dynamic>{
    'v': 1,
    'id': licenseId,
    'licensee': licensee.trim(),
    'email': email.trim(),
    'tier': tier,
    'issuedAt': DateTime.now().toUtc().toIso8601String(),
    'extraCampuses': ?parsedExtraCampuses,
  };

  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPairFromSeed(seedBytes);
  final payloadBytes = utf8.encode(jsonEncode(payload));
  final signature = await algorithm.sign(payloadBytes, keyPair: keyPair);

  final encodedPayload = base64UrlEncode(payloadBytes).replaceAll('=', '');
  final encodedSignature = base64UrlEncode(signature.bytes).replaceAll('=', '');
  final key = 'ZESTAGE-LIC1.$encodedPayload.$encodedSignature';

  if (outPath != null && outPath.isNotEmpty) {
    final file = File(outPath);
    await file.writeAsString('$key\n', flush: true);
    print('Wrote license file to: ${file.path}');
  }

  print('License ID : $licenseId');
  print('Licensee   : ${licensee.trim()}');
  print('Tier       : $tier');
  print('');
  print(key);
}

Map<String, String> _parseFlags(List<String> args) {
  final map = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg.startsWith('--')) {
      final key = arg.substring(2);
      if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
        map[key] = args[++i];
      } else {
        map[key] = 'true';
      }
    }
  }
  return map;
}

void _printUsage() {
  print('Zestage Offline License Key Generator');
  print('');
  print('Commands:');
  print('  keygen   Generate a new Ed25519 keypair (private seed + public key)');
  print('  sign     Sign a ZESTAGE-LIC1 license key');
  print('');
  print('Sign options:');
  print('  --seed <base64>          32-byte Ed25519 private seed (required)');
  print('  --licensee <name>        Church or organization name (required)');
  print('  --email <email>          Buyer email (optional)');
  print('  --tier <tier>            church | multi_campus | supporter');
  print('  --extra-campuses <n>    Additional campuses (1-50, required for multi_campus)');
  print('  --id <id>                Custom license ID (optional)');
  print('  --out <path.zlic>        Write signed key to a .zlic file (optional)');
}
