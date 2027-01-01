import 'package:material_ui/material_ui.dart';
import 'package:scripture_listener/scripture_listener.dart';

import '../../../core/scripture_listener/live_scripture_controller.dart';
import '../../../core/theme/studio_theme.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';
import 'audio_level_meter.dart';
import 'audio_source_selector.dart';
import 'auto_project_controls.dart';
import 'scripture_suggestion_card.dart';
import 'transcript_history_view.dart';

/// Dockable Operator Studio panel for live speech-to-text scripture detection.
///
/// Built from Zestage's reusable `studio_primitives` (`FloatingBayContainer`,
/// `StudioButton`, `StudioStatusBadge`, `StudioSegmentedControl`,
/// `StudioDropdown`, `AutoProjectControls`, `AudioLevelMeter`,
/// `ScriptureSuggestionCard`) with `RepaintBoundary` isolation and subtle,
/// reduced-motion-aware micro-animations.
class LiveScripturePanel extends StatefulWidget {
  final LiveScriptureController controller;
  final ValueChanged<String> onPreviewReference;
  final ValueChanged<String> onGoLiveReference;
  final ValueChanged<String>? onAddReferenceToPlan;
  final ValueChanged<String>? onFeedback;
  final VoidCallback onOpenSettings;
  final VoidCallback onClose;

  const LiveScripturePanel({
    super.key,
    required this.controller,
    required this.onPreviewReference,
    required this.onGoLiveReference,
    this.onAddReferenceToPlan,
    this.onFeedback,
    required this.onOpenSettings,
    required this.onClose,
  });

  @override
  State<LiveScripturePanel> createState() => _LiveScripturePanelState();
}

class _LiveScripturePanelState extends State<LiveScripturePanel> {
  int _activeTab = 0; // 0 = Detected Scriptures, 1 = Searchable Transcript History

  @override
  void initState() {
    super.initState();
    if (widget.controller.devices.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.refreshDevices();
      });
    }
  }

  StudioBadgeStatus _engineBadgeStatus(String badge) {
    switch (badge) {
      case 'PARAKEET':
      case 'DEEPGRAM':
      case 'ZIPFORMER':
        return StudioBadgeStatus.ok;
      case 'FAILOVER':
        return StudioBadgeStatus.accent;
      default:
        return StudioBadgeStatus.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.controller,
        widget.controller.settingsController,
      ]),
      builder: (context, _) {
        final ctrl = widget.controller;
        final settings = ctrl.settingsController.settings;
        final isHybrid = ctrl.isHybridMode;

        return SizedBox(
          width: 344,
          child: FloatingBayContainer(
            title: 'Live Scripture',
            actions: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StudioStatusBadge(
                  label: ctrl.activeEngineBadge,
                  status: _engineBadgeStatus(ctrl.activeEngineBadge),
                ),
                const SizedBox(width: 4),
                StudioButton(
                  icon: Icons.tune_rounded,
                  tooltip: 'Live Transcription Settings',
                  dense: true,
                  variant: StudioButtonVariant.ghost,
                  onPressed: widget.onOpenSettings,
                ),
                StudioButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Close Live Scripture Panel',
                  dense: true,
                  variant: StudioButtonVariant.ghost,
                  onPressed: widget.onClose,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Primary Start/Stop + Local vs Hybrid toggle
                Row(
                  children: [
                    Expanded(
                      child: StudioButton(
                        key: const ValueKey('live-scripture-toggle-btn'),
                        label: ctrl.isStarting
                            ? 'Starting...'
                            : ctrl.isListening
                                ? 'Stop Listening'
                                : 'Start Listening',
                        icon: ctrl.isListening
                            ? Icons.stop_rounded
                            : Icons.graphic_eq_rounded,
                        dense: true,
                        variant: ctrl.isListening
                            ? StudioButtonVariant.danger
                            : StudioButtonVariant.primary,
                        onPressed: ctrl.isStarting
                            ? null
                            : () {
                                if (ctrl.isListening) {
                                  ctrl.stopListening();
                                } else {
                                  ctrl.startListening();
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: StudioSpacing.xs),
                    StudioSegmentedControl<bool>(
                      labels: const {false: 'Local', true: 'Hybrid'},
                      value: isHybrid,
                      onChanged: (hybrid) => ctrl.setHybridMode(hybrid),
                    ),
                  ],
                ),

                const SizedBox(height: StudioSpacing.sm),

                // 2. Audio source selector + isolated live RMS meter
                AudioSourceSelector(
                  compact: true,
                  devices: ctrl.devices,
                  selectedDeviceName: settings.scriptureListenerDeviceName,
                  useLoopback: settings.scriptureListenerUseLoopback,
                  onSelected: ({String? deviceName, required bool loopback}) {
                    ctrl.selectAudioSource(
                      deviceName: deviceName,
                      loopback: loopback,
                    );
                  },
                  onRefresh: ctrl.refreshDevices,
                ),
                const SizedBox(height: StudioSpacing.xs),
                AudioLevelMeter(
                  rms: ctrl.currentRms,
                  droppedSamples: ctrl.droppedSamples,
                  listening: ctrl.isListening,
                ),

                const SizedBox(height: StudioSpacing.sm),

                // 3. Inline Auto-Project control (OFF by default; 90% base confidence)
                AutoProjectControls(
                  compact: true,
                  enabled: settings.scriptureListenerAutoProject,
                  minConfidence: settings.scriptureListenerAutoProjectConfidence,
                  autoProjectFollowUps:
                      settings.scriptureListenerAutoProjectFollowUps,
                  onEnabledChanged: (val) {
                    ctrl.settingsController.updateSettings(
                      settings.copyWith(scriptureListenerAutoProject: val),
                    );
                  },
                  onConfidenceChanged: (val) {
                    ctrl.settingsController.updateSettings(
                      settings.copyWith(
                        scriptureListenerAutoProjectConfidence: val,
                      ),
                    );
                  },
                  onAutoProjectFollowUpsChanged: (val) {
                    ctrl.settingsController.updateSettings(
                      settings.copyWith(
                        scriptureListenerAutoProjectFollowUps: val,
                      ),
                    );
                  },
                ),

                // Missing model inline download prompt
                if (ctrl.missingModelSpec != null) ...[
                  const SizedBox(height: StudioSpacing.sm),
                  _MissingModelPrompt(
                    spec: ctrl.missingModelSpec!,
                    progress: ctrl.downloadProgress,
                    onDownload: ctrl.downloadMissingModelAndStart,
                  ),
                ],

                // Status / error banner
                if (ctrl.errorMessage != null || ctrl.statusMessage != null) ...[
                  const SizedBox(height: StudioSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: StudioSpacing.sm,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ctrl.errorMessage != null
                          ? palette.error.withValues(alpha: 0.12)
                          : palette.subPanel,
                      borderRadius: BorderRadius.circular(StudioRadii.sm),
                      border: Border.all(
                        color: ctrl.errorMessage != null
                            ? palette.error.withValues(alpha: 0.45)
                            : palette.border,
                      ),
                    ),
                    child: Text(
                      ctrl.errorMessage ?? ctrl.statusMessage!,
                      style: TextStyle(
                        color: ctrl.errorMessage != null
                            ? palette.error
                            : palette.textSecondary,
                        fontSize: 11.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],

                const SizedBox(height: StudioSpacing.sm),

                // 4. Segmented switcher: Detected Scriptures vs Searchable Session Transcript
                StudioSegmentedControl<int>(
                  labels: {
                    0: 'Scriptures (${ctrl.suggestions.length})',
                    1: 'Transcript (${ctrl.sessionTranscripts.length})',
                  },
                  value: _activeTab,
                  onChanged: (tab) => setState(() => _activeTab = tab),
                ),

                const SizedBox(height: StudioSpacing.sm),

                Expanded(
                  child: AnimatedSwitcher(
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: _activeTab == 1
                        ? TranscriptHistoryView(
                            key: const ValueKey('tab-transcript'),
                            controller: ctrl,
                            onCopiedFeedback: widget.onFeedback,
                          )
                        : Column(
                            key: const ValueKey('tab-scriptures'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Compact latest-line ticker (tap to jump to full transcript)
                              InkWell(
                                onTap: () => setState(() => _activeTab = 1),
                                borderRadius: BorderRadius.circular(
                                  StudioRadii.sm,
                                ),
                                child: RepaintBoundary(
                                  child: Container(
                                    padding: const EdgeInsets.all(
                                      StudioSpacing.sm,
                                    ),
                                    constraints: const BoxConstraints(
                                      minHeight: 46,
                                      maxHeight: 62,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.subPanel,
                                      borderRadius: BorderRadius.circular(
                                        StudioRadii.sm,
                                      ),
                                      border: Border.all(color: palette.border),
                                    ),
                                    child: Align(
                                      alignment: Alignment.topLeft,
                                      child: Text(
                                        ctrl.livePartialTranscript.isNotEmpty
                                            ? ctrl.livePartialTranscript
                                            : ctrl.recentTranscripts.isNotEmpty
                                                ? ctrl
                                                    .recentTranscripts
                                                    .first
                                                    .text
                                                : ctrl.isListening
                                                    ? 'Listening for scripture references...'
                                                    : 'Press Start Listening to transcribe sermon audio.',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: ctrl
                                                  .livePartialTranscript
                                                  .isNotEmpty
                                              ? palette.textPrimary
                                              : palette.textSecondary,
                                          fontSize: 12,
                                          fontStyle: ctrl
                                                  .livePartialTranscript
                                                  .isNotEmpty
                                              ? FontStyle.italic
                                              : FontStyle.normal,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: StudioSpacing.sm),
                              Row(
                                children: [
                                  Text(
                                    'Detected Scriptures',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (ctrl.suggestions.isNotEmpty)
                                    StudioButton(
                                      label: 'Clear',
                                      dense: true,
                                      variant: StudioButtonVariant.ghost,
                                      onPressed: ctrl.clearSuggestions,
                                    ),
                                ],
                              ),
                              const SizedBox(height: StudioSpacing.xs),
                              Expanded(
                                child: ctrl.suggestions.isEmpty
                                    ? Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(
                                            StudioSpacing.md,
                                          ),
                                          child: Text(
                                            'Spoken references (e.g. "John 3:16") and quoted verses will appear here for 1-click Preview or Go Live.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: palette.textMuted,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      )
                                    : ListView.separated(
                                        itemCount: ctrl.suggestions.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(
                                              height: StudioSpacing.xs,
                                            ),
                                        itemBuilder: (context, index) {
                                          final cand = ctrl.suggestions[index];
                                          return ScriptureSuggestionCard(
                                            key: ValueKey(cand.id),
                                            candidate: cand,
                                            onPreview: () =>
                                                widget.onPreviewReference(
                                                  cand.reference,
                                                ),
                                            onGoLive: () =>
                                                widget.onGoLiveReference(
                                                  cand.reference,
                                                ),
                                            onAddToPlan:
                                                widget.onAddReferenceToPlan ==
                                                    null
                                                ? null
                                                : () => widget
                                                    .onAddReferenceToPlan!(
                                                      cand.reference,
                                                    ),
                                          );
                                        },
                                      ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MissingModelPrompt extends StatelessWidget {
  final SpeechModelSpec spec;
  final SpeechModelDownloadProgress? progress;
  final VoidCallback onDownload;

  const _MissingModelPrompt({
    required this.spec,
    required this.progress,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Container(
      padding: const EdgeInsets.all(StudioSpacing.sm),
      decoration: BoxDecoration(
        color: palette.accentAmber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(StudioRadii.md),
        border: Border.all(color: palette.accentAmber.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${spec.name} is not downloaded yet (~${spec.approxSizeMb} MB).',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: StudioSpacing.xs),
          if (progress != null) ...[
            LinearProgressIndicator(
              value: progress!.phase == SpeechModelDownloadPhase.extracting
                  ? null
                  : progress!.fraction,
            ),
            const SizedBox(height: 4),
            Text(
              progress!.phase == SpeechModelDownloadPhase.extracting
                  ? 'Extracting model...'
                  : 'Downloading ${(progress!.receivedBytes / (1024 * 1024)).toStringAsFixed(0)} / ${(progress!.totalBytes / (1024 * 1024)).toStringAsFixed(0)} MB',
              style: TextStyle(color: palette.textSecondary, fontSize: 11),
            ),
          ] else
            StudioButton(
              label: 'Download & Start',
              icon: Icons.download_rounded,
              dense: true,
              variant: StudioButtonVariant.primary,
              onPressed: onDownload,
            ),
        ],
      ),
    );
  }
}
