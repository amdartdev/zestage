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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF0E141C),
        border: Border(top: BorderSide(color: StudioColors.border)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_done_outlined,
            size: 14,
            color: StudioColors.lime,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$totalItemCount items • $statusText',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: StudioColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
