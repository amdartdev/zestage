import 'package:flutter/material.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/slide_style.dart';
import '../../../domain/models/song_models.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/studio_button.dart';
import '../common/cue_content.dart';
import '../common/studio_primitives.dart';
import '../navigation/studio_workspace_rail.dart';

class StudioTransport extends StatelessWidget {
  const StudioTransport({
    super.key,
    required this.step,
    this.previousHint,
    this.nextHint,
  });

  final ValueChanged<int> step;
  final String? previousHint;
  final String? nextHint;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: StudioSpacing.sm,
    runSpacing: StudioSpacing.xs,
    children: [
      StudioButton(
        label: 'Previous',
        icon: Icons.chevron_left,
        dense: true,
        shortcutHint: previousHint,
        onPressed: () => step(-1),
      ),
      StudioButton(
        label: 'Next',
        icon: Icons.chevron_right,
        dense: true,
        shortcutHint: nextHint,
        variant: StudioButtonVariant.primary,
        onPressed: () => step(1),
      ),
    ],
  );
}

class StudioProgramPreview extends StatelessWidget {
  const StudioProgramPreview({
    super.key,
    required this.hub,
    required this.projectorActive,
  });

  final BroadcastHub hub;
  final bool projectorActive;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final mode = hub.displayState;
    final badge = switch (mode) {
      ScreenDisplayState.blackScreen => 'BLACKOUT',
      ScreenDisplayState.textCleared => 'BG ONLY',
      ScreenDisplayState.frozen => 'FROZEN',
      ScreenDisplayState.logoScreen => 'LOGO',
      ScreenDisplayState.displayed => projectorActive ? 'PGM LIVE' : 'PROGRAM',
    };
    final tally = mode == ScreenDisplayState.frozen
        ? palette.accent
        : projectorActive
        ? palette.live
        : null;
    return MonitorFrame16x9(
      tally: tally,
      statusBadge: DecoratedBox(
        decoration: BoxDecoration(
          color: tally == palette.live ? palette.liveControl : palette.subPanel,
          borderRadius: BorderRadius.circular(StudioRadii.xs),
          border: Border.all(
            color: tally == palette.live ? palette.liveBorder : palette.border,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            badge,
            style: StudioTypography.telemetry.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: tally == palette.live
                  ? palette.onLive
                  : palette.textPrimary,
            ),
          ),
        ),
      ),
      child: PanicOverlayLayer(
        displayState: mode,
        child: VirtualSlideCanvas(
          slide: hub.projectedSlide,
          displayState: mode,
          holdBackground: hub.frozenSlide != null,
          typography: hub.projectedTypography,
          layout: hub.projectedBroadcastLayout,
          isEcoMode: hub.lowSpecEcoMode,
        ),
      ),
    );
  }
}

class SecondaryFeedPreview extends StatefulWidget {
  const SecondaryFeedPreview({super.key, required this.hub});
  final BroadcastHub hub;

  @override
  State<SecondaryFeedPreview> createState() => _SecondaryFeedPreviewState();
}

class _SecondaryFeedPreviewState extends State<SecondaryFeedPreview> {
  bool _stage = false;

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return ListView(
      children: [
        StudioSegmentedControl<bool>(
          labels: const {false: 'OBS Lower-Third', true: 'Stage Preview'},
          value: _stage,
          onChanged: (value) => setState(() => _stage = value),
        ),
        const SizedBox(height: StudioSpacing.sm),
        MonitorFrame16x9(
          alpha: !_stage,
          child: _stage
              ? ColoredBox(
                  color: StudioStageColors.ground,
                  child: Padding(
                    padding: const EdgeInsets.all(StudioSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _countdown(hub.timerState.remainingSeconds),
                          style: StudioTypography.telemetry,
                        ),
                        if (hub.stageAlert.isNotEmpty)
                          Text('ALERT: ${hub.stageAlert}', maxLines: 1),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              ChordParser.stripChords(hub.liveSlide.body),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        Text(
                          'NEXT: ${hub.nextSlide?.header ?? 'End of current cue list'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                )
              : VirtualSlideCanvas(
                  slide: hub.projectedSlide,
                  displayState: hub.displayState,
                  typography: hub.projectedTypography,
                  layout: hub.projectedOverlayLayout,
                  style: SlideStyle.lowerThirdDefault,
                ),
        ),
      ],
    );
  }
}

String _countdown(int seconds) {
  final absolute = seconds.abs();
  return '${seconds < 0 ? '−' : ''}${absolute ~/ 60}:${(absolute % 60).toString().padLeft(2, '0')}';
}

class StageMonitorWorkspace extends StatefulWidget {
  const StageMonitorWorkspace({
    super.key,
    required this.hub,
    required this.port,
    required this.step,
  });
  final BroadcastHub hub;
  final int port;
  final ValueChanged<int> step;

  @override
  State<StageMonitorWorkspace> createState() => _StageMonitorWorkspaceState();
}

class _StageMonitorWorkspaceState extends State<StageMonitorWorkspace> {
  final _alert = TextEditingController();

  @override
  void dispose() {
    _alert.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    return DarkCalibratedMonitorScope(
      child: FloatingBayContainer(
        title: 'Stage Monitor',
        child: ListView(
          children: [
            Wrap(
              spacing: StudioSpacing.md,
              runSpacing: StudioSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Stage Time'),
                const StudioClock(style: TextStyle(fontSize: 26)),
                const Text('Sermon Countdown'),
                Text(
                  _countdown(hub.timerState.remainingSeconds),
                  style: StudioTypography.telemetry.copyWith(
                    fontSize: 28,
                    color: hub.timerState.remainingSeconds <= 0
                        ? StudioColors.emergencyRed
                        : hub.timerState.remainingSeconds <= 300
                        ? StudioColors.accentAmber
                        : StudioProjectionColors.cyan,
                  ),
                ),
                for (final minutes in const [5, 15, 30, 35])
                  StudioButton(
                    label: '${minutes}m',
                    dense: true,
                    onPressed: () => hub.setTimerPreset(minutes),
                  ),
                StudioButton(
                  label: hub.timerState.isRunning ? 'Pause' : 'Start',
                  variant: StudioButtonVariant.primary,
                  onPressed: hub.timerState.isRunning
                      ? hub.pauseTimer
                      : hub.startTimer,
                ),
                StudioButton(label: 'Reset', onPressed: () => hub.resetTimer()),
              ],
            ),
            const SizedBox(height: StudioSpacing.md),
            if (hub.stageAlert.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: StudioSpacing.bayGap),
                child: StudioAlertBanner(
                  label: 'BOOTH ALERT',
                  message: hub.stageAlert,
                  action: StudioButton(
                    label: 'Dismiss',
                    dense: true,
                    onPressed: () => hub.broadcastStageAlert(''),
                  ),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final current = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StageCard(
                      title: 'CURRENT SLIDE · ${hub.liveSlide.header}',
                      tone: StudioCardTone.live,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StudioTransport(step: widget.step),
                          const SizedBox(height: StudioSpacing.md),
                          CueChordPills(slide: hub.liveSlide),
                          Text.rich(
                            cueTextSpan(
                              hub.liveSlide,
                              ink: StudioStageColors.primary,
                              fontSize: 26,
                              weight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StageCard(
                      title: 'Up Next',
                      child: Text(
                        hub.nextSlide?.body ?? 'End of current cue list',
                      ),
                    ),
                  ],
                );
                final notes = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StageCard(
                      title: 'Private Speaker Notes',
                      child: Text(
                        hub.liveSlide.speakerNotes.isEmpty
                            ? 'No speaker notes'
                            : hub.liveSlide.speakerNotes,
                      ),
                    ),
                    _StageCard(
                      title: 'Send Booth Alert to Stage Only',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: StudioSpacing.sm,
                            runSpacing: StudioSpacing.xs,
                            children: [
                              for (final message in const [
                                '5 minutes remaining',
                                'Wrap up for closing hymn',
                                'Mic 2 battery low',
                              ])
                                StudioButton(
                                  label: message,
                                  dense: true,
                                  onPressed: () =>
                                      hub.broadcastStageAlert(message),
                                ),
                            ],
                          ),
                          TextField(
                            controller: _alert,
                            decoration: const InputDecoration(
                              labelText: 'Booth alert',
                            ),
                            onSubmitted: (value) =>
                                hub.broadcastStageAlert(value.trim()),
                          ),
                          Wrap(
                            spacing: StudioSpacing.sm,
                            children: [
                              StudioButton(
                                label: 'Send',
                                onPressed: () =>
                                    hub.broadcastStageAlert(_alert.text.trim()),
                              ),
                              if (hub.stageAlert.isNotEmpty)
                                StudioButton(
                                  label: 'Clear',
                                  onPressed: () => hub.broadcastStageAlert(''),
                                ),
                            ],
                          ),
                          Text(
                            'http://localhost:${widget.port}/stage',
                            style: StudioTypography.telemetry,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 630) {
                  return Column(children: [current, notes]);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 145, child: current),
                    const SizedBox(width: StudioSpacing.bayGap),
                    Expanded(flex: 85, child: notes),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.title,
    required this.child,
    this.tone = StudioCardTone.normal,
  });
  final String title;
  final Widget child;
  final StudioCardTone tone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: StudioSpacing.bayGap),
    child: StudioCard(
      tone: tone,
      padding: const EdgeInsets.all(StudioSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StudioSpacing.sm),
          child,
        ],
      ),
    ),
  );
}
