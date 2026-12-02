import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../broadcast/display_manager.dart';
import '../../broadcast/ndi/ndi_bindings.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/theme/studio_theme.dart';
import '../../rendering/shaders/procedural_shader_manager.dart';
import '../models/app_settings.dart';
import '../services/settings_controller.dart';
import '../../core/shortcuts/shortcut_controller.dart';
import 'shortcuts_settings_tab.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../../studio_ui/components/common/studio_button.dart';
import 'output_layout_designer_dialog.dart';
import 'overlay_layout_designer_dialog.dart';

/// Modal dialog for studio configuration, multi-monitor alignment, eco mode,
/// appearance/light mode toggles, and streaming endpoints.
class SettingsDialog extends StatefulWidget {
  final SettingsController settingsController;
  final Widget? bibleVersions;
  final ValueChanged<String>? onFeedback;
  final DisplayManager displayManager;
  final BroadcastHub? hub;
  final ShortcutController? shortcutController;

  const SettingsDialog({
    super.key,
    required this.settingsController,
    this.bibleVersions,
    this.onFeedback,
    required this.displayManager,
    this.hub,
    this.shortcutController,
  });

  static Future<void> show({
    required BuildContext context,
    required SettingsController settingsController,
    required DisplayManager displayManager,
    BroadcastHub? hub,
    ShortcutController? shortcutController,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => SettingsDialog(
        settingsController: settingsController,
        displayManager: displayManager,
        hub: hub,
        shortcutController: shortcutController,
      ),
    );
  }

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _section = 0;
  bool _changingPort = false;
  late AppSettings _draft;
  late final TextEditingController _ndiSourceNameController;
  late final ShortcutController _shortcutController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _draft = widget.settingsController.settings;
    _ndiSourceNameController = TextEditingController(
      text: _draft.ndiSourceName,
    );
    _shortcutController =
        widget.shortcutController ??
        ShortcutController(initialRawJson: _draft.customShortcutsJson);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _ndiSourceNameController.dispose();
    super.dispose();
  }

  void _saveAndClose() {
    _draft = _draft.copyWith(
      ndiSourceName: _ndiSourceNameController.text.trim(),
      customShortcutsJson: _shortcutController.isAnyCustomized
          ? _shortcutController.toRawJson()
          : null,
    );
    widget.settingsController.updateSettings(_draft);
    if (widget.bibleVersions == null) Navigator.of(context).pop();
    final palette = StudioPalette.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Preferences saved & applied to live outputs.'),
        backgroundColor: palette.isDark ? palette.elevated : palette.panel,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _updateThemeMode(String mode) {
    setState(() {
      _draft = _draft.copyWith(themeMode: mode);
    });
    // Immediately apply live update to controller so the studio reacts in real time
    widget.settingsController.setThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final palette = StudioPalette.of(context);

    if (widget.bibleVersions != null) {
      const sections = [
        'Bible Versions',
        'Displays',
        'Broadcast',
        'Appearance & Performance',
        'Keyboard Shortcuts',
      ];
      final content = switch (_section) {
        0 => widget.bibleVersions!,
        1 => _workspaceDisplays(),
        2 => _workspaceBroadcast(),
        3 => _workspaceAppearance(),
        _ => Column(
          children: [
            const ListTile(
              title: Text('Quick Jump'),
              trailing: Text('Ctrl+K', style: StudioTypography.telemetry),
            ),
            Expanded(
              child: ShortcutsSettingsTab(
                shortcutController: _shortcutController,
                onShortcutsSaved:
                    widget.settingsController.updateCustomShortcuts,
              ),
            ),
          ],
        ),
      };
      return FloatingBayContainer(
        title: 'Settings',
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 650;
            final navigation = [
              for (var index = 0; index < sections.length; index++)
                StudioButton(
                  label: sections[index],
                  icon: const [
                    Icons.menu_book_outlined,
                    Icons.desktop_windows_outlined,
                    Icons.cell_tower,
                    Icons.palette_outlined,
                    Icons.keyboard_outlined,
                  ][index],
                  leading: true,
                  variant: _section == index
                      ? StudioButtonVariant.selected
                      : StudioButtonVariant.ghost,
                  onPressed: () => setState(() => _section = index),
                ),
            ];
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(spacing: StudioSpacing.sm, children: navigation),
                  const SizedBox(height: StudioSpacing.md),
                  Expanded(child: content),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 216,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(StudioRadii.md),
                        border: Border.all(color: palette.border),
                      ),
                      padding: const EdgeInsets.all(StudioSpacing.sm),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: navigation,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: StudioSpacing.md),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(StudioSpacing.lg),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(StudioRadii.lg),
                      border: Border.all(color: palette.border),
                    ),
                    child: content,
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    return Dialog(
      backgroundColor: palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Container(
        width: 760,
        height: 580,
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, color: palette.lime, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'STUDIO PREFERENCES & TUNING',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              'Configure displays, light mode, eco mode, and broadcast hubs',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Tab bar
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorColor: palette.lime,
                indicatorWeight: 3,
                labelColor: palette.lime,
                unselectedLabelColor: palette.textSecondary,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                tabs: const [
                  Tab(icon: Icon(Icons.bolt_rounded), text: 'Performance'),
                  Tab(
                    icon: Icon(Icons.display_settings_rounded),
                    text: 'Projection',
                  ),
                  Tab(icon: Icon(Icons.cell_tower_rounded), text: 'Broadcast'),
                  Tab(icon: Icon(Icons.palette_outlined), text: 'Appearance'),
                  Tab(icon: Icon(Icons.keyboard_rounded), text: 'Shortcuts'),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPerformanceTab(palette),
                  _buildProjectionTab(palette),
                  _buildBroadcastTab(palette),
                  _buildAppearanceTab(palette),
                  ShortcutsSettingsTab(
                    shortcutController: _shortcutController,
                    onShortcutsSaved: (json) {
                      _draft = _draft.copyWith(customShortcutsJson: json);
                      widget.settingsController.updateCustomShortcuts(json);
                    },
                  ),
                ],
              ),
            ),

            Divider(color: palette.border),
            const SizedBox(height: 8),

            // Actions footer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _draft = AppSettings.defaults;
                      _ndiSourceNameController.text = _draft.ndiSourceName;
                    });
                    _shortcutController.resetAllToDefaults();
                    widget.settingsController.updateSettings(_draft);
                  },
                  icon: Icon(
                    Icons.restore_rounded,
                    size: 16,
                    color: palette.textSecondary,
                  ),
                  label: Text(
                    'Reset to Defaults',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.textSecondary,
                        side: BorderSide(color: palette.border),
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: _saveAndClose,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.lime,
                        foregroundColor: palette.limeDark,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text(
                        'Save & Apply',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _workspaceDisplays() {
    final settings = widget.settingsController;
    final current = settings.settings;
    final displays = widget.displayManager.displays;
    DropdownButtonFormField<String> displayField(
      String label,
      String? id,
      ValueChanged<String?> onChanged,
    ) => DropdownButtonFormField<String>(
      key: ValueKey((label, id)),
      initialValue: displays.any((display) => display.id == id) ? id : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final display in displays)
          DropdownMenuItem(value: display.id, child: Text(display.name)),
      ],
      onChanged: displays.isEmpty ? null : onChanged,
    );
    return ListView(
      children: [
        displayField(
          'Sanctuary projector',
          current.targetProjectorDisplayId ??
              widget.displayManager.targetProjectorDisplay?.id,
          settings.setTargetProjectorDisplay,
        ),
        displayField(
          'Stage confidence monitor',
          current.stageDisplayId,
          (id) => settings.updateSettings(
            settings.settings.copyWith(stageDisplayId: id),
          ),
        ),
        const SizedBox(height: StudioSpacing.lg),
        const Text('Projector margins'),
        Wrap(
          spacing: StudioSpacing.sm,
          runSpacing: StudioSpacing.sm,
          children: [
            for (final (label, value) in [
              ('Top', current.overscanTop),
              ('Right', current.overscanRight),
              ('Bottom', current.overscanBottom),
              ('Left', current.overscanLeft),
            ])
              SizedBox(
                width: 102,
                child: TextFormField(
                  initialValue: value.toStringAsFixed(0),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: label,
                    suffixText: 'px',
                  ),
                  onChanged: (input) {
                    final margin = double.tryParse(input);
                    if (margin == null || margin > 120) return;
                    final old = settings.settings;
                    settings.setOverscanMargins(
                      OverscanMargins(
                        top: label == 'Top' ? margin : old.overscanTop,
                        right: label == 'Right' ? margin : old.overscanRight,
                        bottom: label == 'Bottom' ? margin : old.overscanBottom,
                        left: label == 'Left' ? margin : old.overscanLeft,
                      ),
                    );
                  },
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (input) {
                    final number = int.tryParse(input ?? '');
                    return number == null || number > 120 ? '0–120 px' : null;
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _workspaceBroadcast() {
    final settings = widget.settingsController;
    final current = settings.settings;
    return ListView(
      children: [
        const Text('NDI'),
        TextFormField(
          initialValue: current.ndiSourceName,
          decoration: const InputDecoration(labelText: 'NDI source name'),
          onFieldSubmitted: (value) {
            if (value.trim().isEmpty) return;
            settings.updateSettings(
              settings.settings.copyWith(ndiSourceName: value.trim()),
            );
          },
        ),
        SwitchListTile(
          title: const Text('Send transparency'),
          value: current.ndiOutputMode == 'transparentLowerThird',
          onChanged: (value) => settings.updateSettings(
            settings.settings.copyWith(
              ndiOutputMode: value ? 'transparentLowerThird' : 'fullScreen',
            ),
          ),
        ),
        const SizedBox(height: StudioSpacing.lg),
        const Text('Local feeds'),
        TextFormField(
          initialValue: current.broadcastPort.toString(),
          enabled: !_changingPort,
          decoration: const InputDecoration(labelText: 'Broadcast port'),
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (input) {
            final port = int.tryParse(input ?? '');
            return port == null || port < 1024 || port > 65535
                ? '1024–65535'
                : null;
          },
          onFieldSubmitted: (input) async {
            final port = int.tryParse(input);
            if (port == null || port < 1024 || port > 65535 || _changingPort) {
              return;
            }
            setState(() => _changingPort = true);
            try {
              final applied = await widget.hub?.changeServerPort(port) ?? true;
              if (applied) {
                await settings.updateSettings(
                  settings.settings.copyWith(broadcastPort: port),
                );
              } else if (mounted) {
                widget.onFeedback?.call('Could not open broadcast port $port');
              }
            } finally {
              if (mounted) setState(() => _changingPort = false);
            }
          },
        ),
        for (final path in const ['overlay', 'stage'])
          ListTile(
            title: Text('http://localhost:${current.broadcastPort}/$path'),
            trailing: IconButton(
              icon: const Icon(Icons.copy),
              tooltip: 'Copy $path URL',
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: 'http://localhost:${current.broadcastPort}/$path',
                  ),
                );
                if (mounted) widget.onFeedback?.call('Copied $path URL');
              },
            ),
          ),
      ],
    );
  }

  Widget _workspaceAppearance() {
    final settings = widget.settingsController;
    final current = settings.settings;
    return ListView(
      children: [
        ListTile(
          title: const Text('Booth theme'),
          trailing: StudioThemeSelector(
            value: current.themeMode,
            onChanged: settings.setThemeMode,
          ),
        ),
        DropdownButtonFormField<String>(
          key: ValueKey(current.defaultFontFamily),
          initialValue: _resolveFontFamily(current.defaultFontFamily),
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Slide font'),
          items: _buildFontItems(current.defaultFontFamily),
          onChanged: (value) {
            if (value != null) settings.setDefaultFontFamily(value);
          },
        ),
        const SizedBox(height: StudioSpacing.lg),
        StudioSliderField(
          label: 'Outline thickness',
          value: current.outlineThickness,
          min: 1,
          max: 4,
          readout: '${current.outlineThickness.toStringAsFixed(1)} px',
          onChanged: (value) => settings.updateSettings(
            settings.settings.copyWith(outlineThickness: value),
          ),
        ),
        SwitchListTile(
          title: const Text('Eco Mode'),
          value: current.lowSpecEcoMode,
          onChanged: (_) => settings.toggleEcoMode(),
        ),
      ],
    );
  }

  Widget _buildPerformanceTab(StudioPalette palette) {
    return ListView(
      children: [
        SwitchListTile(
          value: _draft.lowSpecEcoMode,
          activeTrackColor: palette.lime,
          title: Text(
            'Low-Spec / Eco Mode',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          subtitle: Text(
            'Throttles in-app operator preview repaints (~20fps) to eliminate CPU/GPU drain on older worship laptops, whilst preserving native 60fps/120fps output on Sanctuary Projector.',
            style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
          ),
          onChanged: (val) {
            setState(() {
              _draft = _draft.copyWith(lowSpecEcoMode: val);
            });
          },
        ),
        const SizedBox(height: 12),
        ListTile(
          title: Text(
            'Preview Throttle Frame Rate',
            style: TextStyle(color: palette.textPrimary, fontSize: 13),
          ),
          trailing: DropdownButton<int>(
            value: _draft.previewThrottleFps,
            dropdownColor: palette.panel,
            style: TextStyle(color: palette.textPrimary),
            items: const [
              DropdownMenuItem(
                value: 15,
                child: Text('15 FPS (Maximum Battery)'),
              ),
              DropdownMenuItem(
                value: 20,
                child: Text('20 FPS (Recommended Eco)'),
              ),
              DropdownMenuItem(value: 30, child: Text('30 FPS (Balanced)')),
            ],
            onChanged: (fps) {
              if (fps != null) {
                setState(
                  () => _draft = _draft.copyWith(previewThrottleFps: fps),
                );
              }
            },
          ),
        ),
        Divider(color: palette.border),
        SwitchListTile(
          value: _draft.hardwareVideoDecoding,
          activeTrackColor: palette.lime,
          title: Text(
            'Hardware-Decoded Video Engine',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          subtitle: Text(
            'Leverages native GPU video decoding (hwdec: auto-safe) for 1080p and 4K background video loops with 0% dropped frames.',
            style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
          ),
          onChanged: (val) {
            setState(() {
              _draft = _draft.copyWith(hardwareVideoDecoding: val);
            });
          },
        ),
      ],
    );
  }

  Widget _buildProjectionTab(StudioPalette palette) {
    final displays = widget.displayManager.displays;
    final currentTargetId =
        _draft.targetProjectorDisplayId ??
        widget.displayManager.targetProjectorDisplay?.id;

    return ListView(
      children: [
        Text(
          'Target Sanctuary Display',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: displays.any((d) => d.id == currentTargetId)
                  ? currentTargetId
                  : (displays.isNotEmpty ? displays.first.id : null),
              dropdownColor: palette.panel,
              style: TextStyle(color: palette.textPrimary),
              items: displays.map((d) {
                return DropdownMenuItem(
                  value: d.id,
                  child: Text(
                    '${d.name} (${d.size.width.toInt()}x${d.size.height.toInt()})${d.isPrimary ? " [Primary]" : " [Audience]"}',
                  ),
                );
              }).toList(),
              onChanged: (newId) {
                if (newId != null) {
                  setState(() {
                    _draft = _draft.copyWith(targetProjectorDisplayId: newId);
                  });
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Overscan Margins (Physical Projector Bezel Compensation)',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: palette.textPrimary,
          ),
        ),
        Text(
          'Offsets output inwards to prevent bezel clipping on legacy projection screens.',
          style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildOverscanField(
                label: 'Left',
                value: _draft.overscanLeft,
                palette: palette,
                onChanged: (val) =>
                    setState(() => _draft = _draft.copyWith(overscanLeft: val)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildOverscanField(
                label: 'Top',
                value: _draft.overscanTop,
                palette: palette,
                onChanged: (val) =>
                    setState(() => _draft = _draft.copyWith(overscanTop: val)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildOverscanField(
                label: 'Right',
                value: _draft.overscanRight,
                palette: palette,
                onChanged: (val) => setState(
                  () => _draft = _draft.copyWith(overscanRight: val),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildOverscanField(
                label: 'Bottom',
                value: _draft.overscanBottom,
                palette: palette,
                onChanged: (val) => setState(
                  () => _draft = _draft.copyWith(overscanBottom: val),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        Divider(color: palette.border),
        const SizedBox(height: 12),

        // Section: 3-Element Output Layout Designer
        Row(
          children: [
            Icon(
              Icons.dashboard_customize_rounded,
              size: 16,
              color: palette.lime,
            ),
            const SizedBox(width: 8),
            Text(
              'Broadcast Output Layout & 3-Element Geometry',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Customize the vertical arrangement, visibility, and font scaling of Title, Body, and Footer across Live View, Display Output, and NDI Output.',
          style: TextStyle(fontSize: 11, color: palette.textSecondary),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current Layout: ${_draft.broadcastLayout.name}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Applies identical 16:9 layout coordinates to operator preview, sanctuary screen, and video streams.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () {
                  if (widget.hub != null) {
                    BroadcastOutputLayoutDialog.show(
                      context: context,
                      hub: widget.hub!,
                      settingsController: widget.settingsController,
                    ).then((_) {
                      setState(() {
                        _draft = widget.settingsController.settings;
                      });
                    });
                  }
                },
                icon: const Icon(Icons.tune_rounded, size: 15),
                label: const Text('Customize Layout...'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.lime,
                  foregroundColor: palette.limeDark,
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOverscanField({
    required String label,
    required double value,
    required StudioPalette palette,
    required ValueChanged<double> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
          Slider(
            value: value.clamp(0.0, 100.0),
            min: 0,
            max: 100,
            divisions: 20,
            activeColor: palette.lime,
            label: '${value.toInt()}px',
            onChanged: onChanged,
          ),
          Center(
            child: Text(
              '${value.toInt()} px',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBroadcastTab(StudioPalette palette) {
    final port = _draft.broadcastPort;
    final obsUrl = 'http://localhost:$port/overlay';
    final stageUrl = 'http://localhost:$port/stage';

    final ndiAvailable = NdiBindings.instance.isAvailable;
    final ndiVersion = NdiBindings.instance.getVersion();

    return ListView(
      children: [
        // Section 1: Embedded Web & OBS Browser Hub
        Row(
          children: [
            Icon(Icons.cell_tower_rounded, size: 16, color: palette.lime),
            const SizedBox(width: 8),
            Text(
              'Local Network Broadcast Endpoints',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildUrlCopyCard(
          title: 'OBS Studio Lower-Third URL',
          subtitle: 'Add as Browser Source (1920x1080) with transparent alpha',
          url: obsUrl,
          palette: palette,
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: palette.subPanel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.borderLight),
          ),
          child: Row(
            children: [
              Icon(Icons.layers_rounded, size: 16, color: palette.lime),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OBS Overlay Layout: ${_draft.overlayLayout.name}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      'Customize card opacity, border, alignment, and title/body/footer ordering',
                      style: TextStyle(
                        fontSize: 10,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  if (widget.hub != null) {
                    OverlayLayoutDialog.show(
                      context: context,
                      hub: widget.hub!,
                      settingsController: widget.settingsController,
                    ).then((_) {
                      setState(() {
                        _draft = widget.settingsController.settings;
                      });
                    });
                  }
                },
                icon: const Icon(Icons.tune_rounded, size: 13),
                label: const Text('Customize'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.lime,
                  side: BorderSide(color: palette.lime.withValues(alpha: 0.6)),
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildUrlCopyCard(
          title: 'Stage Confidence Monitor URL',
          subtitle: 'Open on stage tablets or phones connected to local Wi-Fi',
          url: stageUrl,
          palette: palette,
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          value: _draft.autoStartBroadcastServer,
          activeTrackColor: palette.lime,
          title: Text(
            'Auto-Start Broadcast Server',
            style: TextStyle(color: palette.textPrimary),
          ),
          subtitle: Text(
            'Automatically begins serving WebSocket sync and endpoints when app launches',
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
          onChanged: (val) {
            setState(() {
              _draft = _draft.copyWith(autoStartBroadcastServer: val);
            });
          },
        ),

        const SizedBox(height: 16),
        Divider(color: palette.border),
        const SizedBox(height: 12),

        // Section 2: Native NDI Broadcast Stream
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(Icons.podcasts_rounded, size: 16, color: palette.lime),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'NDI® Network Video Output (Native dart:ffi)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: palette.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: ndiAvailable
                    ? palette.lime.withValues(alpha: 0.15)
                    : Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: ndiAvailable
                      ? palette.lime.withValues(alpha: 0.4)
                      : Colors.amber.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    ndiAvailable
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 12,
                    color: ndiAvailable ? palette.lime : Colors.amberAccent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    ndiAvailable
                        ? 'NDI Runtime Active ${ndiVersion != null ? "($ndiVersion)" : ""}'
                        : 'NDI Runtime Not Installed',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: ndiAvailable ? palette.lime : Colors.amberAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Stream 1080p/720p 60fps video directly over Gigabit LAN to vMix, OBS Studio, and hardware broadcast switchers without browser source lag.',
          style: TextStyle(fontSize: 11, color: palette.textSecondary),
        ),
        const SizedBox(height: 12),

        SwitchListTile(
          value: _draft.ndiEnabled,
          activeTrackColor: palette.lime,
          title: Text(
            'Enable NDI® Video Output',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
          subtitle: Text(
            _draft.ndiEnabled
                ? 'Actively broadcasting on local network as "${_draft.ndiSourceName}"'
                : 'NDI output is currently dormant (0% CPU/GPU overhead)',
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
          onChanged: (val) {
            setState(() {
              _draft = _draft.copyWith(ndiEnabled: val);
            });
          },
        ),

        if (_draft.ndiEnabled) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // NDI Source Name
                Text(
                  'NDI Source Name (Shown in vMix / OBS)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _ndiSourceNameController,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textPrimary,
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    hintText: 'e.g. Zestage Sanctuary Feed',
                  ),
                  onChanged: (val) {
                    _draft = _draft.copyWith(ndiSourceName: val);
                  },
                ),
                const SizedBox(height: 14),

                // Output Mode: Full Screen vs Lower-Third Transparent
                Text(
                  'NDI Output Layout & Alpha Keying',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'fullScreen',
                      label: Text('Full-Screen Presentation'),
                      icon: Icon(Icons.fullscreen_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: 'transparentLowerThird',
                      label: Text('Transparent Lower-Third (Key+Fill)'),
                      icon: Icon(Icons.view_stream_rounded, size: 16),
                    ),
                  ],
                  selected: {_draft.ndiOutputMode},
                  onSelectionChanged: (Set<String> newSelection) {
                    setState(() {
                      _draft = _draft.copyWith(
                        ndiOutputMode: newSelection.first,
                      );
                    });
                  },
                ),
                const SizedBox(height: 14),

                // Resolution & Frame Rate
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Stream Resolution',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: _draft.ndiResolutionWidth == 1280
                                ? '720p'
                                : '1080p',
                            isExpanded: true,
                            isDense: true,
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                                borderSide: BorderSide(color: palette.border),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: '1080p',
                                child: Text(
                                  '1080p (1920 × 1080) - Recommended',
                                ),
                              ),
                              DropdownMenuItem(
                                value: '720p',
                                child: Text(
                                  '720p (1280 × 720) - Low Bandwidth',
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val == '720p') {
                                setState(() {
                                  _draft = _draft.copyWith(
                                    ndiResolutionWidth: 1280,
                                    ndiResolutionHeight: 720,
                                  );
                                });
                              } else {
                                setState(() {
                                  _draft = _draft.copyWith(
                                    ndiResolutionWidth: 1920,
                                    ndiResolutionHeight: 1080,
                                  );
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Frame Rate',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<int>(
                            initialValue: _draft.ndiFrameRate == 30 ? 30 : 60,
                            isExpanded: true,
                            isDense: true,
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                                borderSide: BorderSide(color: palette.border),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 60,
                                child: Text('60 FPS — Broadcast Standard'),
                              ),
                              DropdownMenuItem(
                                value: 30,
                                child: Text('30 FPS — Legacy / Eco'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _draft = _draft.copyWith(ndiFrameRate: val);
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUrlCopyCard({
    required String title,
    required String subtitle,
    required String url,
    required StudioPalette palette,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: palette.textPrimary,
            ),
          ),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.subPanel,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.borderLight),
                  ),
                  child: Text(
                    url,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: palette.lime,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Copied $title URL to clipboard!'),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                tooltip: 'Copy URL',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceTab(StudioPalette palette) {
    return ListView(
      children: [
        // Section title
        Container(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'STUDIO THEME & COLOR SCHEME',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose your operating console color scheme from the Sanctuary Design System.',
                style: TextStyle(fontSize: 11, color: palette.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Quick Light Mode Toggle Switch
        Material(
          color: palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            value: _draft.themeMode == 'light',
            activeTrackColor: palette.lime,
            secondary: Icon(
              _draft.themeMode == 'light'
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              color: palette.lime,
            ),
            title: Text(
              'Light Mode',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: palette.textPrimary,
              ),
            ),
            subtitle: Text(
              _draft.themeMode == 'light'
                  ? 'Sanctuary Production light workspace active (high clarity for bright rooms)'
                  : 'Sanctuary Live Deck dark mode active (low fatigue for dark sanctuaries)',
              style: TextStyle(fontSize: 11, color: palette.textSecondary),
            ),
            onChanged: (isLight) {
              _updateThemeMode(isLight ? 'light' : 'dark');
            },
          ),
        ),
        const SizedBox(height: 12),

        // Visual 3-Way Mode Selector (Dark, Light, System)
        Row(
          children: [
            _buildThemeOptionCard(
              mode: 'dark',
              title: 'Sanctuary Dark',
              subtitle: 'Control Booth & Dim Rooms',
              icon: Icons.nightlight_round,
              previewBg: const Color(0xFF0D131A),
              previewSurface: const Color(0xFF111822),
              previewAccent: const Color(0xFF4BE277),
              palette: palette,
            ),
            const SizedBox(width: 10),
            _buildThemeOptionCard(
              mode: 'light',
              title: 'Sanctuary Light',
              subtitle: 'Daylight & Production Office',
              icon: Icons.wb_sunny_rounded,
              previewBg: const Color(0xFFF8FAFC),
              previewSurface: const Color(0xFFFFFFFF),
              previewAccent: const Color(0xFF22C55E),
              palette: palette,
            ),
            const SizedBox(width: 10),
            _buildThemeOptionCard(
              mode: 'system',
              title: 'Follow System',
              subtitle: 'Sync With OS Appearance',
              icon: Icons.brightness_auto_rounded,
              previewBg: const Color(0xFF1E293B),
              previewSurface: const Color(0xFF334155),
              previewAccent: const Color(0xFF38BDF8),
              palette: palette,
            ),
          ],
        ),

        const SizedBox(height: 16),
        Divider(color: palette.border),
        const SizedBox(height: 12),

        // Default Font Family
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Default Typography Font Family',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            'Font applied to newly created lyric & scripture projection slides',
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
          trailing: DropdownButton<String>(
            value: _resolveFontFamily(_draft.defaultFontFamily),
            dropdownColor: palette.panel,
            menuMaxHeight: 380,
            style: TextStyle(color: palette.textPrimary),
            items: _buildFontItems(_draft.defaultFontFamily),
            onChanged: (font) {
              if (font != null) {
                setState(
                  () => _draft = _draft.copyWith(defaultFontFamily: font),
                );
              }
            },
          ),
        ),
        const SizedBox(height: 12),

        // Default Shader Preset
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Default Procedural Shader Preset',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            'Live dynamic background shader assigned when no media is chosen',
            style: TextStyle(color: palette.textSecondary, fontSize: 11),
          ),
          trailing: DropdownButton<String>(
            value: _draft.defaultShaderPreset,
            dropdownColor: palette.panel,
            style: TextStyle(color: palette.textPrimary),
            items: ShaderPreset.values.map((preset) {
              return DropdownMenuItem(
                value: preset.id,
                child: Text(preset.displayName),
              );
            }).toList(),
            onChanged: (shaderId) {
              if (shaderId != null) {
                setState(
                  () => _draft = _draft.copyWith(defaultShaderPreset: shaderId),
                );
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildThemeOptionCard({
    required String mode,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color previewBg,
    required Color previewSurface,
    required Color previewAccent,
    required StudioPalette palette,
  }) {
    final isSelected = _draft.themeMode == mode;
    return Expanded(
      child: Material(
        color: isSelected ? palette.lime.withValues(alpha: 0.08) : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isSelected ? palette.lime : palette.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _updateThemeMode(mode),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: isSelected ? palette.lime : palette.textSecondary,
                    ),
                    Container(
                      width: 38,
                      height: 20,
                      decoration: BoxDecoration(
                        color: previewBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: palette.border),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: previewSurface,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 14,
                            height: 5,
                            decoration: BoxDecoration(
                              color: previewAccent,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? palette.lime : palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 10, color: palette.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _resolveFontFamily(String current) {
    final available = FontManager().availableFonts;
    final match = available.where(
      (f) => f.family.toLowerCase() == current.toLowerCase(),
    );
    if (match.isNotEmpty) return match.first.family;
    return current;
  }

  List<DropdownMenuItem<String>> _buildFontItems(String current) {
    final available = FontManager().availableFonts;
    final items = available.map((f) {
      return DropdownMenuItem<String>(
        value: f.family,
        child: SizedBox(
          width: 170,
          child: Text(
            f.displayName,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: f.family),
          ),
        ),
      );
    }).toList();

    if (!available.any(
      (f) => f.family.toLowerCase() == current.toLowerCase(),
    )) {
      items.insert(
        0,
        DropdownMenuItem<String>(
          value: current,
          child: SizedBox(
            width: 170,
            child: Text(current, overflow: TextOverflow.ellipsis),
          ),
        ),
      );
    }
    return items;
  }
}
