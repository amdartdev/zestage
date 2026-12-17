import 'package:material_ui/material_ui.dart';

/// Predefined slide layout templates for Built-In Slide & Sermon Notes Studio.
enum SlideTemplate {
  titleSubtitle(
    id: 'title_subtitle',
    displayName: 'Title + Subtitle',
    icon: Icons.title_rounded,
    description: 'Hero title slide for sermon series or announcements',
  ),
  headingBullets(
    id: 'heading_bullets',
    displayName: 'Heading + Bullet List',
    icon: Icons.format_list_bulleted_rounded,
    description: 'Header with progressive step-build bullet points',
  ),
  scriptureCallout(
    id: 'scripture_callout',
    displayName: 'Scripture Callout',
    icon: Icons.menu_book_rounded,
    description: 'Quoted verse text with citation and accent border',
  ),
  twoColumn(
    id: 'two_column',
    displayName: 'Two-Column Comparison',
    icon: Icons.view_column_rounded,
    description: 'Parallel side-by-side points or scripture comparison',
  ),
  keyQuote(
    id: 'key_quote',
    displayName: 'Key Quote / Point',
    icon: Icons.format_quote_rounded,
    description: 'High-emphasis callout quote with speaker attribution',
  ),
  blankCanvas(
    id: 'blank_canvas',
    displayName: 'Blank Canvas',
    icon: Icons.crop_free_rounded,
    description: 'Clean background surface with optional minimal overlay',
  );

  final String id;
  final String displayName;
  final IconData icon;
  final String description;

  const SlideTemplate({
    required this.id,
    required this.displayName,
    required this.icon,
    required this.description,
  });

  /// Resolves a [SlideTemplate] from its unique string [id], with fallback.
  static SlideTemplate fromId(String? id) {
    if (id == null) return SlideTemplate.headingBullets;
    return SlideTemplate.values.firstWhere(
      (t) => t.id == id || t.name == id,
      orElse: () => SlideTemplate.headingBullets,
    );
  }
}
