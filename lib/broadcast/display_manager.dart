import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_retriever/legacy.dart';

/// Configurable margin offsets (in physical pixels) to eliminate bezel clipping
/// on legacy projectors, matching VideoPsalm FormScreen.SetBoundsCore.
@immutable
class OverscanMargins {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const OverscanMargins({
    this.left = 0,
    this.top = 0,
    this.right = 0,
    this.bottom = 0,
  });

  static const zero = OverscanMargins();

  OverscanMargins copyWith({
    double? left,
    double? top,
    double? right,
    double? bottom,
  }) {
    return OverscanMargins(
      left: left ?? this.left,
      top: top ?? this.top,
      right: right ?? this.right,
      bottom: bottom ?? this.bottom,
    );
  }
}

/// Normalized display information representing a physical or virtual screen.
@immutable
class DisplayInfo {
  final String id;
  final String name;
  final Size size;
  final Offset position;
  final double scaleFactor;
  final bool isPrimary;

  const DisplayInfo({
    required this.id,
    required this.name,
    required this.size,
    this.position = Offset.zero,
    this.scaleFactor = 1.0,
    this.isPrimary = false,
  });

  Rect get bounds =>
      Rect.fromLTWH(position.dx, position.dy, size.width, size.height);

  String get resolutionSummary =>
      '${size.width.toInt()} × ${size.height.toInt()}';
}

/// Central manager discovering physical monitors, auto-selecting Monitor 2
/// as the target projector display, and calculating overscan bounds.
class DisplayManager extends ChangeNotifier {
  List<DisplayInfo> _displays = const [];
  String? _selectedProjectorDisplayId;
  OverscanMargins _overscan = OverscanMargins.zero;
  bool _isProjectorLive = false;
  bool _isMocked = false;

  DisplayManager() {
    refreshDisplays();
  }

  List<DisplayInfo> get displays => _displays;
  bool get isProjectorLive => _isProjectorLive;
  OverscanMargins get overscan => _overscan;
  String? get selectedProjectorDisplayId => _selectedProjectorDisplayId;

  /// Whether two or more physical displays are connected to the workstation.
  bool get hasExternalDisplay => _displays.length >= 2;

  /// Primary workstation display (Operator Studio Monitor 1).
  DisplayInfo? get primaryDisplay {
    if (_displays.isEmpty) return null;
    return _displays.firstWhere(
      (d) => d.isPrimary,
      orElse: () => _displays.first,
    );
  }

  /// Target output display (defaults to Monitor 2 if available).
  DisplayInfo? get targetProjectorDisplay {
    if (_displays.isEmpty) return null;

    if (_selectedProjectorDisplayId != null) {
      final found = _displays.where((d) => d.id == _selectedProjectorDisplayId);
      if (found.isNotEmpty) return found.first;
    }

    // Default to first non-primary display (Monitor 2)
    final secondary = _displays.where((d) => !d.isPrimary);
    if (secondary.isNotEmpty) {
      return secondary.first;
    }

    return primaryDisplay;
  }

  /// Computes target display bounding rect with overscan margins applied.
  Rect get targetProjectorRectWithOverscan {
    final target = targetProjectorDisplay;
    if (target == null) {
      return const Rect.fromLTWH(0, 0, 1920, 1080);
    }
    return Rect.fromLTWH(
      target.position.dx + _overscan.left,
      target.position.dy + _overscan.top,
      (target.size.width - _overscan.left - _overscan.right).clamp(
        100.0,
        7680.0,
      ),
      (target.size.height - _overscan.top - _overscan.bottom).clamp(
        100.0,
        4320.0,
      ),
    );
  }

  /// Discovers all physical monitors attached to the host operating system.
  Future<void> refreshDisplays() async {
    if (_isMocked) return;
    try {
      if (!kIsWeb &&
          (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        // ignore: deprecated_member_use
        final rawDisplays = await ScreenRetriever.instance.getAllDisplays();
        // ignore: deprecated_member_use
        final primary = await ScreenRetriever.instance.getPrimaryDisplay();
        if (_isMocked) return;

        _displays = rawDisplays.map((d) {
          final isPrimary = d.id == primary.id;
          return DisplayInfo(
            id: d.id,
            name:
                d.name ??
                (isPrimary
                    ? 'Primary Display (Monitor 1)'
                    : 'Projector Output (Monitor 2)'),
            size: d.size,
            position: d.visiblePosition ?? Offset.zero,
            scaleFactor: (d.scaleFactor ?? 1.0).toDouble(),
            isPrimary: isPrimary,
          );
        }).toList();
      } else {
        _setVirtualFallbackDisplay();
      }
    } catch (_) {
      _setVirtualFallbackDisplay();
    }
    notifyListeners();
  }

  void _setVirtualFallbackDisplay() {
    _displays = [
      const DisplayInfo(
        id: 'monitor_1',
        name: 'Primary Display (Operator Studio)',
        size: Size(1920, 1080),
        isPrimary: true,
      ),
      const DisplayInfo(
        id: 'monitor_2',
        name: 'Projector Sanctuary Output (Monitor 2)',
        size: Size(1920, 1080),
        position: Offset(1920, 0),
        isPrimary: false,
      ),
    ];
  }

  /// Manually selects a target display for projector output.
  void selectProjectorDisplay(String? displayId) {
    if (_selectedProjectorDisplayId == displayId) return;
    _selectedProjectorDisplayId = displayId;
    notifyListeners();
  }

  /// Adjusts overscan margins to counteract physical projector bezel clipping.
  void setOverscanMargins(OverscanMargins margins) {
    _overscan = margins;
    notifyListeners();
  }

  /// Sets the live projector status (e.g., active on Monitor 2).
  void setProjectorLive(bool isLive) {
    _isProjectorLive = isLive;
    notifyListeners();
  }

  /// Toggles the live projector state.
  void toggleProjectorLive() {
    _isProjectorLive = !_isProjectorLive;
    notifyListeners();
  }

  @visibleForTesting
  void setMockDisplays(List<DisplayInfo> mockDisplays) {
    _isMocked = true;
    _displays = mockDisplays;
    notifyListeners();
  }
}
