import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../broadcast/broadcast_hub.dart';
import '../../../broadcast/models/broadcast_packet.dart';
import '../../../broadcast/server/broadcast_address.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/slide_style.dart';
import '../../../domain/models/song_models.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/studio_button.dart';
import '../common/cue_content.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';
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
          customShaders: hub.customShaders,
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${hub.timerState.label.toUpperCase()}  ${_countdown(hub.timerState.remainingSeconds)}',
                              style: StudioTypography.telemetry.copyWith(
                                color: _timerColor(hub.timerState),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (hub.liveSlide.bullets.isNotEmpty &&
                                hub.liveSlide.isProgressiveReveal)
                              Text(
                                'STEP ${hub.liveSlide.visibleStep}/${hub.liveSlide.bullets.length}',
                                style: StudioTypography.telemetry.copyWith(
                                  fontSize: 10,
                                  color: StudioProjectionColors.cyan,
                                ),
                              ),
                          ],
                        ),
                        if (hub.stageAlert.isNotEmpty)
                          Text(
                            'ALERT: ${hub.stageAlert}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: StudioColors.emergencyRed,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              hub.liveSlide.category == SlideCategory.song
                                  ? ChordParser.stripChords(hub.liveSlide.body)
                                  : hub.liveSlide.body,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (hub.liveSlide.speakerNotes.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              'NOTES: ${hub.liveSlide.speakerNotes.trim()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF4BE277),
                                fontSize: 11,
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
                  customShaders: hub.customShaders,
                  style: SlideStyle.lowerThirdDefault,
                ),
        ),
      ],
    );
  }
}

String _countdown(int seconds) {
  final absolute = seconds.abs();
  final hours = absolute ~/ 3600;
  final minutes = (absolute % 3600) ~/ 60;
  final secs = absolute % 60;
  final sign = seconds < 0 ? '−' : '';
  if (hours > 0) {
    return '$sign$hours:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  return '$sign$minutes:${secs.toString().padLeft(2, '0')}';
}

Color _timerColor(StageTimerState timer) {
  if (timer.countUp) return StudioProjectionColors.cyan;
  if (timer.isOvertime || timer.isCritical) return StudioColors.emergencyRed;
  if (timer.isWarning) return StudioColors.accentAmber;
  return StudioProjectionColors.cyan;
}

enum _StageTimerUiMode { countdown, stopwatch, countToTime }

class StageMonitorWorkspace extends StatefulWidget {
  const StageMonitorWorkspace({
    super.key,
    required this.hub,
    required this.port,
    this.host = 'localhost',
    required this.step,
  });
  final BroadcastHub hub;
  final int port;
  final String host;
  final ValueChanged<int> step;

  @override
  State<StageMonitorWorkspace> createState() => _StageMonitorWorkspaceState();
}

class _StageMonitorWorkspaceState extends State<StageMonitorWorkspace> {
  final _alert = TextEditingController();
  final _customMinutes = TextEditingController();
  final _timerLabel = TextEditingController();
  final _notesController = TextEditingController();
  bool _editingNotes = false;
  String? _editingSlideId;
  bool _copiedUrl = false;

  String get _stageUrl =>
      broadcastEndpoint(widget.host, widget.port, '/stage').toString();

  @override
  void initState() {
    super.initState();
    _timerLabel.text = widget.hub.timerState.label;
  }

  @override
  void dispose() {
    _alert.dispose();
    _customMinutes.dispose();
    _timerLabel.dispose();
    _notesController.dispose();
    super.dispose();
  }

  _StageTimerUiMode _currentTimerMode(StageTimerState timer) {
    if (timer.isCountToTime) return _StageTimerUiMode.countToTime;
    if (timer.countUp) return _StageTimerUiMode.stopwatch;
    return _StageTimerUiMode.countdown;
  }

  Future<void> _pickTargetTime() async {
    final now = DateTime.now();
    final initial = TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30)));
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'Count down to target clock time',
    );
    if (picked == null || !mounted) return;
    var target = DateTime(
      now.year,
      now.month,
      now.day,
      picked.hour,
      picked.minute,
    );
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    widget.hub.setCountToTime(
      target,
      label: _timerLabel.text.trim().isEmpty ? 'Service' : _timerLabel.text.trim(),
    );
  }

  void _applyCustomMinutes() {
    final parsed = int.tryParse(_customMinutes.text.trim());
    if (parsed == null || parsed <= 0) return;
    widget.hub.setTimerPreset(
      parsed,
      label: _timerLabel.text.trim().isEmpty
          ? widget.hub.timerState.label
          : _timerLabel.text.trim(),
    );
    _customMinutes.clear();
  }

  Future<void> _copyStageUrl() async {
    await Clipboard.setData(ClipboardData(text: _stageUrl));
    if (!mounted) return;
    setState(() => _copiedUrl = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copiedUrl = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    final timer = hub.timerState;
    final timerMode = _currentTimerMode(timer);
    final timerColor = _timerColor(timer);

    if (_editingNotes && _editingSlideId != hub.liveSlide.id) {
      _editingNotes = false;
      _editingSlideId = null;
    }

    final statusLabel = timer.countUp
        ? (timer.isRunning ? 'STOPWATCH' : 'PAUSED')
        : timer.isOvertime
        ? 'OVERTIME'
        : timer.isCritical
        ? 'CRITICAL'
        : timer.isWarning
        ? 'WARNING'
        : timer.isRunning
        ? 'RUNNING'
        : 'PAUSED';

    final statusBadge = timer.isOvertime || timer.isCritical
        ? StudioBadgeStatus.live
        : timer.isWarning
        ? StudioBadgeStatus.accent
        : timer.isRunning
        ? StudioBadgeStatus.ok
        : StudioBadgeStatus.neutral;

    return DarkCalibratedMonitorScope(
      child: FloatingBayContainer(
        title: 'Stage Monitor',
        child: ListView(
          children: [
            _StageCard(
              title: 'Stage Clock & Countdown Timer',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: StudioSpacing.md,
                    runSpacing: StudioSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const StudioClock(style: TextStyle(fontSize: 26)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: StudioSpacing.md,
                          vertical: StudioSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(StudioRadii.sm),
                          border: Border.all(
                            color: timerColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              timer.label.toUpperCase(),
                              style: StudioTypography.telemetry.copyWith(
                                fontSize: 11,
                                color: StudioColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: StudioSpacing.sm),
                            Text(
                              _countdown(timer.remainingSeconds),
                              style: StudioTypography.telemetry.copyWith(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                color: timerColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StudioStatusBadge(
                        label: statusLabel,
                        status: statusBadge,
                      ),
                      StudioSegmentedControl<_StageTimerUiMode>(
                        labels: const {
                          _StageTimerUiMode.countdown: 'Countdown',
                          _StageTimerUiMode.stopwatch: 'Stopwatch',
                          _StageTimerUiMode.countToTime: 'To Time',
                        },
                        value: timerMode,
                        onChanged: (mode) {
                          if (mode == _StageTimerUiMode.stopwatch) {
                            hub.setTimerMode(countUp: true);
                          } else if (mode == _StageTimerUiMode.countdown) {
                            hub.setTimerMode(countUp: false);
                          } else {
                            _pickTargetTime();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: StudioSpacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(StudioRadii.xs),
                    child: LinearProgressIndicator(
                      value: timer.isOvertime ? 1.0 : timer.remainingFraction,
                      minHeight: 5,
                      backgroundColor: Colors.white10,
                      valueColor: AlwaysStoppedAnimation<Color>(timerColor),
                    ),
                  ),
                  const SizedBox(height: StudioSpacing.md),
                  Wrap(
                    spacing: StudioSpacing.sm,
                    runSpacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StudioButton(
                        label: timer.isRunning ? 'Pause' : 'Start',
                        icon: timer.isRunning ? Icons.pause : Icons.play_arrow,
                        variant: StudioButtonVariant.primary,
                        onPressed: timer.isRunning
                            ? hub.pauseTimer
                            : hub.startTimer,
                      ),
                      StudioButton(
                        label: 'Reset',
                        icon: Icons.restart_alt,
                        onPressed: () => hub.resetTimer(),
                      ),
                      for (final delta in const [-300, -60, 60, 300])
                        StudioButton(
                          label: delta > 0
                              ? '+${delta ~/ 60}m'
                              : '${delta ~/ 60}m',
                          dense: true,
                          onPressed: () => hub.adjustTimer(delta),
                        ),
                      if (timerMode == _StageTimerUiMode.countToTime)
                        StudioButton(
                          label: 'Pick Time',
                          icon: Icons.schedule,
                          dense: true,
                          onPressed: _pickTargetTime,
                        ),
                    ],
                  ),
                  const SizedBox(height: StudioSpacing.sm),
                  Wrap(
                    spacing: StudioSpacing.sm,
                    runSpacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final minutes in const [5, 10, 15, 20, 30, 45])
                        StudioButton(
                          label: '${minutes}m',
                          dense: true,
                          onPressed: () => hub.setTimerPreset(minutes),
                        ),
                      SizedBox(
                        width: 82,
                        child: TextField(
                          controller: _customMinutes,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Min',
                          ),
                          onSubmitted: (_) => _applyCustomMinutes(),
                        ),
                      ),
                      StudioButton(
                        label: 'Set',
                        dense: true,
                        onPressed: _applyCustomMinutes,
                      ),
                    ],
                  ),
                  const SizedBox(height: StudioSpacing.sm),
                  Wrap(
                    spacing: StudioSpacing.sm,
                    runSpacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final presetLabel in const [
                        'Sermon',
                        'Worship',
                        'Pre-Service',
                        'Offering',
                      ])
                        StudioButton(
                          label: presetLabel,
                          dense: true,
                          variant: timer.label == presetLabel
                              ? StudioButtonVariant.primary
                              : StudioButtonVariant.secondary,
                          onPressed: () {
                            _timerLabel.text = presetLabel;
                            hub.setTimerLabel(presetLabel);
                          },
                        ),
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: _timerLabel,
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: 'Custom label',
                          ),
                          onSubmitted: hub.setTimerLabel,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: timer.allowOvertime,
                            onChanged: (v) => hub.setTimerConfig(
                              allowOvertime: v ?? true,
                            ),
                          ),
                          const Text('Allow overtime'),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
                      trailing:
                          hub.liveSlide.bullets.isNotEmpty &&
                              hub.liveSlide.isProgressiveReveal
                          ? StudioStatusBadge(
                              label:
                                  'STEP ${hub.liveSlide.visibleStep}/${hub.liveSlide.bullets.length}',
                              status: StudioBadgeStatus.telemetry,
                            )
                          : null,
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
                      trailing: Wrap(
                        spacing: StudioSpacing.xs,
                        runSpacing: StudioSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const StudioStatusBadge(
                            label: 'STAGE ONLY',
                            status: StudioBadgeStatus.ok,
                          ),
                          StudioButton(
                            label: _editingNotes ? 'Save' : 'Edit Live',
                            dense: true,
                            variant: _editingNotes
                                ? StudioButtonVariant.primary
                                : StudioButtonVariant.secondary,
                            onPressed: () {
                              if (_editingNotes) {
                                hub.updateLiveSpeakerNotes(
                                  _notesController.text.trim(),
                                );
                                setState(() {
                                  _editingNotes = false;
                                  _editingSlideId = null;
                                });
                              } else {
                                _notesController.text =
                                    hub.liveSlide.speakerNotes;
                                setState(() {
                                  _editingNotes = true;
                                  _editingSlideId = hub.liveSlide.id;
                                });
                              }
                            },
                          ),
                        ],
                      ),
                      child: _editingNotes
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TextField(
                                  controller: _notesController,
                                  minLines: 4,
                                  maxLines: 8,
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Private notes synced only to /stage...',
                                  ),
                                ),
                                const SizedBox(height: StudioSpacing.sm),
                                Wrap(
                                  spacing: StudioSpacing.sm,
                                  children: [
                                    StudioButton(
                                      label: 'Cancel',
                                      dense: true,
                                      onPressed: () => setState(() {
                                        _editingNotes = false;
                                        _editingSlideId = null;
                                      }),
                                    ),
                                    if (hub.liveSlide.speakerNotes.isNotEmpty)
                                      StudioButton(
                                        label: 'Clear Notes',
                                        dense: true,
                                        onPressed: () {
                                          _notesController.clear();
                                          hub.updateLiveSpeakerNotes('');
                                          setState(() {
                                            _editingNotes = false;
                                            _editingSlideId = null;
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            )
                          : Text(
                              hub.liveSlide.speakerNotes.isEmpty
                                  ? 'No speaker notes for this slide. Click "Edit Live" to send private pulpit notes.'
                                  : hub.liveSlide.speakerNotes,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.45,
                                color: hub.liveSlide.speakerNotes.isEmpty
                                    ? StudioColors.textSecondary
                                    : StudioStageColors.primary,
                              ),
                            ),
                    ),
                    _StageCard(
                      title: 'Send Booth Alert to Stage Only',
                      trailing: StudioStatusBadge(
                        label: '${hub.server.stageClientCount} STAGE',
                        status: hub.server.stageClientCount > 0
                            ? StudioBadgeStatus.ok
                            : StudioBadgeStatus.neutral,
                      ),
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
                          const SizedBox(height: StudioSpacing.sm),
                          TextField(
                            controller: _alert,
                            decoration: const InputDecoration(
                              labelText: 'Booth alert',
                            ),
                            onSubmitted: (value) =>
                                hub.broadcastStageAlert(value.trim()),
                          ),
                          const SizedBox(height: StudioSpacing.sm),
                          Wrap(
                            spacing: StudioSpacing.sm,
                            runSpacing: StudioSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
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
                              StudioButton(
                                label: _copiedUrl ? 'Copied!' : 'Copy Stage URL',
                                icon: Icons.copy,
                                dense: true,
                                onPressed: _copyStageUrl,
                              ),
                            ],
                          ),
                          const SizedBox(height: StudioSpacing.sm),
                          Text(
                            '$_stageUrl  (?mode=pulpit | musician | timer)',
                            style: StudioTypography.telemetry,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                if (constraints.maxWidth < 780) {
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
    this.trailing,
  });
  final String title;
  final Widget child;
  final StudioCardTone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: StudioSpacing.bayGap),
    child: StudioCard(
      tone: tone,
      padding: const EdgeInsets.all(StudioSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (trailing == null) {
                return Text(title, style: Theme.of(context).textTheme.titleMedium);
              }
              return SizedBox(
                width: constraints.maxWidth,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: StudioSpacing.sm,
                  runSpacing: StudioSpacing.xs,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    trailing!,
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: StudioSpacing.sm),
          child,
        ],
      ),
    ),
  );
}
