import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';

/// Reusable dashed drop-zone button to append songs, scripture, or media cues.
class AddPlaylistItemButton extends StatelessWidget {
  final VoidCallback onPressed;

  const AddPlaylistItemButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colors.borderLight,
              style: BorderStyle.solid,
            ),
          ),
          child: Center(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, size: 16, color: colors.lime),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Add item to agenda',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
