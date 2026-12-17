import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import 'search_input_field.dart';
import 'studio_button.dart';
import 'studio_status_badge.dart';
import 'studio_surfaces.dart';

/// Per-item execution state during a bulk catalog operation.
enum StudioCatalogItemBatchState { none, queued, running, done, failed }

/// Responsive filter bar shared across catalog dialogs (Songbook Catalog,
/// Bible Versions Manager): [SearchInputField] + optional language & feed
/// dropdowns + optional trailing action (e.g. Refresh).
class StudioCatalogFilterBar extends StatelessWidget {
  const StudioCatalogFilterBar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    this.onClearSearch,
    this.selectedLanguage,
    this.languageOptions = const {},
    this.onLanguageChanged,
    this.allLanguagesLabel = 'All Languages',
    this.selectedFeedId,
    this.feedOptions = const {},
    this.onFeedChanged,
    this.allFeedsLabel = 'All Feeds',
    this.trailing,
  });

  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback? onClearSearch;

  final String? selectedLanguage;
  final Map<String, String> languageOptions;
  final ValueChanged<String?>? onLanguageChanged;
  final String allLanguagesLabel;

  final String? selectedFeedId;
  final Map<String, String> feedOptions;
  final ValueChanged<String?>? onFeedChanged;
  final String allFeedsLabel;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 600.0;
        final searchMaxW = maxW < 420 ? maxW : 280.0;
        final dropdownMaxW = maxW < 420 ? maxW : 176.0;

        return Wrap(
          spacing: StudioSpacing.sm,
          runSpacing: StudioSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: searchMaxW),
              child: SearchInputField(
                controller: searchController,
                hintText: searchHint,
                shortcutHint: null,
                onChanged: onSearchChanged,
                onClear: onClearSearch,
              ),
            ),
            if (onLanguageChanged != null && languageOptions.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: dropdownMaxW),
                child: StudioDropdown<String?>(
                  value: languageOptions.containsKey(selectedLanguage)
                      ? selectedLanguage
                      : null,
                  isExpanded: true,
                  hint: Text(
                    allLanguagesLabel,
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        allLanguagesLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final entry in languageOptions.entries)
                      DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: onLanguageChanged,
                ),
              ),
            if (onFeedChanged != null && feedOptions.length > 1)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: dropdownMaxW),
                child: StudioDropdown<String?>(
                  value: feedOptions.containsKey(selectedFeedId)
                      ? selectedFeedId
                      : null,
                  isExpanded: true,
                  hint: Text(
                    allFeedsLabel,
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        allFeedsLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final entry in feedOptions.entries)
                      DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: onFeedChanged,
                ),
              ),
            ?trailing,
          ],
        );
      },
    );
  }
}

/// Recessed [StudioCapsule] batch toolbar for multi-select, Install All /
/// Install Selected, Update All, and bulk removal across catalog dialogs.
class StudioCatalogBatchBar extends StatelessWidget {
  const StudioCatalogBatchBar({
    super.key,
    required this.visibleCount,
    required this.selectedCount,
    required this.uninstalledCount,
    required this.outdatedCount,
    required this.isAllVisibleSelected,
    required this.isAnyVisibleSelected,
    required this.isBatchRunning,
    required this.onToggleSelectAll,
    required this.onClearSelection,
    this.selectedInstalledCount = 0,
    this.scopedFeedName,
    this.onInstallSelected,
    this.onRemoveSelected,
    this.onInstallAll,
    this.onUpdateAll,
  });

  final int visibleCount;
  final int selectedCount;
  final int uninstalledCount;
  final int outdatedCount;
  final int selectedInstalledCount;
  final bool isAllVisibleSelected;
  final bool isAnyVisibleSelected;
  final bool isBatchRunning;
  final String? scopedFeedName;
  final ValueChanged<bool> onToggleSelectAll;
  final VoidCallback onClearSelection;
  final VoidCallback? onInstallSelected;
  final VoidCallback? onRemoveSelected;
  final VoidCallback? onInstallAll;
  final VoidCallback? onUpdateAll;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final bool? checkboxValue = visibleCount == 0
        ? false
        : isAllVisibleSelected
        ? true
        : (isAnyVisibleSelected ? null : false);

    final installAllLabel = scopedFeedName != null
        ? 'Install Feed ($uninstalledCount)'
        : 'Install All ($uninstalledCount)';

    return StudioCapsule(
      padding: const EdgeInsets.symmetric(
        horizontal: StudioSpacing.sm,
        vertical: StudioSpacing.xs,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: StudioSpacing.sm,
        runSpacing: StudioSpacing.xs,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                label: isAllVisibleSelected
                    ? 'Deselect all visible items'
                    : 'Select all $visibleCount visible items',
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Checkbox(
                    tristate: true,
                    value: checkboxValue,
                    activeColor: palette.accent,
                    checkColor: palette.onAccent,
                    onChanged: isBatchRunning || visibleCount == 0
                        ? null
                        : (_) => onToggleSelectAll(!isAllVisibleSelected),
                  ),
                ),
              ),
              const SizedBox(width: StudioSpacing.xs),
              Text(
                selectedCount > 0
                    ? '$selectedCount selected'
                    : 'Select All ($visibleCount)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (selectedCount > 0) ...[
                const SizedBox(width: StudioSpacing.xs),
                StudioButton(
                  label: 'Clear',
                  dense: true,
                  variant: StudioButtonVariant.ghost,
                  tooltip: 'Clear current selection',
                  onPressed: isBatchRunning ? null : onClearSelection,
                ),
              ],
            ],
          ),
          Wrap(
            spacing: StudioSpacing.xs,
            runSpacing: StudioSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (selectedCount > 0) ...[
                if (onInstallSelected != null)
                  StudioButton(
                    label: 'Install Selected ($selectedCount)',
                    icon: Icons.download_rounded,
                    dense: true,
                    variant: StudioButtonVariant.primary,
                    tooltip: 'Install or update all selected items',
                    onPressed: isBatchRunning ? null : onInstallSelected,
                  ),
                if (onRemoveSelected != null && selectedInstalledCount > 0)
                  StudioButton(
                    label: 'Remove Selected ($selectedInstalledCount)',
                    dense: true,
                    variant: StudioButtonVariant.secondary,
                    tooltip: 'Remove selected installed items',
                    onPressed: isBatchRunning ? null : onRemoveSelected,
                  ),
              ] else ...[
                if (onInstallAll != null && uninstalledCount > 0)
                  StudioButton(
                    label: installAllLabel,
                    icon: Icons.download_for_offline_outlined,
                    dense: true,
                    variant: StudioButtonVariant.primary,
                    tooltip: 'Install all available items in this view',
                    onPressed: isBatchRunning ? null : onInstallAll,
                  ),
                if (onUpdateAll != null && outdatedCount > 0)
                  StudioButton(
                    label: 'Update All ($outdatedCount)',
                    icon: Icons.system_update_alt_rounded,
                    dense: true,
                    variant: StudioButtonVariant.secondary,
                    tooltip: 'Update all outdated installed items',
                    onPressed: isBatchRunning ? null : onUpdateAll,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Sticky progress / partial-failure banner for batch catalog operations.
class StudioBatchProgressBanner extends StatelessWidget {
  const StudioBatchProgressBanner({
    super.key,
    required this.isRunning,
    required this.statusTitle,
    this.currentItemLabel,
    this.progress = 0.0,
    this.isCancelling = false,
    this.onCancel,
    this.summaryMessage,
    this.failedCount = 0,
    this.onRetryFailed,
    this.onDismiss,
  });

  final bool isRunning;
  final String statusTitle;
  final String? currentItemLabel;
  final double progress;
  final bool isCancelling;
  final VoidCallback? onCancel;
  final String? summaryMessage;
  final int failedCount;
  final VoidCallback? onRetryFailed;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;

    if (isRunning) {
      return Semantics(
        liveRegion: true,
        child: StudioCard(
          tone: StudioCardTone.selected,
          radius: StudioRadii.sm,
          padding: const EdgeInsets.all(StudioSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusTitle,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                        ),
                        if (currentItemLabel != null &&
                            currentItemLabel!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            currentItemLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onCancel != null) ...[
                    const SizedBox(width: StudioSpacing.sm),
                    StudioButton(
                      label: isCancelling ? 'Cancelling...' : 'Cancel',
                      dense: true,
                      variant: StudioButtonVariant.secondary,
                      tooltip: 'Cancel remaining queued items',
                      onPressed: isCancelling ? null : onCancel,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: StudioSpacing.sm),
              LinearProgressIndicator(
                value: progress > 0 ? progress.clamp(0.0, 1.0) : null,
                color: palette.accent,
                semanticsLabel: statusTitle,
              ),
            ],
          ),
        ),
      );
    }

    if (summaryMessage != null && summaryMessage!.isNotEmpty) {
      return Semantics(
        liveRegion: true,
        child: StudioAlertBanner(
          tone: StudioAlertTone.warning,
          label: failedCount > 0 ? 'PARTIAL' : 'CANCELLED',
          message: summaryMessage!,
          action: Wrap(
            spacing: StudioSpacing.xs,
            runSpacing: StudioSpacing.xs,
            children: [
              if (failedCount > 0 && onRetryFailed != null)
                StudioButton(
                  label: 'Retry Failed ($failedCount)',
                  dense: true,
                  variant: StudioButtonVariant.primary,
                  tooltip: 'Retry only the failed items',
                  onPressed: onRetryFailed,
                ),
              if (onDismiss != null)
                StudioButton(
                  label: 'Dismiss',
                  dense: true,
                  variant: StudioButtonVariant.ghost,
                  onPressed: onDismiss,
                ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

/// Responsive catalog item card built on [StudioCard] with optional multi-select
/// checkbox, metadata/badges, `< 465px` Column/Row breakpoint, and batch status.
class StudioCatalogItemCard extends StatelessWidget {
  const StudioCatalogItemCard({
    super.key,
    required this.title,
    required this.actions,
    this.leading,
    this.badges = const [],
    this.description,
    this.metaLine,
    this.highlighted = false,
    this.selected,
    this.onSelectedChanged,
    this.selectionEnabled = true,
    this.progress,
    this.batchState = StudioCatalogItemBatchState.none,
    this.errorText,
    this.footer,
  });

  final Widget? leading;
  final String title;
  final List<Widget> badges;
  final String? description;
  final String? metaLine;
  final Widget actions;
  final bool highlighted;
  final bool? selected;
  final ValueChanged<bool?>? onSelectedChanged;
  final bool selectionEnabled;
  final double? progress;
  final StudioCatalogItemBatchState batchState;
  final String? errorText;
  final Widget? footer;

  Widget _buildTrailing(BuildContext context, StudioPalette palette) {
    if (progress != null) {
      final pct = (progress!.clamp(0.0, 1.0) * 100).round();
      return SizedBox(
        width: 96,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: progress! > 0 ? progress!.clamp(0.0, 1.0) : null,
              color: palette.accent,
              semanticsLabel: 'Installing $title, $pct percent',
            ),
            const SizedBox(height: StudioSpacing.xs),
            Text(
              '$pct%',
              style: StudioTypography.telemetry.copyWith(
                fontSize: 10,
                color: palette.textMuted,
              ),
            ),
          ],
        ),
      );
    }

    return switch (batchState) {
      StudioCatalogItemBatchState.queued => const StudioStatusBadge(
        label: 'Queued',
        status: StudioBadgeStatus.neutral,
      ),
      StudioCatalogItemBatchState.running => SizedBox(
        width: 96,
        child: LinearProgressIndicator(
          color: palette.accent,
          semanticsLabel: 'Installing $title',
        ),
      ),
      StudioCatalogItemBatchState.done => const StudioStatusBadge(
        label: 'Installed',
        status: StudioBadgeStatus.ok,
      ),
      StudioCatalogItemBatchState.failed => const StudioStatusBadge(
        label: 'Failed',
        status: StudioBadgeStatus.live,
      ),
      StudioCatalogItemBatchState.none => actions,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final isChecked = selected == true;
    final tone = isChecked
        ? StudioCardTone.selected
        : (highlighted ? StudioCardTone.accent : StudioCardTone.normal);

    final metadata = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null) ...[
          Semantics(
            label: 'Select $title',
            child: SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: isChecked,
                activeColor: palette.accent,
                checkColor: palette.onAccent,
                onChanged: selectionEnabled && progress == null
                    ? onSelectedChanged
                    : null,
              ),
            ),
          ),
          const SizedBox(width: StudioSpacing.sm),
        ],
        if (leading != null) ...[
          leading!,
          const SizedBox(width: StudioSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: StudioSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  ...badges,
                ],
              ),
              if (description != null && description!.isNotEmpty) ...[
                const SizedBox(height: StudioSpacing.xs),
                Text(
                  description!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: palette.textSecondary,
                  ),
                ),
              ],
              if (metaLine != null && metaLine!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  metaLine!,
                  style: StudioTypography.telemetry.copyWith(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final trailing = _buildTrailing(context, palette);

    return StudioCard(
      tone: tone,
      radius: StudioRadii.sm,
      padding: const EdgeInsets.all(StudioSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 465) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    metadata,
                    const SizedBox(height: StudioSpacing.sm),
                    Align(alignment: Alignment.centerRight, child: trailing),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: metadata),
                  const SizedBox(width: StudioSpacing.md),
                  trailing,
                ],
              );
            },
          ),
          if (errorText != null && errorText!.isNotEmpty) ...[
            const SizedBox(height: StudioSpacing.xs),
            Text(
              errorText!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.emergencyRed,
              ),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: StudioSpacing.sm),
            footer!,
          ],
        ],
      ),
    );
  }
}
