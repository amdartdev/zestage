import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/models/presentation_deck.dart';
import '../../domain/models/projection_slide.dart';

/// Service responsible for packaging [PresentationDeck] instances and their
/// referenced local media files into portable `.zdeck` zip archives,
/// and re-hydrating them on import.
class PresentationBundleService {
  /// Exports a [PresentationDeck] and any referenced local media into a `.zdeck` archive.
  static Future<File> exportZdeck(
    PresentationDeck deck, {
    required String targetPath,
  }) async {
    final archive = Archive();
    final assetManifestEntries = <Map<String, dynamic>>[];
    final updatedSlides = <ProjectionSlide>[];

    for (var i = 0; i < deck.slides.length; i++) {
      final slide = deck.slides[i];
      final bg = slide.background;

      if ((bg.type == BackgroundType.imageFile ||
              bg.type == BackgroundType.videoLoop) &&
          bg.presetIdOrPath != null &&
          bg.presetIdOrPath!.isNotEmpty) {
        final originalFile = File(bg.presetIdOrPath!);
        if (await originalFile.exists()) {
          final fileBytes = await originalFile.readAsBytes();
          final checksum = sha256.convert(fileBytes).toString();
          final ext = p.extension(originalFile.path);
          final bundleName = 'asset_${i}_${checksum.substring(0, 8)}$ext';
          final bundlePath = 'assets/media/$bundleName';

          archive.addFile(ArchiveFile(bundlePath, fileBytes.length, fileBytes));
          assetManifestEntries.add({
            'originalPath': originalFile.path,
            'bundlePath': bundlePath,
            'sha256': checksum,
          });

          updatedSlides.add(slide.copyWith(
            background: bg.copyWith(presetIdOrPath: bundlePath),
          ));
          continue;
        }
      }
      updatedSlides.add(slide);
    }

    // Also check defaultBackground if it references a local file
    BackgroundSpec? updatedDefaultBg = deck.defaultBackground;
    if (deck.defaultBackground != null) {
      final bg = deck.defaultBackground!;
      if ((bg.type == BackgroundType.imageFile ||
              bg.type == BackgroundType.videoLoop) &&
          bg.presetIdOrPath != null &&
          bg.presetIdOrPath!.isNotEmpty) {
        final originalFile = File(bg.presetIdOrPath!);
        if (await originalFile.exists()) {
          final fileBytes = await originalFile.readAsBytes();
          final checksum = sha256.convert(fileBytes).toString();
          final ext = p.extension(originalFile.path);
          final bundleName = 'default_bg_${checksum.substring(0, 8)}$ext';
          final bundlePath = 'assets/media/$bundleName';

          archive.addFile(ArchiveFile(bundlePath, fileBytes.length, fileBytes));
          assetManifestEntries.add({
            'originalPath': originalFile.path,
            'bundlePath': bundlePath,
            'sha256': checksum,
          });

          updatedDefaultBg = bg.copyWith(presetIdOrPath: bundlePath);
        }
      }
    }

    final deckForManifest = deck.copyWith(
      slides: updatedSlides,
      defaultBackground: updatedDefaultBg,
    );

    final manifestDoc = {
      'format': PresentationDeck.zdeckFormat,
      'version': 1,
      'exportedAt': DateTime.now().millisecondsSinceEpoch,
      'deck': deckForManifest.toJson(),
      'assets': assetManifestEntries,
    };

    final manifestBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(manifestDoc),
    );
    archive.addFile(ArchiveFile(
      PresentationDeck.manifestFileName,
      manifestBytes.length,
      manifestBytes,
    ));

    final zipData = ZipEncoder().encode(archive);

    final targetFile = File(targetPath);
    if (!targetFile.parent.existsSync()) {
      targetFile.parent.createSync(recursive: true);
    }
    await targetFile.writeAsBytes(zipData);
    return targetFile;
  }

  /// Imports a `.zdeck` archive, extracts media to local storage, and recreates the [PresentationDeck].
  static Future<PresentationDeck> importZdeck(
    File zdeckFile, {
    bool asCopy = true,
    Directory? storageDirectoryOverride,
  }) async {
    final rawBytes = await zdeckFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(rawBytes);

    final manifestEntry = archive.findFile(PresentationDeck.manifestFileName);
    if (manifestEntry == null) {
      throw const FormatException('Invalid .zdeck file: missing deck.json');
    }

    final manifestJson = jsonDecode(
      utf8.decode(manifestEntry.content as List<int>),
    ) as Map<String, dynamic>;

    if (manifestJson['format'] != PresentationDeck.zdeckFormat ||
        manifestJson['deck'] is! Map<String, dynamic>) {
      throw const FormatException('Unsupported or corrupt .zdeck format.');
    }

    final deckData = manifestJson['deck'] as Map<String, dynamic>;
    var deck = PresentationDeck.fromJson(deckData);

    // Resolve media storage directory
    Directory baseDir;
    if (storageDirectoryOverride != null) {
      baseDir = storageDirectoryOverride;
    } else {
      try {
        baseDir = await getApplicationSupportDirectory();
      } catch (_) {
        baseDir = Directory.systemTemp;
      }
    }

    final deckAssetsDir = Directory(
      p.join(baseDir.path, 'presentation_media', deck.id),
    );
    if (!deckAssetsDir.existsSync()) {
      deckAssetsDir.createSync(recursive: true);
    }

    final extractedMap = <String, String>{};
    for (final file in archive.files) {
      if (file.name == PresentationDeck.manifestFileName) continue;
      if (file.isFile) {
        final localTarget = File(p.join(deckAssetsDir.path, file.name));
        if (!localTarget.parent.existsSync()) {
          localTarget.parent.createSync(recursive: true);
        }
        await localTarget.writeAsBytes(file.content as List<int>);
        extractedMap[file.name] = localTarget.path;
      }
    }

    // Remap relative bundle paths back to physical disk paths
    final resolvedSlides = deck.slides.map((s) {
      final bg = s.background;
      if (bg.presetIdOrPath != null &&
          extractedMap.containsKey(bg.presetIdOrPath)) {
        return s.copyWith(
          background:
              bg.copyWith(presetIdOrPath: extractedMap[bg.presetIdOrPath]),
        );
      }
      return s;
    }).toList();

    BackgroundSpec? resolvedDefaultBg = deck.defaultBackground;
    if (deck.defaultBackground != null) {
      final bg = deck.defaultBackground!;
      if (bg.presetIdOrPath != null &&
          extractedMap.containsKey(bg.presetIdOrPath)) {
        resolvedDefaultBg =
            bg.copyWith(presetIdOrPath: extractedMap[bg.presetIdOrPath]);
      }
    }

    deck = deck.copyWith(
      slides: resolvedSlides,
      defaultBackground: resolvedDefaultBg,
    );

    if (asCopy) {
      final now = DateTime.now();
      return deck.copyWith(
        id: 'deck_${now.microsecondsSinceEpoch}',
        title: '${deck.title} (Imported)',
        createdAt: now,
        updatedAt: now,
      );
    }
    return deck;
  }
}
