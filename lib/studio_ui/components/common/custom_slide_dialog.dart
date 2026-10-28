import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';

/// Modal dialog for creating a custom presentation or announcement slide.
class CustomSlideDialog extends StatefulWidget {
  final ValueChanged<PlaylistItem> onSlideCreated;

  const CustomSlideDialog({super.key, required this.onSlideCreated});

  static Future<void> show({
    required BuildContext context,
    required ValueChanged<PlaylistItem> onSlideCreated,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => CustomSlideDialog(onSlideCreated: onSlideCreated),
    );
  }

  @override
  State<CustomSlideDialog> createState() => _CustomSlideDialogState();
}

class _CustomSlideDialogState extends State<CustomSlideDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  final TextEditingController _footerController = TextEditingController();
  String _selectedTag = 'WELCOME';
  SlideCategory _selectedCategory = SlideCategory.announcement;

  static const List<(String, SlideCategory)> _tagPresets = [
    ('WELCOME', SlideCategory.announcement),
    ('ANNOUNCEMENT', SlideCategory.announcement),
    ('SERMON', SlideCategory.custom),
    ('PRAYER', SlideCategory.custom),
    ('BENEDICTION', SlideCategory.custom),
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _footerController.dispose();
    super.dispose();
  }

  void _handleCreate() {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    final footer = _footerController.text.trim();

    if (title.isEmpty && body.isEmpty) {
      return;
    }

    final resolvedTitle = title.isNotEmpty ? title : _selectedTag;
    final resolvedBody = body.isNotEmpty ? body : resolvedTitle;
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    // Split by double newline into multiple slides if operator enters paragraphs
    final paragraphs = resolvedBody
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final slides = (paragraphs.isNotEmpty ? paragraphs : [resolvedBody])
        .asMap()
        .entries
        .map((entry) {
          final index = entry.key;
          final text = entry.value;
          final tag = paragraphs.length > 1
              ? '$_selectedTag ${index + 1}'
              : _selectedTag;
          return ProjectionSlide(
            id: 'custom_slide_${timestamp}_$index',
            category: _selectedCategory,
            header: resolvedTitle,
            body: text,
            footer: footer,
            stanzaTag: tag,
          );
        })
        .toList();

    final item = PlaylistItem(
      id: 'pl_custom_$timestamp',
      category: _selectedCategory,
      title: resolvedTitle,
      subtitle: footer.isNotEmpty
          ? '$_selectedTag • $footer'
          : '$_selectedTag • ${slides.length} ${slides.length == 1 ? 'slide' : 'slides'}',
      slides: slides,
    );

    Navigator.of(context).pop();
    widget.onSlideCreated(item);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final canSubmit =
        _titleController.text.trim().isNotEmpty ||
        _bodyController.text.trim().isNotEmpty;

    return AlertDialog(
      backgroundColor: colors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.borderLight),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colors.deepGreen,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.post_add_rounded, color: colors.lime, size: 20),
          ),
          const SizedBox(width: 12),
          Text(
            'New Custom Slide',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SECTION TYPE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _tagPresets.map((preset) {
                  final isSelected = _selectedTag == preset.$1;
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _selectedTag = preset.$1;
                        _selectedCategory = preset.$2;
                      });
                    },
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colors.lime.withValues(alpha: 0.15)
                            : colors.card,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected ? colors.lime : colors.borderLight,
                        ),
                      ),
                      child: Text(
                        preset.$1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? colors.lime
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                'SLIDE TITLE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _titleController,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'e.g. Welcome to Sunday Service',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  filled: true,
                  fillColor: colors.card,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.lime),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'SLIDE TEXT (SEPARATE SLIDES WITH A BLANK LINE)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _bodyController,
                onChanged: (_) => setState(() {}),
                maxLines: 5,
                style: TextStyle(
                  fontSize: 13,
                  color: colors.textPrimary,
                  height: 1.4,
                ),
                decoration: InputDecoration(
                  hintText: 'Enter slide text to project...',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  filled: true,
                  fillColor: colors.card,
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.lime),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'CAPTION / SPEAKER (OPTIONAL)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _footerController,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'e.g. Sanctuary Main Hall',
                  hintStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                  filled: true,
                  fillColor: colors.card,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: colors.lime),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
        ),
        ElevatedButton.icon(
          onPressed: canSubmit ? _handleCreate : null,
          icon: const Icon(Icons.add_rounded, size: 16),
          label: const Text('Add to Service'),
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.lime,
            foregroundColor: const Color(0xFF0F172A),
            disabledBackgroundColor: colors.card,
            disabledForegroundColor: colors.textMuted,
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ],
    );
  }
}
