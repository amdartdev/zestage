import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/config/app_branding.dart';
import '../../core/licensing/license_controller.dart';
import '../../core/licensing/license_models.dart';
import '../../core/theme/studio_theme.dart';
import '../../core/updates/app_update_controller.dart';
import '../../core/updates/app_update_models.dart';
import '../components/common/studio_button.dart';
import '../components/common/studio_primitives.dart';
import '../components/common/studio_status_badge.dart';
import '../components/licensing/license_purchase.dart';
import '../components/updates/update_available_dialog.dart';

/// Settings → License & About section implementing Zestage's WinRAR-style
/// offline evaluation and Ed25519 license activation flow.
class SettingsLicenseSection extends StatefulWidget {
  final LicenseController controller;
  final AppUpdateController? updateController;
  final ValueChanged<String> onFeedback;

  const SettingsLicenseSection({
    super.key,
    required this.controller,
    this.updateController,
    required this.onFeedback,
  });

  @override
  State<SettingsLicenseSection> createState() => _SettingsLicenseSectionState();
}

class _SettingsLicenseSectionState extends State<SettingsLicenseSection> {
  final TextEditingController _keyController = TextEditingController();
  bool _activating = false;
  String? _error;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _activateFromText() async {
    setState(() {
      _activating = true;
      _error = null;
    });
    final res = await widget.controller.activateKey(_keyController.text);
    if (!mounted) return;
    if (res.success && res.payload != null) {
      _keyController.clear();
      setState(() => _activating = false);
      widget.onFeedback('Activated license for ${res.payload!.licensee}');
      return;
    }
    setState(() {
      _activating = false;
      _error = res.errorMessage ?? 'Invalid license key.';
    });
  }

  Future<void> _loadLicenseFile() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Zestage License Key',
            extensions: ['zlic', 'lic', 'txt'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      final content = await File(file.path).readAsString();
      _keyController.text = content.trim();
      await _activateFromText();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not read license file: $e');
    }
  }

  Future<void> _confirmRemoveLicense() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StudioDialogFrame(
        title: 'Remove License From This PC?',
        maxWidth: 420,
        maxHeight: 220,
        footer: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            StudioButton(
              label: 'Cancel',
              variant: StudioButtonVariant.secondary,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(width: StudioSpacing.sm),
            StudioButton(
              label: 'Remove License',
              variant: StudioButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
        child: Text(
          'Zestage will return to evaluation mode on this machine. '
          'You can re-enter your license key anytime.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: context.studioPalette.textSecondary),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.clearLicense();
    if (!mounted) return;
    widget.onFeedback('License removed from this PC');
  }

  Future<void> _copyPurchaseLink() async {
    await Clipboard.setData(
      ClipboardData(text: LicenseController.purchaseUrl),
    );
    if (!mounted) return;
    widget.onFeedback(
      LicenseController.isTestMode
          ? 'Copied test checkout URL'
          : 'Copied license page URL',
    );
  }

  Future<void> _openPurchase() async {
    final opened = await openLicensePurchase();
    if (!mounted || opened) return;
    widget.onFeedback('Copied license checkout URL to clipboard');
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;
        final payload = state.payload;

        final badge = switch (state.status) {
          EvaluationStatus.licensed => const StudioStatusBadge(
            label: 'LICENSED',
            status: StudioBadgeStatus.ok,
          ),
          EvaluationStatus.evaluating => StudioStatusBadge(
            label: 'EVALUATION · ${state.daysRemaining} DAYS LEFT',
            status: StudioBadgeStatus.telemetry,
          ),
          EvaluationStatus.evaluationEnded => const StudioStatusBadge(
            label: 'EVALUATION ENDED',
            status: StudioBadgeStatus.accent,
          ),
        };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StudioCard(
              padding: const EdgeInsets.all(StudioSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StudioSectionHeader(
                    title: 'License Status',
                    trailing: Wrap(
                      spacing: StudioSpacing.xs,
                      runSpacing: StudioSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (LicenseController.isTestMode)
                          const StudioStatusBadge(
                            label: 'TEST CHECKOUT',
                            status: StudioBadgeStatus.accent,
                          ),
                        badge,
                      ],
                    ),
                  ),
                  const SizedBox(height: StudioSpacing.md),
                  if (state.isLicensed && payload != null) ...[
                    Text(
                      'Licensed to ${payload.licensee}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: StudioSpacing.xs),
                    Wrap(
                      spacing: StudioSpacing.md,
                      runSpacing: StudioSpacing.xs,
                      children: [
                        Text(
                          'Tier: ${payload.tier.displayName}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.textSecondary),
                        ),
                        Text(
                          'ID: ${payload.licenseId}',
                          style: StudioTypography.telemetry.copyWith(
                            color: palette.textMuted,
                          ),
                        ),
                        if (payload.extraCampuses != null)
                          Text(
                            'Campuses: ${payload.campusesCovered}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                        if (payload.email.isNotEmpty)
                          Text(
                            payload.email,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                      ],
                    ),
                    const SizedBox(height: StudioSpacing.md),
                    StudioButton(
                      label: 'Remove License',
                      icon: Icons.link_off_outlined,
                      dense: true,
                      variant: StudioButtonVariant.secondary,
                      onPressed: _confirmRemoveLicense,
                    ),
                  ] else ...[
                    Text(
                      state.status == EvaluationStatus.evaluationEnded
                          ? 'Your ${state.evaluationDays}-day evaluation has ended. '
                                'All features remain unlocked with zero watermarks.'
                          : 'Day ${state.daysElapsed + 1} of ${state.evaluationDays}-day '
                                'evaluation. All features remain unlocked forever—you '
                                'can purchase and activate a one-time license anytime.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: palette.textSecondary),
                    ),
                    const SizedBox(height: StudioSpacing.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(StudioRadii.xs),
                      child: LinearProgressIndicator(
                        value: state.evaluationProgress,
                        minHeight: 6,
                        backgroundColor: palette.border,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          state.status == EvaluationStatus.evaluationEnded
                              ? palette.accent
                              : palette.telemetry,
                        ),
                      ),
                    ),
                    const SizedBox(height: StudioSpacing.md),
                    TextField(
                      controller: _keyController,
                      maxLines: 3,
                      minLines: 2,
                      style: StudioTypography.telemetry.copyWith(fontSize: 12),
                      decoration: const InputDecoration(
                        labelText: 'Offline License Key',
                        hintText: 'Paste ZESTAGE-LIC1.... key here',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: StudioSpacing.xs),
                      Text(
                        _error!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: palette.emergencyRed),
                      ),
                    ],
                    const SizedBox(height: StudioSpacing.sm),
                    Wrap(
                      spacing: StudioSpacing.sm,
                      runSpacing: StudioSpacing.xs,
                      children: [
                        StudioButton(
                          label: _activating
                              ? 'Verifying…'
                              : 'Activate License',
                          icon: Icons.verified_outlined,
                          variant: StudioButtonVariant.primary,
                          onPressed: _activating ? null : _activateFromText,
                        ),
                        StudioButton(
                          label: 'Load .zlic File',
                          icon: Icons.file_open_outlined,
                          variant: StudioButtonVariant.secondary,
                          onPressed: _activating ? null : _loadLicenseFile,
                        ),
                        StudioButton(
                          label: 'Buy License',
                          icon: Icons.open_in_new,
                          variant: StudioButtonVariant.secondary,
                          onPressed: _openPurchase,
                        ),
                        StudioButton(
                          label: 'Copy License Link',
                          icon: Icons.copy_outlined,
                          variant: StudioButtonVariant.secondary,
                          onPressed: _copyPurchaseLink,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: StudioSpacing.md),
            StudioCard(
              padding: const EdgeInsets.all(StudioSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StudioSectionHeader(
                    title: 'About ${AppBranding.displayName}',
                    trailing: StudioStatusBadge(
                      label: 'v${AppBranding.version}',
                      status: StudioBadgeStatus.neutral,
                    ),
                  ),
                  const SizedBox(height: StudioSpacing.sm),
                  Text(
                    '${AppBranding.displayName} is built on a church-friendly '
                    'perpetual evaluation model: offline verification, zero '
                    'watermarks, and zero feature lockouts. Purchasing a '
                    'one-time license supports ongoing development and removes '
                    'the startup reminder.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.textSecondary),
                  ),
                  const SizedBox(height: StudioSpacing.sm),
                  Text(
                    '${LicenseController.isTestMode ? 'Test Checkout' : 'Docs & Licensing'}: ${LicenseController.purchaseUrl}',
                    style: StudioTypography.telemetry.copyWith(
                      color: palette.textMuted,
                    ),
                  ),
                  if (widget.updateController != null) ...[
                    const SizedBox(height: StudioSpacing.md),
                    Divider(color: palette.border, height: 1),
                    const SizedBox(height: StudioSpacing.md),
                    ListenableBuilder(
                      listenable: widget.updateController!,
                      builder: (context, _) {
                        final updates = widget.updateController!;
                        final uState = updates.state;
                        final release = uState.availableRelease;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: StudioSpacing.sm,
                              runSpacing: StudioSpacing.xs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (release != null)
                                  StudioButton(
                                    label: 'Update to ${release.tagName}',
                                    icon: Icons.system_update_alt,
                                    dense: true,
                                    variant: StudioButtonVariant.primary,
                                    onPressed: () => UpdateAvailableDialog.show(
                                      context: context,
                                      controller: updates,
                                    ),
                                  ),
                                StudioButton(
                                  label: uState.phase == UpdatePhase.checking
                                      ? 'Checking…'
                                      : 'Check for Updates',
                                  icon: Icons.refresh,
                                  dense: true,
                                  variant: StudioButtonVariant.secondary,
                                  onPressed: uState.isBusy
                                      ? null
                                      : () async {
                                          final found = await updates
                                              .checkForUpdates(silent: false);
                                          if (!context.mounted) return;
                                          if (found != null) {
                                            await UpdateAvailableDialog.show(
                                              context: context,
                                              controller: updates,
                                            );
                                          } else {
                                            widget.onFeedback(
                                              updates.state.errorMessage ??
                                                  'Zestage is up to date.',
                                            );
                                          }
                                        },
                                ),
                                if (uState.phase == UpdatePhase.upToDate)
                                  Text(
                                    'Up to date',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: palette.textMuted),
                                  ),
                              ],
                            ),
                            const SizedBox(height: StudioSpacing.xs),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch.adaptive(
                                  value: uState.autoCheckEnabled,
                                  onChanged: updates.setAutoCheckEnabled,
                                ),
                                const SizedBox(width: StudioSpacing.xs),
                                Text(
                                  'Check for updates on startup',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.textSecondary),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
