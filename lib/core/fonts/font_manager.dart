import 'dart:io';
import 'package:flutter/foundation.dart';

/// Font classification category for studio typography.
enum FontCategory {
  serif,
  sansSerif,
  display,
  monospace,
}

/// Metadata describing a font family available for broadcast projection.
@immutable
class StudioFontInfo {
  final String family;
  final String displayName;
  final FontCategory category;
  final bool isSystemFont;

  const StudioFontInfo({
    required this.family,
    required this.displayName,
    this.category = FontCategory.sansSerif,
    this.isSystemFont = false,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StudioFontInfo &&
          runtimeType == other.runtimeType &&
          family.toLowerCase() == other.family.toLowerCase();

  @override
  int get hashCode => family.toLowerCase().hashCode;
}

/// Discovery and catalog service for broadcast typography fonts.
///
/// Provides church-standard curated fonts alongside automatic discovery
/// of system-installed fonts across Windows, macOS, and Linux.
class FontManager {
  static final FontManager _instance = FontManager._internal();
  factory FontManager() => _instance;
  FontManager._internal();

  /// Curated broadcast fonts optimized for projection legibility.
  static const List<StudioFontInfo> curatedFonts = [
    // Serif
    StudioFontInfo(
      family: 'Cormorant Garamond',
      displayName: 'Cormorant Garamond (Serif)',
      category: FontCategory.serif,
    ),
    StudioFontInfo(
      family: 'Georgia',
      displayName: 'Georgia (Serif)',
      category: FontCategory.serif,
    ),
    StudioFontInfo(
      family: 'Cambria',
      displayName: 'Cambria (Serif)',
      category: FontCategory.serif,
    ),
    StudioFontInfo(
      family: 'Times New Roman',
      displayName: 'Times New Roman (Serif)',
      category: FontCategory.serif,
    ),
    StudioFontInfo(
      family: 'Palatino Linotype',
      displayName: 'Palatino Linotype (Serif)',
      category: FontCategory.serif,
    ),

    // Sans-Serif
    StudioFontInfo(
      family: 'Inter',
      displayName: 'Inter (Sans)',
      category: FontCategory.sansSerif,
    ),
    StudioFontInfo(
      family: 'Segoe UI',
      displayName: 'Segoe UI (Sans)',
      category: FontCategory.sansSerif,
    ),
    StudioFontInfo(
      family: 'Calibri',
      displayName: 'Calibri (Sans)',
      category: FontCategory.sansSerif,
    ),
    StudioFontInfo(
      family: 'Arial',
      displayName: 'Arial (Sans)',
      category: FontCategory.sansSerif,
    ),
    StudioFontInfo(
      family: 'Trebuchet MS',
      displayName: 'Trebuchet MS (Sans)',
      category: FontCategory.sansSerif,
    ),
    StudioFontInfo(
      family: 'Space Grotesk',
      displayName: 'Space Grotesk (Modern)',
      category: FontCategory.sansSerif,
    ),

    // Display / Bold
    StudioFontInfo(
      family: 'Impact',
      displayName: 'Impact (Display)',
      category: FontCategory.display,
    ),
    StudioFontInfo(
      family: 'Century Gothic',
      displayName: 'Century Gothic (Display)',
      category: FontCategory.display,
    ),
    StudioFontInfo(
      family: 'Franklin Gothic Medium',
      displayName: 'Franklin Gothic Medium (Display)',
      category: FontCategory.display,
    ),

    // Monospace
    StudioFontInfo(
      family: 'JetBrains Mono',
      displayName: 'JetBrains Mono (Mono)',
      category: FontCategory.monospace,
    ),
    StudioFontInfo(
      family: 'Consolas',
      displayName: 'Consolas (Mono)',
      category: FontCategory.monospace,
    ),
  ];

  static const String defaultFontFamily = 'Inter';

  List<StudioFontInfo>? _discoveredFonts;
  bool _isDiscovering = false;

  /// Returns all available fonts (curated + discovered system fonts).
  List<StudioFontInfo> get availableFonts {
    if (_discoveredFonts == null || _discoveredFonts!.isEmpty) {
      return curatedFonts;
    }
    return _discoveredFonts!;
  }

  /// Returns fonts filtered by their typography category.
  List<StudioFontInfo> fontsByCategory(FontCategory category) {
    return availableFonts.where((f) => f.category == category).toList();
  }

  /// Finds font info by family name or falls back to the default font.
  StudioFontInfo getFontOrDefault(String family) {
    final lower = family.toLowerCase();
    for (final font in availableFonts) {
      if (font.family.toLowerCase() == lower) {
        return font;
      }
    }
    return availableFonts.firstWhere(
      (f) => f.family.toLowerCase() == defaultFontFamily.toLowerCase(),
      orElse: () => curatedFonts.first,
    );
  }

  /// Checks if a given font family is part of the curated collection.
  bool isCuratedFont(String family) {
    final lower = family.toLowerCase();
    return curatedFonts.any((f) => f.family.toLowerCase() == lower);
  }

  /// Initializes font discovery in the background.
  Future<void> initialize() async {
    if (_discoveredFonts != null || _isDiscovering) return;
    _isDiscovering = true;
    try {
      final systemFonts = await _scanSystemFonts();
      final combined = <String, StudioFontInfo>{};

      // Add curated first
      for (final f in curatedFonts) {
        combined[f.family.toLowerCase()] = f;
      }

      // Merge discovered system fonts
      for (final sf in systemFonts) {
        final key = sf.family.toLowerCase();
        if (!combined.containsKey(key)) {
          combined[key] = sf;
        }
      }

      final list = combined.values.toList()
        ..sort((a, b) {
          // Curated first, then alphabetical
          if (!a.isSystemFont && b.isSystemFont) return -1;
          if (a.isSystemFont && !b.isSystemFont) return 1;
          return a.displayName.compareTo(b.displayName);
        });

      _discoveredFonts = List.unmodifiable(list);
    } catch (e) {
      debugPrint('Warning: Font discovery encountered error: $e');
      _discoveredFonts = curatedFonts;
    } finally {
      _isDiscovering = false;
    }
  }

  /// Scans desktop host OS for installed font families.
  Future<List<StudioFontInfo>> _scanSystemFonts() async {
    if (kIsWeb) return const [];

    final fonts = <StudioFontInfo>[];
    final seen = <String>{};

    void addFont(String name) {
      final clean = _cleanFontFamilyName(name);
      if (clean.isNotEmpty && !seen.contains(clean.toLowerCase())) {
        seen.add(clean.toLowerCase());
        fonts.add(
          StudioFontInfo(
            family: clean,
            displayName: clean,
            category: FontCategory.sansSerif,
            isSystemFont: true,
          ),
        );
      }
    }

    if (Platform.isWindows) {
      try {
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          'Get-ItemProperty "HKLM:\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" | Get-Member -MemberType NoteProperty | ForEach-Object { \$_.Name }',
        ]);
        if (result.exitCode == 0 && result.stdout is String) {
          final lines = (result.stdout as String).split(RegExp(r'[\r\n]+'));
          for (final line in lines) {
            addFont(line);
          }
        }
      } catch (_) {
        // Fallback: standard Windows fallback list
      }
    } else if (Platform.isMacOS) {
      try {
        final dirs = [
          Directory('/System/Library/Fonts'),
          Directory('/Library/Fonts'),
        ];
        for (final dir in dirs) {
          if (dir.existsSync()) {
            for (final entity in dir.listSync()) {
              if (entity is File) {
                final name = entity.uri.pathSegments.last.split('.').first;
                addFont(name);
              }
            }
          }
        }
      } catch (_) {}
    } else if (Platform.isLinux) {
      try {
        final result = await Process.run('fc-list', [':', 'family']);
        if (result.exitCode == 0 && result.stdout is String) {
          final lines = (result.stdout as String).split('\n');
          for (final line in lines) {
            for (final part in line.split(',')) {
              addFont(part);
            }
          }
        }
      } catch (_) {}
    }

    return fonts;
  }

  /// Strips TrueType/OpenType descriptors and weights to isolate the family name.
  static String _cleanFontFamilyName(String raw) {
    var name = raw.trim();
    // Remove registry suffixes like " (TrueType)", " (OpenType)"
    name = name.replaceAll(RegExp(r'\s*\((TrueType|OpenType)\)', caseSensitive: false), '');
    // Remove style suffixes like " Bold", " Italic", " Regular"
    name = name.replaceAll(RegExp(r'\s+(Bold|Italic|Regular|Bold Italic|Light|Light Italic|Medium|SemiBold|Black|ExtraBold)$', caseSensitive: false), '');
    return name.trim();
  }
}

