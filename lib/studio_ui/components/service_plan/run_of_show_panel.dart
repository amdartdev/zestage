import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/service_playlist.dart';
import 'add_playlist_item_button.dart';
import 'playlist_item_card.dart';
import 'service_meta_header.dart';

/// 330px width schedule panel managing the setlist and order of worship.
/// Supports drag-and-drop reordering, inline title/subtitle editing,
/// item duplication, section dividers, and missing translation warning badges.
class RunOfShowPanel extends StatelessWidget {
  final ServicePlaylist playlist;
  final int activeItemIndex;
  final ValueChanged<int> onItemSelected;
  final VoidCallback onAddItemPressed;
  final ValueChanged<int>? onItemDeleted;
  final VoidCallback? onClearServicePressed;
  final Set<int> warningItemIndices;
  final ValueChanged<String>? onAddSectionDivider;
  final VoidCallback? onNewPlan;
  final VoidCallback? onOpenPlanManager;
  final VoidCallback? onSavePlan;
  final VoidCallback? onSavePlanAs;

  const RunOfShowPanel({
    super.key,
    required this.playlist,
    required this.activeItemIndex,
    required this.onItemSelected,
    required this.onAddItemPressed,
    this.onItemDeleted,
    this.onClearServicePressed,
    this.warningItemIndices = const {},
    this.onAddSectionDivider,
    this.onNewPlan,
    this.onOpenPlanManager,
    this.onSavePlan,
    this.onSavePlanAs,
  });

  Future<void> _showAddSectionDialog(BuildContext context) async {
    final controller = TextEditingController(text: 'PRAISE & WORSHIP');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Add Section Divider',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter section title:',
                style: TextStyle(color: colors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                ),
                onSubmitted: (val) => Navigator.of(ctx).pop(val.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Add Section'),
            ),
          ],
        );
      },
    );

    if (result != null && result.isNotEmpty) {
      if (onAddSectionDivider != null) {
        onAddSectionDivider!(result);
      } else {
        playlist.addItem(PlaylistItem.sectionDivider(title: result));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final totalSlides = playlist.items.fold<int>(
      0,
      (sum, item) => sum + item.slides.length,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.subPanel,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: RUN OF SHOW • Service plan + Options Popup
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Column(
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
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Service Plan Options',
                  color: colors.panel,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: colors.borderLight),
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'new_slide':
                        onAddItemPressed();
                        break;
                      case 'add_section':
                        _showAddSectionDialog(context);
                        break;
                      case 'new_plan':
                        onNewPlan?.call();
                        break;
                      case 'open_plan':
                        onOpenPlanManager?.call();
                        break;
                      case 'save_plan':
                        onSavePlan?.call();
                        break;
                      case 'save_as':
                        onSavePlanAs?.call();
                        break;
                      case 'clear':
                        if (onClearServicePressed != null) {
                          onClearServicePressed!();
                        }
                        break;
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
                      value: 'add_section',
                      height: 36,
                      child: Row(
                        children: [
                          Icon(
                            Icons.view_agenda_outlined,
                            size: 15,
                            color: colors.lime,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Add Section Divider',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    if (onNewPlan != null)
                      PopupMenuItem<String>(
                        value: 'new_plan',
                        height: 36,
                        child: Row(
                          children: [
                            Icon(
                              Icons.note_add_outlined,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'New Service Plan',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (onOpenPlanManager != null)
                      PopupMenuItem<String>(
                        value: 'open_plan',
                        height: 36,
                        child: Row(
                          children: [
                            Icon(
                              Icons.folder_open_outlined,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Open / Manage Plans...',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (onSavePlan != null)
                      PopupMenuItem<String>(
                        value: 'save_plan',
                        height: 36,
                        child: Row(
                          children: [
                            Icon(
                              Icons.save_outlined,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Save Service Plan',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (onSavePlanAs != null)
                      PopupMenuItem<String>(
                        value: 'save_as',
                        height: 36,
                        child: Row(
                          children: [
                            Icon(
                              Icons.save_as_outlined,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Save Plan As...',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const PopupMenuDivider(),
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

          // Telemetry badge pill: N items • M slides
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
                      vertical: StudioSpacing.sm,
                    ),
                    child: Center(
                      child: SingleChildScrollView(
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
                              'Add songs or scripture from the library, create custom slides, or insert section dividers.',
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
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    itemCount: playlist.items.length,
                    buildDefaultDragHandles: false,
                    // ignore: deprecated_member_use
                    onReorder: (oldIndex, newIndex) {
                      playlist.reorderItem(oldIndex, newIndex);
                    },
                    itemBuilder: (context, index) {
                      final item = playlist.items[index];

                      // Section divider row rendering
                      if (item.isSectionDivider) {
                        return SectionDividerTile(
                          key: ValueKey(item.id),
                          item: item,
                          index: index,
                          onEdit: (newTitle) {
                            playlist.updateItem(
                              index,
                              item.copyWith(title: newTitle),
                            );
                          },
                          onDelete: onItemDeleted != null
                              ? () => onItemDeleted!(index)
                              : null,
                        );
                      }

                      // Standard service item card
                      return Padding(
                        key: ValueKey(item.id),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: PlaylistItemCard(
                          item: item,
                          index: index,
                          isSelected: activeItemIndex == index,
                          hasWarning: warningItemIndices.contains(index),
                          warningMessage: 'Referenced Bible translation is missing on this PC',
                          onTap: () => onItemSelected(index),
                          onDelete: onItemDeleted != null
                              ? () => onItemDeleted!(index)
                              : null,
                          onDuplicate: () {
                            final copy = item.copyWith(
                              id: '${item.id}_copy_${DateTime.now().microsecondsSinceEpoch}',
                              title: '${item.title} (Copy)',
                            );
                            playlist.insertItem(index + 1, copy);
                          },
                          onEdit: (updated) {
                            playlist.updateItem(index, updated);
                          },
                        ),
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

/// Specialized section divider header item within the service schedule.
class SectionDividerTile extends StatefulWidget {
  final PlaylistItem item;
  final int index;
  final ValueChanged<String>? onEdit;
  final VoidCallback? onDelete;

  const SectionDividerTile({
    super.key,
    required this.item,
    required this.index,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<SectionDividerTile> createState() => _SectionDividerTileState();
}

class _SectionDividerTileState extends State<SectionDividerTile> {
  bool _isEditing = false;
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.item.title);
  }

  @override
  void didUpdateWidget(covariant SectionDividerTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && oldWidget.item.title != widget.item.title) {
      _controller.text = widget.item.title;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final text = _controller.text.trim();
    if (text.isNotEmpty && widget.onEdit != null) {
      widget.onEdit!(text);
    }
    setState(() => _isEditing = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          // Drag handle for section reordering
          ReorderableDragStartListener(
            index: widget.index,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.drag_indicator,
                  size: 14,
                  color: colors.textMuted,
                ),
              ),
            ),
          ),

          // Left divider line
          Expanded(
            flex: 1,
            child: Container(height: 1, color: colors.borderLight),
          ),

          // Centered section badge or inline editor
          Flexible(
            flex: 10,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: _isEditing
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: SizedBox(
                            width: 140,
                            height: 24,
                            child: TextField(
                              controller: _controller,
                              autofocus: true,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                filled: true,
                                fillColor: colors.panel,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(4),
                                  borderSide: BorderSide(color: colors.lime),
                                ),
                              ),
                              onSubmitted: (_) => _save(),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.check, size: 13, color: colors.lime),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 20,
                            minHeight: 20,
                          ),
                          onPressed: _save,
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close,
                            size: 13,
                            color: colors.textMuted,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 20,
                            minHeight: 20,
                          ),
                          onPressed: () {
                            _controller.text = widget.item.title;
                            setState(() => _isEditing = false);
                          },
                        ),
                      ],
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.borderLight),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.view_agenda_outlined,
                            size: 11,
                            color: colors.lime,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              widget.item.title.toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),

          // Right divider line
          Expanded(
            flex: 1,
            child: Container(height: 1, color: colors.borderLight),
          ),

          // Actions
          if (!_isEditing) ...[
            if (widget.onEdit != null)
              IconButton(
                icon: Icon(
                  Icons.edit_outlined,
                  size: 12,
                  color: colors.textMuted,
                ),
                tooltip: 'Edit Section Title',
                splashRadius: 12,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                onPressed: () => setState(() => _isEditing = true),
              ),
            if (widget.onDelete != null)
              IconButton(
                icon: Icon(Icons.close, size: 12, color: colors.textMuted),
                tooltip: 'Remove Section',
                splashRadius: 12,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                onPressed: widget.onDelete,
              ),
          ],
        ],
      ),
    );
  }
}
