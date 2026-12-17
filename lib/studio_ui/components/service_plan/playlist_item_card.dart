import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';

/// Draggable card representing an individual service agenda item (Song, Scripture, Media, Section).
class PlaylistItemCard extends StatefulWidget {
  final PlaylistItem item;
  final int index;
  final bool isSelected;
  final bool isLiveOnAir;
  final bool hasWarning;
  final String? warningMessage;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onDuplicate;
  final ValueChanged<PlaylistItem>? onEdit;

  const PlaylistItemCard({
    super.key,
    required this.item,
    required this.index,
    required this.isSelected,
    this.isLiveOnAir = false,
    this.hasWarning = false,
    this.warningMessage,
    required this.onTap,
    this.onDelete,
    this.onDuplicate,
    this.onEdit,
  });

  @override
  State<PlaylistItemCard> createState() => _PlaylistItemCardState();
}

class _PlaylistItemCardState extends State<PlaylistItemCard> {
  bool _isEditing = false;
  late TextEditingController _titleController;
  late TextEditingController _subtitleController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.item.title);
    _subtitleController = TextEditingController(text: widget.item.subtitle);
  }

  @override
  void didUpdateWidget(covariant PlaylistItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing) {
      if (oldWidget.item.title != widget.item.title) {
        _titleController.text = widget.item.title;
      }
      if (oldWidget.item.subtitle != widget.item.subtitle) {
        _subtitleController.text = widget.item.subtitle;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subtitleController.dispose();
    super.dispose();
  }

  IconData get _categoryIcon {
    switch (widget.item.category) {
      case SlideCategory.song:
        return Icons.music_note_rounded;
      case SlideCategory.bible:
        return Icons.menu_book_rounded;
      case SlideCategory.announcement:
        return Icons.campaign_rounded;
      case SlideCategory.custom:
        return Icons.slideshow_rounded;
      case SlideCategory.section:
        return Icons.view_agenda_outlined;
      case SlideCategory.presentation:
        return Icons.co_present_rounded;
    }
  }

  void _saveInlineEdit() {
    final newTitle = _titleController.text.trim();
    final newSub = _subtitleController.text.trim();
    if (widget.onEdit != null) {
      widget.onEdit!(
        widget.item.copyWith(
          title: newTitle.isNotEmpty ? newTitle : widget.item.title,
          subtitle: newSub,
        ),
      );
    }
    setState(() => _isEditing = false);
  }

  void _cancelInlineEdit() {
    setState(() {
      _titleController.text = widget.item.title;
      _subtitleController.text = widget.item.subtitle;
      _isEditing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    const warningColor = Color(0xFFF59E0B);

    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isSelected
              ? colors.deepGreen
              : (colors.isDark ? const Color(0xFF141D28) : colors.card),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.isSelected
                ? colors.lime
                : (widget.hasWarning
                      ? warningColor.withValues(alpha: 0.6)
                      : colors.borderLight),
            width: widget.isSelected ? 2 : 1,
          ),
          boxShadow: widget.isSelected
              ? [
                  BoxShadow(
                    color: colors.lime.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // Drag handle grip dots
            ReorderableDragStartListener(
              index: widget.index,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Icon(
                    Icons.drag_indicator,
                    size: 16,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Category Icon box
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: widget.isSelected
                    ? (colors.isDark
                          ? const Color(0xFF183925)
                          : colors.bannerGreen)
                    : (colors.isDark
                          ? const Color(0xFF1C2837)
                          : colors.subPanel),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: widget.isSelected
                      ? colors.lime.withValues(alpha: 0.3)
                      : Colors.transparent,
                ),
              ),
              child: Icon(
                _categoryIcon,
                size: 16,
                color: widget.isSelected
                    ? (colors.isDark ? colors.lime : const Color(0xFF15803D))
                    : colors.textSecondary,
              ),
            ),
            const SizedBox(width: 6),

            // Title & Subtitle Info (or inline editing controls)
            Expanded(
              child: _isEditing
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 28,
                          child: TextField(
                            controller: _titleController,
                            autofocus: true,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 6,
                              ),
                              hintText: 'Title',
                              filled: true,
                              fillColor: colors.panel,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(4),
                                borderSide: BorderSide(color: colors.lime),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(4),
                                borderSide: BorderSide(
                                  color: colors.lime,
                                  width: 1.5,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _saveInlineEdit(),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 24,
                          child: TextField(
                            controller: _subtitleController,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textSecondary,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              hintText: 'Subtitle / Notes',
                              filled: true,
                              fillColor: colors.panel,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(4),
                                borderSide: BorderSide(
                                  color: colors.borderLight,
                                ),
                              ),
                            ),
                            onSubmitted: (_) => _saveInlineEdit(),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: widget.isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: widget.isSelected
                                ? (colors.isDark
                                      ? Colors.white
                                      : colors.textPrimary)
                                : colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.item.subtitle.isNotEmpty
                              ? '${widget.item.subtitle} • ${widget.item.slides.length} slides'
                              : '${widget.item.slides.length} slides',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: widget.isSelected
                                ? (colors.isDark
                                      ? const Color(0xFF86EFAC)
                                      : const Color(0xFF166534))
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: 4),

            // Actions: Warning badge, inline edit actions, or card controls
            if (_isEditing) ...[
              IconButton(
                icon: Icon(Icons.check, size: 14, color: colors.lime),
                splashRadius: 14,
                tooltip: 'Save Edit',
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: BoxConstraints.tightFor(width: 20, height: 20),
                onPressed: _saveInlineEdit,
              ),
              IconButton(
                icon: Icon(Icons.close, size: 14, color: colors.textMuted),
                splashRadius: 14,
                tooltip: 'Cancel Edit',
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: BoxConstraints.tightFor(width: 20, height: 20),
                onPressed: _cancelInlineEdit,
              ),
            ] else ...[
              // Warning badge pill if missing asset detected
              if (widget.hasWarning)
                Tooltip(
                  message:
                      widget.warningMessage ??
                      'Referenced Bible translation is missing on this PC',
                  child: Container(
                    margin: const EdgeInsets.only(right: 3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: warningColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: warningColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 10,
                          color: warningColor,
                        ),
                        SizedBox(width: 2),
                        Text(
                          'MISSING',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: warningColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Live On-Air indicator
              if (widget.isLiveOnAir)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.liveControl,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: colors.onLive,
                    ),
                  ),
                )
              else ...[
                // Inline Edit trigger
                if (widget.onEdit != null)
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 13,
                      color: colors.textMuted,
                    ),
                    splashRadius: 14,
                    tooltip: 'Edit Title & Subtitle',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: BoxConstraints.tightFor(width: 20, height: 20),
                    onPressed: () {
                      setState(() {
                        _isEditing = true;
                        _titleController.text = widget.item.title;
                        _subtitleController.text = widget.item.subtitle;
                      });
                    },
                  ),

                // Duplicate Button
                if (widget.onDuplicate != null)
                  IconButton(
                    icon: Icon(
                      Icons.content_copy_rounded,
                      size: 13,
                      color: colors.textMuted,
                    ),
                    splashRadius: 14,
                    tooltip: 'Duplicate Item',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: BoxConstraints.tightFor(width: 20, height: 20),
                    onPressed: widget.onDuplicate,
                  ),

                // Delete Button
                if (widget.onDelete != null)
                  IconButton(
                    icon: Icon(Icons.close, size: 13, color: colors.textMuted),
                    splashRadius: 14,
                    tooltip: 'Remove Item',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: BoxConstraints.tightFor(width: 20, height: 20),
                    onPressed: widget.onDelete,
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
