import '../../domain/models/bible_models.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/service_plan.dart';
import '../../domain/models/service_playlist.dart';
import '../database/bible_service.dart';

/// Information regarding a referenced Bible translation not currently installed on the local system.
class MissingTranslation {
  final String code;
  final BibleMetadata? metadata;
  final List<int> affectedItemIndices;

  const MissingTranslation({
    required this.code,
    this.metadata,
    this.affectedItemIndices = const [],
  });

  String get displayName => metadata?.name ?? code.toUpperCase();
  String get abbreviation => metadata?.abbreviation ?? code.toUpperCase();
}

/// Comprehensive report detailing missing assets detected within a service plan.
class MissingTranslationReport {
  final List<MissingTranslation> missingTranslations;
  final Set<int> affectedItemIndices;

  const MissingTranslationReport({
    this.missingTranslations = const [],
    this.affectedItemIndices = const {},
  });

  bool get hasMissing => missingTranslations.isNotEmpty;
}

/// Verifies asset integrity (Bible translations, media files) for service plans.
class ServicePlanAssetVerifier {
  const ServicePlanAssetVerifier();

  /// Scans a [ServicePlan] for referenced Bible translations and verifies whether
  /// they are installed locally in [BibleService].
  static MissingTranslationReport detectMissingTranslations(
    ServicePlan plan,
    BibleService bibleService,
  ) {
    return detectMissingTranslationsFromItems(plan.items, bibleService);
  }

  /// Scans a list of [PlaylistItem] for referenced Bible translations and verifies
  /// whether they are installed locally in [BibleService].
  static MissingTranslationReport detectMissingTranslationsFromItems(
    List<PlaylistItem> items,
    BibleService bibleService,
  ) {
    final installedCodes = <String>{};

    // 1. Gather all installed version IDs and abbreviations
    for (final v in bibleService.installedVersions) {
      installedCodes.add(v.id.toLowerCase());
      installedCodes.add(v.abbreviation.toLowerCase());
    }

    final catalog = bibleService.allCatalogVersions;
    for (final meta in catalog) {
      if (meta.isInstalled) {
        installedCodes.add(meta.id.toLowerCase());
        installedCodes.add(meta.abbreviation.toLowerCase());
      }
    }

    if (bibleService.database != null) {
      try {
        final dbInstalled = bibleService.database!.getInstalledBibles();
        for (final b in dbInstalled) {
          installedCodes.add(b.id.toLowerCase());
          installedCodes.add(b.abbreviation.toLowerCase());
        }
      } catch (_) {}
    }

    // 2. Map of missing code -> affected indices
    final missingMap = <String, List<int>>{};
    final affectedIndices = <int>{};

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      if (item.category != SlideCategory.bible) continue;

      final translationCode = extractTranslationCode(item);
      if (translationCode == null || translationCode.isEmpty) continue;

      final normalized = translationCode.toLowerCase();
      if (!installedCodes.contains(normalized)) {
        missingMap.putIfAbsent(normalized, () => []).add(i);
        affectedIndices.add(i);
      }
    }

    if (missingMap.isEmpty) {
      return const MissingTranslationReport();
    }

    // 3. Resolve metadata for each missing translation code
    final missingList = <MissingTranslation>[];
    for (final entry in missingMap.entries) {
      final codeLower = entry.key;
      BibleMetadata? resolvedMeta;

      for (final m in catalog) {
        if (m.id.toLowerCase() == codeLower ||
            m.abbreviation.toLowerCase() == codeLower) {
          resolvedMeta = m;
          break;
        }
      }

      missingList.add(
        MissingTranslation(
          code: entry.key,
          metadata: resolvedMeta,
          affectedItemIndices: entry.value,
        ),
      );
    }

    return MissingTranslationReport(
      missingTranslations: missingList,
      affectedItemIndices: affectedIndices,
    );
  }

  /// Extracts the Bible translation code or abbreviation referenced by a [PlaylistItem].
  static String? extractTranslationCode(PlaylistItem item) {
    if (item.category != SlideCategory.bible) return null;

    // A. Check slides footer
    for (final s in item.slides) {
      final footer = s.footer.trim();
      if (footer.isNotEmpty && footer.length <= 16) {
        return footer;
      }
    }

    // B. Check subtitle (e.g. "KJV • 2 verses" or "KJV")
    if (item.subtitle.isNotEmpty) {
      final part = item.subtitle.split('•').first.trim();
      if (part.isNotEmpty && part.length <= 16) {
        return part;
      }
    }

    // C. Check title (e.g. "John 3:16 (KJV)")
    final match = RegExp(r'\(([A-Za-z0-9_-]+)\)\s*$').firstMatch(item.title);
    if (match != null) {
      return match.group(1);
    }

    return null;
  }
}
