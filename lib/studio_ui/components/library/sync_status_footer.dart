import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';

/// Bottom dock status strip showing catalog item count and cloud sync state.
/// Ensures single-line layout without horizontal RenderFlex overflow.
class SyncStatusFooter extends StatelessWidget {
  final int totalItemCount;
  final String statusText;

  const SyncStatusFooter({
    super.key,
    required this.totalItemCount,
    this.statusText = 'Synced just now',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.subPanel,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_done_outlined,
            size: 14,
            color: colors.lime,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$totalItemCount items • $statusText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
