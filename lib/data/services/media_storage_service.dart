import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/media_item.dart';
import '../database/app_database.dart';

/// Service responsible for managing local image and video assets
/// uploaded into the Zestage media repository.
class MediaStorageService {
  final LibraryRepository repository;

  MediaStorageService({required this.repository});

  static const Set<String> supportedImageExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
    '.bmp',
    '.gif',
  };

  static const Set<String> supportedVideoExtensions = {
    '.mp4',
    '.mov',
    '.mkv',
    '.webm',
    '.avi',
  };

  /// Gets the dedicated local directory where uploaded media is stored.
  static Future<Directory> getMediaStorageDirectory() async {
    final appSupport = await getApplicationSupportDirectory();
    final mediaDir = Directory(p.join(appSupport.path, 'media'));
    if (!mediaDir.existsSync()) {
      mediaDir.createSync(recursive: true);
    }
    return mediaDir;
  }

  /// Prompts operator with a native file picker to upload one or more media files.
  Future<List<UploadedMediaItem>> pickAndUploadMedia() async {
    const typeGroup = XTypeGroup(
      label: 'Media (Images & Videos)',
      extensions: <String>[
        'png',
        'jpg',
        'jpeg',
        'webp',
        'bmp',
        'gif',
        'mp4',
        'mov',
        'mkv',
        'webm',
      ],
    );

    final files = await openFiles(
      acceptedTypeGroups: const <XTypeGroup>[typeGroup],
      confirmButtonText: 'Import to Library',
    );

    if (files.isEmpty) {
      return const [];
    }

    final uploaded = <UploadedMediaItem>[];
    for (final pickedFile in files) {
      final file = File(pickedFile.path);
      if (!file.existsSync()) continue;

      final item = await importMediaFile(file, originalName: pickedFile.name);
      uploaded.add(item);
    }

    return uploaded;
  }

  /// Copies [sourceFile] into the managed media storage directory and returns
  /// the destination path. Used for assets (such as lower-third plate images)
  /// that must live inside the application's managed media folder.
  static Future<String> copyIntoManagedStorage(
    File sourceFile, {
    String? originalName,
  }) async {
    final targetDir = await getMediaStorageDirectory();
    final name = originalName ?? p.basename(sourceFile.path);
    final ext = p.extension(sourceFile.path).toLowerCase();

    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final sanitizedBase = p
        .basenameWithoutExtension(name)
        .replaceAll(RegExp(r'[^\w\-_]'), '_');
    final uniqueFileName = '${sanitizedBase}_$timestamp$ext';
    final destinationPath = p.join(targetDir.path, uniqueFileName);

    await sourceFile.copy(destinationPath);
    return destinationPath;
  }

  /// Copies a local [sourceFile] into the application's media repository
  /// and persists its record in the database.
  Future<UploadedMediaItem> importMediaFile(
    File sourceFile, {
    String? originalName,
  }) async {
    final name = originalName ?? p.basename(sourceFile.path);
    final ext = p.extension(sourceFile.path).toLowerCase();

    final isVid = supportedVideoExtensions.contains(ext);
    final mediaType = isVid ? MediaType.video : MediaType.image;

    final destinationPath = await copyIntoManagedStorage(
      sourceFile,
      originalName: originalName,
    );
    final fileSize = await sourceFile.length();

    final item = UploadedMediaItem(
      id: 'media_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      filePath: destinationPath,
      mediaType: mediaType,
      fileSizeBytes: fileSize,
      createdAt: DateTime.now(),
    );

    repository.saveUploadedMedia(item);
    return item;
  }

  /// Deletes an uploaded media item both from SQLite and local disk storage.
  Future<void> deleteMedia(UploadedMediaItem item) async {
    repository.deleteUploadedMedia(item.id);
    try {
      final file = File(item.filePath);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore disk deletion errors if file was already moved or removed
    }
  }
}
