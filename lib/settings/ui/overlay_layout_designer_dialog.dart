import 'package:material_ui/material_ui.dart';

import '../../broadcast/broadcast_hub.dart';
import '../../data/services/media_storage_service.dart';
import '../../studio_ui/components/common/studio_primitives.dart';
import '../services/settings_controller.dart';
import 'output_layout_designer_dialog.dart';

class OverlayLayoutDialog extends StatelessWidget {
  const OverlayLayoutDialog({
    super.key,
    required this.hub,
    required this.settingsController,
    this.mediaService,
    this.embedded = false,
  });

  final BroadcastHub hub;
  final SettingsController settingsController;
  final MediaStorageService? mediaService;
  final bool embedded;

  static Future<void> show({
    required BuildContext context,
    required BroadcastHub hub,
    required SettingsController settingsController,
    MediaStorageService? mediaService,
  }) => showDialog<void>(
    context: context,
    builder: (_) => OverlayLayoutDialog(
      hub: hub,
      settingsController: settingsController,
      mediaService: mediaService,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final editor = OutputLayoutEditor(
      hub: hub,
      settings: settingsController,
      mediaService: mediaService,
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
