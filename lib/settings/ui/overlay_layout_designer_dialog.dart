import 'package:material_ui/material_ui.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../services/settings_controller.dart';
import 'output_layout_designer_dialog.dart';

class OverlayLayoutDialog extends StatelessWidget {
  const OverlayLayoutDialog({
    super.key,
    required this.hub,
    required this.settingsController,
    this.embedded = false,
  });

  final BroadcastHub hub;
  final SettingsController settingsController;
  final bool embedded;

  static Future<void> show({
    required BuildContext context,
    required BroadcastHub hub,
    required SettingsController settingsController,
  }) => showDialog<void>(
    context: context,
    builder: (_) =>
        OverlayLayoutDialog(hub: hub, settingsController: settingsController),
  );

  @override
  Widget build(BuildContext context) {
    final editor = OutputLayoutEditor(
      hub: hub,
      settings: settingsController,
      overlay: true,
      applyImmediately: embedded,
    );
    return embedded
        ? editor
        : StudioDialogFrame(
            title: 'OBS Lower-Third Overlay',
            maxWidth: 1020,
            maxHeight: 680,
            child: editor,
          );
  }
}
