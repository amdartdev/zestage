import 'package:material_ui/material_ui.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/shortcuts/shortcut_controller.dart';
import '../../../core/shortcuts/studio_action.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../data/database/app_database.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';

/// Global 3-zone Broadcast Header Bar (56px min height) composed strictly from
/// reusable studio primitives ([ZestageBrandMark], [StudioStatusBadge],
/// [StudioCapsule], [StudioDropdown], [StudioTallyButton], [StudioButton]).
class BroadcastHeaderBar extends StatelessWidget {
  const BroadcastHeaderBar({
    super.key,
    required this.compact,
    required this.hub,
    required this.plans,
    required this.activePlanId,
    required this.playlistName,
    required this.projectorLive,
    required this.broadcastPort,
    required this.themeMode,
    required this.shortcutController,
    required this.onSelectPlan,
    required this.onOpenPlans,
    required this.onOpenQuickJump,
    required this.onToggleProjector,
    required this.onToggleNdi,
    required this.onToggleObs,
    this.scriptureListenerOpen = false,
    this.scriptureListenerActive = false,
    this.onToggleScriptureListener,
    required this.onTriggerPanic,
    required this.onThemeChanged,
  });

  final bool compact;
  final BroadcastHub hub;
  final List<ServicePlanSummary> plans;
  final String? activePlanId;
  final String playlistName;
  final bool projectorLive;
  final int broadcastPort;
  final String themeMode;
  final ShortcutController shortcutController;
  final ValueChanged<String> onSelectPlan;
  final VoidCallback onOpenPlans;
  final VoidCallback onOpenQuickJump;
  final VoidCallback onToggleProjector;
  final VoidCallback onToggleNdi;
  final VoidCallback onToggleObs;
  final bool scriptureListenerOpen;
  final bool scriptureListenerActive;
  final VoidCallback? onToggleScriptureListener;
  final ValueChanged<StudioAction> onTriggerPanic;
  final ValueChanged<String> onThemeChanged;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final selectedPlanId = plans.any((plan) => plan.id == activePlanId)
        ? activePlanId
        : null;

    final zones = [
      Wrap(
        spacing: StudioSpacing.sm,
        runSpacing: StudioSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const ZestageBrandMark(),
          Text('Zestage', style: Theme.of(context).textTheme.titleMedium),
          if (!compact)
            const StudioStatusBadge(
              label: 'STUDIO',
              status: StudioBadgeStatus.accent,
            ),
          StudioCapsule(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 164),
                  child: StudioDropdown<String>(
                    value: selectedPlanId,
                    isExpanded: true,
                    borderless: true,
                    hint: Text(
                      playlistName,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    items: [
                      for (final plan in plans)
                        DropdownMenuItem(
                          value: plan.id,
                          child: Text(
                            plan.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) onSelectPlan(value);
                    },
                  ),
                ),
                const SizedBox(width: StudioSpacing.xs),
                StudioButton(
                  label: 'Plans',
                  icon: Icons.folder_outlined,
                  dense: true,
                  variant: StudioButtonVariant.ghost,
                  onPressed: onOpenPlans,
                ),
              ],
            ),
          ),
          StudioButton(
            label: compact ? null : 'Quick Jump',
            tooltip: 'Quick Jump',
            icon: Icons.search,
            dense: true,
            shortcutHint: 'Ctrl+K',
            onPressed: onOpenQuickJump,
          ),
        ],
      ),
      StudioCapsule(
        child: Wrap(
          spacing: 3,
          runSpacing: 3,
          children: [
            Semantics(
              toggled: projectorLive,
              child: StudioTallyButton(
                label: 'Projector',
                active: projectorLive,
                tone: StudioTallyTone.live,
                onPressed: onToggleProjector,
              ),
            ),
            Semantics(
              toggled: hub.ndiOutputEnabled,
              child: StudioTallyButton(
                label: 'NDI',
                active: hub.ndiOutputEnabled,
                tone: StudioTallyTone.telemetry,
                onPressed: onToggleNdi,
              ),
            ),
            Semantics(
              toggled: hub.obsServerEnabled,
              child: StudioTallyButton(
                label: 'OBS :$broadcastPort',
                active: hub.obsServerEnabled,
                tone: StudioTallyTone.telemetry,
                onPressed: onToggleObs,
              ),
            ),
            if (onToggleScriptureListener != null)
              Semantics(
                toggled: scriptureListenerOpen || scriptureListenerActive,
                child: StudioTallyButton(
                  key: const ValueKey('header-listen-toggle'),
                  label: scriptureListenerActive ? 'Listening' : 'Listen',
                  active: scriptureListenerActive || scriptureListenerOpen,
                  tone: scriptureListenerActive
                      ? StudioTallyTone.live
                      : StudioTallyTone.telemetry,
                  onPressed: onToggleScriptureListener!,
                ),
              ),
          ],
        ),
      ),
      Wrap(
        spacing: StudioSpacing.sm,
        runSpacing: StudioSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StudioCapsule(
            child: Wrap(
              spacing: 3,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (mode, action, label) in const [
                  (
                    ScreenDisplayState.blackScreen,
                    StudioAction.blackout,
                    'Blackout',
                  ),
                  (
                    ScreenDisplayState.textCleared,
                    StudioAction.clearText,
                    'Clear',
                  ),
                  (ScreenDisplayState.frozen, StudioAction.freeze, 'Freeze'),
                  (ScreenDisplayState.logoScreen, StudioAction.logo, 'Logo'),
                ])
                  Semantics(
                    toggled: hub.isPanicActive(mode),
                    child: StudioButton(
                      key: ValueKey('panic-${action.name}'),
                      label: label,
                      dense: true,
                      shortcutHint: compact
                          ? null
                          : shortcutController.getShortcutHint(action),
                      variant: !hub.isPanicActive(mode)
                          ? StudioButtonVariant.ghost
                          : mode == ScreenDisplayState.frozen
                          ? StudioButtonVariant.primary
                          : StudioButtonVariant.danger,
                      onPressed: () => onTriggerPanic(action),
                    ),
                  ),
              ],
            ),
          ),
          StudioCapsule(
            pill: true,
            backgroundColor: palette.surface,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: StudioThemeSelector(
              value: themeMode,
              onChanged: onThemeChanged,
            ),
          ),
        ],
      ),
    ];

    return Material(
      color: palette.panel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: 56,
          minWidth: double.infinity,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StudioSpacing.md,
            vertical: StudioSpacing.sm,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth <= 1024) {
                return Wrap(
                  spacing: StudioSpacing.md,
                  runSpacing: StudioSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: zones,
                );
              }
              return Row(
                children: [
                  Expanded(flex: 42, child: zones[0]),
                  Expanded(flex: 22, child: Center(child: zones[1])),
                  Expanded(
                    flex: 36,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: zones[2],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
