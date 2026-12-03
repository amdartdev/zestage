import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../broadcast/broadcast_hub.dart';
import '../broadcast/display_manager.dart';
import '../broadcast/ndi/ndi_frame_capturer.dart';
import '../broadcast/ndi/ndi_sender_service.dart';
import '../broadcast/projector_output_window.dart';
import '../core/shortcuts/shortcut_controller.dart';
import '../core/shortcuts/studio_action.dart';
import '../core/theme/studio_theme.dart';
import '../data/database/app_database.dart';
import '../data/database/bible_service.dart';
import '../data/services/media_storage_service.dart';
import '../data/services/service_plan_asset_verifier.dart';
import '../domain/models/custom_shader_spec.dart';
import '../domain/models/presentation_deck.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/service_plan.dart';
import '../domain/models/service_playlist.dart';
import '../domain/models/verse_annotation.dart';

import 'components/canvas/sanctuary_preview_canvas.dart';
import 'components/canvas/workspace_header.dart';
import 'components/slide_studio/slide_studio_modal.dart';
import 'components/common/import_archive_dialog.dart';
import 'components/library/bible_translations_dialog.dart';
import 'components/library/content_library_panel.dart';
import 'components/media/media_manager_view.dart';
import 'components/navigation/left_navigation_rail.dart';
import 'components/navigation/top_header_bar.dart';
import 'components/playback/playback_control_bar.dart';
import 'components/playback/up_next_cue_drawer.dart';
import 'components/sequence/empty_workspace_state.dart';
import 'components/sequence/slide_sequence_list.dart';
import 'components/service_plan/missing_translations_dialog.dart';
import 'components/service_plan/run_of_show_panel.dart';
import 'components/service_plan/service_plan_manager_dialog.dart';
import 'components/shaders/shader_builder_dialog.dart';
import 'controllers/slide_formatting_controller.dart';
import '../settings/services/settings_controller.dart';
import '../settings/ui/output_layout_designer_dialog.dart';
import '../settings/ui/settings_dialog.dart';

/// Main Broadcast Studio Console Coordinator for Zestage.
/// Strictly coordinates top-level layout composition while delegating
/// state, controls, and presentation to modular components.
class StudioShell extends StatefulWidget {
  final BroadcastHub hub;
  final LibraryRepository repository;
  final BibleService? bibleService;
  final ServicePlaylist? playlist;
  final DisplayManager? displayManager;
  final SettingsController? settingsController;

  const StudioShell({
    super.key,
    required this.hub,
    required this.repository,
    this.bibleService,
    this.playlist,
    this.displayManager,
    this.settingsController,
  });

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  // Navigation & View state
  int _activeRailIndex = 0; // 0 = Service, 1 = Library, 2 = Media, 3 = Team
  int _selectedLibraryTab = 0; // 0 = Songs, 1 = Scripture, 2 = Media
  int _viewMode = 0; // 0 = Stage, 1 = Slides

  // Search & Content state
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late final ServicePlaylist _playlist;
  late final BibleService _bibleService;

  // Shortcuts & Action Controller (Milestone 11)
  late final ShortcutController _shortcutController;

  // Active Presentation state
  int _activeItemIndex = -1;
  int _activeSlideIndex = 0;
  PlaylistItem? _standalonePreviewItem;

  // Service Plan Session & Autosave State (Milestone 9)
  String? _activePlanId;
  Set<int> _warningItemIndices = const {};
  Timer? _autosaveTimer;

  // Decoupled formatting & selection controller
  late final SlideFormattingController _formattingController;

  PlaylistItem? get _currentPlaylistItem {
    if (_standalonePreviewItem != null) {
      return _standalonePreviewItem;
    }
    if (_playlist.items.isEmpty) return null;
    if (_activeItemIndex < 0 || _activeItemIndex >= _playlist.items.length) {
      return null;
    }
    return _playlist.items[_activeItemIndex];
  }

  late final DisplayManager _displayManager;
  late final SettingsController _settingsController;
  late final MediaStorageService _mediaStorageService;

  ProjectionSlide? get _currentSlide {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return null;
    final slideIdx = _activeSlideIndex.clamp(0, item.slides.length - 1);
    return item.slides[slideIdx];
  }

  @override
  void initState() {
    super.initState();
    _formattingController = SlideFormattingController();
    _formattingController.addListener(_onFormattingChanged);
    _playlist =
        widget.playlist ?? ServicePlaylist(name: 'Sunday Morning Service');
    _bibleService = widget.bibleService ?? BibleService();
    _mediaStorageService = MediaStorageService(repository: widget.repository);
    _displayManager = widget.displayManager ?? DisplayManager();
    _settingsController =
        widget.settingsController ??
        SettingsController(displayManager: _displayManager);
    _settingsController.attachDisplayManager(_displayManager);
    _settingsController.addListener(_onSettingsChanged);
    _shortcutController = ShortcutController(
      initialRawJson: _settingsController.settings.customShortcutsJson,
    );

    // Startup Session Restoration: Restore last active service plan if autosave enabled
    if (widget.playlist == null && _settingsController.settings.autoSaveService) {
      final lastId = _settingsController.settings.lastActiveServicePlanId;
      ServicePlan? restoredPlan;
      if (lastId != null && lastId.isNotEmpty) {
        restoredPlan = widget.repository.loadServicePlan(lastId);
      }
      if (restoredPlan == null) {
        final all = widget.repository.listServicePlans();
        if (all.isNotEmpty) {
          restoredPlan = widget.repository.loadServicePlan(all.first.id);
        }
      }
      if (restoredPlan != null) {
        restoredPlan.applyTo(_playlist);
        _activePlanId = restoredPlan.id;
        final report = ServicePlanAssetVerifier.detectMissingTranslations(
          restoredPlan,
          _bibleService,
        );
        if (report.hasMissing) {
          _warningItemIndices = report.affectedItemIndices;
        }
      }
    }

    _playlist.addListener(_onPlaylistModified);

    // Sync initial shader background & eco mode from settings
    widget.hub.setBackground(_defaultBroadcastBackground());
    widget.hub.setEcoMode(_settingsController.isEcoMode);
    widget.hub.setBroadcastLayout(_settingsController.settings.broadcastLayout);
    widget.hub.setOverlayLayout(_settingsController.settings.overlayLayout);
    if (_formattingController.fontFamily !=
        _settingsController.settings.defaultFontFamily) {
      _formattingController.setFontFamily(
        _settingsController.settings.defaultFontFamily,
      );
    }
    _onFormattingChanged();

    _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;

    final initialSlide = _currentSlide;
    if (initialSlide != null) {
      final nextSlide = _computeNextSlide(0, 0);
      _formattingController.updateActiveSlideAnnotations(
        initialSlide.annotations,
      );
      widget.hub.projectSlide(initialSlide, nextSlide: nextSlide);
    }

    if (_settingsController.settings.ndiEnabled) {
      final s = _settingsController.settings;
      widget.hub.setNdiOutputEnabled(
        true,
        sourceName: s.ndiSourceName,
        config: NdiVideoConfig(
          width: s.ndiResolutionWidth,
          height: s.ndiResolutionHeight,
          frameRateNumerator: s.ndiFrameRate,
          outputMode: s.ndiOutputMode == 'transparentLowerThird'
              ? NdiOutputMode.transparentLowerThird
              : NdiOutputMode.fullScreen,
        ),
      );
    }
  }

  void _onPlaylistModified() {
    if (!_settingsController.settings.autoSaveService) return;
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(milliseconds: 800), _performAutosave);
  }

  void _performAutosave() {
    if (!mounted) return;
    final now = DateTime.now();
    final plan = ServicePlan(
      id: _activePlanId ?? 'plan_${now.microsecondsSinceEpoch}',
      title: _playlist.name,
      items: List.of(_playlist.items),
      createdAt: now,
      updatedAt: now,
    );
    widget.repository.saveServicePlan(plan);
    _activePlanId = plan.id;
    _settingsController.updateSettings(
      _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
    );
  }

  void _showServicePlanManagerDialog() {
    ServicePlanManagerDialog.show(
      context: context,
      repository: widget.repository,
      playlist: _playlist,
      bibleService: _bibleService,
      activePlanId: _activePlanId,
      onPlanLoaded: (plan) {
        setState(() {
          _activePlanId = plan.id;
          _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;
          _activeSlideIndex = 0;
        });
        _settingsController.updateSettings(
          _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
        );
      },
      onWarningIndicesChanged: (indices) {
        setState(() {
          _warningItemIndices = indices;
        });
      },
    );
  }

  void _handleNewServicePlan() {
    if (_settingsController.settings.autoSaveService && _playlist.items.isNotEmpty) {
      _performAutosave();
    }
    final now = DateTime.now();
    final newId = 'plan_${now.microsecondsSinceEpoch}';
    _playlist.replaceWith('Sunday Morning Worship', const []);
    _activePlanId = newId;
    setState(() {
      _activeItemIndex = -1;
      _activeSlideIndex = 0;
      _warningItemIndices = const {};
    });
    _settingsController.updateSettings(
      _settingsController.settings.copyWith(lastActiveServicePlanId: newId),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Created new service plan')),
    );
  }

  void _handleSaveServicePlan() {
    final now = DateTime.now();
    final planId = _activePlanId ?? 'plan_${now.microsecondsSinceEpoch}';
    final plan = ServicePlan(
      id: planId,
      title: _playlist.name,
      items: List.of(_playlist.items),
      createdAt: now,
      updatedAt: now,
    );
    widget.repository.saveServicePlan(plan);
    _activePlanId = plan.id;
    _settingsController.updateSettings(
      _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "${plan.title}"'),
        backgroundColor: const Color(0xFF166534),
      ),
    );
  }

  Future<void> _handleSavePlanAs() async {
    final controller = TextEditingController(text: _playlist.name);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Save Plan As...',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: colors.panel,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (title != null && title.isNotEmpty) {
      final now = DateTime.now();
      final newPlan = ServicePlan(
        id: 'plan_${now.microsecondsSinceEpoch}',
        title: title,
        items: List.of(_playlist.items),
        createdAt: now,
        updatedAt: now,
      );
      widget.repository.saveServicePlan(newPlan);
      _playlist.setName(title);
      _activePlanId = newPlan.id;
      _settingsController.updateSettings(
        _settingsController.settings.copyWith(lastActiveServicePlanId: newPlan.id),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved plan as "$title"'),
            backgroundColor: const Color(0xFF166534),
          ),
        );
      }
    }
  }

  Future<void> _handleRenameServicePlan() async {
    final controller = TextEditingController(text: _playlist.name);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final colors = ctx.studioColors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.borderLight),
          ),
          title: Text(
            'Rename Service',
            style: TextStyle(color: colors.textPrimary),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: colors.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: colors.panel,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.lime,
                foregroundColor: colors.limeDark,
              ),
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );

    if (newTitle != null && newTitle.isNotEmpty) {
      _playlist.setName(newTitle);
      if (_settingsController.settings.autoSaveService) {
        _performAutosave();
      }
      setState(() {});
    }
  }

  Future<void> _handleSelectRecentPlan(String planId) async {
    final plan = widget.repository.loadServicePlan(planId);
    if (plan == null) return;

    final report = ServicePlanAssetVerifier.detectMissingTranslations(
      plan,
      _bibleService,
    );

    if (report.hasMissing && mounted) {
      final res = await MissingTranslationsDialog.show(
        context: context,
        missing: report.missingTranslations,
        bibleService: _bibleService,
      );

      if (res == MissingTranslationResolution.cancel) return;

      plan.applyTo(_playlist);
      _activePlanId = plan.id;
      _settingsController.updateSettings(
        _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
      );
      setState(() {
        _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;
        _activeSlideIndex = 0;
        _warningItemIndices = res == MissingTranslationResolution.loadAnyway
            ? report.affectedItemIndices
            : const {};
      });
    } else {
      plan.applyTo(_playlist);
      _activePlanId = plan.id;
      _settingsController.updateSettings(
        _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
      );
      setState(() {
        _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;
        _activeSlideIndex = 0;
        _warningItemIndices = const {};
      });
    }
  }

  void _onFormattingChanged() {
    widget.hub.setTypography(
      BroadcastTypographySpec(
        fontFamily: _formattingController.fontFamily,
        fontSize: _formattingController.fontSize,
        isBold: _formattingController.isBold,
        isItalic: _formattingController.isItalic,
        isStrikethrough: _formattingController.isStrikethrough,
        textAlign: _formattingController.textAlign,
        customTextColor: _formattingController.customTextColor,
      ),
    );
  }

  BackgroundSpec _defaultBroadcastBackground() {
    final settings = _settingsController.settings;
    final id = settings.defaultCustomShaderId;
    return (id == null ? null : widget.repository.getCustomShaderById(id))
            ?.toBackgroundSpec() ??
        BackgroundSpec.forShaderPreset(settings.defaultShaderPreset);
  }

  void _onSettingsChanged() {
    final s = _settingsController.settings;
    final active = widget.hub.activeBackground;
    if (active.customShaderId != s.defaultCustomShaderId ||
        active.presetIdOrPath != s.defaultShaderPreset) {
      final targetBg = _defaultBroadcastBackground();
      if (active.selectionKey != targetBg.selectionKey) {
        widget.hub.setBackground(targetBg);
      }
    }
    widget.hub.setEcoMode(_settingsController.isEcoMode);
    widget.hub.setBroadcastLayout(s.broadcastLayout);
    widget.hub.setOverlayLayout(s.overlayLayout);
    final rawShortcuts = s.customShortcutsJson;
    if (rawShortcuts != null && rawShortcuts.trim().isNotEmpty) {
      if (_shortcutController.toRawJson() != rawShortcuts) {
        _shortcutController.loadFromRawJson(rawShortcuts);
      }
    } else if (_shortcutController.isAnyCustomized) {
      _shortcutController.resetAllToDefaults();
    }
  }

  Future<void> _selectBroadcastBackground(BackgroundSpec background) async {
    widget.hub.setBackground(background);
    if (background.presetIdOrPath != null) {
      await _settingsController.updateSettings(
        _settingsController.settings.copyWith(
          defaultShaderPreset: background.presetIdOrPath,
          defaultCustomShaderId: background.customShaderId,
        ),
      );
    }
    if (mounted) {
      setState(() {});
    }
  }

  /// Calculates upcoming slide preview for Stage Confidence Monitors.
  ProjectionSlide? _computeNextSlide(int itemIndex, int slideIndex) {
    if (_standalonePreviewItem != null) {
      final item = _standalonePreviewItem!;
      if (slideIndex + 1 < item.slides.length) {
        return item.slides[slideIndex + 1];
      }
      return null;
    }
    if (itemIndex < 0 || itemIndex >= _playlist.items.length) return null;
    final item = _playlist.items[itemIndex];
    if (slideIndex + 1 < item.slides.length) {
      return item.slides[slideIndex + 1];
    }
    if (itemIndex + 1 < _playlist.items.length) {
      final nextItem = _playlist.items[itemIndex + 1];
      if (nextItem.slides.isNotEmpty) {
        return nextItem.slides.first;
      }
    }
    return null;
  }

  void _openSettings() {
    SettingsDialog.show(
      context: context,
      settingsController: _settingsController,
      displayManager: _displayManager,
      hub: widget.hub,
      shortcutController: _shortcutController,
    );
  }

  void _openOutputLayoutDesigner() {
    BroadcastOutputLayoutDialog.show(
      context: context,
      hub: widget.hub,
      settingsController: _settingsController,
    );
  }

  void _toggleProjector() {
    ProjectorWindowLauncher.toggle(
      context: context,
      hub: widget.hub,
      displayManager: _displayManager,
    );
    final slide = _currentSlide;
    if (slide != null) {
      final nextSlide = _computeNextSlide(_activeItemIndex, _activeSlideIndex);
      widget.hub.projectSlide(slide, nextSlide: nextSlide);
    }
    setState(() {});
  }

  void _openProjectorPreview() {
    ProjectorWindowLauncher.showPreviewDialog(
      context: context,
      hub: widget.hub,
      displayManager: _displayManager,
    );
  }

  Future<void> _toggleNdiStream() async {
    final next = !widget.hub.ndiOutputEnabled;
    final settings = _settingsController.settings;
    final config = NdiVideoConfig(
      width: settings.ndiResolutionWidth,
      height: settings.ndiResolutionHeight,
      frameRateNumerator: settings.ndiFrameRate,
      outputMode: settings.ndiOutputMode == 'transparentLowerThird'
          ? NdiOutputMode.transparentLowerThird
          : NdiOutputMode.fullScreen,
    );
    await widget.hub.setNdiOutputEnabled(
      next,
      sourceName: settings.ndiSourceName,
      config: config,
    );
    await _settingsController.setNdiConfig(enabled: next);
    setState(() {});
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _playlist.removeListener(_onPlaylistModified);
    _settingsController.removeListener(_onSettingsChanged);
    _formattingController.removeListener(_onFormattingChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _shortcutController.dispose();
    _formattingController.dispose();
    super.dispose();
  }

  void _previewLibraryItem(PlaylistItem item) {
    _formattingController.clearSelection();
    setState(() {
      _standalonePreviewItem = item;
      _activeItemIndex = -1;
      _activeSlideIndex = 0;
    });
    if (item.slides.isNotEmpty) {
      _formattingController.updateActiveSlideAnnotations(
        item.slides.first.annotations,
      );
    }
  }

  void _addCurrentPreviewItemToService() {
    final item = _standalonePreviewItem;
    if (item == null) return;
    _playlist.addItem(item);
    final newIdx = _playlist.items.length - 1;
    setState(() {
      _standalonePreviewItem = null;
      _activeItemIndex = newIdx;
    });
    final colors = context.studioColors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added "${item.title}" to Service Plan'),
        duration: const Duration(milliseconds: 1500),
        backgroundColor: colors.deepGreen,
      ),
    );
  }

  void _selectPlaylistItem(int itemIndex) {
    if (itemIndex < 0 || itemIndex >= _playlist.items.length) return;
    _formattingController.clearSelection();
    setState(() {
      _standalonePreviewItem = null;
      _activeItemIndex = itemIndex;
      _activeSlideIndex = 0;
    });
    final slide = _currentSlide;
    if (slide != null) {
      final nextSlide = _computeNextSlide(itemIndex, 0);
      _formattingController.updateActiveSlideAnnotations(slide.annotations);
      widget.hub.projectSlide(slide, nextSlide: nextSlide);
    }
  }

  void _selectSlide(int slideIndex) {
    final item = _currentPlaylistItem;
    if (item == null || slideIndex < 0 || slideIndex >= item.slides.length) {
      return;
    }
    _formattingController.clearSelection();
    setState(() {
      _activeSlideIndex = slideIndex;
    });
    final slide = item.slides[slideIndex];
    final nextSlide = _computeNextSlide(_activeItemIndex, slideIndex);
    _formattingController.updateActiveSlideAnnotations(slide.annotations);
    widget.hub.projectSlide(slide, nextSlide: nextSlide);
  }

  void _stepSlide(int delta) {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return;

    final currentSlide = _currentSlide;
    // Handle progressive bullet reveal within current slide
    if (currentSlide != null &&
        (currentSlide.isProgressiveReveal || currentSlide.visibleStep > 0) &&
        currentSlide.hasBullets) {
      if (delta > 0 && currentSlide.visibleStep < currentSlide.totalSteps) {
        final updatedSlide = currentSlide.copyWith(
          visibleStep: currentSlide.visibleStep + 1,
        );
        _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
        widget.hub.projectSlide(
          updatedSlide,
          nextSlide: _computeNextSlide(_activeItemIndex, _activeSlideIndex),
        );
        setState(() {});
        return;
      } else if (delta < 0 && currentSlide.visibleStep > 1) {
        final updatedSlide = currentSlide.copyWith(
          visibleStep: currentSlide.visibleStep - 1,
        );
        _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
        widget.hub.projectSlide(
          updatedSlide,
          nextSlide: _computeNextSlide(_activeItemIndex, _activeSlideIndex),
        );
        setState(() {});
        return;
      }
    }

    final targetIndex = _activeSlideIndex + delta;
    if (targetIndex >= 0 && targetIndex < item.slides.length) {
      final targetSlide = item.slides[targetIndex];
      if (targetSlide.isProgressiveReveal && targetSlide.hasBullets) {
        final preparedSlide = targetSlide.copyWith(
          visibleStep: delta > 0 ? 1 : targetSlide.totalSteps,
        );
        _updateSlideAtIndex(targetIndex, preparedSlide);
      }
      _selectSlide(targetIndex);
    } else if (_standalonePreviewItem == null) {
      if (targetIndex >= item.slides.length &&
          _activeItemIndex + 1 < _playlist.items.length) {
        _selectPlaylistItem(_activeItemIndex + 1);
      } else if (targetIndex < 0 && _activeItemIndex - 1 >= 0) {
        _formattingController.clearSelection();
        final prevItem = _playlist.items[_activeItemIndex - 1];
        final newSlideIdx = prevItem.slides.isNotEmpty
            ? prevItem.slides.length - 1
            : 0;
        setState(() {
          _activeItemIndex = _activeItemIndex - 1;
          _activeSlideIndex = newSlideIdx;
        });
        final slide = _currentSlide;
        if (slide != null) {
          final nextSlide = _computeNextSlide(_activeItemIndex, newSlideIdx);
          widget.hub.projectSlide(slide, nextSlide: nextSlide);
        }
      }
    }
  }

  void _advanceNext() {
    _stepSlide(1);
  }

  void _updateSlideAtIndex(int slideIndex, ProjectionSlide updatedSlide) {
    if (_standalonePreviewItem != null) {
      final updatedSlides = List<ProjectionSlide>.from(
        _standalonePreviewItem!.slides,
      );
      if (slideIndex >= 0 && slideIndex < updatedSlides.length) {
        updatedSlides[slideIndex] = updatedSlide;
        _standalonePreviewItem = _standalonePreviewItem!.copyWith(
          slides: updatedSlides,
        );
      }
    } else if (_activeItemIndex >= 0 &&
        _activeItemIndex < _playlist.items.length) {
      _playlist.updateSlide(_activeItemIndex, slideIndex, updatedSlide);
    }
  }

  void _handleAnnotationCreated(VerseAnnotation annotation) {
    final slide = _currentSlide;
    if (slide == null) return;

    final updatedAnnotations = threadFormattingOnRange(
      annotations: slide.annotations,
      startOffset: annotation.startOffset,
      endOffset: annotation.endOffset,
      addTypes: annotation.types,
      setTextColorArgb: annotation.customTextColorArgb,
      setHighlightColorArgb: annotation.customHighlightColorArgb,
    );

    final updatedSlide = slide.copyWith(annotations: updatedAnnotations);
    _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
    widget.hub.projectSlide(updatedSlide);
    _formattingController.updateActiveSlideAnnotations(updatedAnnotations);
    setState(() {});
  }

  void _handleAnnotationsUpdated(List<VerseAnnotation> annotations) {
    final slide = _currentSlide;
    if (slide == null) return;

    final updatedSlide = slide.copyWith(annotations: annotations);
    _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
    widget.hub.projectSlide(updatedSlide);
    _formattingController.updateActiveSlideAnnotations(annotations);
    setState(() {});
  }

  void _handleClearSelectionFormatting() {
    final slide = _currentSlide;
    if (slide == null) return;

    if (_formattingController.hasActiveSelection) {
      final updated = _formattingController.clearSelectionFormatting();
      if (updated != null) {
        final updatedSlide = slide.copyWith(annotations: updated);
        _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
        widget.hub.projectSlide(updatedSlide);
        setState(() {});
      }
    } else {
      _clearAnnotations();
    }
  }

  void _toggleFormatEmphasis(EmphasisType type) {
    if (_formattingController.hasActiveSelection) {
      final updated = _formattingController.toggleEmphasisForSelection(type);
      if (updated != null) {
        _handleAnnotationsUpdated(updated);
      }
    } else {
      if (type == EmphasisType.bold) {
        _formattingController.toggleBold();
      } else if (type == EmphasisType.italic) {
        _formattingController.toggleItalic();
      }
    }
  }

  static const _highlightPalette = [
    StudioColors.highlightGoldArgb, // Yellow / Gold
    StudioColors.highlightLimeArgb, // Green / Lime
    StudioColors.highlightBlueArgb, // Cyan / Blue
    0xD9E91E63, // Magenta
  ];

  void _applyHighlightColor(int colorIndex) {
    if (colorIndex < 1 || colorIndex > _highlightPalette.length) return;
    final colorArgb = _highlightPalette[colorIndex - 1];
    if (_formattingController.hasActiveSelection) {
      final updated =
          _formattingController.setHighlightColorForSelection(colorArgb);
      if (updated != null) {
        _handleAnnotationsUpdated(updated);
      }
    }
  }

  void _togglePastorSpotlight() {
    if (_formattingController.hasActiveSelection) {
      final updated = _formattingController.toggleEmphasisForSelection(
        EmphasisType.spotlightDim,
      );
      if (updated != null) {
        _handleAnnotationsUpdated(updated);
        return;
      }
    }
    widget.hub.toggleSpotlightOnActiveAnnotations();
    final updatedAnnotations = widget.hub.liveSlide.annotations;
    _handleAnnotationsUpdated(updatedAnnotations);
  }

  void _handleStudioAction(StudioActionIntent intent) {
    switch (intent.action) {
      // Navigation
      case StudioAction.nextSlide:
        _stepSlide(1);
        break;
      case StudioAction.previousSlide:
        _stepSlide(-1);
        break;
      case StudioAction.nextItem:
        if (_activeItemIndex + 1 < _playlist.items.length) {
          _selectPlaylistItem(_activeItemIndex + 1);
        }
        break;
      case StudioAction.previousItem:
        if (_activeItemIndex > 0) {
          _selectPlaylistItem(_activeItemIndex - 1);
        }
        break;
      case StudioAction.firstSlide:
        if ((_currentPlaylistItem?.slides.length ?? 0) > 0) {
          _selectSlide(0);
        }
        break;
      case StudioAction.lastSlide:
        final count = _currentPlaylistItem?.slides.length ?? 0;
        if (count > 0) {
          _selectSlide(count - 1);
        }
        break;

      // Panic Overrides
      case StudioAction.blackout:
        widget.hub.setDisplayState(ScreenDisplayState.blackScreen);
        setState(() {});
        break;
      case StudioAction.clearText:
        widget.hub.setDisplayState(ScreenDisplayState.textCleared);
        setState(() {});
        break;
      case StudioAction.freeze:
        widget.hub.setDisplayState(ScreenDisplayState.frozen);
        setState(() {});
        break;
      case StudioAction.logo:
        widget.hub.setDisplayState(ScreenDisplayState.logoScreen);
        setState(() {});
        break;

      // Live Formatting & Highlighting
      case StudioAction.bold:
        _toggleFormatEmphasis(EmphasisType.bold);
        break;
      case StudioAction.italic:
        _toggleFormatEmphasis(EmphasisType.italic);
        break;
      case StudioAction.underline:
        _toggleFormatEmphasis(EmphasisType.underline);
        break;
      case StudioAction.highlightColor1:
        _applyHighlightColor(1);
        break;
      case StudioAction.highlightColor2:
        _applyHighlightColor(2);
        break;
      case StudioAction.highlightColor3:
        _applyHighlightColor(3);
        break;
      case StudioAction.highlightColor4:
        _applyHighlightColor(4);
        break;
      case StudioAction.pastorSpotlight:
        _togglePastorSpotlight();
        break;

      // Broadcast & Outputs
      case StudioAction.toggleProjector:
        _toggleProjector();
        break;
      case StudioAction.toggleNdi:
        _toggleNdiStream();
        break;
      case StudioAction.toggleOverlay:
        _openOutputLayoutDesigner();
        break;
      case StudioAction.presentLive:
        if (!_displayManager.isProjectorLive) {
          _toggleProjector();
        } else {
          final slide = _currentSlide;
          if (slide != null) {
            final nextSlide =
                _computeNextSlide(_activeItemIndex, _activeSlideIndex);
            widget.hub.projectSlide(slide, nextSlide: nextSlide);
          }
        }
        break;

      // Workspace & Search
      case StudioAction.globalSearch:
        setState(() {
          _activeRailIndex = 0;
          _selectedLibraryTab = 0;
        });
        _searchFocusNode.requestFocus();
        _searchController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchController.text.length,
        );
        break;
      case StudioAction.newPresentation:
        _showCreateCustomSlideDialog();
        break;
      case StudioAction.saveServicePlan:
        _handleSaveServicePlan();
        break;
      case StudioAction.openSettings:
        _openSettings();
        break;
    }
  }

  void _clearAnnotations() {
    final slide = _currentSlide;
    if (slide == null) return;
    final updatedSlide = slide.copyWith(annotations: const []);
    _updateSlideAtIndex(_activeSlideIndex, updatedSlide);
    widget.hub.projectSlide(updatedSlide);
    _formattingController.updateActiveSlideAnnotations(const []);
    _formattingController.clearSelection();
    setState(() {});
  }

  void _resetSlideFormatting() {
    _formattingController.setFontFamily('Cormorant Garamond');
    _formattingController.setFontSize(32.0);
    _formattingController.setTextAlign(TextAlign.center);
    _formattingController.setCustomTextColor(null);
    _clearAnnotations();
  }

  void _showImportDialog() {
    ImportArchiveDialog.show(
      context: context,
      repository: widget.repository,
      bibleService: _bibleService,
      onImportSuccess: () => setState(() {}),
    );
  }

  void _showManageBiblesDialog() {
    BibleTranslationsDialog.show(
      context: context,
      bibleService: _bibleService,
      repository: widget.repository,
    ).then((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _showShaderStudioDialog({CustomShaderSpec? shader}) {
    showDialog<CustomShaderSpec>(
      context: context,
      barrierDismissible: true,
      builder: (context) => ShaderBuilderDialog(
        initialShader: shader,
        savedShaders: widget.repository.getAllCustomShaders(),
        onTakeLive: (liveShader) {
          widget.repository.saveCustomShader(liveShader);
          _selectBroadcastBackground(liveShader.toBackgroundSpec());
          setState(() {});
        },
      ),
    ).then((saved) {
      if (saved != null && mounted) {
        widget.repository.saveCustomShader(saved);
        setState(() {});
      }
    });
  }

  void _showCreateCustomSlideDialog({String? presentationId}) {
    PresentationDeck? initialDeck;
    if (presentationId != null) {
      initialDeck = widget.repository.loadPresentation(presentationId);
    }

    SlideStudioModal.show(
      context: context,
      repository: widget.repository,
      bibleService: widget.repository.bibleService,
      initialDeck: initialDeck,
      onSaveToService: (item) {
        _playlist.addItem(item);
        final newIdx = _playlist.items.length - 1;
        _selectPlaylistItem(newIdx);
        final colors = context.studioColors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added "${item.title}" to Service Plan'),
            duration: const Duration(milliseconds: 1500),
            backgroundColor: colors.deepGreen,
          ),
        );
      },
    ).then((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _handleShareNetworkUrls() {
    final port = _settingsController.settings.broadcastPort;
    final urlSummary =
        'Stage Monitor: http://localhost:$port/stage | OBS Overlay: http://localhost:$port/obs';
    Clipboard.setData(ClipboardData(text: urlSummary));
    final colors = context.studioColors;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied broadcast endpoints ($urlSummary)'),
        duration: const Duration(seconds: 2),
        backgroundColor: colors.deepGreen,
      ),
    );
  }

  void _handleClearServicePlan() {
    _playlist.clear();
    _formattingController.clearSelection();
    setState(() {
      _activeItemIndex = -1;
      _activeSlideIndex = 0;
    });
    widget.hub.projectSlide(
      const ProjectionSlide(
        id: 'standby',
        category: SlideCategory.custom,
        header: '',
        body: '',
        footer: '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentItem = _currentPlaylistItem;
    final currentSlide = _currentSlide;
    final totalSlides = currentItem?.slides.length ?? 0;

    return ListenableBuilder(
      listenable: _shortcutController,
      builder: (context, _) {
        return Shortcuts(
          shortcuts: _shortcutController.buildShortcutsMap(),
          child: Actions(
            actions: <Type, Action<Intent>>{
              StudioActionIntent: FocusSafeStudioAction(
                onInvokeAction: _handleStudioAction,
              ),
            },
            child: Focus(
              autofocus: true,
              child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.hub,
              _displayManager,
              _settingsController,
              _playlist,
            ]),
            builder: (context, _) {
              final colors = context.studioColors;
              return Scaffold(
                backgroundColor: colors.background,
                body: Stack(
                  children: [
                    SafeArea(
                      child: Column(
                        children: [
                          // Top Header Bar
                          TopHeaderBar(
                            serviceTitle: _playlist.name,
                            isBroadcasting: widget.hub.ndiOutputEnabled,
                            isProjectorLive: _displayManager.isProjectorLive,
                            projectorDisplayName:
                                _displayManager.targetProjectorDisplay?.name,
                            prevShortcutHint: _shortcutController
                                .getShortcutHint(StudioAction.previousSlide),
                            nextShortcutHint: _shortcutController
                                .getShortcutHint(StudioAction.nextSlide),
                            projectorShortcutHint: _shortcutController
                                .getShortcutHint(StudioAction.toggleProjector),
                            onToggleProjector: _toggleProjector,
                            onOpenProjectorPreview: _openProjectorPreview,
                            onToggleBroadcast: _toggleNdiStream,
                            onImportVpc: _showImportDialog,
                            onStepPrevious: () => _stepSlide(-1),
                            onStepNext: () => _stepSlide(1),
                            onShare: _handleShareNetworkUrls,
                            onServiceTitleTapped: _showServicePlanManagerDialog,
                            onNewPlan: _handleNewServicePlan,
                            onOpenPlanManager: _showServicePlanManagerDialog,
                            onSavePlan: _handleSaveServicePlan,
                            onSavePlanAs: _handleSavePlanAs,
                            onRenamePlan: _handleRenameServicePlan,
                            onSelectRecentPlan: _handleSelectRecentPlan,
                            recentPlans: widget.repository.listServicePlans(),
                            onMenuSelected: (menu) {
                              if (menu == 'File') {
                                _showServicePlanManagerDialog();
                              } else if (menu == 'Edit' || menu == 'Tools') {
                                _openSettings();
                              } else if (menu == 'View') {
                                _openProjectorPreview();
                              } else if (menu == 'Present') {
                                _toggleProjector();
                              } else if (menu == 'Help') {
                                _showManageBiblesDialog();
                              }
                            },
                          ),

                          // Studio Workspace Rack
                          Expanded(
                            child: Row(
                              children: [
                                // Left Navigation Rail (68px)
                                LeftNavigationRail(
                                  selectedIndex: _activeRailIndex,
                                  onDestinationSelected: (idx) {
                                    if (idx == 3) {
                                      _openSettings();
                                      return;
                                    }
                                    setState(() {
                                      _activeRailIndex = idx;
                                      if (idx == 0) {
                                        _selectedLibraryTab = 0;
                                      }
                                    });
                                  },
                                  onSettingsPressed: _openSettings,
                                ),

                                if (_activeRailIndex == 2)
                                  Expanded(
                                    child: MediaManagerView(
                                      hub: widget.hub,
                                      repository: widget.repository,
                                      mediaService: _mediaStorageService,
                                      onAddItemToService: (item) {
                                        final wasEmpty = _playlist.items.isEmpty;
                                        _playlist.addItem(item);
                                        if (wasEmpty &&
                                            _standalonePreviewItem == null) {
                                          _selectPlaylistItem(0);
                                        } else {
                                          setState(() {});
                                        }
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Added "${item.title}" to Service Plan',
                                            ),
                                            duration: const Duration(
                                              milliseconds: 1500,
                                            ),
                                            backgroundColor: colors.deepGreen,
                                          ),
                                        );
                                      },
                                      onOpenShaderStudio: _showShaderStudioDialog,
                                      onSelectShader: _selectBroadcastBackground,
                                      onBackToService: () =>
                                          setState(() => _activeRailIndex = 0),
                                    ),
                                  )
                                else ...[
                                  // Column 1: Content Library (280px)
                                  ContentLibraryPanel(
                                    repository: widget.repository,
                                    bibleService: _bibleService,
                                    selectedTabIndex: _selectedLibraryTab,
                                    searchQuery: _searchQuery,
                                    searchController: _searchController,
                                    searchFocusNode: _searchFocusNode,
                                    searchShortcutHint: _shortcutController
                                        .getShortcutHint(StudioAction.globalSearch),
                                    onTabSelected: (idx) {
                                      setState(() => _selectedLibraryTab = idx);
                                    },
                                    onSearchQueryChanged: (query) {
                                      setState(() => _searchQuery = query);
                                    },
                                    onClearSearch: () {
                                      setState(() => _searchQuery = '');
                                    },
                                    onPreviewItem: _previewLibraryItem,
                                    onAddItemToService: (item) {
                                      final wasEmpty = _playlist.items.isEmpty;
                                      _playlist.addItem(item);
                                      if (wasEmpty &&
                                          _standalonePreviewItem == null) {
                                        _selectPlaylistItem(0);
                                      } else {
                                        setState(() {});
                                      }
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Added "${item.title}" to Service Plan',
                                          ),
                                          duration: const Duration(
                                            milliseconds: 1500,
                                          ),
                                          backgroundColor: colors.deepGreen,
                                        ),
                                      );
                                    },
                                    onImportPressed: _showImportDialog,
                                    onManageBiblesPressed:
                                        _showManageBiblesDialog,
                                    onOpenSlideStudio: ({presentationId}) =>
                                        _showCreateCustomSlideDialog(
                                      presentationId: presentationId,
                                    ),
                                  ),

                                // Right Working Area: Top Elevated Preview Monitor + Dual Sub-Columns Below
                                Expanded(
                                  child: Column(
                                    children: [
                                      // Top Elevated Preview Monitor & Controls Deck (~224px)
                                      Container(
                                        decoration: BoxDecoration(
                                          color: colors.isDark
                                              ? colors.panel
                                              : colors.card,
                                          border: Border(
                                            bottom: BorderSide(
                                              color: colors.border,
                                            ),
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        height: 234,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            // 16:9 Presentation Output Monitor
                                            Expanded(
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: AspectRatio(
                                                  aspectRatio: 16 / 9,
                                                  child: SanctuaryPreviewCanvas(
                                                    slide: currentSlide,
                                                    activeBackground: widget
                                                        .hub
                                                        .activeBackground,
                                                    currentSlideIndex:
                                                        _activeSlideIndex,
                                                    totalSlideCount:
                                                        totalSlides,
                                                    isBlanked:
                                                        widget
                                                            .hub
                                                            .displayState ==
                                                        ScreenDisplayState
                                                            .blackScreen,
                                                    isEcoMode:
                                                        _settingsController
                                                            .isEcoMode,
                                                    controller:
                                                        _formattingController,
                                                    layoutConfig:
                                                        widget.hub.broadcastLayout,
                                                    onClearAnnotations:
                                                        _clearAnnotations,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),

                                            // Playback Actions & Up Next Cue Drawer (350px)
                                            SizedBox(
                                              width: 350,
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  PlaybackControlBar(
                                                    currentSlideIndex:
                                                        _activeSlideIndex,
                                                    totalSlides: totalSlides,
                                                    isBlanked:
                                                        widget
                                                            .hub
                                                            .displayState ==
                                                        ScreenDisplayState
                                                            .blackScreen,
                                                    onPresent: () {
                                                      final slide =
                                                          _currentSlide;
                                                      if (slide != null) {
                                                        final nextSlide =
                                                            _computeNextSlide(
                                                              _activeItemIndex,
                                                              _activeSlideIndex,
                                                            );
                                                        widget.hub.projectSlide(
                                                          slide,
                                                          nextSlide: nextSlide,
                                                        );
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          SnackBar(
                                                            content: const Text(
                                                              'Slide taken LIVE on output',
                                                            ),
                                                            duration:
                                                                const Duration(
                                                                  milliseconds:
                                                                      1500,
                                                                ),
                                                            backgroundColor:
                                                                colors
                                                                    .deepGreen,
                                                          ),
                                                        );
                                                      }
                                                    },
                                                    onToggleBlank: () {
                                                      final isBlanked =
                                                          widget
                                                              .hub
                                                              .displayState ==
                                                          ScreenDisplayState
                                                              .blackScreen;
                                                      widget.hub.setDisplayState(
                                                        isBlanked
                                                            ? ScreenDisplayState
                                                                  .displayed
                                                            : ScreenDisplayState
                                                                  .blackScreen,
                                                      );
                                                      setState(() {});
                                                    },
                                                    onClear:
                                                        _handleClearSelectionFormatting,
                                                    onStepPrevious: () =>
                                                        _stepSlide(-1),
                                                    onStepNext: () =>
                                                        _stepSlide(1),
                                                    presentShortcutHint:
                                                        _shortcutController
                                                            .getShortcutHint(
                                                              StudioAction
                                                                  .presentLive,
                                                            ),
                                                    blankShortcutHint:
                                                        _shortcutController
                                                            .getShortcutHint(
                                                              StudioAction
                                                                  .blackout,
                                                            ),
                                                    clearShortcutHint:
                                                        _shortcutController
                                                            .getShortcutHint(
                                                              StudioAction
                                                                  .clearText,
                                                            ),
                                                  ),
                                                  UpNextCueDrawer(
                                                    currentItem: currentItem,
                                                    activeSlideIndex:
                                                        _activeSlideIndex,
                                                    onAdvanceNext: _advanceNext,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // Dual Columns Below Preview: Service Plan + Sanctuary Display
                                      Expanded(
                                        child: Row(
                                          children: [
                                            // Sub-Column 1: Run of Show / Service Plan (330px)
                                            RunOfShowPanel(
                                              warningItemIndices: _warningItemIndices,
                                              onNewPlan: _handleNewServicePlan,
                                              onOpenPlanManager: _showServicePlanManagerDialog,
                                              onSavePlan: _handleSaveServicePlan,
                                              onSavePlanAs: _handleSavePlanAs,
                                              playlist: _playlist,
                                              activeItemIndex: _activeItemIndex,
                                              onItemSelected:
                                                  _selectPlaylistItem,
                                              onAddItemPressed:
                                                  _showCreateCustomSlideDialog,
                                              onClearServicePressed:
                                                  _handleClearServicePlan,
                                              onItemDeleted: (index) {
                                                if (index >= 0 &&
                                                    index <
                                                        _playlist
                                                            .items
                                                            .length) {
                                                  _playlist.removeItem(index);
                                                  if (_playlist.items.isEmpty) {
                                                    _activeItemIndex = -1;
                                                    _activeSlideIndex = 0;
                                                    widget.hub.projectSlide(
                                                      const ProjectionSlide(
                                                        id: 'standby',
                                                        category: SlideCategory
                                                            .custom,
                                                        header: '',
                                                        body: '',
                                                        footer: '',
                                                      ),
                                                    );
                                                  } else if (_activeItemIndex >=
                                                      _playlist.items.length) {
                                                    _activeItemIndex =
                                                        _playlist.items.length -
                                                        1;
                                                    _activeSlideIndex = 0;
                                                  }
                                                  setState(() {});
                                                }
                                              },
                                            ),

                                            // Sub-Column 2: Sanctuary Display / Slide Workspace (Flex-1)
                                            Expanded(
                                              child: Container(
                                                color: colors.background,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    // Workspace Header (Output 1 title, Stage/Slides toggle, Subheader & Toolbar)
                                                    WorkspaceHeader(
                                                      viewMode: _viewMode,
                                                      onViewModeChanged:
                                                          (mode) => setState(
                                                            () => _viewMode =
                                                                mode,
                                                          ),
                                                      controller:
                                                          _formattingController,
                                                      onResetSlideFormatting:
                                                          _resetSlideFormatting,
                                                      onAnnotationCreated:
                                                          _handleAnnotationCreated,
                                                      onAnnotationsUpdated:
                                                          _handleAnnotationsUpdated,
                                                      onClearSelectionFormatting:
                                                          _handleClearSelectionFormatting,
                                                      onSettingsPressed:
                                                          _openSettings,
                                                      onConfigureOutputLayout:
                                                          _openOutputLayoutDesigner,
                                                      currentItemTitle:
                                                          currentItem?.title,
                                                      currentItemSubtitle:
                                                          currentItem?.subtitle,
                                                      totalSlides: totalSlides,
                                                      isStandalonePreview:
                                                          _standalonePreviewItem !=
                                                          null,
                                                      onAddToServicePlan:
                                                          _standalonePreviewItem !=
                                                              null
                                                          ? _addCurrentPreviewItemToService
                                                          : null,
                                                      isNdiActive: widget
                                                          .hub
                                                          .ndiOutputEnabled,
                                                      onToggleNdi:
                                                          _toggleNdiStream,
                                                    ),

                                                    // Scrollable Slide Sequence Cards or First-Run Empty State
                                                    Expanded(
                                                      child:
                                                          currentItem != null &&
                                                              currentItem
                                                                  .slides
                                                                  .isNotEmpty
                                                          ? ListView(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        20,
                                                                    vertical:
                                                                        14,
                                                                  ),
                                                              children: [
                                                                SlideSequenceList(
                                                                  slides:
                                                                      currentItem
                                                                          .slides,
                                                                  activeSlideIndex:
                                                                      _activeSlideIndex,
                                                                  controller:
                                                                      _formattingController,
                                                                  onSlideSelected:
                                                                      _selectSlide,
                                                                ),
                                                              ],
                                                            )
                                                          : EmptyWorkspaceState(
                                                              songCount: widget
                                                                  .repository
                                                                  .database
                                                                  .songCount,
                                                              installedBiblesCount:
                                                                  _bibleService
                                                                      .installedVersions
                                                                      .length,
                                                              onImportSongbook:
                                                                  _showImportDialog,
                                                              onManageBibles:
                                                                  _showManageBiblesDialog,
                                                              onCreateCustomSlide:
                                                                  _showCreateCustomSlideDialog,
                                                            ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          ),
                        ],
                      ),
                    ),
                    NdiFrameCapturer(
                      hub: widget.hub,
                      sender: widget.hub.ndiSender,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  },
);
  }
}
