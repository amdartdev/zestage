import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../broadcast/display_manager.dart';
import '../../broadcast/markdown_text_output.dart';
import '../../broadcast/server/broadcast_address.dart';
import '../../broadcast/server/local_broadcast_server.dart';
import '../../core/licensing/license_controller.dart';
import '../../core/updates/app_update_controller.dart';
import '../../core/shortcuts/shortcut_controller.dart';
import '../../core/theme/studio_theme.dart';
import '../../data/database/bible_service.dart';
import '../../settings/services/settings_controller.dart';
import '../../settings/ui/broadcast_host_field.dart';
import '../../settings/ui/slide_font_options.dart';
import '../components/common/studio_button.dart';
import '../components/common/studio_primitives.dart';
import '../components/library/bible_translations_dialog.dart';
import 'settings_license.dart';
import 'settings_scripture_listener.dart';
import 'settings_shortcuts.dart';

enum SettingsSection {
  bibles(
    'Bible Versions',
    Icons.menu_book_outlined,
    'Download editions for offline use and pin the ones you use most.',
  ),
  scriptureListener(
    'Live Transcription',
    Icons.graphic_eq_outlined,
    'Manage offline speech models (Parakeet default) and Deepgram cloud failover.',
  ),
  displays(
    'Displays',
    Icons.desktop_windows_outlined,
    'Choose where the sanctuary projection and stage confidence feed appear.',
  ),
  broadcast(
    'Broadcast',
    Icons.cell_tower,
    'Configure NDI, local feeds, and Markdown text output.',
  ),
  appearance(
    'Appearance & Performance',
    Icons.palette_outlined,
    'Set the booth theme, projected text, and preview performance.',
  ),
  shortcuts(
    'Keyboard Shortcuts',
    Icons.keyboard_outlined,
    'Select a key, then press its replacement.',
  ),
  license(
    'License & About',
    Icons.verified_user_outlined,
    'View evaluation status, activate an offline license key, and check version info.',
  );

  const SettingsSection(this.label, this.icon, this.description);
  final String label;
  final IconData icon;
  final String description;
}

class SettingsWorkspace extends StatefulWidget {
  const SettingsWorkspace({
    super.key,
    required this.settingsController,
    required this.displayManager,
    required this.hub,
    required this.shortcutController,
    required this.bibleService,
    required this.onFeedback,
    required this.onRecordingChanged,
    this.licenseController,
    this.updateController,
    this.initialSection,
  });

  final SettingsController settingsController;
  final DisplayManager displayManager;
  final BroadcastHub hub;
  final ShortcutController shortcutController;
  final BibleService bibleService;
  final ValueChanged<String> onFeedback;
  final ValueChanged<bool> onRecordingChanged;
  final LicenseController? licenseController;
  final AppUpdateController? updateController;
  final SettingsSection? initialSection;

  @override
  State<SettingsWorkspace> createState() => _SettingsWorkspaceState();
}

class _SettingsWorkspaceState extends State<SettingsWorkspace> {
  final _compactScroll = ScrollController();
  late SettingsSection _section;
  LicenseController? _ownedLicenseController;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection ?? SettingsSection.bibles;
  }

  @override
  void didUpdateWidget(covariant SettingsWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != null &&
        widget.initialSection != oldWidget.initialSection &&
        widget.initialSection != _section) {
      _section = widget.initialSection!;
    }
  }

  LicenseController get _licenseController =>
      widget.licenseController ?? (_ownedLicenseController ??= LicenseController());

  @override
  void dispose() {
    _compactScroll.dispose();
    _ownedLicenseController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.all(StudioSpacing.xl);
    return FloatingBayContainer(
      title: 'Settings',
      padding: EdgeInsets.zero,
      child: ColoredBox(
        color: context.studioPalette.subPanel,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final navigation = _navigation(width > 480 && width <= 760 ? 2 : 1);
            final section = KeyedSubtree(
              key: ValueKey(_section),
              child: _buildSection(),
            );
            if (width <= 760) {
              return NestedScrollView(
                controller: _compactScroll,
                headerSliverBuilder: (context, _) => [
                  SliverPadding(
                    padding: padding,
                    sliver: SliverToBoxAdapter(child: navigation),
                  ),
                ],
                body: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: StudioSpacing.xl,
                  ),
                  child: section,
                ),
              );
            }
            return Padding(
              padding: padding,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 216,
                        child: SingleChildScrollView(child: navigation),
                      ),
                      const SizedBox(width: StudioSpacing.lg),
                      Expanded(child: section),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _navigation(int columns) => Semantics(
    label: 'Settings sections',
    container: true,
    child: _SettingsSurface(
      radius: StudioRadii.md,
      padding: const EdgeInsets.all(StudioSpacing.sm),
      child: _FieldGrid(
        columns: columns,
        gap: StudioSpacing.xs,
        children: [
          for (final section in SettingsSection.values)
            _SectionButton(
              section: section,
              selected: _section == section,
              onPressed: () {
                if (_section == section) return;
                if (_compactScroll.hasClients) _compactScroll.jumpTo(0);
                setState(() => _section = section);
              },
            ),
        ],
      ),
    ),
  );

  Widget _buildSection() {
    final palette = context.studioPalette;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            _section.label,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: StudioSpacing.xs),
        Text(
          _section.description,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: context.studioPalette.textSecondary),
        ),
      ],
    );
    if (_section == SettingsSection.bibles) {
      return _SettingsSurface(
        child: BibleVersionsManager(
          service: widget.bibleService,
          settings: widget.settingsController,
          hub: widget.hub,
          header: heading,
        ),
      );
    }
    final settings = widget.settingsController;
    OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(StudioRadii.sm),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecorationTheme(
      filled: true,
      fillColor: palette.subPanel,
      border: fieldBorder(palette.border),
      enabledBorder: fieldBorder(palette.border),
      focusedBorder: fieldBorder(palette.borderFocused, width: 2),
      errorBorder: fieldBorder(palette.error),
      focusedErrorBorder: fieldBorder(palette.error, width: 2),
      child: ListView(
        padding: const EdgeInsets.only(bottom: StudioSpacing.xl),
        children: [
          _SettingsSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_section != SettingsSection.shortcuts) ...[
                  heading,
                  const SizedBox(height: StudioSpacing.lg),
                ],
                switch (_section) {
                  SettingsSection.displays => _Displays(
                    settings: settings,
                    displayManager: widget.displayManager,
                  ),
                  SettingsSection.broadcast => _Broadcast(
                    settings: settings,
                    hub: widget.hub,
                    onFeedback: widget.onFeedback,
                  ),
                  SettingsSection.appearance => _Appearance(settings: settings),
                  SettingsSection.shortcuts => SettingsShortcuts(
                    heading: heading,
                    controller: widget.shortcutController,
                    onSaved: settings.updateCustomShortcuts,
                    onRecordingChanged: widget.onRecordingChanged,
                  ),
                  SettingsSection.license => SettingsLicenseSection(
                    controller: _licenseController,
                    updateController: widget.updateController,
                    onFeedback: widget.onFeedback,
                  ),
                  SettingsSection.scriptureListener =>
                    SettingsScriptureListenerSection(
                      settingsController: settings,
                      onFeedback: widget.onFeedback,
                    ),
                  SettingsSection.bibles => const SizedBox.shrink(),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionButton extends StatelessWidget {
  const _SectionButton({
    required this.section,
    required this.selected,
    required this.onPressed,
  });

  final SettingsSection section;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final amber = palette.accentAmber;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        style:
            TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(
                horizontal: StudioSpacing.md,
                vertical: StudioSpacing.sm,
              ),
              foregroundColor: selected ? amber : palette.textSecondary,
              backgroundColor: selected ? amber.withValues(alpha: 0.12) : null,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(StudioRadii.sm)),
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused)) {
                  return BorderSide(color: palette.borderFocused, width: 2);
                }
                return selected
                    ? BorderSide(color: amber.withValues(alpha: 0.45))
                    : BorderSide.none;
              }),
            ),
        child: Row(
          children: [
            Icon(section.icon, size: 16),
            const SizedBox(width: StudioSpacing.sm),
            Expanded(child: Text(section.label)),
          ],
        ),
      ),
    );
  }
}

class _SettingsSurface extends StatelessWidget {
  const _SettingsSurface({
    required this.child,
    this.padding = const EdgeInsets.all(StudioSpacing.xl),
    this.radius = StudioRadii.lg,
    this.inset = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return Material(
      color: inset ? palette.subPanel : palette.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: palette.border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _Fieldset extends StatelessWidget {
  const _Fieldset({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _SettingsSurface(
    radius: StudioRadii.md,
    padding: const EdgeInsets.all(StudioSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: StudioSpacing.md,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        ...children,
      ],
    ),
  );
}

class _FieldGrid extends StatelessWidget {
  const _FieldGrid({
    required this.columns,
    required this.children,
    this.gap = StudioSpacing.md,
  });

  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = ((constraints.maxWidth - gap * (columns - 1)) / columns)
          .floorToDouble();
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final field in children) SizedBox(width: width, child: field),
        ],
      );
    },
  );
}

class _SettingToggle extends StatelessWidget {
  const _SettingToggle({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => _SettingsSurface(
    inset: true,
    radius: StudioRadii.sm,
    padding: EdgeInsets.zero,
    child: SwitchListTile(
      title: Text(title),
      subtitle: Text(description),
      value: value,
      onChanged: onChanged,
    ),
  );
}

enum _Margin { top, right, bottom, left }

class _Displays extends StatelessWidget {
  const _Displays({required this.settings, required this.displayManager});

  final SettingsController settings;
  final DisplayManager displayManager;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([settings, displayManager]),
    builder: (context, _) {
      final current = settings.settings;
      final displays = displayManager.displays;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.lg,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => _FieldGrid(
              columns: constraints.maxWidth >= 520 ? 2 : 1,
              children: [
                _DisplayField(
                  label: 'Sanctuary projector',
                  defaultLabel: 'Automatic',
                  id: current.targetProjectorDisplayId,
                  displays: displays,
                  onChanged: settings.setTargetProjectorDisplay,
                ),
                _DisplayField(
                  label: 'Stage confidence monitor',
                  defaultLabel: 'Unassigned',
                  id: current.stageDisplayId,
                  displays: displays,
                  onChanged: (id) => settings.updateSettings(
                    settings.settings.copyWith(
                      stageDisplayId: id,
                      clearStageDisplayId: id == null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _Fieldset(
            title: 'Projector margins',
            children: [
              const Text(
                'Inset the projection from an edge. Enter pixels from 0 to 120.',
              ),
              LayoutBuilder(
                builder: (context, constraints) => _FieldGrid(
                  columns: constraints.maxWidth >= 460 ? 4 : 2,
                  children: [
                    for (final edge in _Margin.values)
                      _marginField(edge, current.overscanMargins),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    },
  );

  TextFormField _marginField(_Margin edge, OverscanMargins current) {
    final value = switch (edge) {
      _Margin.top => current.top,
      _Margin.right => current.right,
      _Margin.bottom => current.bottom,
      _Margin.left => current.left,
    };
    return TextFormField(
      key: ValueKey(edge),
      initialValue: value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toString(),
      style: StudioTypography.telemetry,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: '${edge.name[0].toUpperCase()}${edge.name.substring(1)}',
        suffixText: 'px',
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (input) => _readMargin(input) == null ? '0–120 px' : null,
      onChanged: (input) {
        final next = _readMargin(input);
        if (next == null) return;
        final old = settings.overscanMargins;
        settings.setOverscanMargins(
          OverscanMargins(
            top: edge == _Margin.top ? next : old.top,
            right: edge == _Margin.right ? next : old.right,
            bottom: edge == _Margin.bottom ? next : old.bottom,
            left: edge == _Margin.left ? next : old.left,
          ),
        );
      },
    );
  }

  double? _readMargin(String? input) {
    final value = double.tryParse(input ?? '');
    return value != null && value >= 0 && value <= 120 ? value : null;
  }
}

class _DisplayField extends StatelessWidget {
  const _DisplayField({
    required this.label,
    required this.defaultLabel,
    required this.id,
    required this.displays,
    required this.onChanged,
  });

  final String label;
  final String defaultLabel;
  final String? id;
  final List<DisplayInfo> displays;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final missing = id != null && !displays.any((display) => display.id == id);
    return DropdownButtonFormField<String>(
      key: ValueKey((label, id, missing)),
      initialValue: id ?? '',
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(value: '', child: Text(defaultLabel)),
        if (missing)
          DropdownMenuItem(
            value: id,
            enabled: false,
            child: const Text('Saved display unavailable'),
          ),
        for (final display in displays)
          DropdownMenuItem(
            value: display.id,
            child: Text(display.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => onChanged(value == '' ? null : value),
    );
  }
}

class _Broadcast extends StatefulWidget {
  const _Broadcast({
    required this.settings,
    required this.hub,
    required this.onFeedback,
  });

  final SettingsController settings;
  final BroadcastHub hub;
  final ValueChanged<String> onFeedback;

  @override
  State<_Broadcast> createState() => _BroadcastState();
}

class _BroadcastState extends State<_Broadcast> {
  String? _markdownPickerError;
  bool _choosingMarkdownFile = false;

  Future<void> _chooseMarkdownFile() async {
    setState(() {
      _choosingMarkdownFile = true;
      _markdownPickerError = null;
    });
    try {
      final location = await getSaveLocation(
        suggestedName: 'zestage-overlay.md',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Markdown', extensions: ['md']),
        ],
      );
      if (!mounted || location == null) return;
      if (!location.path.toLowerCase().endsWith('.md')) {
        setState(() => _markdownPickerError = 'Choose a file ending in .md.');
        return;
      }
      await widget.settings.setMarkdownOutput(path: location.path);
    } on PlatformException {
      if (mounted) {
        setState(
          () => _markdownPickerError = 'Could not open the file picker.',
        );
      }
    } finally {
      if (mounted) setState(() => _choosingMarkdownFile = false);
    }
  }

  late final _source = TextEditingController(
    text: widget.settings.settings.ndiSourceName,
  );
  late final _port = TextEditingController(
    text: widget.settings.settings.broadcastPort.toString(),
  );
  final _sourceFocus = FocusNode();
  late int _lastSavedPort;
  String? _portError;

  @override
  void initState() {
    super.initState();
    _lastSavedPort = widget.settings.settings.broadcastPort;
    widget.settings.addListener(_syncSavedPort);
    _sourceFocus.addListener(_onSourceFocus);
  }

  @override
  void didUpdateWidget(covariant _Broadcast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_syncSavedPort);
      widget.settings.addListener(_syncSavedPort);
      _syncSavedPort();
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_syncSavedPort);
    _sourceFocus.dispose();
    _source.dispose();
    _port.dispose();
    super.dispose();
  }

  void _syncSavedPort() {
    final saved = widget.settings.settings.broadcastPort;
    if (saved == _lastSavedPort) return;
    if (_port.text == _lastSavedPort.toString()) _port.text = saved.toString();
    _lastSavedPort = saved;
  }

  void _onSourceFocus() {
    if (!_sourceFocus.hasFocus) _saveSource();
  }

  void _saveSource() {
    final name = _source.text.trim();
    if (name.isNotEmpty && name != widget.settings.settings.ndiSourceName) {
      widget.settings.setNdiConfig(sourceName: name);
    }
  }

  Future<void> _applyPort() async {
    final settings = widget.settings;
    if (settings.isApplyingBroadcastPort) return;
    final port = int.tryParse(_port.text);
    if (port == null || port < 1024 || port > 65535) {
      setState(() => _portError = 'Enter a port from 1024 to 65535.');
      return;
    }
    if (port == settings.settings.broadcastPort) return;
    setState(() => _portError = null);
    final applied = await settings.applyBroadcastPort(
      port,
      widget.hub.changeServerPort,
    );
    if (!applied && mounted) {
      setState(() => _portError = 'Could not open broadcast port $port.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final current = widget.settings.settings;
      final changingPort = widget.settings.isApplyingBroadcastPort;
      final markdownPath = widget.settings.markdownOutputDestination;
      final markdownEnabled =
          current.markdownOutputEnabled && markdownPath != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.lg,
        children: [
          _Fieldset(
            title: 'NDI',
            children: [
              TextFormField(
                controller: _source,
                focusNode: _sourceFocus,
                decoration: const InputDecoration(
                  labelText: 'Source name',
                  helperText:
                      'Receivers look for this name on the local network.',
                  helperMaxLines: 3,
                ),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter an NDI source name.'
                    : null,
                onTapOutside: (_) {
                  _saveSource();
                  _sourceFocus.unfocus();
                },
                onFieldSubmitted: (_) => _saveSource(),
              ),
              _SettingToggle(
                title: 'Send transparency',
                description: 'Keep lower-thirds transparent in receivers that support alpha.',
                value: current.ndiOutputMode == 'transparentLowerThird',
                onChanged: (value) => widget.settings.setNdiConfig(
                  outputMode: value ? 'transparentLowerThird' : 'fullScreen',
                ),
              ),
            ],
          ),
          _Fieldset(
            title: 'Local feeds',
            children: [
              TextField(
                controller: _port,
                enabled: !changingPort,
                style: StudioTypography.telemetry,
                decoration: InputDecoration(
                  labelText: 'Broadcast port',
                  helperText: 'Use a port from 1024 to 65535.',
                  errorText: _portError,
                  errorMaxLines: 2,
                ),
                keyboardType: TextInputType.number,
                onChanged: (_) {
                  if (_portError != null) setState(() => _portError = null);
                },
                onSubmitted: (_) => _applyPort(),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: StudioButton(
                  label: changingPort ? 'Applying…' : 'Apply',
                  onPressed: changingPort ? null : _applyPort,
                ),
              ),
              BroadcastHostField(
                settings: widget.settings,
                host: current.broadcastHost,
                onChanged: widget.settings.setBroadcastHost,
              ),
              for (final (label, path) in const [
                ('OBS overlay', '/overlay'),
                ('Stage feed', '/stage'),
              ])
                _FeedUrl(
                  label: label,
                  url: widget.settings.broadcastUrl(path),
                  onFeedback: widget.onFeedback,
                ),
            ],
          ),
          _Fieldset(
            title: 'Markdown text output',
            children: [
              _SettingToggle(
                title: 'Share Markdown over HTTP',
                description: 'Makes live Bible and song text available through the local broadcast server.',
                value: current.markdownHttpEnabled,
                onChanged: (enabled) {
                  if (enabled) widget.settings.refreshBroadcastAddresses();
                  widget.settings.updateSettings(
                    current.copyWith(markdownHttpEnabled: enabled),
                  );
                },
              ),
              if (current.markdownHttpEnabled)
                for (final address in {
                  widget.settings.resolveBroadcastHost(),
                  ...widget.settings.broadcastAddresses,
                })
                  _FeedUrl(
                    label: 'Markdown feed',
                    url: broadcastEndpoint(
                      address,
                      current.broadcastPort,
                      LocalBroadcastServer.markdownPath,
                    ).toString(),
                    onFeedback: widget.onFeedback,
                  ),
              _SettingToggle(
                title: 'Export live Bible and song text',
                description: 'Writes the header, body, and footer to a file an OBS reader can parse.',
                value: markdownEnabled,
                onChanged: markdownPath == null
                    ? null
                    : (enabled) =>
                          widget.settings.setMarkdownOutput(enabled: enabled),
              ),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      markdownPath ?? 'No Markdown file selected',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Markdown path',
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: markdownPath == null
                        ? null
                        : () async {
                            await Clipboard.setData(
                              ClipboardData(text: markdownPath),
                            );
                            if (mounted) {
                              widget.onFeedback('Copied Markdown path');
                            }
                          },
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StudioButton(
                  label: 'Choose Markdown file',
                  onPressed: _choosingMarkdownFile ? null : _chooseMarkdownFile,
                ),
              ),
              if (_markdownPickerError case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ListenableBuilder(
                listenable: widget.hub.markdownOutput,
                builder: (context, _) {
                  final output = widget.hub.markdownOutput;
                  final message = switch (output.status) {
                    MarkdownWriteStatus.idle =>
                      markdownEnabled
                          ? 'Waiting for a live Bible or song cue.'
                          : 'Markdown output is off.',
                    MarkdownWriteStatus.writing => 'Writing Markdown file…',
                    MarkdownWriteStatus.written => 'Markdown file updated.',
                    MarkdownWriteStatus.failed => 'Could not write the Markdown file. Check folder access and close any reader locking the file.',
                  };
                  final failed = output.status == MarkdownWriteStatus.failed;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: StudioSpacing.sm,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          style: TextStyle(
                            color: failed
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                        ),
                      ),
                      if (failed)
                        StudioButton(label: 'Retry', onPressed: output.retry),
                    ],
                  );
                },
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _FeedUrl extends StatelessWidget {
  const _FeedUrl({
    required this.label,
    required this.url,
    required this.onFeedback,
  });

  final String label;
  final String url;
  final ValueChanged<String> onFeedback;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            Text(url, style: StudioTypography.telemetry),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Copy $label URL',
        icon: const Icon(Icons.copy_outlined),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: url));
          if (context.mounted) onFeedback('Copied $label URL');
        },
      ),
    ],
  );
}

class _Appearance extends StatelessWidget {
  const _Appearance({required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final current = settings.settings;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.lg,
        children: [
          Semantics(
            label: 'Booth theme',
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Booth theme',
                helperText: 'System follows your device appearance.',
                helperMaxLines: 2,
              ),
              child: StudioThemeSelector(
                value: current.themeMode,
                onChanged: settings.setThemeMode,
                expanded: true,
              ),
            ),
          ),
          _Fieldset(
            title: 'Projected text',
            children: [
              LayoutBuilder(
                builder: (context, constraints) => _FieldGrid(
                  columns: constraints.maxWidth >= 480 ? 2 : 1,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey(current.defaultFontFamily),
                      initialValue: resolveSlideFontFamily(
                        current.defaultFontFamily,
                      ),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Slide font',
                      ),
                      items: buildSlideFontItems(current.defaultFontFamily),
                      onChanged: (value) {
                        if (value != null) settings.setDefaultFontFamily(value);
                      },
                    ),
                    StudioSliderField(
                      label: 'Outline thickness',
                      value: current.outlineThickness,
                      min: 1,
                      max: 4,
                      readout:
                          '${current.outlineThickness.toStringAsFixed(1)} px',
                      onChanged: (value) => settings.updateSettings(
                        settings.settings.copyWith(outlineThickness: value),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          _SettingToggle(
            title: 'Eco Mode',
            description: 'Reduce animation in the booth preview to ease the load on this computer.',
            value: current.lowSpecEcoMode,
            onChanged: (_) => settings.toggleEcoMode(),
          ),
        ],
      );
    },
  );
}
