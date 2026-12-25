import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_branding.dart';
import '../../../core/licensing/license_controller.dart';
import '../../../core/licensing/license_models.dart';
import '../../../core/theme/studio_theme.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';
import 'license_purchase.dart';

/// Polite, WinRAR-style evaluation reminder shown once on startup after the
/// 40-day evaluation window has elapsed without a license key.
///
/// Church-safe guarantees:
/// - Never blocks or disables any feature.
/// - Instant dismissal via "Continue Evaluating" (no countdown delay).
/// - Never shown on Projector, OBS Overlay, NDI, or Stage Monitor outputs.
class EvaluationReminderDialog extends StatefulWidget {
  final LicenseController licenseController;
  final VoidCallback? onOpenLicenseSettings;

  const EvaluationReminderDialog({
    super.key,
    required this.licenseController,
    this.onOpenLicenseSettings,
  });

  static Future<void> show({
    required BuildContext context,
    required LicenseController licenseController,
    VoidCallback? onOpenLicenseSettings,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => EvaluationReminderDialog(
        licenseController: licenseController,
        onOpenLicenseSettings: onOpenLicenseSettings,
      ),
    );
  }

  @override
  State<EvaluationReminderDialog> createState() =>
      _EvaluationReminderDialogState();
}

class _EvaluationReminderDialogState extends State<EvaluationReminderDialog> {
  final TextEditingController _keyController = TextEditingController();
  bool _showKeyInput = false;
  bool _activating = false;
  String? _error;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    setState(() {
      _activating = true;
      _error = null;
    });
    final res = await widget.licenseController.activateKey(_keyController.text);
    if (!mounted) return;
    if (res.success && res.payload != null) {
      StudioToastOverlay.show(
        context,
        'Licensed to ${res.payload!.licensee}. Thank you for supporting ${AppBranding.displayName}!',
      );
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _activating = false;
      _error = res.errorMessage ?? 'Could not verify license key.';
    });
  }

  Future<void> _openPurchase() async {
    final opened = await openLicensePurchase();
    if (!mounted || opened) return;
    StudioToastOverlay.show(
      context,
      'Copied license checkout URL to clipboard.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final state = widget.licenseController.state;
    final isEvaluationEnded = state.status == EvaluationStatus.evaluationEnded;
    final statusBadge = isEvaluationEnded
        ? StudioStatusBadge(
            label: 'DAY ${state.daysElapsed} · EVALUATION',
            status: StudioBadgeStatus.accent,
          )
        : StudioStatusBadge(
            label: 'EVALUATION · ${state.daysRemaining} DAYS LEFT',
            status: StudioBadgeStatus.telemetry,
          );

    return StudioDialogFrame(
      title: 'Support ${AppBranding.displayName}',
      maxWidth: 540,
      maxHeight: _showKeyInput ? 470 : 350,
      footer: Wrap(
        spacing: StudioSpacing.sm,
        runSpacing: StudioSpacing.xs,
        alignment: WrapAlignment.end,
        children: [
          StudioButton(
            label: isEvaluationEnded ? 'Continue Evaluating' : 'Close',
            variant: StudioButtonVariant.secondary,
            onPressed: () => Navigator.of(context).pop(),
          ),
          if (widget.onOpenLicenseSettings != null)
            StudioButton(
              label: 'License Settings',
              icon: Icons.settings_outlined,
              variant: StudioButtonVariant.secondary,
              onPressed: () {
                Navigator.of(context).pop();
                widget.onOpenLicenseSettings!();
              },
            ),
          if (!_showKeyInput)
            StudioButton(
              label: 'Enter License Key',
              icon: Icons.vpn_key_outlined,
              variant: StudioButtonVariant.secondary,
              onPressed: () => setState(() => _showKeyInput = true),
            ),
          StudioButton(
            label: _showKeyInput ? 'Activate Key' : 'Buy License',
            icon: _showKeyInput
                ? Icons.check_circle_outline
                : Icons.open_in_new,
            variant: StudioButtonVariant.primary,
            onPressed: _activating
                ? null
                : (_showKeyInput ? _activate : _openPurchase),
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
                statusBadge,
                if (LicenseController.isTestMode)
                  const StudioStatusBadge(
                    label: 'TEST CHECKOUT',
                    status: StudioBadgeStatus.accent,
                  ),
                Text(
                  'v${AppBranding.version}',
                  style: StudioTypography.telemetry.copyWith(
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudioSpacing.md),
            Text(
              isEvaluationEnded
                  ? 'Your ${state.evaluationDays}-day evaluation period has ended.'
                  : 'Support ${AppBranding.displayName} anytime during your evaluation.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: StudioSpacing.xs),
            Text(
              isEvaluationEnded
                  ? '${AppBranding.displayName} remains 100% functional with zero '
                        'watermarks or feature limits—your Sunday service will never be '
                        'interrupted. If your church or ministry uses '
                        '${AppBranding.displayName} regularly, please consider purchasing '
                        'a one-time license to remove this reminder and support ongoing '
                        'development.'
                  : 'You are on day ${state.daysElapsed + 1} of your '
                        '${state.evaluationDays}-day evaluation. All features remain '
                        'unlocked with zero watermarks. You can purchase a one-time '
                        'perpetual license now to support development and activate '
                        'offline whenever you are ready.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: palette.textSecondary),
            ),
            if (_showKeyInput) ...[
              const SizedBox(height: StudioSpacing.md),
              TextField(
                controller: _keyController,
                maxLines: 3,
                minLines: 2,
                style: StudioTypography.telemetry.copyWith(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'License Key',
                  hintText: 'ZESTAGE-LIC1....',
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
            ],
          ],
        ),
      ),
    );
  }
}
