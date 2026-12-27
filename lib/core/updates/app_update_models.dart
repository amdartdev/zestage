import 'package:flutter/foundation.dart';

/// Parsed semantic version (`major.minor.patch` with optional pre-release tag).
@immutable
class SemanticVersion implements Comparable<SemanticVersion> {
  final int major;
  final int minor;
  final int patch;
  final String? preRelease;

  const SemanticVersion(
    this.major,
    this.minor,
    this.patch, {
    this.preRelease,
  });

  static SemanticVersion? tryParse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final withoutBuild = cleaned.split('+').first;
    final match = RegExp(
      r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$',
    ).firstMatch(withoutBuild);
    if (match == null) return null;
    return SemanticVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      preRelease: match.group(4),
    );
  }

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // Stable release (preRelease == null) is always newer than a pre-release
    // of the same major.minor.patch.
    if (preRelease == null && other.preRelease == null) return 0;
    if (preRelease == null) return 1;
    if (other.preRelease == null) return -1;
    return preRelease!.compareTo(other.preRelease!);
  }

  bool operator >(SemanticVersion other) => compareTo(other) > 0;
  bool operator <(SemanticVersion other) => compareTo(other) < 0;
  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is SemanticVersion &&
      major == other.major &&
      minor == other.minor &&
      patch == other.patch &&
      preRelease == other.preRelease;

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() =>
      preRelease == null ? '$major.$minor.$patch' : '$major.$minor.$patch-$preRelease';
}

/// Downloadable binary or checksum asset attached to a GitHub Release.
@immutable
class ReleaseAsset {
  final String name;
  final Uri downloadUrl;
  final int sizeBytes;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });
}

/// Metadata for a published Zestage release on GitHub Releases.
@immutable
class AppReleaseInfo {
  final String tagName;
  final SemanticVersion version;
  final String title;
  final String releaseNotes;
  final Uri htmlUrl;
  final DateTime? publishedAt;
  final ReleaseAsset? windowsInstallerAsset;
  final ReleaseAsset? windowsPortableAsset;
  final ReleaseAsset? checksumAsset;

  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.htmlUrl,
    this.publishedAt,
    this.windowsInstallerAsset,
    this.windowsPortableAsset,
    this.checksumAsset,
  });

  ReleaseAsset? assetForWindows({required bool portableMode}) =>
      portableMode ? windowsPortableAsset : windowsInstallerAsset;

  static AppReleaseInfo? tryFromGitHubJson(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] as String?)?.trim() ?? '';
    final version = SemanticVersion.tryParse(tagName);
    if (version == null) return null;

    final htmlUrlRaw = (json['html_url'] as String?)?.trim() ?? '';
    final htmlUrl = Uri.tryParse(htmlUrlRaw);
    if (htmlUrl == null || !htmlUrl.hasScheme) return null;

    ReleaseAsset? installer;
    ReleaseAsset? portable;
    ReleaseAsset? checksums;

    final rawAssets = json['assets'];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is! Map<String, dynamic>) continue;
        final name = (item['name'] as String?)?.trim() ?? '';
        final urlRaw = (item['browser_download_url'] as String?)?.trim() ?? '';
        final url = Uri.tryParse(urlRaw);
        if (name.isEmpty || url == null || url.scheme != 'https') continue;
        final size = (item['size'] as num?)?.toInt() ?? 0;
        final asset = ReleaseAsset(
          name: name,
          downloadUrl: url,
          sizeBytes: size,
        );
        final lower = name.toLowerCase();
        if (lower.startsWith('zestagesetup-') && lower.endsWith('.exe')) {
          installer = asset;
        } else if (lower.startsWith('zestage-') &&
            lower.endsWith('-windows-portable.zip')) {
          portable = asset;
        } else if (lower == 'sha256sums.txt') {
          checksums = asset;
        }
      }
    }

    final title = (json['name'] as String?)?.trim();
    final body = (json['body'] as String?)?.trim() ?? '';
    final publishedRaw = json['published_at'] as String?;

    return AppReleaseInfo(
      tagName: tagName,
      version: version,
      title: (title != null && title.isNotEmpty) ? title : 'Zestage $tagName',
      releaseNotes: body,
      htmlUrl: htmlUrl,
      publishedAt: publishedRaw != null
          ? DateTime.tryParse(publishedRaw)?.toUtc()
          : null,
      windowsInstallerAsset: installer,
      windowsPortableAsset: portable,
      checksumAsset: checksums,
    );
  }
}

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  installing,
  error,
}

@immutable
class AppUpdateState {
  final UpdatePhase phase;
  final String currentVersion;
  final AppReleaseInfo? availableRelease;
  final double? downloadProgress;
  final int downloadedBytes;
  final int totalBytes;
  final String? errorMessage;
  final bool autoCheckEnabled;
  final String? skippedVersion;

  const AppUpdateState({
    required this.phase,
    required this.currentVersion,
    this.availableRelease,
    this.downloadProgress,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
    this.autoCheckEnabled = true,
    this.skippedVersion,
  });

  bool get hasUpdate => availableRelease != null;

  bool get isBusy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.verifying ||
      phase == UpdatePhase.installing;

  AppUpdateState copyWith({
    UpdatePhase? phase,
    String? currentVersion,
    AppReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    double? downloadProgress,
    bool clearDownloadProgress = false,
    int? downloadedBytes,
    int? totalBytes,
    String? errorMessage,
    bool clearErrorMessage = false,
    bool? autoCheckEnabled,
    String? skippedVersion,
    bool clearSkippedVersion = false,
  }) {
    return AppUpdateState(
      phase: phase ?? this.phase,
      currentVersion: currentVersion ?? this.currentVersion,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      downloadProgress: clearDownloadProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      skippedVersion: clearSkippedVersion
          ? null
          : (skippedVersion ?? this.skippedVersion),
    );
  }
}
