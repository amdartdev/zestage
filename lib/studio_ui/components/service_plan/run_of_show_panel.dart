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
  final VoidCallback? onClearServicePressed;

  const RunOfShowPanel({
    super.key,
    required this.playlist,
    required this.activeItemIndex,
    required this.onItemSelected,
    required this.onAddItemPressed,
    this.onItemDeleted,
    this.onClearServicePressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final totalSlides = playlist.items.fold<int>(
      0,
      (sum, item) => sum + item.slides.length,
    );

    return Container(
      width: 330,
      decoration: BoxDecoration(
        color: colors.subPanel,
        border: Border(right: BorderSide(color: colors.border)),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RUN OF SHOW',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colors.textSecondary,
                      ),
                    ),
                    Text(
                      'Service plan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                PopupMenuButton<String>(
                  tooltip: 'Service Plan Options',
                  color: colors.panel,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: colors.borderLight),
                  ),
                  onSelected: (value) {
                    if (value == 'new_slide') {
                      onAddItemPressed();
                    } else if (value == 'clear' &&
                        onClearServicePressed != null) {
                      onClearServicePressed!();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      value: 'new_slide',
                      height: 36,
                      child: Row(
                        children: [
                          Icon(
                            Icons.post_add_rounded,
                            size: 15,
                            color: colors.lime,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'New Custom Slide',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'clear',
                      enabled: playlist.items.isNotEmpty,
                      height: 36,
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_sweep_outlined,
                            size: 15,
                            color: playlist.items.isNotEmpty
                                ? colors.emergencyRed
                                : colors.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Clear Service Plan',
                            style: TextStyle(
                              fontSize: 12,
                              color: playlist.items.isNotEmpty
                                  ? colors.textPrimary
                                  : colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.borderLight),
                    ),
                    child: Icon(
                      Icons.more_horiz,
                      color: colors.textSecondary,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Telemetry badge pill: N items • M slides • Ready/Empty
          ServiceMetaHeader(
            itemCount: playlist.items.length,
            totalSlideCount: totalSlides,
          ),

          // Draggable / Selectable Service Items List OR Empty State
          Expanded(
            child: playlist.items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: colors.card,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.borderLight),
                            ),
                            child: Icon(
                              Icons.playlist_add_rounded,
                              size: 22,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Service plan is empty',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Add songs or scripture from the library, or create a custom slide for your service order.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    itemCount: playlist.items.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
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
