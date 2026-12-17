import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
import '../toolbar/slide_formatting_toolbar.dart';

/// Workspace header bar displaying output status, Stage/Slides view modes,
/// active item subheader, and hosting the [SlideFormattingToolbar].
class WorkspaceHeader extends StatelessWidget {
  final int viewMode;
  final ValueChanged<int> onViewModeChanged;
  final SlideFormattingController controller;
  final VoidCallback onResetSlideFormatting;
  final void Function(VerseAnnotation annotation) onAnnotationCreated;
  final void Function(List<VerseAnnotation> annotations)? onAnnotationsUpdated;
  final VoidCallback onClearSelectionFormatting;
  final VoidCallback? onSettingsPressed;
  final VoidCallback? onConfigureOutputLayout;
  final String? currentItemTitle;
  final String? currentItemSubtitle;
  final int? totalSlides;
  final bool isStandalonePreview;
  final VoidCallback? onAddToServicePlan;
  final bool isNdiActive;
  final VoidCallback? onToggleNdi;

  const WorkspaceHeader({
    super.key,
    required this.viewMode,
    required this.onViewModeChanged,
    required this.controller,
    required this.onResetSlideFormatting,
    required this.onAnnotationCreated,
    this.onAnnotationsUpdated,
    required this.onClearSelectionFormatting,
    this.onSettingsPressed,
    this.onConfigureOutputLayout,
    this.currentItemTitle,
    this.currentItemSubtitle,
    this.totalSlides,
    this.isStandalonePreview = false,
    this.onAddToServicePlan,
    this.isNdiActive = false,
    this.onToggleNdi,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: OUTPUT 1 • Sanctuary display & View Mode Toggles
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'OUTPUT 1',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: colors.textSecondary,
                    ),
                  ),
                  Text(
                    'Main Preview',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.borderLight),
                    ),
                    child: Row(
                      children: [
                        _ViewToggleButton(
                          mode: 0,
                          label: 'Stage',
                          icon: Icons.tv_rounded,
                          isSelected: viewMode == 0,
                          onTap: () => onViewModeChanged(0),
                        ),
                        // _ViewToggleButton(
                        //   mode: 1,
                        //   label: 'Slides',
                        //   icon: Icons.grid_view_rounded,
                        //   isSelected: viewMode == 1,
                        //   onTap: () => onViewModeChanged(1),
                        // ),
                      ],
                    ),
                  ),
                  if (onToggleNdi != null) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: isNdiActive
                          ? 'NDI Output Active (Click to toggle)'
                          : 'NDI Output Dormant (Click to enable)',
                      child: InkWell(
                        onTap: onToggleNdi,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isNdiActive
                                ? colors.lime.withValues(alpha: 0.15)
                                : colors.card,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isNdiActive
                                  ? colors.lime.withValues(alpha: 0.5)
                                  : colors.borderLight,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.podcasts_rounded,
                                size: 13,
                                color: isNdiActive
                                    ? colors.lime
                                    : colors.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'NDI',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                  color: isNdiActive
                                      ? colors.lime
                                      : colors.textSecondary,
                                ),
                              ),
                              if (isNdiActive) ...[
                                const SizedBox(width: 5),
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: colors.lime,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (onConfigureOutputLayout != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: onConfigureOutputLayout,
                      icon: Icon(
                        Icons.dashboard_customize_rounded,
                        size: 17,
                        color: colors.textSecondary,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: colors.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.borderLight),
                        ),
                      ),
                      tooltip:
                          'Customize Output Layout (Live View, Display, NDI)',
                    ),
                  ],
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: onSettingsPressed ?? () {},
                    icon: Icon(
                      Icons.settings_outlined,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: colors.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: colors.borderLight),
                      ),
                    ),
                    tooltip: 'Output Settings',
                  ),
                ],
              ),
            ],
          ),

          // Row 2: Active Item Subheader (Song/Scripture Title & Sections)
          if (currentItemTitle != null) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        currentItemSubtitle?.toLowerCase().contains('verse') ==
                                    true ||
                                currentItemSubtitle?.toLowerCase().contains(
                                      'kjv',
                                    ) ==
                                    true
                            ? Icons.menu_book_rounded
                            : Icons.music_note_rounded,
                        size: 15,
                        color: colors.lime,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        (currentItemSubtitle ?? 'SONG').toUpperCase(),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          currentItemTitle!,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isStandalonePreview) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.lime.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: colors.lime.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            'LIBRARY PREVIEW',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: colors.isDark
                                  ? colors.lime
                                  : const Color(0xFF15803D),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  children: [
                    if (isStandalonePreview && onAddToServicePlan != null) ...[
                      OutlinedButton.icon(
                        onPressed: onAddToServicePlan,
                        icon: const Icon(Icons.playlist_add_rounded, size: 14),
                        label: const Text(''),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.lime,
                          side: BorderSide(
                            color: colors.lime.withValues(alpha: 0.6),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      '${totalSlides ?? 0} sections',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.more_horiz,
                      size: 16,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ],
            ),
          ],

          const SizedBox(height: 10),

          // Row 3: Formatting Toolbar
          SlideFormattingToolbar(
            controller: controller,
            onResetSlideFormatting: onResetSlideFormatting,
            onAnnotationCreated: onAnnotationCreated,
            onAnnotationsUpdated: onAnnotationsUpdated,
            onClearSelectionFormatting: onClearSelectionFormatting,
          ),
        ],
      ),
    );
  }
}

class _ViewToggleButton extends StatelessWidget {
  final int mode;
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ViewToggleButton({
    required this.mode,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? (colors.isDark ? colors.elevated : colors.subPanel)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? (colors.isDark ? Colors.white : colors.textPrimary)
                  : colors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? (colors.isDark ? Colors.white : colors.textPrimary)
                    : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
