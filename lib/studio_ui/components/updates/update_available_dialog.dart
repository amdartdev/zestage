import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_branding.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../core/updates/app_update_controller.dart';
import '../../../core/updates/app_update_models.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';

/// User-consent update dialog showing release notes, download progress,
/// SHA-256 verification status, and automatic install handoff.
class UpdateAvailableDialog extends StatelessWidget {
  final AppUpdateController controller;

  const UpdateAvailableDialog({super.key, required this.controller});

  static Future<void> show({
    required BuildContext context,
    required AppUpdateController controller,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !controller.state.isBusy,
      builder: (_) => UpdateAvailableDialog(controller: controller),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _openReleasePage(BuildContext context, Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (opened) return;
    } on PlatformException {
      // Fall back to clipboard.
    } on MissingPluginException {
      // Fall back to clipboard.
    }
    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (!context.mounted) return;
    StudioToastOverlay.show(context, 'Copied release URL to clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        final release = state.availableRelease;
        if (release == null) {
          return const SizedBox.shrink();
        }

        final portable = AppUpdateController.isPortableMode();
        final canAutoInstall =
            Platform.isWindows &&
            release.assetForWindows(portableMode: portable) != null;
        final isDownloading = state.phase == UpdatePhase.downloading;
        final isVerifying = state.phase == UpdatePhase.verifying;
        final isInstalling = state.phase == UpdatePhase.installing;
        final isWorking = isDownloading || isVerifying || isInstalling;

        final statusLabel = switch (state.phase) {
          UpdatePhase.downloading =>
            state.totalBytes > 0
                ? 'Downloading update… ${_formatBytes(state.downloadedBytes)} / ${_formatBytes(state.totalBytes)}'
                : 'Downloading update…',
          UpdatePhase.verifying => 'Verifying SHA-256 integrity checksum…',
          UpdatePhase.installing =>
            'Installing update and restarting ${AppBranding.displayName}…',
          _ => null,
        };

        return PopScope(
          canPop: !isWorking,
          child: StudioDialogFrame(
            title: 'Update Available',
            maxWidth: 540,
            maxHeight: 460,
            footer: Wrap(
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.xs,
              alignment: WrapAlignment.end,
              children: [
                if (!isWorking)
                  StudioButton(
                    label: 'Skip Version',
                    variant: StudioButtonVariant.ghost,
                    onPressed: () async {
                      await controller.skipVersion(release.version.toString());
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                if (!isWorking)
                  StudioButton(
                    label: 'Remind Me Later',
                    variant: StudioButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                if (canAutoInstall)
                  StudioButton(
                    label: isWorking
                        ? (isVerifying
                              ? 'Verifying…'
                              : isInstalling
                              ? 'Installing…'
                              : 'Downloading…')
                        : 'Download & Install',
                    icon: Icons.system_update_alt,
                    variant: StudioButtonVariant.primary,
                    onPressed: isWorking
                        ? null
                        : () => controller.downloadAndInstallUpdate(),
                  )
                else
                  StudioButton(
                    label: 'Open Release Page',
                    icon: Icons.open_in_new,
                    variant: StudioButtonVariant.primary,
                    onPressed: () => _openReleasePage(context, release.htmlUrl),
                  ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: StudioSpacing.sm,
                    runSpacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StudioStatusBadge(
                        label: 'v${state.currentVersion} → ${release.tagName}',
                        status: StudioBadgeStatus.ok,
                      ),
                      if (canAutoInstall)
                        StudioStatusBadge(
                          label: portable ? 'PORTABLE UPDATE' : 'AUTO INSTALL',
                          status: StudioBadgeStatus.telemetry,
                        ),
                    ],
                  ),
                  const SizedBox(height: StudioSpacing.md),
                  Text(
                    'A new version of ${AppBranding.displayName} is ready.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: StudioSpacing.xs),
                  Text(
                    canAutoInstall
                        ? 'Allow ${AppBranding.displayName} to download, verify (SHA-256), '
                              'install, and restart automatically? Your library, service '
                              'plans, settings, and license are preserved.'
                        : 'A newer release is available on GitHub. Open the release page '
                              'to download the package for your platform.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                  if (release.releaseNotes.isNotEmpty) ...[
                    const SizedBox(height: StudioSpacing.md),
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 160),
                      padding: const EdgeInsets.all(StudioSpacing.md),
                      decoration: BoxDecoration(
                        color: palette.subPanel,
                        borderRadius: BorderRadius.circular(StudioRadii.sm),
                        border: Border.all(color: palette.border),
                      ),
                      child: SingleChildScrollView(
                        child: Text(
                          release.releaseNotes,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: palette.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (statusLabel != null) ...[
                    const SizedBox(height: StudioSpacing.md),
                    Text(
                      statusLabel,
                      style: StudioTypography.telemetry.copyWith(
                        color: palette.telemetry,
                      ),
                    ),
                    const SizedBox(height: StudioSpacing.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(StudioRadii.xs),
                      child: LinearProgressIndicator(
                        value: isDownloading ? state.downloadProgress : null,
                        minHeight: 6,
                        backgroundColor: palette.border,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          palette.telemetry,
                        ),
                      ),
                    ),
                  ],
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: StudioSpacing.md),
                    Text(
                      state.errorMessage!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.emergencyRed,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
