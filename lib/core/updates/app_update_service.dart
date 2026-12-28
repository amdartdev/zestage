import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../config/app_branding.dart';
import 'app_update_models.dart';

class UpdateException implements Exception {
  final String message;
  const UpdateException(this.message);

  @override
  String toString() => message;
}

/// Checks GitHub Releases for newer Zestage versions, downloads and verifies
/// release assets against `SHA256SUMS.txt`, and hands off to a detached
/// installer/updater script on Windows.
class AppUpdateService {
  static const String defaultRepoOwner = 'amdartdev';
  static const String defaultRepoName = 'zestage';

  final String repoOwner;
  final String repoName;
  final HttpClient Function() _httpClientFactory;

  AppUpdateService({
    this.repoOwner = defaultRepoOwner,
    this.repoName = defaultRepoName,
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  Uri get latestReleaseApiUri => Uri.https(
    'api.github.com',
    '/repos/$repoOwner/$repoName/releases/latest',
  );

  /// Queries GitHub Releases for the latest stable release.
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final client = _httpClientFactory();
    client.connectionTimeout = timeout;
    try {
      final request = await client.getUrl(latestReleaseApiUri).timeout(timeout);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Zestage/${AppBranding.version}',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final response = await request.close().timeout(timeout);
      final body = await utf8.decodeStream(response).timeout(timeout);
      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'Update server returned HTTP ${response.statusCode}.',
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const UpdateException('Unexpected update metadata format.');
      }
      return AppReleaseInfo.tryFromGitHubJson(decoded);
    } finally {
      client.close(force: true);
    }
  }

  /// Parses `SHA256SUMS.txt` lines (`<64-hex>  <filename>`) into a lowercase
  /// map of filename -> expected SHA-256 hex digest.
  static Map<String, String> parseSha256Sums(String raw) {
    final result = <String, String>{};
    for (final line in const LineSplitter().convert(raw)) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final match = RegExp(
        r'^([0-9a-fA-F]{64})\s+\*?(.+)$',
      ).firstMatch(trimmed);
      if (match != null) {
        final hash = match.group(1)!.toLowerCase();
        final fileName = p.basename(match.group(2)!.trim());
        result[fileName.toLowerCase()] = hash;
      }
    }
    return result;
  }

  /// Computes the lowercase hex SHA-256 digest of [file].
  static Future<String> computeFileSha256(File file) async {
    final sink = Sha256().newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final hash = await sink.hash();
    final buffer = StringBuffer();
    for (final byte in hash.bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Downloads the Windows installer (or portable ZIP in portable mode) and
  /// verifies its SHA-256 checksum against `SHA256SUMS.txt` if present.
  Future<File> downloadAndVerifyUpdate({
    required AppReleaseInfo release,
    required bool portableMode,
    Directory? targetDirectory,
    void Function(int received, int total)? onProgress,
    void Function()? onVerifying,
  }) async {
    final asset = release.assetForWindows(portableMode: portableMode);
    if (asset == null) {
      throw UpdateException(
        portableMode
            ? 'No Windows portable archive was found for ${release.tagName}.'
            : 'No Windows installer was found for ${release.tagName}.',
      );
    }

    final updateDir =
        targetDirectory ??
        Directory(
          p.join(
            Directory.systemTemp.path,
            'zestage_update_${release.version}',
          ),
        );
    if (!updateDir.existsSync()) {
      updateDir.createSync(recursive: true);
    }

    final file = File(p.join(updateDir.path, asset.name));
    await _downloadToFile(
      asset.downloadUrl,
      file,
      expectedBytes: asset.sizeBytes,
      onProgress: onProgress,
    );

    if (release.checksumAsset != null) {
      onVerifying?.call();
      final sumsText = await _downloadText(release.checksumAsset!.downloadUrl);
      final sums = parseSha256Sums(sumsText);
      final expectedHash = sums[asset.name.toLowerCase()];
      if (expectedHash != null) {
        final actualHash = await computeFileSha256(file);
        if (actualHash != expectedHash) {
          if (file.existsSync()) file.deleteSync();
          throw const UpdateException(
            'Downloaded update failed SHA-256 integrity verification.',
          );
        }
      }
    }

    return file;
  }

  /// Writes a detached Windows update handoff script and launches it so the
  /// running app can exit cleanly, unlock `zestage.exe`, apply the update,
  /// and relaunch automatically.
  Future<void> launchWindowsUpdate({
    required File downloadedFile,
    required bool portableMode,
    required String installDir,
    required String executablePath,
    int? currentPid,
  }) async {
    if (!Platform.isWindows) {
      throw const UpdateException(
        'Automatic in-place installation is currently supported on Windows.',
      );
    }

    final pidValue = currentPid ?? pid;
    final scriptPath = p.join(
      downloadedFile.parent.path,
      'apply_zestage_update.ps1',
    );
    final script = buildWindowsUpdateScript(
      pid: pidValue,
      downloadedFilePath: downloadedFile.path,
      installDir: installDir,
      executablePath: executablePath,
      portableMode: portableMode,
    );
    await File(scriptPath).writeAsString(script, flush: true);

    await Process.start(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptPath,
      ],
      mode: ProcessStartMode.detached,
    );
  }

  /// Generates the hidden PowerShell script used to wait for app exit, apply
  /// the verified installer or portable archive, and relaunch Zestage cleanly
  /// with no console window.
  static String buildWindowsUpdateScript({
    required int pid,
    required String downloadedFilePath,
    required String installDir,
    required String executablePath,
    required bool portableMode,
  }) {
    String psQuote(String value) => value.replaceAll("'", "''");
    final safeDownload = psQuote(downloadedFilePath);
    final safeInstallDir = psQuote(installDir);
    final safeExe = psQuote(executablePath);
    final safeDirArg = psQuote('/DIR="$installDir"');

    final applyStep = portableMode
        ? "Expand-Archive -LiteralPath '$safeDownload' -DestinationPath '$safeInstallDir' -Force"
        : "Start-Process -FilePath '$safeDownload' -ArgumentList '/SILENT', '$safeDirArg' -Wait -WindowStyle Hidden";

    return '''\$ErrorActionPreference = 'SilentlyContinue'
\$targetPid = $pid
for (\$i = 0; \$i -lt 40; \$i++) {
  if (-not (Get-Process -Id \$targetPid -ErrorAction SilentlyContinue)) { break }
  Start-Sleep -Milliseconds 500
}
Start-Sleep -Milliseconds 400
$applyStep
if (Test-Path -LiteralPath '$safeExe') {
  Start-Process -FilePath '$safeExe'
}
''';
  }

  Future<void> _downloadToFile(
    Uri uri,
    File target, {
    int expectedBytes = 0,
    void Function(int received, int total)? onProgress,
  }) async {
    final client = _httpClientFactory();
    client.connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Zestage/${AppBranding.version}',
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'Failed to download update (HTTP ${response.statusCode}).',
        );
      }

      final total = response.contentLength > 0
          ? response.contentLength
          : expectedBytes;
      var received = 0;
      final sink = target.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _downloadText(Uri uri) async {
    final client = _httpClientFactory();
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Zestage/${AppBranding.version}',
      );
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException(
          'Failed to fetch checksum file (HTTP ${response.statusCode}).',
        );
      }
      return await utf8.decodeStream(response);
    } finally {
      client.close(force: true);
    }
  }
}
