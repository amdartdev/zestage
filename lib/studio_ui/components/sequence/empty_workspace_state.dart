import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';

/// Actionable workspace state rendered in the central sequence area when no
/// service item is cued or when the application is opened for the first time
/// with an empty library.
class EmptyWorkspaceState extends StatelessWidget {
  final int songCount;
  final int installedBiblesCount;
  final VoidCallback onImportSongbook;
  final VoidCallback onManageBibles;
  final VoidCallback onCreateCustomSlide;

  const EmptyWorkspaceState({
    super.key,
    required this.songCount,
    required this.installedBiblesCount,
    required this.onImportSongbook,
    required this.onManageBibles,
    required this.onCreateCustomSlide,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final isFirstRun = songCount == 0 && installedBiblesCount == 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colors.panel,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: colors.deepGreen,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.borderActive),
                          ),
                          child: Icon(
                            isFirstRun
                                ? Icons.library_add_check_rounded
                                : Icons.playlist_play_rounded,
                            color: colors.lime,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isFirstRun
                                    ? 'FIRST-TIME STUDIO SETUP'
                                    : 'WORKSPACE READY',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: colors.lime,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isFirstRun
                                    ? 'Set up your projection library'
                                    : 'No service item selected',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isFirstRun
                          ? 'Your studio library starts clean with 0 songs and 0 Bibles installed. Import your congregation songbooks and Bible translations, or create a custom slide to begin projecting immediately.'
                          : 'Select an item from the Service Plan, pick a song or scripture passage from the left library, or create a custom slide.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _SetupActionCard(
                      stepBadge: '1',
                      icon: Icons.library_music_rounded,
                      title: 'Import Songbook Archive (.vpc / .json)',
                      subtitle: songCount > 0
                          ? '$songCount songs installed in local SQLite library'
                          : 'Load legacy VideoPsalm (.vpc) songbooks or JSON lyric collections',
                      actionLabel: 'Import Songbook',
                      isCompleted: songCount > 0,
                      onPressed: onImportSongbook,
                    ),
                    const SizedBox(height: 10),
                    _SetupActionCard(
                      stepBadge: '2',
                      icon: Icons.menu_book_rounded,
                      title: 'Install Bible Translation (.json)',
                      subtitle: installedBiblesCount > 0
                          ? '$installedBiblesCount Bible ${installedBiblesCount == 1 ? 'translation' : 'translations'} installed and indexed'
                          : 'Add offline Bible translation files for instant scripture lookup',
                      actionLabel: 'Manage Bibles',
                      isCompleted: installedBiblesCount > 0,
                      onPressed: onManageBibles,
                    ),
                    const SizedBox(height: 10),
                    _SetupActionCard(
                      stepBadge: '3',
                      icon: Icons.post_add_rounded,
                      title: 'Create Custom Slide',
                      subtitle: 'Add a welcome banner, announcement, sermon point, or prayer slide to the service plan',
                      actionLabel: 'New Custom Slide',
                      isCompleted: false,
                      onPressed: onCreateCustomSlide,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetupActionCard extends StatelessWidget {
  final String stepBadge;
  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final bool isCompleted;
  final VoidCallback onPressed;

  const _SetupActionCard({
    required this.stepBadge,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.isCompleted,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isCompleted ? colors.borderActive : colors.borderLight,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isCompleted
                  ? colors.lime.withValues(alpha: 0.15)
                  : colors.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isCompleted ? colors.lime : colors.borderLight,
              ),
            ),
            child: Icon(
              isCompleted ? Icons.check_rounded : icon,
              size: 16,
              color: isCompleted ? colors.lime : colors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.lime,
                side: BorderSide(color: colors.lime.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(actionLabel, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}
