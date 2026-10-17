import 'package:flutter/material.dart';

/// Broadcast-grade dark studio palette and theme tokens.
///
/// Designed for low-light church media booths: deep neutral slate surfaces,
/// crisp 1px structural borders, high-contrast readable typography, and
/// semantic live/preview status indicators.
abstract final class StudioColors {
  // Base surfaces (Dark neutral carbon/slate — no washed-out grays)
  static const Color background = Color(0xFF0B0E14);
  static const Color panelSurface = Color(0xFF111621);
  static const Color cardSurface = Color(0xFF171E2C);
  static const Color elevatedSurface = Color(0xFF1F293A);
  static const Color borderSubtle = Color(0xFF263145);
  static const Color borderFocused = Color(0xFF3B82F6);

  // Typography
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFF9CA3AF);
  static const Color textMuted = Color(0xFF6B7280);

  // Broadcast status accents
  static const Color liveProgramRed = Color(0xFFEF4444);
  static const Color previewGreen = Color(0xFF10B981);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentBlue = Color(0xFF3B82F6);
  static const Color accentCyan = Color(0xFF38BDF8);

  // Preset live scripture highlight colors
  static const int highlightGoldArgb = 0xD9F59E0B;
  static const int highlightBlueArgb = 0xCC0284C7;
  static const int highlightEmeraldArgb = 0xCC059669;
  static const int textGoldArgb = 0xFFFDE047;
  static const int textCyanArgb = 0xFF38BDF8;
  static const int textCoralArgb = 0xFFFB7185;
}

abstract final class StudioTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: StudioColors.background,
      colorScheme: const ColorScheme.dark(
        surface: StudioColors.panelSurface,
        primary: StudioColors.accentBlue,
        secondary: StudioColors.accentAmber,
        error: StudioColors.liveProgramRed,
      ),
      dividerColor: StudioColors.borderSubtle,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textTheme: const TextTheme(
        titleMedium: TextStyle(
          color: StudioColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyMedium: TextStyle(
          color: StudioColors.textPrimary,
          fontSize: 13,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          color: StudioColors.textSecondary,
          fontSize: 11.5,
        ),
      ),
      iconTheme: const IconThemeData(
        color: StudioColors.textSecondary,
        size: 18,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: StudioColors.elevatedSurface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioColors.borderSubtle),
        ),
        textStyle: const TextStyle(
          color: StudioColors.textPrimary,
          fontSize: 11.5,
        ),
      ),
    );
  }
}
