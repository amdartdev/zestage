import 'dart:io';

import 'package:flutter/foundation.dart';

/// Represents a configured Songbook catalog feed source (built-in or user-added
/// church/denomination `manifest.json` URL).
@immutable
class SongbookFeedSource {
  final String id;
  final String name;
  final String manifestUrl;
  final bool enabled;
  final bool isBuiltIn;

  const SongbookFeedSource({
    required this.id,
    required this.name,
    required this.manifestUrl,
    this.enabled = true,
    this.isBuiltIn = false,
  });

  SongbookFeedSource copyWith({
    String? id,
    String? name,
    String? manifestUrl,
    bool? enabled,
    bool? isBuiltIn,
  }) {
    return SongbookFeedSource(
      id: id ?? this.id,
      name: name ?? this.name,
      manifestUrl: manifestUrl ?? this.manifestUrl,
      enabled: enabled ?? this.enabled,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'manifestUrl': manifestUrl,
    'enabled': enabled,
    'isBuiltIn': isBuiltIn,
  };

  factory SongbookFeedSource.fromJson(Map<String, dynamic> json) {
    return SongbookFeedSource(
      id: (json['id'] ?? 'feed_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      name: (json['name'] ?? 'Custom Feed').toString(),
      manifestUrl: (json['manifestUrl'] ?? '').toString(),
      enabled: json['enabled'] as bool? ?? true,
      isBuiltIn: json['isBuiltIn'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SongbookFeedSource &&
          other.id == id &&
          other.name == name &&
          other.manifestUrl == manifestUrl &&
          other.enabled == enabled &&
          other.isBuiltIn == isBuiltIn;

  @override
  int get hashCode => Object.hash(id, name, manifestUrl, enabled, isBuiltIn);
}

/// A single installable songbook entry advertised inside a catalog manifest
/// (`zestage.catalog.v1`).
@immutable
class SongbookCatalogEntry {
  final String id;
  final String title;
  final String abbreviation;
  final String language;
  final String description;
  final int songCount;
  final String license;
  final String version;
  final int sizeBytes;
  final String sha256;
  final String downloadUrl;
  final String feedId;
  final String feedName;

  const SongbookCatalogEntry({
    required this.id,
    required this.title,
    required this.abbreviation,
    this.language = 'en',
    this.description = '',
    this.songCount = 0,
    this.license = 'Public Domain',
    this.version = '1.0.0',
    this.sizeBytes = 0,
    this.sha256 = '',
    required this.downloadUrl,
    this.feedId = 'bundled',
    this.feedName = 'Zestage Starter Catalog',
  });

  SongbookCatalogEntry copyWith({
    String? feedId,
    String? feedName,
    String? downloadUrl,
  }) {
    return SongbookCatalogEntry(
      id: id,
      title: title,
      abbreviation: abbreviation,
      language: language,
      description: description,
      songCount: songCount,
      license: license,
      version: version,
      sizeBytes: sizeBytes,
      sha256: sha256,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      feedId: feedId ?? this.feedId,
      feedName: feedName ?? this.feedName,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'abbreviation': abbreviation,
    'language': language,
    'description': description,
    'songCount': songCount,
    'license': license,
    'version': version,
    'sizeBytes': sizeBytes,
    if (sha256.isNotEmpty) 'sha256': sha256,
    'downloadUrl': downloadUrl,
  };

  factory SongbookCatalogEntry.fromJson(
    Map<String, dynamic> json, {
    String feedId = 'bundled',
    String feedName = 'Zestage Starter Catalog',
  }) {
    final title = (json['title'] ?? 'Untitled Songbook').toString();
    final abbrev = (json['abbreviation'] ?? title.split(' ').first).toString();

    // Support both zestage.catalog.v1 (top-level downloadUrl/sizeBytes/sha256)
    // and open-hymnal.catalog.v1 / opensongbook (formats.{zip,json,chordpro,openlyrics}).
    String downloadUrl = (json['downloadUrl'] ?? '').toString().trim();
    int sizeBytes = (json['sizeBytes'] as num?)?.toInt() ?? 0;
    String sha256 = (json['sha256'] ?? '').toString().trim().toLowerCase();

    if (downloadUrl.isEmpty && json['formats'] is Map<String, dynamic>) {
      final formats = json['formats'] as Map<String, dynamic>;
      Map<String, dynamic>? chosen;
      for (final key in const ['zip', 'json', 'chordpro', 'openlyrics']) {
        final candidate = formats[key];
        if (candidate is Map<String, dynamic> &&
            (candidate['url']?.toString().trim().isNotEmpty ?? false)) {
          chosen = candidate;
          break;
        }
      }
      if (chosen != null) {
        downloadUrl = chosen['url'].toString().trim();
        sizeBytes = (chosen['sizeBytes'] as num?)?.toInt() ?? sizeBytes;
        sha256 = (chosen['sha256'] ?? sha256).toString().trim().toLowerCase();
      }
    }

    return SongbookCatalogEntry(
      id: (json['id'] ?? 'sb_${abbrev.toLowerCase()}').toString(),
      title: title,
      abbreviation: abbrev,
      language: (json['language'] ?? 'en').toString().toLowerCase(),
      description: (json['description'] ?? '').toString(),
      songCount: (json['songCount'] as num?)?.toInt() ?? 0,
      license: (json['license'] ?? 'Public Domain').toString(),
      version: (json['version'] ?? '1.0.0').toString(),
      sizeBytes: sizeBytes,
      sha256: sha256,
      downloadUrl: downloadUrl,
      feedId: feedId,
      feedName: feedName,
    );
  }

  /// Human-readable file size label (e.g. `14 KB`, `1.2 MB`).
  String get formattedSize {
    if (sizeBytes <= 0) return '';
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Returns `true` when this entry's [version] is strictly newer than
  /// [installedVersion] using semantic version comparison.
  bool isNewerThan(String? installedVersion) =>
      isNewerVersion(version, installedVersion);

  /// Compares two version strings using SemVer semantics (optional `v` prefix,
  /// numeric `major.minor.patch`, and pre-release precedence). Returns `> 0`
  /// when [a] > [b], `0` when equal, and `< 0` when [a] < [b].
  static int compareVersions(String a, String b) {
    final normA = _stripVersionPrefix(a);
    final normB = _stripVersionPrefix(b);
    if (normA == normB) return 0;

    final parsedA = _parseSemver(normA);
    final parsedB = _parseSemver(normB);
    if (parsedA != null && parsedB != null) {
      final maxLen = parsedA.core.length > parsedB.core.length
          ? parsedA.core.length
          : parsedB.core.length;
      for (var i = 0; i < maxLen; i++) {
        final segA = i < parsedA.core.length ? parsedA.core[i] : 0;
        final segB = i < parsedB.core.length ? parsedB.core[i] : 0;
        if (segA != segB) return segA.compareTo(segB);
      }
      if (parsedA.preRelease == null && parsedB.preRelease == null) return 0;
      if (parsedA.preRelease == null) return 1;
      if (parsedB.preRelease == null) return -1;
      return parsedA.preRelease!.compareTo(parsedB.preRelease!);
    }
    return normA.toLowerCase().compareTo(normB.toLowerCase());
  }

  /// Returns `true` when [candidate] is strictly newer than [installed].
  static bool isNewerVersion(String candidate, String? installed) {
    if (installed == null || installed.trim().isEmpty) return false;
    return compareVersions(candidate, installed) > 0;
  }

  static String _stripVersionPrefix(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1).trim();
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) {
      s = s.substring(0, plusIdx);
    }
    return s;
  }

  static ({List<int> core, String? preRelease})? _parseSemver(String raw) {
    if (raw.isEmpty) return null;
    final dashIdx = raw.indexOf('-');
    final coreStr = dashIdx >= 0 ? raw.substring(0, dashIdx) : raw;
    final pre = dashIdx >= 0 ? raw.substring(dashIdx + 1) : null;
    final parts = coreStr.split('.');
    final nums = <int>[];
    for (final part in parts) {
      final n = int.tryParse(part);
      if (n == null || n < 0) return null;
      nums.add(n);
    }
    return (core: nums, preRelease: pre);
  }
}

/// Root manifest document (`zestage.catalog.v1`) served by official or custom
/// songbook feeds.
@immutable
class SongbookCatalogManifest {
  static const String catalogFormat = 'zestage.catalog.v1';

  final String format;
  final String catalogName;
  final String updatedAt;
  final List<SongbookCatalogEntry> songbooks;

  const SongbookCatalogManifest({
    this.format = catalogFormat,
    required this.catalogName,
    required this.updatedAt,
    required this.songbooks,
  });

  Map<String, dynamic> toJson() => {
    'format': format,
    'catalogName': catalogName,
    'updatedAt': updatedAt,
    'songbooks': songbooks.map((e) => e.toJson()).toList(),
  };

  factory SongbookCatalogManifest.fromJson(
    Map<String, dynamic> json, {
    String feedId = 'bundled',
    String? feedNameOverride,
  }) {
    final catalogName =
        feedNameOverride ??
        (json['catalogName'] ?? 'Songbook Catalog').toString();
    final rawBooks =
        (json['songbooks'] as List<dynamic>?) ??
        (json['collections'] as List<dynamic>?) ??
        const <dynamic>[];
    final entries = <SongbookCatalogEntry>[];
    for (final item in rawBooks) {
      if (item is Map<String, dynamic>) {
        entries.add(
          SongbookCatalogEntry.fromJson(
            item,
            feedId: feedId,
            feedName: catalogName,
          ),
        );
      }
    }
    return SongbookCatalogManifest(
      format: (json['format'] ?? catalogFormat).toString(),
      catalogName: catalogName,
      updatedAt: (json['updatedAt'] ?? '').toString(),
      songbooks: entries,
    );
  }
}

/// Structured error captured when fetching a catalog feed fails.
@immutable
class FeedLoadError {
  final String feedId;
  final String feedName;
  final String message;
  final bool usedCachedFallback;

  const FeedLoadError({
    required this.feedId,
    required this.feedName,
    required this.message,
    this.usedCachedFallback = false,
  });

  @override
  String toString() => message;
}

/// Aggregated catalog load result containing merged entries, per-feed errors
/// keyed by `feedId`, and the set of feed IDs served from offline disk cache.
@immutable
class CatalogLoadResult {
  final List<SongbookCatalogEntry> entries;
  final Map<String, FeedLoadError> feedErrors;
  final Set<String> cachedFeedIds;

  const CatalogLoadResult({
    required this.entries,
    this.feedErrors = const {},
    this.cachedFeedIds = const {},
  });
}

/// Cooperative cancellation token for batch catalog installations.
class CatalogBatchCancelToken {
  bool _cancelled = false;
  final List<VoidCallback> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<VoidCallback>.from(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      try {
        listener();
      } catch (_) {}
    }
  }

  void addListener(VoidCallback listener) {
    if (_cancelled) {
      try {
        listener();
      } catch (_) {}
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }
}

/// Progress snapshot emitted during bulk catalog installation.
@immutable
class CatalogBatchProgress {
  final int totalEntries;
  final int completedEntries;
  final int failedEntries;
  final int skippedEntries;
  final String? currentEntryId;
  final String? currentEntryTitle;
  final double currentEntryProgress;
  final Map<String, double> perEntryProgress;
  final double overallProgress;

  const CatalogBatchProgress({
    required this.totalEntries,
    required this.completedEntries,
    this.failedEntries = 0,
    this.skippedEntries = 0,
    this.currentEntryId,
    this.currentEntryTitle,
    this.currentEntryProgress = 0.0,
    this.perEntryProgress = const {},
    required this.overallProgress,
  });

  int get processedEntries => completedEntries + failedEntries + skippedEntries;
}

/// Final summary returned by batch catalog installation (`installEntries` /
/// `installFeed`).
@immutable
class CatalogBatchInstallResult {
  final List<SongbookCatalogEntry> installedEntries;
  final Map<String, int> importedSongsByEntryId;
  final Map<String, String> failuresByEntryId;
  final List<String> skippedEntryIds;
  final bool cancelled;
  final int totalSongsImported;

  const CatalogBatchInstallResult({
    this.installedEntries = const [],
    this.importedSongsByEntryId = const {},
    this.failuresByEntryId = const {},
    this.skippedEntryIds = const [],
    this.cancelled = false,
    this.totalSongsImported = 0,
  });

  int get succeededCount => installedEntries.length;
  bool get hasFailures => failuresByEntryId.isNotEmpty;
  bool get isCompleteSuccess => !cancelled && failuresByEntryId.isEmpty;

  /// Convenience map of `songbookId -> version` for batch recording in settings.
  Map<String, String> get installedVersionsMap => {
    for (final entry in installedEntries) entry.id: entry.version,
  };
}

/// Result of publishing one or more local Songbook collections into a single
/// hostable catalog feed (`manifest.json` + `.zsongs` archives).
@immutable
class PublishedMultiFeedResult {
  final List<File> songbookFiles;
  final File manifestFile;
  final Map<String, String> sha256ByEntryId;
  final int totalSizeBytes;

  const PublishedMultiFeedResult({
    required this.songbookFiles,
    required this.manifestFile,
    required this.sha256ByEntryId,
    required this.totalSizeBytes,
  });
}
