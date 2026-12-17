import 'package:material_ui/material_ui.dart';

abstract final class StudioTypography {
  static const telemetry = TextStyle(
    fontFamily: 'JetBrains Mono',
    fontFamilyFallback: ['Cascadia Mono', 'Consolas'],
    fontFeatures: [FontFeature.tabularFigures()],
    fontSize: 11.5,
  );
}

abstract final class StudioSpacing {
  static const double xs = 4,
      sm = 8,
      bayGap = 10,
      md = 12,
      lg = 16,
      xl = 20,
      xxl = 24;
}

abstract final class StudioRadii {
  static const double xs = 5, sm = 7, md = 10, lg = 13, dock = 18, pill = 999;
}

abstract final class StudioMotion {
  static const fast = Duration(milliseconds: 140);
  static const fade = Duration(milliseconds: 200);
  static const marker = Duration(milliseconds: 240);
  static const curve = Cubic(0.22, 1, 0.36, 1);

  static Duration duration(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
}

abstract final class StudioProjectionColors {
  static const canvas = Color(0xFF070A10);
  static const logo = Color(0xFF0B0F17);
  static const text = Color(0xFFF5F7FA);
  static const header = Color(0xFFF5D587);
  static const footer = Color(0xD1F0F3F9);
  static const stroke = Color(0xE0070A10);
  static const marker = Color(0xF2E8A33D);
  static const markerInk = Color(0xFF120E07);
  static const gold = Color(0xFFF8D46B);
  static const cyan = Color(0xFF5CD0FA);
  static const obsPlate = Color(0xD90A0E16);
}

abstract final class StudioStageColors {
  static const ground = Color(0xFF080B10);
  static const bar = Color(0xFF0F141E);
  static const card = Color(0xFF141A27);
  static const border = Color(0x1AE8EEF8);
  static const primary = Color(0xFFF2F5F9);
  static const secondary = Color(0xFFC2CAD9);
  static const muted = Color(0xFF8D98B0);
}

/// Broadcast-grade dark studio palette and theme tokens from the
/// "Sanctuary Live Deck" design system (Zestage Studio).
abstract final class StudioColors {
  // Navigation rail & base surfaces
  static const Color rail = Color(0xFF0D1119);
  static const Color railHover = Color(0xFF1E2738);
  static const Color background = Color(0xFF0A0D12);
  static const Color panel = Color(0xFF11161F);
  static const Color subPanel = Color(0xFF0D1119);
  static const Color card = Color(0xFF171E2B);
  static const Color cardHover = Color(0xFF1E2738);
  static const Color elevated = Color(0xFF1C2434);

  // Structural borders & hairlines
  static const Color border = Color(0x14E8EEF8);
  static const Color borderLight = Color(0x0DE8EEF8);
  static const Color borderActive = Color(0x29E8EEF8);

  // Typography
  static const Color textPrimary = Color(0xFFEDF1F7);
  static const Color textSecondary = Color(0xFFB1BACB);
  static const Color textMuted = Color(0xFF8793A8);
  static const Color textDark = Color(0xFF141008);

  // Signal / Chromatic System (Electric Lime On-Air & Cue Highlights)
  static const Color lime = Color(0xFFE8A33D);
  static const Color limeDark = Color(0xFF141008);
  static const Color limeContainer = Color(0x21E8A33D);
  static const Color limeHover = Color(0xFFF0B454);
  static const Color standbyAccent = Color(0xFFF8D46B);
  static const Color emergencyRed = Color(0xFFEF4444);

  // Deep green accents & containers
  static const Color deepGreen = Color(0x21E8A33D);
  static const Color deepGreenBorder = Color(0x57E8A33D);
  static const Color bannerGreen = Color(0x2138BDF8);
  static const Color bannerGreenBorder = Color(0x5C38BDF8);

  // Stage preview radial gradient colors
  static const Color stageGradientCenter = Color(0xFF141A27);
  static const Color stageGradientMid = Color(0xFF0F141E);
  static const Color stageGradientOuter = Color(0xFF080B10);

  // Legacy compatibility mappings
  static const Color panelSurface = panel;
  static const Color cardSurface = card;
  static const Color elevatedSurface = elevated;
  static const Color borderSubtle = border;
  static const Color borderFocused = lime;
  static const Color liveProgramRed = emergencyRed;
  static const Color previewGreen = lime;
  static const Color accentAmber = Color(0xFFE8A33D);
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

  /// Retrieves the active [StudioPalette] from the widget tree's [Theme].
  static StudioPalette of(BuildContext context) => StudioPalette.of(context);
}

/// Broadcast-grade light studio palette and theme tokens from the
/// "Sanctuary Production" design system in Stitch.
abstract final class StudioLightColors {
  // Navigation rail & base surfaces
  // The dark rail is preserved as an anchor per the Stitch specification
  static const Color rail = Color(0xFFE4EAF2);
  static const Color railHover = Color(0xFFF0F4F9);
  static const Color background = Color(0xFFE8EBF1);
  static const Color panel = Color(0xFFF4F6FA);
  static const Color subPanel = Color(0xFFE4EAF2);
  static const Color card = Color(0xFFFCFDFE);
  static const Color cardHover = Color(0xFFF0F4F9);
  static const Color elevated = Color(0xFFFAFBFD);

  // Structural borders & hairlines
  static const Color border = Color(0x160F172A);
  static const Color borderLight = Color(0x0D0F172A);
  static const Color borderActive = Color(0x2E0F172A);

  // Typography
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF3D4A5C);
  static const Color textMuted = Color(0xFF57657A);
  static const Color textDark = Color(0xFFFCFDFE);

  // Signal / Chromatic System (Emerald On-Air & Cue Highlights)
  static const Color lime = Color(0xFFA85E0A);
  static const Color limeDark = Color(0xFFFCFDFE);
  static const Color limeContainer = Color(0x1AA85E0A);
  static const Color limeHover = Color(0xFF8E4E07);
  static const Color standbyAccent = Color(0xFFC67214);
  static const Color emergencyRed = Color(0xFFC82D2D);

  // Deep green accents & containers (light emerald tint)
  static const Color deepGreen = Color(0x1AA85E0A);
  static const Color deepGreenBorder = Color(0x47A85E0A);
  static const Color bannerGreen = Color(0x1A0B74A3);
  static const Color bannerGreenBorder = Color(0x4D0B74A3);

  // Stage preview radial gradient colors
  static const Color stageGradientCenter = Color(0xFF141A27);
  static const Color stageGradientMid = Color(0xFF0F141E);
  static const Color stageGradientOuter = Color(0xFF080B10);

  // Compatibility mappings
  static const Color panelSurface = panel;
  static const Color cardSurface = card;
  static const Color elevatedSurface = elevated;
  static const Color borderSubtle = border;
  static const Color borderFocused = lime;
  static const Color liveProgramRed = emergencyRed;
  static const Color previewGreen = lime;
  static const Color accentAmber = Color(0xFFA85E0A);
  static const Color accentCyan = Color(0xFF0B74A3);
  static const Color accentBlue = Color(0xFF2563EB);

  // Highlight ARGB presets for verse annotation
  static const int highlightGoldArgb = 0xD9F59E0B;
  static const int highlightLimeArgb = 0xCC22C55E;
  static const int highlightBlueArgb = 0xCC0284C7;
  static const int highlightEmeraldArgb = 0xCC059669;
  static const int textGoldArgb = 0xFFB45309;
  static const int textLimeArgb = 0xFF15803D;
  static const int textCyanArgb = 0xFF0369A1;
  static const int textCoralArgb = 0xFFE11D48;
}

/// Unified reactive palette contract provided via [ThemeExtension].
typedef StudioThemeColors = StudioPalette;

@immutable
class StudioPalette extends ThemeExtension<StudioPalette> {
  final Brightness brightness;
  final Color rail;
  final Color railHover;
  final Color background;
  final Color panel;
  final Color subPanel;
  final Color card;
  final Color cardHover;
  final Color elevated;
  final Color border;
  final Color borderLight;
  final Color borderActive;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textDark;
  final Color lime;
  final Color limeDark;
  final Color limeContainer;
  final Color limeHover;
  final Color standbyAccent;
  final Color emergencyRed;
  final Color deepGreen;
  final Color deepGreenBorder;
  final Color bannerGreen;
  final Color bannerGreenBorder;
  final Color stageGradientCenter;
  final Color stageGradientMid;
  final Color stageGradientOuter;
  final Color accentAmber;
  final Color accentCyan;
  final Color accentBlue;
  final Color selectedItemBg;

  const StudioPalette({
    required this.brightness,
    required this.rail,
    required this.railHover,
    required this.background,
    required this.panel,
    required this.subPanel,
    required this.card,
    required this.cardHover,
    required this.elevated,
    required this.border,
    required this.borderLight,
    required this.borderActive,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textDark,
    required this.lime,
    required this.limeDark,
    required this.limeContainer,
    required this.limeHover,
    required this.standbyAccent,
    required this.emergencyRed,
    required this.deepGreen,
    required this.deepGreenBorder,
    required this.bannerGreen,
    required this.bannerGreenBorder,
    required this.stageGradientCenter,
    required this.stageGradientMid,
    required this.stageGradientOuter,
    required this.accentAmber,
    required this.accentCyan,
    required this.accentBlue,
    required this.selectedItemBg,
  });

  bool get isDark => brightness == Brightness.dark;
  bool get isLight => brightness == Brightness.light;

  // Convenience and legacy alias getters
  Color get page => background;
  Color get surface => card;
  Color get accent => lime;
  Color get onAccent => limeDark;
  Color get accentSoft => deepGreen;
  Color get accentBorder => deepGreenBorder;
  Color get telemetry => accentCyan;
  Color get telemetrySoft => bannerGreen;
  Color get telemetryBorder => bannerGreenBorder;
  Color get live => emergencyRed;
  Color get liveControl =>
      isDark ? const Color(0xFFBA2B32) : const Color(0xFFAF272D);
  Color get onLive =>
      isDark ? const Color(0xFFFAF8F8) : const Color(0xFFFCFDFE);
  Color get liveSoft => live.withValues(alpha: 0.14);
  Color get liveBorder => live.withValues(alpha: 0.44);
  Color get liveSoftText =>
      isDark ? const Color(0xFFF88A8A) : const Color(0xFFB52323);
  Color get ok => isDark ? const Color(0xFF34C380) : const Color(0xFF1B7A4C);
  Color get okSoft =>
      isDark ? const Color(0x2434C380) : const Color(0x1A1B7A4C);
  Color get checkerA =>
      isDark ? const Color(0xFF171E2C) : const Color(0xFFCFD8E3);
  Color get checkerB =>
      isDark ? const Color(0xFF0E131D) : const Color(0xFFE4EAF2);

  Color get error => emergencyRed;
  Color get panelSurface => panel;
  Color get cardSurface => card;
  Color get elevatedSurface => elevated;
  Color get borderSubtle => border;
  Color get borderFocused => accentCyan;
  Color get liveProgramRed => emergencyRed;
  Color get previewGreen => lime;

  static const StudioPalette dark = StudioPalette(
    brightness: Brightness.dark,
    rail: StudioColors.rail,
    railHover: StudioColors.railHover,
    background: StudioColors.background,
    panel: StudioColors.panel,
    subPanel: StudioColors.subPanel,
    card: StudioColors.card,
    cardHover: StudioColors.cardHover,
    elevated: StudioColors.elevated,
    border: StudioColors.border,
    borderLight: StudioColors.borderLight,
    borderActive: StudioColors.borderActive,
    textPrimary: StudioColors.textPrimary,
    textSecondary: StudioColors.textSecondary,
    textMuted: StudioColors.textMuted,
    textDark: StudioColors.textDark,
    lime: StudioColors.lime,
    limeDark: StudioColors.limeDark,
    limeContainer: StudioColors.limeContainer,
    limeHover: StudioColors.limeHover,
    standbyAccent: StudioColors.standbyAccent,
    emergencyRed: StudioColors.emergencyRed,
    deepGreen: StudioColors.deepGreen,
    deepGreenBorder: StudioColors.deepGreenBorder,
    bannerGreen: StudioColors.bannerGreen,
    bannerGreenBorder: StudioColors.bannerGreenBorder,
    stageGradientCenter: StudioColors.stageGradientCenter,
    stageGradientMid: StudioColors.stageGradientMid,
    stageGradientOuter: StudioColors.stageGradientOuter,
    accentAmber: StudioColors.accentAmber,
    accentCyan: StudioColors.accentCyan,
    accentBlue: StudioColors.accentBlue,
    selectedItemBg: StudioColors.previewGreen,
  );

  static const StudioPalette light = StudioPalette(
    brightness: Brightness.light,
    rail: StudioLightColors.rail,
    railHover: StudioLightColors.railHover,
    background: StudioLightColors.background,
    panel: StudioLightColors.panel,
    subPanel: StudioLightColors.subPanel,
    card: StudioLightColors.card,
    cardHover: StudioLightColors.cardHover,
    elevated: StudioLightColors.elevated,
    border: StudioLightColors.border,
    borderLight: StudioLightColors.borderLight,
    borderActive: StudioLightColors.borderActive,
    textPrimary: StudioLightColors.textPrimary,
    textSecondary: StudioLightColors.textSecondary,
    textMuted: StudioLightColors.textMuted,
    textDark: StudioLightColors.textDark,
    lime: StudioLightColors.lime,
    limeDark: StudioLightColors.limeDark,
    limeContainer: StudioLightColors.limeContainer,
    limeHover: StudioLightColors.limeHover,
    standbyAccent: StudioLightColors.standbyAccent,
    emergencyRed: StudioLightColors.emergencyRed,
    deepGreen: StudioLightColors.deepGreen,
    deepGreenBorder: StudioLightColors.deepGreenBorder,
    bannerGreen: StudioLightColors.bannerGreen,
    bannerGreenBorder: StudioLightColors.bannerGreenBorder,
    stageGradientCenter: StudioLightColors.stageGradientCenter,
    stageGradientMid: StudioLightColors.stageGradientMid,
    stageGradientOuter: StudioLightColors.stageGradientOuter,
    accentAmber: StudioLightColors.accentAmber,
    accentCyan: StudioLightColors.accentCyan,
    accentBlue: StudioLightColors.accentBlue,
    selectedItemBg: StudioLightColors.bannerGreen,
  );

  static StudioPalette of(BuildContext context) {
    final ext = Theme.of(context).extension<StudioPalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.light ? light : dark;
  }

  @override
  StudioPalette copyWith({
    Brightness? brightness,
    Color? rail,
    Color? railHover,
    Color? background,
    Color? panel,
    Color? subPanel,
    Color? card,
    Color? cardHover,
    Color? elevated,
    Color? border,
    Color? borderLight,
    Color? borderActive,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textDark,
    Color? lime,
    Color? limeDark,
    Color? limeContainer,
    Color? limeHover,
    Color? standbyAccent,
    Color? emergencyRed,
    Color? deepGreen,
    Color? deepGreenBorder,
    Color? bannerGreen,
    Color? bannerGreenBorder,
    Color? stageGradientCenter,
    Color? stageGradientMid,
    Color? stageGradientOuter,
    Color? accentAmber,
    Color? accentCyan,
    Color? accentBlue,
    Color? selectedItemBg,
  }) {
    return StudioPalette(
      brightness: brightness ?? this.brightness,
      rail: rail ?? this.rail,
      railHover: railHover ?? this.railHover,
      background: background ?? this.background,
      panel: panel ?? this.panel,
      subPanel: subPanel ?? this.subPanel,
      card: card ?? this.card,
      cardHover: cardHover ?? this.cardHover,
      elevated: elevated ?? this.elevated,
      border: border ?? this.border,
      borderLight: borderLight ?? this.borderLight,
      borderActive: borderActive ?? this.borderActive,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      textDark: textDark ?? this.textDark,
      lime: lime ?? this.lime,
      limeDark: limeDark ?? this.limeDark,
      limeContainer: limeContainer ?? this.limeContainer,
      limeHover: limeHover ?? this.limeHover,
      standbyAccent: standbyAccent ?? this.standbyAccent,
      emergencyRed: emergencyRed ?? this.emergencyRed,
      deepGreen: deepGreen ?? this.deepGreen,
      deepGreenBorder: deepGreenBorder ?? this.deepGreenBorder,
      bannerGreen: bannerGreen ?? this.bannerGreen,
      bannerGreenBorder: bannerGreenBorder ?? this.bannerGreenBorder,
      stageGradientCenter: stageGradientCenter ?? this.stageGradientCenter,
      stageGradientMid: stageGradientMid ?? this.stageGradientMid,
      stageGradientOuter: stageGradientOuter ?? this.stageGradientOuter,
      accentAmber: accentAmber ?? this.accentAmber,
      accentCyan: accentCyan ?? this.accentCyan,
      accentBlue: accentBlue ?? this.accentBlue,
      selectedItemBg: selectedItemBg ?? this.selectedItemBg,
    );
  }

  @override
  StudioPalette lerp(ThemeExtension<StudioPalette>? other, double t) {
    if (other is! StudioPalette) return this;
    return StudioPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      rail: Color.lerp(rail, other.rail, t) ?? rail,
      railHover: Color.lerp(railHover, other.railHover, t) ?? railHover,
      background: Color.lerp(background, other.background, t) ?? background,
      panel: Color.lerp(panel, other.panel, t) ?? panel,
      subPanel: Color.lerp(subPanel, other.subPanel, t) ?? subPanel,
      card: Color.lerp(card, other.card, t) ?? card,
      cardHover: Color.lerp(cardHover, other.cardHover, t) ?? cardHover,
      elevated: Color.lerp(elevated, other.elevated, t) ?? elevated,
      border: Color.lerp(border, other.border, t) ?? border,
      borderLight: Color.lerp(borderLight, other.borderLight, t) ?? borderLight,
      borderActive:
          Color.lerp(borderActive, other.borderActive, t) ?? borderActive,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      textDark: Color.lerp(textDark, other.textDark, t) ?? textDark,
      lime: Color.lerp(lime, other.lime, t) ?? lime,
      limeDark: Color.lerp(limeDark, other.limeDark, t) ?? limeDark,
      limeContainer:
          Color.lerp(limeContainer, other.limeContainer, t) ?? limeContainer,
      limeHover: Color.lerp(limeHover, other.limeHover, t) ?? limeHover,
      standbyAccent:
          Color.lerp(standbyAccent, other.standbyAccent, t) ?? standbyAccent,
      emergencyRed:
          Color.lerp(emergencyRed, other.emergencyRed, t) ?? emergencyRed,
      deepGreen: Color.lerp(deepGreen, other.deepGreen, t) ?? deepGreen,
      deepGreenBorder:
          Color.lerp(deepGreenBorder, other.deepGreenBorder, t) ??
          deepGreenBorder,
      bannerGreen: Color.lerp(bannerGreen, other.bannerGreen, t) ?? bannerGreen,
      bannerGreenBorder:
          Color.lerp(bannerGreenBorder, other.bannerGreenBorder, t) ??
          bannerGreenBorder,
      stageGradientCenter:
          Color.lerp(stageGradientCenter, other.stageGradientCenter, t) ??
          stageGradientCenter,
      stageGradientMid:
          Color.lerp(stageGradientMid, other.stageGradientMid, t) ??
          stageGradientMid,
      stageGradientOuter:
          Color.lerp(stageGradientOuter, other.stageGradientOuter, t) ??
          stageGradientOuter,
      accentAmber: Color.lerp(accentAmber, other.accentAmber, t) ?? accentAmber,
      accentCyan: Color.lerp(accentCyan, other.accentCyan, t) ?? accentCyan,
      accentBlue: Color.lerp(accentBlue, other.accentBlue, t) ?? accentBlue,
      selectedItemBg:
          Color.lerp(selectedItemBg, other.selectedItemBg, t) ?? selectedItemBg,
    );
  }
}

extension StudioThemeContextX on BuildContext {
  StudioPalette get studioColors => StudioPalette.of(this);
  StudioPalette get studioPalette => StudioPalette.of(this);
}

abstract final class StudioTheme {
  static TextTheme ofTypography(BuildContext context) =>
      Theme.of(context).textTheme;

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: StudioColors.background,
      colorScheme: const ColorScheme.dark(
        surface: StudioColors.panel,
        primary: StudioColors.lime,
        secondary: StudioColors.standbyAccent,
        onPrimary: StudioColors.limeDark,
        error: StudioColors.emergencyRed,
        onSurface: StudioColors.textPrimary,
      ),
      dividerColor: StudioColors.border,
      cardColor: StudioColors.card,
      canvasColor: StudioColors.panel,
      dialogTheme: const DialogThemeData(backgroundColor: StudioColors.panel),
      popupMenuTheme: const PopupMenuThemeData(color: StudioColors.card),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: StudioColors.lime.withValues(alpha: 0.35),
        selectionHandleColor: StudioColors.lime,
        cursorColor: StudioColors.lime,
      ),
      fontFamily: 'Geist',
      fontFamilyFallback: const ['Segoe UI', 'Arial'],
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
          fontSize: 14,
          height: 1.5,
        ),
        bodySmall: TextStyle(color: StudioColors.textSecondary, fontSize: 11.5),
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
      extensions: const [StudioPalette.dark],
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: StudioLightColors.background,
      colorScheme: const ColorScheme.light(
        surface: StudioLightColors.panel,
        primary: StudioLightColors.lime,
        secondary: StudioLightColors.standbyAccent,
        error: StudioLightColors.emergencyRed,
        onSurface: StudioLightColors.textPrimary,
        onPrimary: Colors.white,
      ),
      dividerColor: StudioLightColors.border,
      cardColor: StudioLightColors.card,
      canvasColor: StudioLightColors.panel,
      dialogTheme: const DialogThemeData(
        backgroundColor: StudioLightColors.panel,
      ),
      popupMenuTheme: const PopupMenuThemeData(color: StudioLightColors.card),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: StudioLightColors.lime.withValues(alpha: 0.35),
        selectionHandleColor: StudioLightColors.lime,
        cursorColor: StudioLightColors.lime,
      ),
      fontFamily: 'Geist',
      fontFamilyFallback: const ['Segoe UI', 'Arial'],
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: StudioLightColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.02,
        ),
        titleMedium: TextStyle(
          color: StudioLightColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyMedium: TextStyle(
          color: StudioLightColors.textPrimary,
          fontSize: 14,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          color: StudioLightColors.textSecondary,
          fontSize: 11.5,
        ),
        labelSmall: TextStyle(
          color: StudioLightColors.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
      iconTheme: const IconThemeData(
        color: StudioLightColors.textSecondary,
        size: 18,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: StudioLightColors.textPrimary,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioLightColors.borderLight),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 11.5),
      ),
      extensions: const [StudioPalette.light],
    );
  }
}
