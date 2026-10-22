import 'package:flutter/material.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/service_playlist.dart';
import 'add_playlist_item_button.dart';
import 'playlist_item_card.dart';
import 'service_meta_header.dart';

/// 330px width schedule panel managing the setlist and order of worship.
class RunOfShowPanel extends StatelessWidget {
  final ServicePlaylist playlist;
  final int activeItemIndex;
  final ValueChanged<int> onItemSelected;
  final VoidCallback onAddItemPressed;
  final ValueChanged<int>? onItemDeleted;

  const RunOfShowPanel({
    super.key,
    required this.playlist,
    required this.activeItemIndex,
    required this.onItemSelected,
    required this.onAddItemPressed,
    this.onItemDeleted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 330,
      decoration: const BoxDecoration(
        color: StudioColors.subPanel,
        border: Border(right: BorderSide(color: StudioColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: RUN OF SHOW • Service plan
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RUN OF SHOW',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: StudioColors.textSecondary,
                      ),
                    ),
                    Text(
                      'Service plan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(
                    Icons.more_horiz,
                    color: StudioColors.textSecondary,
                    size: 18,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: StudioColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: StudioColors.borderLight),
                    ),
                  ),
                  tooltip: 'Options',
                ),
              ],
            ),
          ),

          // Telemetry badge pill: 46 min • N items • Ready
          ServiceMetaHeader(itemCount: playlist.items.length),

          // Draggable / Selectable Service Items List
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: playlist.items.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = playlist.items[index];
                return PlaylistItemCard(
                  item: item,
                  index: index,
                  isSelected: activeItemIndex == index,
                  onTap: () => onItemSelected(index),
                  onDelete: onItemDeleted != null
                      ? () => onItemDeleted!(index)
                      : null,
                );
              },
            ),
          ),

          // Add item to agenda button
          AddPlaylistItemButton(onPressed: onAddItemPressed),
        ],
      ),
    );
  }
}
