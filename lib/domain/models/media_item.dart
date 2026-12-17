import 'package:material_ui/material_ui.dart';
import 'projection_slide.dart';
import 'service_playlist.dart';

/// Supported types for uploaded media assets.
enum MediaType {
  image,
  video,
}

/// Represents an image or video asset uploaded into the Zestage media library.
@immutable
class UploadedMediaItem {
  final String id;
  final String name;
  final String filePath;
  final MediaType mediaType;
  final int fileSizeBytes;
  final DateTime createdAt;

  const UploadedMediaItem({
    required this.id,
    required this.name,
    required this.filePath,
    required this.mediaType,
    required this.fileSizeBytes,
    required this.createdAt,
  });

  /// True if this asset is a static or animated image.
  bool get isImage => mediaType == MediaType.image;

  /// True if this asset is a video loop.
  bool get isVideo => mediaType == MediaType.video;

  /// Formatted human-readable file size (e.g., "4.2 MB", "850 KB").
  String get formattedFileSize {
    if (fileSizeBytes <= 0) return '0 B';
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      final kb = (fileSizeBytes / 1024).toStringAsFixed(1);
      return '$kb KB';
    }
    final mb = (fileSizeBytes / (1024 * 1024)).toStringAsFixed(1);
    return '$mb MB';
  }

  /// Converts this media item into a renderable [BackgroundSpec].
  BackgroundSpec toBackgroundSpec() {
    return BackgroundSpec(
      type: isImage ? BackgroundType.imageFile : BackgroundType.videoLoop,
      presetIdOrPath: filePath,
      primaryColor: const Color(0xFF0F172A),
      secondaryColor: const Color(0xFF1E1B4B),
    );
  }

  /// Creates a ready-to-present [PlaylistItem] for this media asset.
  PlaylistItem toPlaylistItem() {
    final background = toBackgroundSpec();
    final slide = ProjectionSlide(
      id: 'media_slide_${id}_0',
      category: SlideCategory.custom,
      header: name,
      body: '',
      footer: '',
      background: background,
    );

    return PlaylistItem(
      id: 'item_media_$id',
      category: SlideCategory.custom,
      title: name,
      subtitle: isVideo ? 'Video Loop' : 'Image Asset',
      slides: [slide],
    );
  }

  UploadedMediaItem copyWith({
    String? id,
    String? name,
    String? filePath,
    MediaType? mediaType,
    int? fileSizeBytes,
    DateTime? createdAt,
  }) {
    return UploadedMediaItem(
      id: id ?? this.id,
      name: name ?? this.name,
      filePath: filePath ?? this.filePath,
      mediaType: mediaType ?? this.mediaType,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'file_path': filePath,
        'media_type': mediaType.name,
        'file_size': fileSizeBytes,
        'created_at': createdAt.toIso8601String(),
      };

  factory UploadedMediaItem.fromJson(Map<String, dynamic> json) {
    return UploadedMediaItem(
      id: json['id'] as String,
      name: json['name'] as String,
      filePath: json['file_path'] as String,
      mediaType: (json['media_type'] as String?) == 'video'
          ? MediaType.video
          : MediaType.image,
      fileSizeBytes: (json['file_size'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
