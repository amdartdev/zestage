import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/studio_button.dart';

/// 56px global application title bar with session breadcrumbs, desktop menus,
/// quick navigation triggers, and live broadcast switcher.
class TopHeaderBar extends StatelessWidget {
  final String serviceCategory;
  final String serviceTitle;
  final bool isBroadcasting;
  final bool isProjectorLive;
  final VoidCallback onToggleBroadcast;
  final VoidCallback? onToggleProjector;
  final VoidCallback? onOpenProjectorPreview;
  final String? projectorDisplayName;
  final VoidCallback onImportVpc;
  final VoidCallback onStepPrevious;
  final VoidCallback onStepNext;
  final VoidCallback onShare;
  final VoidCallback? onServiceTitleTapped;
  final ValueChanged<String>? onMenuSelected;

  const TopHeaderBar({
    super.key,
    this.serviceCategory = 'SUNDAY SERVICE',
    this.serviceTitle = 'Morning Worship',
    required this.isBroadcasting,
    this.isProjectorLive = false,
    required this.onToggleBroadcast,
    this.onToggleProjector,
    this.onOpenProjectorPreview,
    this.projectorDisplayName,
    required this.onImportVpc,
    required this.onStepPrevious,
    required this.onStepNext,
    required this.onShare,
    this.onServiceTitleTapped,
    this.onMenuSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Event Title with Live Indicator
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: isBroadcasting ? colors.emergencyRed : colors.lime,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color:
                          (isBroadcasting ? colors.emergencyRed : colors.lime)
                              .withValues(alpha: 0.4),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    serviceCategory.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: colors.textSecondary,
                    ),
                  ),
                  InkWell(
                    onTap:
                        onServiceTitleTapped ??
                        () => onMenuSelected?.call('File'),
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      children: [
                        Text(
                          serviceTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Center: App Menu Pill Bar
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderLight),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MenuPill(
                      'File',
                      onTap: () => onMenuSelected?.call('File'),
                    ),
                    _MenuPill(
                      'Edit',
                      onTap: () => onMenuSelected?.call('Edit'),
                    ),
                    _MenuPill(
                      'View',
                      onTap: () => onMenuSelected?.call('View'),
                    ),
                    _MenuPill(
                      'Present',
                      isActive: true,
                      onTap: () => onMenuSelected?.call('Present'),
                    ),
                    _MenuPill(
                      'Tools',
                      onTap: () => onMenuSelected?.call('Tools'),
                    ),
                    _MenuPill(
                      'Help',
                      onTap: () => onMenuSelected?.call('Help'),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Quick cue buttons & Right Action Bar
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StudioButton(
                label: 'Import .vpc',
                icon: Icons.file_upload_outlined,
                variant: StudioButtonVariant.secondary,
                dense: true,
                onPressed: onImportVpc,
              ),
              const SizedBox(width: 6),

              // Prev / Next quick cue buttons
              StudioButton(
                label: 'Prev',
                variant: StudioButtonVariant.secondary,
                dense: true,
                shortcutHint: 'PgUp',
                onPressed: onStepPrevious,
              ),
              const SizedBox(width: 4),
              StudioButton(
                label: 'Next',
                variant: StudioButtonVariant.secondary,
                dense: true,
                shortcutHint: 'PgDn',
                onPressed: onStepNext,
              ),
              const SizedBox(width: 6),

              // Share Button
              StudioButton(
                label: 'Share',
                icon: Icons.share_rounded,
                variant: StudioButtonVariant.secondary,
                dense: true,
                onPressed: onShare,
              ),
              // Projector Output Button
              if (onToggleProjector != null) ...[
                const SizedBox(width: 6),
                StudioButton(
                  label: isProjectorLive ? 'Projector ON' : 'Projector',
                  icon: Icons.cast_connected_rounded,
                  variant: isProjectorLive
                      ? StudioButtonVariant.primary
                      : StudioButtonVariant.secondary,
                  dense: true,
                  shortcutHint: 'F5',
                  onPressed: onToggleProjector,
                ),
              ],
              const SizedBox(width: 6),

              // GO LIVE / ON AIR Button
              StudioButton(
                label: isBroadcasting ? 'ON AIR' : 'Go live',
                variant: isBroadcasting
                    ? StudioButtonVariant.danger
                    : StudioButtonVariant.primary,
                dense: true,
                onPressed: onToggleBroadcast,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuPill extends StatelessWidget {
  final String title;
  final bool isActive;
  final VoidCallback? onTap;

  const _MenuPill(this.title, {this.isActive = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: isActive
              ? (colors.isDark ? colors.elevated : colors.subPanel)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? colors.textPrimary : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
