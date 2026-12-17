import 'dart:convert';
import 'dart:io';

/// Thrown when the app is offline and the user requests a Bible version
/// that has not been downloaded to their computer's local file system.
class OfflineVersionUnavailableException implements Exception {
  final String versionIdOrAbbr;
  final String message;

  const OfflineVersionUnavailableException(
    this.versionIdOrAbbr, [
    this.message =
        'No internet connection and this Bible version has not been downloaded for offline use.',
  ]);

  @override
  String toString() =>
      'OfflineVersionUnavailableException($versionIdOrAbbr): $message';
}

/// Abstract loader so the pure-Dart repository works with local files,
/// compressed `.json.gz` files, hybrid online/offline storage, or Flutter assets.
abstract class BibleDataSource {
  Future<Map<String, dynamic>> loadJsonMap(String relativePath);

  /// Checks whether internet/remote access is currently available.
  Future<bool> isOnline() async => true;

  /// Checks whether [relativePath] is saved on the user's local file system for offline access.
  Future<bool> isAvailableOffline(String relativePath) async => true;

  /// Resolves the absolute local file path if downloaded on disk, or `null` if not installed.
  String? getLocalFilePath(String relativePath) => null;

  /// Saves raw JSON content to the user's local file system for offline access.
  Future<String> saveOfflineFile(String relativePath, String rawContent) async {
    throw UnsupportedError('saveOfflineFile is not supported by $runtimeType');
  }

  /// Removes a previously downloaded file from the user's local file system.
  Future<void> removeOfflineFile(String relativePath) async {
    throw UnsupportedError(
        'removeOfflineFile is not supported by $runtimeType');
  }
}

/// Loads JSON (or `.json.gz` fallback) directly from a local directory on disk.
class FileBibleDataSource extends BibleDataSource {
  final String rootDirectory;

  FileBibleDataSource(this.rootDirectory);

  String _resolveFullPath(String relativePath) {
    final normalizedRel = relativePath.replaceAll('/', Platform.pathSeparator);
    return '$rootDirectory${Platform.pathSeparator}$normalizedRel';
  }

  @override
  String? getLocalFilePath(String relativePath) {
    final fullPath = _resolveFullPath(relativePath);
    if (File(fullPath).existsSync()) return fullPath;
    if (File('$fullPath.gz').existsSync()) return '$fullPath.gz';
    return null;
  }

  @override
  Future<bool> isAvailableOffline(String relativePath) async {
    final fullPath = _resolveFullPath(relativePath);
    return await File(fullPath).exists() || await File('$fullPath.gz').exists();
  }

  @override
  Future<Map<String, dynamic>> loadJsonMap(String relativePath) async {
    final fullPath = _resolveFullPath(relativePath);
    final file = File(fullPath);

    if (await file.exists()) {
      final content = await file.readAsString();
      return jsonDecode(content) as Map<String, dynamic>;
    }

    final gzFile = File('$fullPath.gz');
    if (await gzFile.exists()) {
      final bytes = await gzFile.readAsBytes();
      final decoded = utf8.decode(gzip.decode(bytes));
      return jsonDecode(decoded) as Map<String, dynamic>;
    }

    throw FileSystemException('Bible data file not found', fullPath);
  }
}

/// Hybrid Online/Offline Data Source for Desktop & Mobile Flutter apps.
///
/// Behavior:
/// - **Offline Storage (`localStorageDirectory`)**: Stores user-selected offline Bible versions
///   and a cached copy of `manifest.json` on the user's computer file system.
/// - **When Online**:
///   1. If a requested version is already downloaded locally (`isAvailableOffline == true`),
///      it loads immediately from disk with zero network latency.
///   2. Otherwise, it lazy-loads the version on demand from [remoteBaseUrl] (or [remoteLoader]).
/// - **When Offline**:
///   1. Lazy-loads **only** the Bible versions that have been downloaded into [localStorageDirectory].
///   2. Throws [OfflineVersionUnavailableException] if an un-downloaded version is requested while offline.
class HybridBibleDataSource extends BibleDataSource {
  /// Directory on the user's computer where offline-pinned Bibles are saved.
  final String localStorageDirectory;

  /// Base URL of the remote repository (e.g. `https://raw.githubusercontent.com/<user>/<repo>/main`).
  final String? remoteBaseUrl;

  /// Optional custom remote fetcher (used for custom CDNs, auth headers, or unit testing).
  final Future<String> Function(String relativePath)? remoteLoader;

  /// Optional custom connectivity check callback.
  final Future<bool> Function()? connectivityChecker;

  bool? _forcedOnlineState;

  HybridBibleDataSource({
    required this.localStorageDirectory,
    this.remoteBaseUrl,
    this.remoteLoader,
    this.connectivityChecker,
  }) : assert(
          remoteBaseUrl != null || remoteLoader != null,
          'Either remoteBaseUrl or remoteLoader must be provided.',
        );

  /// Allows overriding online/offline state (e.g. from Flutter `connectivity_plus` listener or offline toggle).
  void setOnlineStateOverride(bool? isOnline) {
    _forcedOnlineState = isOnline;
  }

  String _resolveLocalPath(String relativePath) {
    final normalizedRel = relativePath.replaceAll('/', Platform.pathSeparator);
    return '$localStorageDirectory${Platform.pathSeparator}$normalizedRel';
  }

  @override
  String? getLocalFilePath(String relativePath) {
    final fullPath = _resolveLocalPath(relativePath);
    if (File(fullPath).existsSync()) return fullPath;
    if (File('$fullPath.gz').existsSync()) return '$fullPath.gz';
    return null;
  }

  @override
  Future<bool> isAvailableOffline(String relativePath) async {
    final fullPath = _resolveLocalPath(relativePath);
    return await File(fullPath).exists() || await File('$fullPath.gz').exists();
  }

  @override
  Future<bool> isOnline() async {
    if (_forcedOnlineState != null) return _forcedOnlineState!;
    if (connectivityChecker != null) {
      try {
        return await connectivityChecker!();
      } catch (_) {
        return false;
      }
    }
    if (remoteLoader != null) return true;

    try {
      final uri = Uri.parse(remoteBaseUrl!);
      final result = await InternetAddress.lookup(uri.host)
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Fetches raw text from the remote source.
  Future<String> fetchRemoteString(String relativePath) async {
    if (remoteLoader != null) {
      return await remoteLoader!(relativePath);
    }

    final cleanBase = remoteBaseUrl!.endsWith('/')
        ? remoteBaseUrl!.substring(0, remoteBaseUrl!.length - 1)
        : remoteBaseUrl!;
    final encodedSegments =
        relativePath.split('/').map(Uri.encodeComponent).join('/');
    final uri = Uri.parse('$cleanBase/$encodedSegments');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException(
          'HTTP ${response.statusCode} when fetching $relativePath',
          uri: uri,
        );
      }
      return await utf8.decoder.bind(response).join();
    } finally {
      client.close(force: false);
    }
  }

  @override
  Future<Map<String, dynamic>> loadJsonMap(String relativePath) async {
    // 1. Always check local disk first (works both online and offline!)
    final localFullPath = _resolveLocalPath(relativePath);
    final localFile = File(localFullPath);
    if (await localFile.exists()) {
      final content = await localFile.readAsString();
      return jsonDecode(content) as Map<String, dynamic>;
    }

    final localGz = File('$localFullPath.gz');
    if (await localGz.exists()) {
      final bytes = await localGz.readAsBytes();
      final decoded = utf8.decode(gzip.decode(bytes));
      return jsonDecode(decoded) as Map<String, dynamic>;
    }

    // 2. Not on local disk: check if we have internet access
    final online = await isOnline();
    if (!online) {
      throw OfflineVersionUnavailableException(relativePath);
    }

    // 3. Online lazy load from remote source
    try {
      final remoteContent = await fetchRemoteString(relativePath);
      // Automatically cache manifest.json locally so future offline startups succeed
      if (relativePath == 'manifest.json') {
        await saveOfflineFile(relativePath, remoteContent);
      }
      return jsonDecode(remoteContent) as Map<String, dynamic>;
    } catch (e) {
      if (e is SocketException || e is HttpException) {
        throw OfflineVersionUnavailableException(
          relativePath,
          'Network error while lazy-loading "$relativePath": $e',
        );
      }
      rethrow;
    }
  }

  @override
  Future<String> saveOfflineFile(String relativePath, String rawContent) async {
    final fullPath = _resolveLocalPath(relativePath);
    final file = File(fullPath);
    await file.parent.create(recursive: true);

    // Write atomically via a temporary file
    final tempFile = File('$fullPath.tmp');
    await tempFile.writeAsString(rawContent, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tempFile.rename(fullPath);
    return fullPath;
  }

  @override
  Future<void> removeOfflineFile(String relativePath) async {
    final fullPath = _resolveLocalPath(relativePath);
    final file = File(fullPath);
    if (await file.exists()) {
      await file.delete();
    }
    final gzFile = File('$fullPath.gz');
    if (await gzFile.exists()) {
      await gzFile.delete();
    }
  }
}

/// Callback-based data source for Flutter `rootBundle.loadString` or custom loaders.
class CallbackBibleDataSource extends BibleDataSource {
  final Future<String> Function(String relativePath) loader;

  CallbackBibleDataSource(this.loader);

  @override
  Future<Map<String, dynamic>> loadJsonMap(String relativePath) async {
    final raw = await loader(relativePath);
    return jsonDecode(raw) as Map<String, dynamic>;
  }
}
