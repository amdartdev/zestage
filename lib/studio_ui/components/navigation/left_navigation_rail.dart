import 'package:flutter/material.dart';
import '../../../core/config/app_branding.dart';
import '../../../core/theme/studio_theme.dart';

/// 68px vertical workstation rail for switching modes, branding, and app preferences.
class LeftNavigationRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onSettingsPressed;
  final String userInitials;

  const LeftNavigationRail({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.onSettingsPressed,
    this.userInitials = 'JD',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      decoration: const BoxDecoration(
        color: StudioColors.rail,
        border: Border(right: BorderSide(color: StudioColors.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top Brand Sparkle Icon Button & Nav Items
          Column(
            children: [
              // Brand Icon & Name
              Tooltip(
                message: '${AppBranding.displayName} Studio',
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: StudioColors.lime,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: StudioColors.lime.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: StudioColors.limeDark,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppBranding.displayName,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: StudioColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Nav item: Service
              _RailButton(
                index: 0,
                icon: Icons.grid_view_rounded,
                label: 'Service',
                isActive: selectedIndex == 0,
                onTap: () => onDestinationSelected(0),
              ),
              const SizedBox(height: 14),

              // Nav item: Library
              _RailButton(
                index: 1,
                icon: Icons.library_books_rounded,
                label: 'Library',
                isActive: selectedIndex == 1,
                onTap: () => onDestinationSelected(1),
              ),
              const SizedBox(height: 14),

              // Nav item: Media
              _RailButton(
                index: 2,
                icon: Icons.photo_library_rounded,
                label: 'Media',
                isActive: selectedIndex == 2,
                onTap: () => onDestinationSelected(2),
              ),
              const SizedBox(height: 14),

              // Nav item: Team
              _RailButton(
                index: 3,
                icon: Icons.people_alt_rounded,
                label: 'Team',
                isActive: selectedIndex == 3,
                onTap: () => onDestinationSelected(3),
              ),
            ],
          ),

          // Bottom Settings & Operator Avatar
          Column(
            children: [
              IconButton(
                onPressed: onSettingsPressed ??
                    () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Settings • Audio, NDI Outputs, Displays & Hotkeys',
                          ),
                          backgroundColor: StudioColors.elevated,
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                icon: const Icon(
                  Icons.settings_outlined,
                  color: StudioColors.textSecondary,
                  size: 20,
                ),
                tooltip: 'Settings',
              ),
              const SizedBox(height: 12),
              // User Avatar
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: StudioColors.card,
                  border: Border.all(color: StudioColors.borderLight),
                ),
                child: Center(
                  child: Text(
                    userInitials,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: StudioColors.lime,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  final int index;
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _RailButton({
    required this.index,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive ? StudioColors.deepGreen : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive
                    ? StudioColors.lime.withValues(alpha: 0.4)
                    : Colors.transparent,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isActive ? StudioColors.lime : StudioColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: isActive
                  ? const Color(0xFF6EE7B7)
                  : StudioColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
