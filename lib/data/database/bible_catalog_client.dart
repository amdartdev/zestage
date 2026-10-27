import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../domain/models/bible_models.dart';
import 'app_database.dart';
import 'bible_service.dart';

/// Client that syncs with the remote Git repository holding Bible translations
/// grouped by language, downloads physical files, and verifies SHA-256 integrity.
class BibleCatalogClient {
  final AppDatabase database;
  final BibleService bibleService;
  final HttpClient _httpClient;

  BibleCatalogClient({
    required this.database,
    required this.bibleService,
    HttpClient? httpClient,
  }) : _httpClient = httpClient ?? HttpClient();

  /// Fetches the remote `index.json` catalog from the Git repository.
  ///
  /// Expected JSON structure:
  /// ```json
  /// {
  ///   "version": 1,
  ///   "bibles": [
  ///     {
  ///       "id": "kjv",
  ///       "abbreviation": "KJV",
  ///       "name": "King James Version",
  ///       "language": "en",
  ///       "languageName": "English",
  ///       "copyright": "Public Domain",
  ///       "fileHash": "...",
  ///       "fileSize": 4512000,
  ///       "verseCount": 31102,
  ///       "downloadUrl": "https://raw.githubusercontent.com/.../bibles/en/kjv/kjv.json"
  ///     }
  ///   ]
  /// }
  /// ```
  Future<List<BibleMetadata>> fetchRemoteCatalog(String catalogUrl) async {
    try {
      final request = await _httpClient.getUrl(Uri.parse(catalogUrl));
      final response = await request.close();

      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Failed to load remote Bible catalog: HTTP ${response.statusCode}',
          uri: Uri.parse(catalogUrl),
        );
      }

      final rawBody = await response.transform(utf8.decoder).join();
      final data = jsonDecode(rawBody);

      final List<dynamic> biblesJson;
      if (data is Map && data.containsKey('bibles')) {
        biblesJson = data['bibles'] as List<dynamic>? ?? [];
      } else if (data is Map && data.containsKey('versions')) {
        biblesJson = data['versions'] as List<dynamic>? ?? [];
      } else if (data is List) {
        biblesJson = data;
      } else {
        throw const FormatException('Invalid catalog format');
      }

      final result = <BibleMetadata>[];
      for (final item in biblesJson) {
        if (item is Map<String, dynamic>) {
          final meta = BibleMetadata.fromJson(item);
          // Check if already installed locally
          final local = database.getBibleById(meta.id);
          final merged = meta.copyWith(
            isInstalled: local?.isInstalled ?? false,
            filePath: local?.filePath,
          );
          database.upsertBibleMetadata(merged);
          result.add(merged);
        }
      }
      return result;
    } catch (e) {
      debugPrint('Error fetching Bible catalog from $catalogUrl: $e');
      rethrow;
    }
  }

  /// Downloads a physical Bible translation file from the remote Git repository,
  /// computes its SHA-256 hash to guarantee authenticity, and saves it locally.
  Future<BibleVersion> downloadAndInstall({
    required BibleMetadata metadata,
    void Function(double progress)? onProgress,
  }) async {
    final downloadUrl = metadata.downloadUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw ArgumentError('No download URL provided for ${metadata.name}');
    }

    final request = await _httpClient.getUrl(Uri.parse(downloadUrl));
    final response = await request.close();

    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Download failed for ${metadata.abbreviation}: HTTP ${response.statusCode}',
        uri: Uri.parse(downloadUrl),
      );
    }

    final contentLength = response.contentLength;
    var receivedBytes = 0;
    final buffer = StringBuffer();

    await for (final chunk in response.transform(utf8.decoder)) {
      buffer.write(chunk);
      receivedBytes += chunk.length;
      if (contentLength > 0 && onProgress != null) {
        onProgress((receivedBytes / contentLength).clamp(0.0, 1.0));
      }
    }

    final rawJson = buffer.toString();

    // Verify cryptographic SHA-256 integrity and import
    final imported = await bibleService.importBibleJson(
      rawJson,
      expectedHash: metadata.fileHash,
      verifyHash: metadata.fileHash != null && metadata.fileHash!.isNotEmpty,
    );

    // Update database status
    database.markBibleInstalled(
      imported.id,
      filePath: imported.filePath,
      fileHash: imported.fileHash ?? '',
      fileSize: rawJson.length,
      verseCount: imported.totalVerses,
    );

    return imported;
  }
}
