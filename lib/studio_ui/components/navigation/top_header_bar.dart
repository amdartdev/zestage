import 'package:flutter/material.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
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

  // Milestone 9 Service Plan Actions
  final VoidCallback? onNewPlan;
  final VoidCallback? onOpenPlanManager;
  final VoidCallback? onSavePlan;
  final VoidCallback? onSavePlanAs;
  final VoidCallback? onRenamePlan;
  final ValueChanged<String>? onSelectRecentPlan;
  final List<ServicePlanSummary> recentPlans;

  // Milestone 11 Dynamic Shortcut Hints
  final String? prevShortcutHint;
  final String? nextShortcutHint;
  final String? projectorShortcutHint;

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
    this.onNewPlan,
    this.onOpenPlanManager,
    this.onSavePlan,
    this.onSavePlanAs,
    this.onRenamePlan,
    this.onSelectRecentPlan,
    this.recentPlans = const [],
    this.prevShortcutHint,
    this.nextShortcutHint,
    this.projectorShortcutHint,
  });

  void _handleFileAction(String val) {
    if (val == 'new_plan') {
      onNewPlan?.call();
    } else if (val == 'open_plan') {
      onOpenPlanManager?.call();
    } else if (val == 'save_plan') {
      onSavePlan?.call();
    } else if (val == 'save_as') {
      onSavePlanAs?.call();
    } else if (val == 'rename_plan') {
      onRenamePlan?.call();
    } else if (val == 'import_vpc') {
      onImportVpc();
    } else if (val.startsWith('recent_')) {
      onSelectRecentPlan?.call(val.substring(7));
    } else if (val == 'settings') {
      onMenuSelected?.call('Tools');
    }
  }

  PopupMenuItem<String> _buildMenuItem(
    BuildContext context, {
    required String value,
    required IconData icon,
    required String label,
    String? shortcut,
    Color? iconColor,
  }) {
    final colors = context.studioColors;
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 16, color: iconColor ?? colors.lime),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
            ),
          ),
          if (shortcut != null) ...[
            const SizedBox(width: 12),
            Text(
              shortcut,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<PopupMenuEntry<String>> _buildServiceMenuItems(BuildContext context) {
    final colors = context.studioColors;
    return [
      _buildMenuItem(
        context,
        value: 'new_plan',
        icon: Icons.note_add_outlined,
        label: 'New Service Plan',
        shortcut: 'Ctrl+N',
      ),
      _buildMenuItem(
        context,
        value: 'open_plan',
        icon: Icons.folder_open_outlined,
        label: 'Open / Manage Plans...',
        shortcut: 'Ctrl+O',
      ),
      _buildMenuItem(
        context,
        value: 'save_plan',
        icon: Icons.save_outlined,
        label: 'Save Service Plan',
        shortcut: 'Ctrl+S',
      ),
      _buildMenuItem(
        context,
        value: 'save_as',
        icon: Icons.save_as_outlined,
        label: 'Save Plan As...',
        shortcut: 'Ctrl+Shift+S',
      ),
      _buildMenuItem(
        context,
        value: 'rename_plan',
        icon: Icons.drive_file_rename_outline_rounded,
        label: 'Rename Service...',
      ),
      const PopupMenuDivider(),
      _buildMenuItem(
        context,
        value: 'import_vpc',
        icon: Icons.file_upload_outlined,
        label: 'Import .vpc Archive...',
        iconColor: colors.textSecondary,
      ),
      if (recentPlans.isNotEmpty) ...[
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          enabled: false,
          height: 24,
          child: Text(
            'RECENT PLANS',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: colors.textMuted,
            ),
          ),
        ),
        for (final rp in recentPlans.take(5))
          PopupMenuItem<String>(
            value: 'recent_${rp.id}',
            height: 32,
            child: Row(
              children: [
                Icon(Icons.event_note_rounded, size: 14, color: colors.lime),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rp.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${rp.itemCount} items',
                  style: TextStyle(fontSize: 10, color: colors.textMuted),
                ),
              ],
            ),
          ),
      ],
    ];
  }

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
          // Left: Event Title with Live Indicator & Service Plan Dropdown Menu
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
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
                Flexible(
                  child: Column(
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
                      PopupMenuButton<String>(
                        tooltip: 'Service Plan Menu',
                        color: colors.panel,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.borderLight),
                        ),
                        onSelected: _handleFileAction,
                        itemBuilder: _buildServiceMenuItems,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  serviceTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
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
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Center: App Menu Pill Bar with Desktop-style File Menu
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
                    PopupMenuButton<String>(
                      tooltip: 'File Menu',
                      color: colors.panel,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: colors.borderLight),
                      ),
                      onSelected: _handleFileAction,
                      itemBuilder: _buildServiceMenuItems,
                      child: const _MenuPill('File'),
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
                onPressed: onImportVpc,
              ),
              const SizedBox(width: 6),
              StudioButton(
                label: 'Prev',
                icon: Icons.arrow_back,
                shortcutHint: prevShortcutHint ?? 'PgUp',
                onPressed: onStepPrevious,
              ),
              const SizedBox(width: 6),
              StudioButton(
                label: 'Next',
                icon: Icons.arrow_forward,
                shortcutHint: nextShortcutHint ?? 'PgDn',
                onPressed: onStepNext,
              ),
              const SizedBox(width: 6),
              StudioButton(
                label: 'Share',
                icon: Icons.share_rounded,
                onPressed: onShare,
              ),
              if (onToggleProjector != null) ...[
                const SizedBox(width: 6),
                StudioButton(
                  label: isProjectorLive ? 'Projector ON' : 'Projector',
                  icon: Icons.personal_video_rounded,
                  variant: isProjectorLive
                      ? StudioButtonVariant.primary
                      : StudioButtonVariant.secondary,
                  dense: true,
                  shortcutHint: projectorShortcutHint ?? 'F5',
                  onPressed: onToggleProjector,
                ),
              ],
              const SizedBox(width: 6),
              StudioButton(
                label: isBroadcasting ? 'ON AIR' : 'Go live',
                icon: isBroadcasting
                    ? Icons.sensors_rounded
                    : Icons.sensors_off_rounded,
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
