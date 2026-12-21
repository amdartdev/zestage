import 'package:material_ui/material_ui.dart';

/// Self-contained visual theme for [CueEditorToolbar] and [CueEditorView].
///
/// Hosts can use [CueEditorTheme.dark], [CueEditorTheme.light],
/// [CueEditorTheme.fromColorScheme], or construct a custom theme directly
/// without coupling to any host-specific palette.
@immutable
class CueEditorTheme {
  const CueEditorTheme({
    required this.surface,
    required this.subPanel,
    required this.card,
    required this.cardHover,
    required this.border,
    required this.borderActive,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.accentBorder,
    required this.preview,
    required this.previewSoft,
    required this.live,
    required this.liveSoft,
    required this.liveSoftText,
    this.highlightGoldArgb = 0xFFFACC15,
    this.textGoldArgb = 0xFFFDE047,
    this.textCyanArgb = 0xFF38BDF8,
    this.cardRadius = 10.0,
    this.controlRadius = 6.0,
    this.spacingSm = 8.0,
    this.spacingMd = 12.0,
  });

  final Color surface;
  final Color subPanel;
  final Color card;
  final Color cardHover;
  final Color border;
  final Color borderActive;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color accentBorder;
  final Color preview;
  final Color previewSoft;
  final Color live;
  final Color liveSoft;
  final Color liveSoftText;

  final int highlightGoldArgb;
  final int textGoldArgb;
  final int textCyanArgb;

  final double cardRadius;
  final double controlRadius;
  final double spacingSm;
  final double spacingMd;

  factory CueEditorTheme.dark() => const CueEditorTheme(
    surface: Color(0xFF0E1117),
    subPanel: Color(0xFF141923),
    card: Color(0xFF181E2A),
    cardHover: Color(0xFF202838),
    border: Color(0xFF2A3242),
    borderActive: Color(0xFF3D495E),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFB8C0CC),
    textMuted: Color(0xFF7B8598),
    accent: Color(0xFFF59E0B),
    accentSoft: Color(0x26F59E0B),
    accentBorder: Color(0x66F59E0B),
    preview: Color(0xFF38BDF8),
    previewSoft: Color(0x2238BDF8),
    live: Color(0xFFEF4444),
    liveSoft: Color(0x26EF4444),
    liveSoftText: Color(0xFFFCA5A5),
  );

  factory CueEditorTheme.light() => const CueEditorTheme(
    surface: Color(0xFFF8FAFC),
    subPanel: Color(0xFFF1F5F9),
    card: Color(0xFFFFFFFF),
    cardHover: Color(0xFFF1F5F9),
    border: Color(0xFFE2E8F0),
    borderActive: Color(0xFFCBD5E1),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFFD97706),
    accentSoft: Color(0x1FD97706),
    accentBorder: Color(0x66D97706),
    preview: Color(0xFF0284C7),
    previewSoft: Color(0x1C0284C7),
    live: Color(0xFFDC2626),
    liveSoft: Color(0x1FDC2626),
    liveSoftText: Color(0xFFB91C1C),
  );

  factory CueEditorTheme.of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark
        ? CueEditorTheme.dark()
        : CueEditorTheme.light();
  }
}
