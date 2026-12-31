import 'package:material_ui/material_ui.dart';
import 'package:scripture_listener/scripture_listener.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';

/// Shared, reusable connected audio source selector used in both
/// **Settings → Live Transcription** and the **Live Scripture Studio Panel**.
///
/// Lists:
/// - Default Microphone
/// - System Audio (All Apps / Windows Process Loopback)
/// - Every connected Microphone / Line-In / NDI audio input device
/// - Every connected Output / Loopback endpoint
class AudioSourceSelector extends StatelessWidget {
  static const String _defaultMicKey = '__default_mic__';
  static const String _allLoopbackKey = '__all_loopback__';
  static const String _micPrefix = 'mic::';
  static const String _outPrefix = 'out::';

  final List<NativeAudioDevice> devices;
  final String? selectedDeviceName;
  final bool useLoopback;
  final void Function({String? deviceName, required bool loopback}) onSelected;
  final VoidCallback onRefresh;
  final bool compact;

  const AudioSourceSelector({
    super.key,
    required this.devices,
    required this.selectedDeviceName,
    required this.useLoopback,
    required this.onSelected,
    required this.onRefresh,
    this.compact = false,
  });

  String _resolveSelectedKey(
    List<NativeAudioDevice> inputs,
    List<NativeAudioDevice> outputs,
  ) {
    if (useLoopback) {
      if (selectedDeviceName != null &&
          outputs.any((d) => d.name == selectedDeviceName)) {
        return '$_outPrefix$selectedDeviceName';
      }
      return _allLoopbackKey;
    }
    if (selectedDeviceName != null &&
        inputs.any((d) => d.name == selectedDeviceName)) {
      return '$_micPrefix$selectedDeviceName';
    }
    return _defaultMicKey;
  }

  void _handleChanged(String? key) {
    if (key == null) return;
    if (key == _defaultMicKey) {
      onSelected(deviceName: null, loopback: false);
    } else if (key == _allLoopbackKey) {
      onSelected(deviceName: null, loopback: true);
    } else if (key.startsWith(_micPrefix)) {
      onSelected(
        deviceName: key.substring(_micPrefix.length),
        loopback: false,
      );
    } else if (key.startsWith(_outPrefix)) {
      onSelected(
        deviceName: key.substring(_outPrefix.length),
        loopback: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final inputs = devices.where((d) => !d.isLoopback).toList();
    final outputs = devices.where((d) => d.isLoopback).toList();
    final value = _resolveSelectedKey(inputs, outputs);

    return Row(
      children: [
        Expanded(
          child: StudioDropdown<String>(
            key: ValueKey(
              compact
                  ? 'live-audio-source-dropdown'
                  : 'settings-audio-source-dropdown',
            ),
            value: value,
            isExpanded: true,
            items: [
              DropdownMenuItem(
                value: _defaultMicKey,
                child: Row(
                  children: [
                    Icon(Icons.mic_rounded, size: 14, color: palette.ok),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Default Microphone',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              DropdownMenuItem(
                value: _allLoopbackKey,
                child: Row(
                  children: [
                    Icon(
                      Icons.surround_sound_rounded,
                      size: 14,
                      color: palette.accentAmber,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'System Audio (All Apps Loopback)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              for (final dev in inputs)
                DropdownMenuItem(
                  value: '$_micPrefix${dev.name}',
                  child: Row(
                    children: [
                      Icon(
                        Icons.mic_none_rounded,
                        size: 14,
                        color: palette.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${dev.name}${dev.isDefault ? " (Default)" : ""}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final dev in outputs)
                DropdownMenuItem(
                  value: '$_outPrefix${dev.name}',
                  child: Row(
                    children: [
                      Icon(
                        Icons.speaker_outlined,
                        size: 14,
                        color: palette.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Loopback: ${dev.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: _handleChanged,
          ),
        ),
        const SizedBox(width: StudioSpacing.xs),
        StudioButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Refresh connected audio devices',
          dense: true,
          variant: StudioButtonVariant.ghost,
          onPressed: onRefresh,
        ),
      ],
    );
  }
}
