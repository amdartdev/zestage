import 'package:material_ui/material_ui.dart';
import '../../../core/shortcuts/shortcut_controller.dart';
import '../../../core/shortcuts/studio_action.dart';
import '../../../core/theme/studio_theme.dart';

/// Clean monospace keycap tag for displaying keyboard shortcuts (e.g., ⌘K, Space).
class KeyboardShortcutTag extends StatelessWidget {
  final String? shortcut;
  final StudioAction? action;
  final ShortcutController? controller;

  const KeyboardShortcutTag(
    String this.shortcut, {
    super.key,
    this.action,
    this.controller,
  });

  const KeyboardShortcutTag.forAction({
    super.key,
    required this.action,
    this.controller,
    String? fallback,
  }) : shortcut = fallback;

  @override
  Widget build(BuildContext context) {
    if (action != null && controller != null) {
      return ListenableBuilder(
        listenable: controller!,
        builder: (context, _) {
          final hint = controller!.getShortcutHint(action!);
          if (hint.isEmpty) return const SizedBox.shrink();
          return _buildKeycap(context, hint);
        },
      );
    }

    final display = shortcut ?? '';
    if (display.isEmpty) return const SizedBox.shrink();
    return _buildKeycap(context, display);
  }

  Widget _buildKeycap(BuildContext context, String display) {
    final colors = context.studioColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: colors.subPanel,
        borderRadius: BorderRadius.circular(StudioRadii.xs),
        border: Border.all(color: colors.borderActive, width: 1),
      ),
      child: Text(
        display,
        style: StudioTypography.telemetry.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: colors.textMuted,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
