import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/licensing/license_controller.dart';
import '../../../core/licensing/license_models.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';

enum StudioWorkspace {
  live('Live Studio', Icons.sensors),
  stage('Stage Monitor', Icons.desktop_windows_outlined),
  slides('Slides & Notes', Icons.slideshow_outlined),
  layouts('Output Layouts', Icons.dashboard_outlined),
  shaders('Shader Lab & Media', Icons.layers_outlined),
  settings('Settings', Icons.settings_outlined);

  const StudioWorkspace(this.label, this.icon);
  final String label;
  final IconData icon;
}

class StudioWorkspaceRail extends StatelessWidget {
  const StudioWorkspaceRail({
    super.key,
    required this.value,
    required this.collapsed,
    required this.compact,
    required this.onSelect,
    required this.onToggle,
    this.licenseController,
    this.onOpenLicenseDialog,
  });

  final StudioWorkspace value;
  final bool collapsed;
  final bool compact;
  final ValueChanged<StudioWorkspace> onSelect;
  final VoidCallback onToggle;
  final LicenseController? licenseController;
  final VoidCallback? onOpenLicenseDialog;

  @override
  Widget build(BuildContext context) {
    Widget section(String label) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StudioSpacing.sm,
        vertical: StudioSpacing.sm,
      ),
      child: collapsed
          ? const Divider(height: 1)
          : Text(label, style: Theme.of(context).textTheme.bodySmall),
    );
    Widget destination(StudioWorkspace workspace) => Semantics(
      selected: value == workspace,
      child: Container(
        height: 38,
        margin: const EdgeInsets.only(bottom: StudioSpacing.sm),
        child: StudioButton(
          key: ValueKey('workspace-${workspace.name}'),
          label: collapsed ? null : workspace.label,
          icon: workspace.icon,
          tooltip: workspace.label,
          leading: !collapsed,
          alignment: Alignment.centerLeft,
          dense: true,
          variant: value == workspace
              ? StudioButtonVariant.selected
              : StudioButtonVariant.ghost,
          onPressed: () => onSelect(workspace),
        ),
      ),
    );
    return SizedBox(
      width: collapsed ? 60 : (compact ? 164 : 196),
      child: FloatingBayContainer(
        padding: const EdgeInsets.all(StudioSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                children: [
                  section('Live'),
                  destination(StudioWorkspace.live),
                  destination(StudioWorkspace.stage),
                  section('Authoring'),
                  destination(StudioWorkspace.slides),
                  destination(StudioWorkspace.layouts),
                  destination(StudioWorkspace.shaders),
                ],
              ),
            ),
            section('System'),
            if (licenseController != null && onOpenLicenseDialog != null)
              ListenableBuilder(
                listenable: licenseController!,
                builder: (context, _) {
                  if (licenseController!.isLicensed) {
                    return const SizedBox.shrink();
                  }
                  final state = licenseController!.state;
                  final tooltip =
                      state.status == EvaluationStatus.evaluationEnded
                      ? 'Buy License (evaluation ended)'
                      : 'Buy License (${state.daysRemaining} days left in evaluation)';
                  return Container(
                    height: 38,
                    margin: const EdgeInsets.only(bottom: StudioSpacing.sm),
                    child: StudioButton(
                      key: const ValueKey('rail-buy-license'),
                      label: collapsed ? null : 'Buy License',
                      icon: Icons.verified_user_outlined,
                      tooltip: tooltip,
                      leading: !collapsed,
                      alignment: Alignment.centerLeft,
                      dense: true,
                      variant: StudioButtonVariant.ghost,
                      onPressed: onOpenLicenseDialog,
                    ),
                  );
                },
              ),
            destination(StudioWorkspace.settings),
            const Divider(),
            StudioButton(
              label: collapsed ? null : 'Collapse Rail',
              icon: collapsed ? Icons.chevron_right : Icons.chevron_left,
              tooltip: collapsed ? 'Expand Rail' : 'Collapse Rail',
              dense: true,
              leading: !collapsed,
              onPressed: onToggle,
            ),
          ],
        ),
      ),
    );
  }
}

class StudioClock extends StatefulWidget {
  const StudioClock({super.key, this.clock, this.style});

  final DateTime Function()? clock;
  final TextStyle? style;

  @override
  State<StudioClock> createState() => _StudioClockState();
}

class _StudioClockState extends State<StudioClock> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    final value = [
      now.hour,
      now.minute,
      now.second,
    ].map((part) => part.toString().padLeft(2, '0')).join(':');
    return Text(value, style: StudioTypography.telemetry.merge(widget.style));
  }
}

class StatusTelemetryBar extends StatelessWidget {
  const StatusTelemetryBar({
    super.key,
    required this.hub,
    required this.projectorActive,
    this.clock,
    this.licenseController,
    this.onOpenLicenseDialog,
  });

  final BroadcastHub hub;
  final bool projectorActive;
  final DateTime Function()? clock;
  final LicenseController? licenseController;
  final VoidCallback? onOpenLicenseDialog;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final outputs =
        projectorActive || hub.ndiOutputEnabled || hub.obsServerEnabled;
    final mode = hub.displayState;
    final label = switch (mode) {
      ScreenDisplayState.blackScreen => 'BLACKOUT',
      ScreenDisplayState.logoScreen => 'LOGO',
      ScreenDisplayState.textCleared => 'TEXT CLEARED',
      ScreenDisplayState.frozen => 'FROZEN',
      ScreenDisplayState.displayed =>
        outputs ? 'OUTPUTS ENABLED' : 'OUTPUTS OFF',
    };
    final color = mode != ScreenDisplayState.displayed
        ? palette.accent
        : projectorActive
        ? palette.live
        : outputs
        ? palette.telemetry
        : palette.textMuted;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: StudioSpacing.lg),
      decoration: BoxDecoration(
        color: palette.panel,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.circle, size: 7, color: color),
          const SizedBox(width: StudioSpacing.sm),
          Text(label, style: StudioTypography.telemetry.copyWith(color: color)),
          const SizedBox(width: StudioSpacing.md),
          Expanded(
            child: Text(
              'Program: ${hub.projectedSlide.header}   ·   Backdrop: ${hub.activeBackground.presetIdOrPath ?? hub.activeBackground.type.name}',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (hub.lowSpecEcoMode)
            const Padding(
              padding: EdgeInsets.only(right: StudioSpacing.md),
              child: Text('Eco preview'),
            ),
          if (licenseController != null && onOpenLicenseDialog != null)
            ListenableBuilder(
              listenable: licenseController!,
              builder: (context, _) {
                if (licenseController!.isLicensed) {
                  return const SizedBox.shrink();
                }
                final state = licenseController!.state;
                final ended = state.status == EvaluationStatus.evaluationEnded;
                final text = ended
                    ? 'Evaluation ended · Buy License'
                    : 'Eval · ${state.daysRemaining}d left · Buy License';
                final tint = ended ? palette.accent : palette.textSecondary;
                return Padding(
                  padding: const EdgeInsets.only(right: StudioSpacing.md),
                  child: Tooltip(
                    message: 'Purchase or activate a Zestage license',
                    child: InkWell(
                      key: const ValueKey('status-buy-license'),
                      borderRadius: BorderRadius.circular(StudioRadii.xs),
                      onTap: onOpenLicenseDialog,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          text,
                          style: StudioTypography.telemetry.copyWith(
                            color: tint,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          StudioClock(clock: clock),
        ],
      ),
    );
  }
}
