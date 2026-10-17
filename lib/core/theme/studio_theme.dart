import 'package:flutter/material.dart';

/// Broadcast-grade dark studio palette and theme tokens from the
/// "Sanctuary Live Deck" design system (Zestage Studio).
abstract final class StudioColors {
  // Navigation rail & base surfaces
  static const Color rail = Color(0xFF080C11);
  static const Color railHover = Color(0xFF111822);
  static const Color background = Color(0xFF0D131A);
  static const Color panel = Color(0xFF111822);
  static const Color subPanel = Color(0xFF0E151E);
  static const Color card = Color(0xFF161F2C);
  static const Color cardHover = Color(0xFF182330);
  static const Color elevated = Color(0xFF223143);

  // Structural borders & hairlines
  static const Color border = Color(0xFF1E293B);
  static const Color borderLight = Color(0xFF243042);
  static const Color borderActive = Color(0xFF3B495A);

  // Typography
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textDark = Color(0xFF003915);

  // Signal / Chromatic System (Electric Lime On-Air & Cue Highlights)
  static const Color lime = Color(0xFF4BE277);
  static const Color limeDark = Color(0xFF003915);
  static const Color limeContainer = Color(0xFF22C55E);
  static const Color limeHover = Color(0xFF3CD368);
  static const Color standbyAccent = Color(0xFF84CC16);
  static const Color emergencyRed = Color(0xFFEF4444);

  // Deep green accents & containers
  static const Color deepGreen = Color(0xFF12281C);
  static const Color deepGreenBorder = Color(0xFF1D412D);
  static const Color bannerGreen = Color(0xFF14281E);
  static const Color bannerGreenBorder = Color(0xFF1E4830);

  // Stage preview radial gradient colors
  static const Color stageGradientCenter = Color(0xFF0D3B24);
  static const Color stageGradientMid = Color(0xFF082417);
  static const Color stageGradientOuter = Color(0xFF04120B);

  // Legacy compatibility mappings
  static const Color panelSurface = panel;
  static const Color cardSurface = card;
  static const Color elevatedSurface = elevated;
  static const Color borderSubtle = border;
  static const Color borderFocused = lime;
  static const Color liveProgramRed = emergencyRed;
  static const Color previewGreen = lime;
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentCyan = Color(0xFF38BDF8);
  static const Color accentBlue = Color(0xFF3B82F6);

  // Highlight ARGB presets for verse annotation
  static const int highlightGoldArgb = 0xD9F59E0B;
  static const int highlightLimeArgb = 0xCC4BE277;
  static const int highlightBlueArgb = 0xCC0284C7;
  static const int highlightEmeraldArgb = 0xCC059669;
  static const int textGoldArgb = 0xFFFDE047;
  static const int textLimeArgb = 0xFF4BE277;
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
        surface: StudioColors.panel,
        primary: StudioColors.lime,
        secondary: StudioColors.standbyAccent,
        error: StudioColors.emergencyRed,
        onSurface: StudioColors.textPrimary,
      ),
      dividerColor: StudioColors.border,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: StudioColors.lime.withValues(alpha: 0.35),
        selectionHandleColor: StudioColors.lime,
        cursorColor: StudioColors.lime,
      ),
      fontFamily: 'Inter',
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: StudioColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.02,
        ),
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
        labelSmall: TextStyle(
          color: StudioColors.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
      iconTheme: const IconThemeData(
        color: StudioColors.textSecondary,
        size: 18,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: StudioColors.elevated,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioColors.borderLight),
        ),
        textStyle: const TextStyle(
          color: StudioColors.textPrimary,
          fontSize: 11.5,
        ),
      ),
    );
  }
}

