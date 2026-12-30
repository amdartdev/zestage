import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:scripture_listener/scripture_listener.dart';

import '../../core/scripture_listener/live_scripture_controller.dart';
import '../../core/theme/studio_theme.dart';
import '../../settings/services/settings_controller.dart';
import '../components/common/studio_button.dart';
import '../components/common/studio_primitives.dart';
import '../components/common/studio_status_badge.dart';
import '../components/scripture_listener/audio_source_selector.dart';
import '../components/scripture_listener/auto_project_controls.dart';

/// Settings → Live Transcription section for configuring Zestage's
/// speech-to-text engine (Local Parakeet default, Deepgram Cloud + Automatic
/// Default-Local Failover, or Deepgram Cloud Only) and managing downloadable
/// local speech models (Download, Set as Default, Remove).
class SettingsScriptureListenerSection extends StatefulWidget {
  final SettingsController settingsController;
  final ValueChanged<String> onFeedback;

  /// Optional override for tests so model storage can point to a temp directory.
  final SpeechModelManager? modelManagerOverride;

  const SettingsScriptureListenerSection({
    super.key,
    required this.settingsController,
    required this.onFeedback,
    this.modelManagerOverride,
  });

  @override
  State<SettingsScriptureListenerSection> createState() =>
      _SettingsScriptureListenerSectionState();
}

class _SettingsScriptureListenerSectionState
    extends State<SettingsScriptureListenerSection> {
  SpeechModelManager? _modelManager;
  bool _loadingManager = true;
  List<NativeAudioDevice> _audioDevices = const [];
  final Map<String, SpeechModelDownloadProgress> _activeDownloads = {};
  final TextEditingController _deepgramKeyController = TextEditingController();
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _deepgramKeyController.text =
        widget.settingsController.settings.deepgramApiKey ?? '';
    _initModelManager();
    _refreshAudioDevices();
  }

  void _refreshAudioDevices() {
    try {
      final dllPath = LiveScriptureController.resolveNativeLibraryPath();
      if (dllPath == null) return;
      final bridge = NativeAudioPipelineBridge.open(libraryPath: dllPath);
      try {
        final found = bridge.listDevices(includeLoopback: true);
        if (mounted) {
          setState(() => _audioDevices = found);
        }
      } finally {
        bridge.dispose();
      }
    } catch (_) {
      // Keep graceful defaults if native audio library is unavailable
    }
  }

  @override
  void dispose() {
    _deepgramKeyController.dispose();
    super.dispose();
  }

  Future<void> _initModelManager() async {
    if (widget.modelManagerOverride != null) {
      _modelManager = widget.modelManagerOverride;
      if (mounted) setState(() => _loadingManager = false);
      return;
    }
    try {
      final supportDir = await getApplicationSupportDirectory();
      final modelsDir = Directory(p.join(supportDir.path, 'speech_models'));
      _modelManager = SpeechModelManager(modelsDirectory: modelsDir);
    } catch (_) {
      _modelManager = SpeechModelManager(
        modelsDirectory: Directory(
          p.join(Directory.current.path, '.zestage_speech_models'),
        ),
      );
    }
    if (mounted) setState(() => _loadingManager = false);
  }

  bool get _isHybridMode =>
      AsrEngineMode.fromId(widget.settingsController.settings.asrEngineMode) ==
          AsrEngineMode.autoHybrid ||
      AsrEngineMode.fromId(widget.settingsController.settings.asrEngineMode) ==
          AsrEngineMode.deepgramCloud;

  bool get _isLocalMode => !_isHybridMode;

  Future<void> _selectMode(String modeId) async {
    final settings = widget.settingsController.settings;
    String resolvedMode = modeId;
    if (modeId == 'local') {
      final defaultSpec = SpeechModelManager.findById(
        settings.defaultLocalSpeechModelId,
      );
      resolvedMode = (defaultSpec?.engineMode ?? AsrEngineMode.localParakeet).id;
    }
    await widget.settingsController.updateSettings(
      settings.copyWith(asrEngineMode: resolvedMode),
    );
    widget.onFeedback('Updated live transcription mode.');
  }

  Future<void> _saveDeepgramKey() async {
    final trimmed = _deepgramKeyController.text.trim();
    final settings = widget.settingsController.settings;
    await widget.settingsController.updateSettings(
      trimmed.isEmpty
          ? settings.copyWith(clearDeepgramApiKey: true)
          : settings.copyWith(deepgramApiKey: trimmed),
    );
    widget.onFeedback(
      trimmed.isEmpty
          ? 'Cleared Deepgram API key.'
          : 'Saved Deepgram API key.',
    );
  }

  Future<void> _setDefaultModel(SpeechModelSpec spec) async {
    final settings = widget.settingsController.settings;
    // If user is in a local mode, switch the active engine mode to match the
    // newly chosen default local model. If in Deepgram Hybrid mode, keep
    // autoHybrid so failover automatically uses the new default local model.
    final nextMode = _isLocalMode ? spec.engineMode.id : settings.asrEngineMode;
    await widget.settingsController.updateSettings(
      settings.copyWith(
        defaultLocalSpeechModelId: spec.id,
        asrEngineMode: nextMode,
      ),
    );
    widget.onFeedback('${spec.name} set as default local model.');
  }

  Future<void> _downloadModel(SpeechModelSpec spec) async {
    final manager = _modelManager;
    if (manager == null || _activeDownloads.containsKey(spec.id)) return;

    setState(() {
      _activeDownloads[spec.id] = SpeechModelDownloadProgress(
        modelId: spec.id,
        phase: SpeechModelDownloadPhase.downloading,
        receivedBytes: 0,
        totalBytes: spec.approxSizeMb * 1024 * 1024,
      );
    });

    try {
      await manager.downloadModel(
        spec.id,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _activeDownloads[spec.id] = progress);
        },
      );
      if (!mounted) return;
      setState(() => _activeDownloads.remove(spec.id));
      widget.onFeedback('Downloaded ${spec.name}.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _activeDownloads.remove(spec.id));
      widget.onFeedback('Failed to download ${spec.name}: $e');
    }
  }

  Future<void> _confirmRemoveModel(SpeechModelSpec spec) async {
    final manager = _modelManager;
    if (manager == null) return;

    final isDefault =
        widget.settingsController.settings.defaultLocalSpeechModelId == spec.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StudioDialogFrame(
        title: 'Remove ${spec.name}?',
        maxWidth: 440,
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
              label: 'Remove Model',
              variant: StudioButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
        child: Text(
          isDefault
              ? 'This is currently your default local model. Removing it frees ~${spec.approxSizeMb} MB of disk space and you can re-download it anytime.'
              : 'This will remove the downloaded model files (~${spec.approxSizeMb} MB) from disk.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: context.studioPalette.textSecondary),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    await manager.removeModel(spec.id);
    if (!mounted) return;

    // If the removed model was the default, auto-promote another installed model if any
    if (isDefault) {
      final remaining = manager.installedModels();
      if (remaining.isNotEmpty) {
        await _setDefaultModel(remaining.first);
      }
    }
    setState(() {});
    widget.onFeedback('Removed ${spec.name}.');
  }

  String _formatBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(0)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final manager = _modelManager;

    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final settings = widget.settingsController.settings;
        final defaultSpec =
            SpeechModelManager.findById(settings.defaultLocalSpeechModelId) ??
            SpeechModelManager.catalog.first;
        final defaultInstalled =
            manager != null && manager.isInstalled(defaultSpec.id);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Recognition Engine Mode
            Text(
              'Recognition Engine',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: StudioSpacing.xs),
            Text(
              'Choose whether live scripture listening runs 100% offline using your default local model or streams to Deepgram Nova-3 with automatic local failover.',
              style: TextStyle(color: palette.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: StudioSpacing.md),
            Wrap(
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.sm,
              children: [
                _ModeChoiceCard(
                  title: 'Local Only (Offline)',
                  subtitle:
                      '100% offline using ${defaultSpec.name} — zero internet needed',
                  selected: _isLocalMode,
                  onTap: () => _selectMode('local'),
                ),
                _ModeChoiceCard(
                  title: 'Hybrid (Deepgram + Local Failover)',
                  subtitle:
                      'Deepgram Nova-3 primary; auto-switches to ${defaultSpec.name} if offline',
                  selected: _isHybridMode,
                  onTap: () => _selectMode(AsrEngineMode.autoHybrid.id),
                ),
              ],
            ),

            // Failover status banner when Hybrid mode is active
            if (_isHybridMode) ...[
              const SizedBox(height: StudioSpacing.md),
              Container(
                padding: const EdgeInsets.all(StudioSpacing.md),
                decoration: BoxDecoration(
                  color: palette.subPanel,
                  borderRadius: BorderRadius.circular(StudioRadii.md),
                  border: Border.all(
                    color: defaultInstalled
                        ? palette.accentAmber.withValues(alpha: 0.45)
                        : palette.error.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      defaultInstalled
                          ? Icons.shield_outlined
                          : Icons.warning_amber_rounded,
                      size: 18,
                      color: defaultInstalled
                          ? palette.accentAmber
                          : palette.error,
                    ),
                    const SizedBox(width: StudioSpacing.sm),
                    Expanded(
                      child: Text(
                        defaultInstalled
                            ? 'Failover armed: if Deepgram drops, Zestage automatically switches to ${defaultSpec.name} with zero dropped audio.'
                            : 'Default local failover model (${defaultSpec.name}) is not downloaded yet. Download it below to enable offline failover.',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // 2. Deepgram API Key (shown for Hybrid mode)
            if (_isHybridMode) ...[
              const SizedBox(height: StudioSpacing.lg),
              Text(
                'Deepgram API Key',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: StudioSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _deepgramKeyController,
                      obscureText: _obscureApiKey,
                      decoration: InputDecoration(
                        hintText: 'Enter Deepgram API key (Nova-3)',
                        suffixIcon: IconButton(
                          tooltip: _obscureApiKey ? 'Show key' : 'Hide key',
                          icon: Icon(
                            _obscureApiKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _obscureApiKey = !_obscureApiKey),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: StudioSpacing.sm),
                  StudioButton(
                    label: 'Save Key',
                    variant: StudioButtonVariant.primary,
                    onPressed: _saveDeepgramKey,
                  ),
                ],
              ),
            ],

            // 3. Connected Audio Source
            const SizedBox(height: StudioSpacing.xl),
            Text(
              'Audio Input Device',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: StudioSpacing.xs),
            Text(
              'Choose the connected microphone, mixer/USB interface, NDI input, or Windows system audio loopback to listen to.',
              style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: StudioSpacing.sm),
            AudioSourceSelector(
              devices: _audioDevices,
              selectedDeviceName: settings.scriptureListenerDeviceName,
              useLoopback: settings.scriptureListenerUseLoopback,
              onSelected: ({String? deviceName, required bool loopback}) async {
                await widget.settingsController.updateSettings(
                  deviceName == null
                      ? settings.copyWith(
                          clearScriptureListenerDeviceName: true,
                          scriptureListenerUseLoopback: loopback,
                        )
                      : settings.copyWith(
                          scriptureListenerDeviceName: deviceName,
                          scriptureListenerUseLoopback: loopback,
                        ),
                );
                widget.onFeedback(
                  loopback
                      ? (deviceName == null
                          ? 'Audio source set to System Audio (All Apps Loopback).'
                          : 'Audio source set to Loopback: $deviceName.')
                      : (deviceName == null
                          ? 'Audio source set to Default Microphone.'
                          : 'Audio source set to $deviceName.'),
                );
              },
              onRefresh: _refreshAudioDevices,
            ),

            // 4. Projection Behavior (Auto-Project toggle + 90% default base confidence)
            const SizedBox(height: StudioSpacing.xl),
            Text(
              'Projection Behavior',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: StudioSpacing.xs),
            AutoProjectControls(
              enabled: settings.scriptureListenerAutoProject,
              minConfidence: settings.scriptureListenerAutoProjectConfidence,
              autoProjectFollowUps:
                  settings.scriptureListenerAutoProjectFollowUps,
              onEnabledChanged: (value) async {
                await widget.settingsController.updateSettings(
                  settings.copyWith(scriptureListenerAutoProject: value),
                );
                widget.onFeedback(
                  value
                      ? 'Auto-Project enabled (≥ ${(settings.scriptureListenerAutoProjectConfidence * 100).round()}% confidence).'
                      : 'Auto-Project disabled (manual preview/go-live only).',
                );
              },
              onConfidenceChanged: (value) {
                widget.settingsController.updateSettings(
                  settings.copyWith(
                    scriptureListenerAutoProjectConfidence: value,
                  ),
                );
              },
              onAutoProjectFollowUpsChanged: (value) async {
                await widget.settingsController.updateSettings(
                  settings.copyWith(
                    scriptureListenerAutoProjectFollowUps: value,
                  ),
                );
                widget.onFeedback(
                  value
                      ? 'Auto-project follow-up verses enabled.'
                      : 'Auto-project follow-up verses disabled.',
                );
              },
            ),

            // 3. Local Speech Model Manager
            const SizedBox(height: StudioSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Local Speech Models',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Download models on demand, choose your default local model, or remove unused models to save space.',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudioSpacing.md),
            if (_loadingManager || manager == null)
              const Padding(
                padding: EdgeInsets.all(StudioSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ...SpeechModelManager.catalog.map((spec) {
                final installed = manager.isInstalled(spec.id);
                final isDefault =
                    settings.defaultLocalSpeechModelId == spec.id;
                final download = _activeDownloads[spec.id];
                final sizeLabel = installed
                    ? _formatBytes(manager.installedSizeBytes(spec.id))
                    : '~${spec.approxSizeMb} MB';

                return Padding(
                  padding: const EdgeInsets.only(bottom: StudioSpacing.sm),
                  child: Container(
                    padding: const EdgeInsets.all(StudioSpacing.md),
                    decoration: BoxDecoration(
                      color: palette.subPanel,
                      borderRadius: BorderRadius.circular(StudioRadii.md),
                      border: Border.all(
                        color: isDefault
                            ? palette.accentAmber.withValues(alpha: 0.7)
                            : palette.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: StudioSpacing.xs,
                                    runSpacing: StudioSpacing.xs,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        spec.name,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (isDefault)
                                        const StudioStatusBadge(
                                          label: 'DEFAULT',
                                          status: StudioBadgeStatus.accent,
                                        ),
                                      StudioStatusBadge(
                                        label: installed
                                            ? 'INSTALLED · $sizeLabel'
                                            : sizeLabel,
                                        status: installed
                                            ? StudioBadgeStatus.ok
                                            : StudioBadgeStatus.neutral,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    spec.subtitle,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: StudioSpacing.md),
                            if (download != null)
                              StudioStatusBadge(
                                label: download.phase ==
                                        SpeechModelDownloadPhase.extracting
                                    ? 'EXTRACTING...'
                                    : 'DOWNLOADING...',
                                status: StudioBadgeStatus.accent,
                              )
                            else if (!installed)
                              StudioButton(
                                label: 'Download',
                                icon: Icons.download_rounded,
                                variant: isDefault
                                    ? StudioButtonVariant.primary
                                    : StudioButtonVariant.secondary,
                                onPressed: () => _downloadModel(spec),
                              )
                            else
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isDefault) ...[
                                    StudioButton(
                                      label: 'Set Default',
                                      variant: StudioButtonVariant.secondary,
                                      onPressed: () => _setDefaultModel(spec),
                                    ),
                                    const SizedBox(width: StudioSpacing.xs),
                                  ],
                                  StudioButton(
                                    label: 'Remove',
                                    icon: Icons.delete_outline,
                                    variant: StudioButtonVariant.ghost,
                                    onPressed: () => _confirmRemoveModel(spec),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        if (download != null) ...[
                          const SizedBox(height: StudioSpacing.sm),
                          LinearProgressIndicator(
                            value: download.phase ==
                                    SpeechModelDownloadPhase.extracting
                                ? null
                                : download.fraction,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            download.phase ==
                                    SpeechModelDownloadPhase.extracting
                                ? 'Extracting model archive...'
                                : 'Downloading ${_formatBytes(download.receivedBytes)} / ${_formatBytes(download.totalBytes)}',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

class _ModeChoiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(StudioRadii.md),
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(StudioSpacing.md),
        decoration: BoxDecoration(
          color: selected
              ? palette.accentAmber.withValues(alpha: 0.12)
              : palette.subPanel,
          borderRadius: BorderRadius.circular(StudioRadii.md),
          border: Border.all(
            color: selected ? palette.accentAmber : palette.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 16,
                  color: selected ? palette.accentAmber : palette.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
