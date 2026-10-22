import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
import '../toolbar/slide_formatting_toolbar.dart';

/// Workspace header bar displaying output status, Stage/Slides view modes,
/// and hosting the [SlideFormattingToolbar].
class WorkspaceHeader extends StatelessWidget {
  final int viewMode;
  final ValueChanged<int> onViewModeChanged;
  final SlideFormattingController controller;
  final VoidCallback onResetSlideFormatting;
  final void Function(VerseAnnotation annotation) onAnnotationCreated;
  final void Function(List<VerseAnnotation> annotations)? onAnnotationsUpdated;
  final VoidCallback onClearSelectionFormatting;
  final VoidCallback? onSettingsPressed;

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
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: StudioColors.panel,
        border: Border(bottom: BorderSide(color: StudioColors.border)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'OUTPUT 1',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: StudioColors.textSecondary,
                    ),
                  ),
                  Text(
                    'Sanctuary display',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: StudioColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: StudioColors.card,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: StudioColors.borderLight),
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
                        _ViewToggleButton(
                          mode: 1,
                          label: 'Slides',
                          icon: Icons.grid_view_rounded,
                          isSelected: viewMode == 1,
                          onTap: () => onViewModeChanged(1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: onSettingsPressed ?? () {},
                    icon: const Icon(
                      Icons.settings_outlined,
                      size: 18,
                      color: StudioColors.textSecondary,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: StudioColors.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: StudioColors.borderLight),
                      ),
                    ),
                    tooltip: 'Output Settings',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? StudioColors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : StudioColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : StudioColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
