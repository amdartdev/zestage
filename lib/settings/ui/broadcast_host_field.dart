import 'package:material_ui/material_ui.dart';

import '../../broadcast/server/broadcast_address.dart';
import '../../core/theme/studio_theme.dart';
import '../../studio_ui/components/common/studio_button.dart';
import '../services/settings_controller.dart';

/// Edits the host portion of the published broadcast URLs.
class BroadcastHostField extends StatefulWidget {
  const BroadcastHostField({
    super.key,
    required this.settings,
    required this.host,
    required this.onChanged,
  });

  final SettingsController settings;
  final String host;
  final ValueChanged<String> onChanged;

  @override
  State<BroadcastHostField> createState() => _BroadcastHostFieldState();
}

class _BroadcastHostFieldState extends State<BroadcastHostField> {
  late final _controller = TextEditingController(text: widget.host);
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.settings.refreshBroadcastAddresses();
  }

  @override
  void didUpdateWidget(covariant BroadcastHostField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host) {
      _controller.text = widget.host;
      _error = null;
    }
    if (oldWidget.settings != widget.settings) {
      widget.settings.refreshBroadcastAddresses();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply(String value) {
    final host = normalizeBroadcastHost(value);
    if (host == null) {
      setState(() => _error = 'Enter a valid IPv4 address or host name.');
      return;
    }
    setState(() {
      _error = null;
      _controller.text = host;
    });
    widget.onChanged(host);
    if (host.isEmpty) widget.settings.refreshBroadcastAddresses();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final addresses = widget.settings.broadcastAddresses;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: StudioSpacing.sm,
        children: [
          TextField(
            controller: _controller,
            style: StudioTypography.telemetry,
            decoration: InputDecoration(
              labelText: 'Broadcast host',
              hintText: widget.settings.automaticBroadcastHost,
              helperText: 'Leave blank to use the detected network address.',
              helperMaxLines: 3,
              errorText: _error,
              errorMaxLines: 2,
              suffixIcon: addresses.isEmpty
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'Choose detected address',
                      onSelected: _apply,
                      itemBuilder: (_) => [
                        for (final address in addresses)
                          PopupMenuItem(value: address, child: Text(address)),
                      ],
                    ),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: _apply,
          ),
          Wrap(
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.xs,
            children: [
              StudioButton(
                label: 'Apply host',
                onPressed: () => _apply(_controller.text),
                dense: true,
              ),
              StudioButton(
                label: 'Automatic IP',
                onPressed: () => _apply(''),
                dense: true,
              ),
              StudioButton(
                label: 'Use localhost',
                onPressed: () => _apply('localhost'),
                dense: true,
              ),
            ],
          ),
        ],
      );
    },
  );
}
