import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../core/theme/studio_theme.dart';
import '../domain/models/projection_slide.dart';
import '../rendering/canvas/virtual_slide_canvas.dart';
import 'broadcast_hub.dart';
import 'display_manager.dart';

/// Fullscreen projector presentation canvas rendered on Monitor 2.
/// Connects to [BroadcastHub] and renders [VirtualSlideCanvas] at 60fps/120fps.
class ProjectorOutputView extends StatelessWidget {
  final BroadcastHub hub;
  final DisplayManager displayManager;

  const ProjectorOutputView({
    super.key,
    required this.hub,
    required this.displayManager,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([hub, displayManager]),
      builder: (context, _) {
        final slide = hub.projectedSlide;
        final state = hub.displayState;
        final overscan = displayManager.overscan;

        return Container(
          color: Colors.black,
          padding: EdgeInsets.only(
            left: overscan.left,
            top: overscan.top,
            right: overscan.right,
            bottom: overscan.bottom,
          ),
          child: Center(
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Layer 1: Core 16:9 VirtualSlideCanvas shared with Preview & NDI
                  VirtualSlideCanvas(
                    slide: slide,
                    backgroundOverride: slide.background,
                    typography: hub.projectedTypography,
                    layoutConfig: hub.projectedBroadcastLayout,
                    customShaders: hub.customShaders,
                    displayState: state,
                    holdBackground: hub.frozenSlide != null,
                    isEcoMode: hub.lowSpecEcoMode,
                  ),

                  // Layer 2: Freeze Snapshot Watermark
                  if (state == ScreenDisplayState.frozen)
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.ac_unit_rounded,
                              size: 12,
                              color: Colors.lightBlueAccent,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'FROZEN ON STAGE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.lightBlueAccent,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Helper launching or toggling the secondary Projector Window.
class ProjectorWindowLauncher {
  /// Launches or toggles the Projector Window on Monitor 2 or opens the
  /// in-app floating monitor preview if in single-monitor mode.
  static Future<void> toggle({
    required BuildContext context,
    required BroadcastHub hub,
    required DisplayManager displayManager,
  }) async {
    final willBeLive = !displayManager.isProjectorLive;
    displayManager.setProjectorLive(willBeLive);

    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      try {
        if (displayManager.hasExternalDisplay) {
          final targetRect = displayManager.targetProjectorRectWithOverscan;
          await windowManager.ensureInitialized();
          await windowManager.setBounds(targetRect);
          if (willBeLive) {
            await windowManager.show();
          }
        }
      } catch (_) {
        // Fallback gracefully
      }
    }

    if (willBeLive && context.mounted) {
      final colors = context.studioColors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            displayManager.hasExternalDisplay
                ? 'Projector LIVE on ${displayManager.targetProjectorDisplay?.name ?? "Monitor 2"}'
                : 'Projector LIVE (Operating in Single-Display Studio Mode)',
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: colors.deepGreen,
        ),
      );
    }
  }

  /// Displays an interactive Projector Output Preview dialog for operators
  /// working on a single monitor or testing without a physical projector.
  static void showPreviewDialog({
    required BuildContext context,
    required BroadcastHub hub,
    required DisplayManager displayManager,
  }) {
    showDialog(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: Container(
            width: 960,
            decoration: BoxDecoration(
              color: colors.panel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.borderLight),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.8),
                  blurRadius: 32,
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  color: colors.subPanel,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.cast_connected_rounded,
                            size: 16,
                            color: colors.lime,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'PROJECTOR OUTPUT MONITOR • ${displayManager.targetProjectorDisplay?.name ?? "1920 × 1080"}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),

                // Canvas
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ProjectorOutputView(
                    hub: hub,
                    displayManager: displayManager,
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
