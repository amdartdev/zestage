/// Centralized application branding and identity configuration.
///
/// Official Project Name: Zestage
abstract final class AppBranding {
  /// Indicates whether the current app name is a temporary development placeholder.
  static const bool isPlaceholderName = false;

  /// Primary display name shown in window titles, headers, and about dialogs.
  static const String displayName = 'Zestage';

  /// Subtitle / badge text in the studio header.
  static const String codenameBadge = 'LIVE PRESENTATION STUDIO';

  /// Full window title for the main Operator Studio window.
  static String get studioWindowTitle => isPlaceholderName
      ? '$displayName Studio (Development)'
      : '$displayName Studio';

  /// Full window title for the secondary Projector Output window.
  static String get projectorWindowTitle =>
      '$displayName - Live Projector Output';

  /// Default NDI broadcast source name visible on the local network (OBS / vMix).
  static const String ndiSourceName = 'Zestage (Live Output)';

  /// Default NDI lower-thirds source name with alpha channel.
  static const String ndiLowerThirdsSourceName = 'Zestage (Lower-Thirds RGBA)';

  /// Local SQLite database filename.
  static const String databaseFileName = 'zestage_library.db';

  /// Semantic version string.
  static const String version = '1.0.0-beta.1';
}
