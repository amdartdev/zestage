import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';

/// Bottom dock status strip showing local SQLite library song and Bible counts.
/// Ensures single-line layout without horizontal RenderFlex overflow.
class SyncStatusFooter extends StatelessWidget {
  final int songCount;
  final int bibleCount;
  final int? totalItemCount;
  final String? statusText;

  const SyncStatusFooter({
    super.key,
    this.songCount = 0,
    this.bibleCount = 0,
    this.totalItemCount,
    this.statusText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final hasAnyContent =
        songCount > 0 || bibleCount > 0 || (totalItemCount ?? 0) > 0;

    final String label;
    if (statusText != null && totalItemCount != null) {
      label = '$totalItemCount items • $statusText';
    } else {
      final songLabel = '$songCount ${songCount == 1 ? 'song' : 'songs'}';
      final bibleLabel =
          '$bibleCount ${bibleCount == 1 ? 'Bible' : 'Bibles'} installed';
      label = '$songLabel • $bibleLabel';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.subPanel,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Icon(
            hasAnyContent ? Icons.storage_rounded : Icons.folder_open_rounded,
            size: 14,
            color: hasAnyContent ? colors.lime : colors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
