import 'package:material_ui/material_ui.dart';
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
    this.userInitials = 'OP',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: colors.rail,
        border: Border(right: BorderSide(color: colors.border)),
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
                        color: colors.lime,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: colors.lime.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          Icons.tv_rounded,
                          color: colors.limeDark,
                          size: 20,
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
                        color: Colors.white,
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
                        SnackBar(
                          content: const Text(
                            'Settings • Audio, NDI Outputs, Displays & Hotkeys',
                          ),
                          backgroundColor: colors.elevated,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                icon: const Icon(
                  Icons.settings_outlined,
                  color: Color(0xFF94A3B8),
                  size: 20,
                ),
                tooltip: 'Settings',
              ),
              const SizedBox(height: 12),
              // Operator Console Badge Button
              Tooltip(
                message: 'Operator Console Preferences',
                child: InkWell(
                  onTap: onSettingsPressed,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.isDark ? colors.card : const Color(0xFF13241C),
                      border: Border.all(
                        color: colors.isDark
                            ? colors.borderLight
                            : const Color(0xFF1E3A2B),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        userInitials,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: colors.lime,
                        ),
                      ),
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
    final colors = context.studioColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive ? const Color(0xFF12281C) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive
                    ? colors.lime.withValues(alpha: 0.4)
                    : Colors.transparent,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: isActive ? colors.lime : const Color(0xFF94A3B8),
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
                  : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}
