import 'dart:async';

import 'package:cue_editor/cue_editor.dart';

import 'components/canvas/studio_monitors.dart';
import 'components/common/cue_content.dart';
import 'components/common/shortcut_cheatsheet_dialog.dart';
import 'components/common/studio_button.dart';
import 'components/common/studio_primitives.dart';
import 'components/navigation/broadcast_header_bar.dart';
import 'components/navigation/command_palette_dialog.dart';
import 'components/navigation/studio_workspace_rail.dart';
import '../domain/models/output_layout_config.dart';
import '../domain/models/song_models.dart';
import '../data/database/smart_search_parser.dart';
import '../rendering/shaders/procedural_shader_manager.dart';
import '../settings/ui/overlay_layout_designer_dialog.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../broadcast/broadcast_hub.dart';
import '../broadcast/display_manager.dart';
import '../broadcast/ndi/ndi_frame_capturer.dart';
import '../broadcast/ndi/ndi_sender_service.dart';
import '../broadcast/projector_output_window.dart';
import '../core/licensing/license_controller.dart';
import '../core/scripture_listener/live_scripture_controller.dart';
import '../core/shortcuts/contextual_save_scope.dart';
import '../core/updates/app_update_controller.dart';
import '../core/shortcuts/shortcut_binding.dart';
import '../core/shortcuts/shortcut_controller.dart';
import '../core/shortcuts/studio_action.dart';
import '../core/shortcuts/windows_global_hotkeys.dart';
import '../core/theme/studio_theme.dart';
import '../data/database/app_database.dart';
import '../data/database/bible_service.dart';
import '../data/services/media_storage_service.dart';
import '../data/services/service_plan_asset_verifier.dart';
import '../domain/models/custom_shader_spec.dart';
import '../domain/models/bible_models.dart';
import '../domain/models/presentation_deck.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/service_plan.dart';
import '../domain/models/service_playlist.dart';
import '../domain/models/verse_annotation.dart';

import 'components/slide_studio/slide_studio_modal.dart';
import 'components/common/import_archive_dialog.dart';
import 'components/library/bible_translations_dialog.dart';
import 'components/library/content_library_panel.dart';
import 'components/library/scripture_passage.dart';
import 'components/library/song_editor_dialog.dart';
import 'components/library/songbook_catalog_dialog.dart';
import 'components/licensing/evaluation_reminder_dialog.dart';
import 'components/licensing/license_purchase.dart';
import 'components/scripture_listener/live_scripture_panel.dart';
import 'components/updates/update_available_dialog.dart';
import 'components/media/media_manager_view.dart';
import 'components/sequence/cue_document_adapter.dart';
import 'components/sequence/empty_workspace_state.dart';
import 'components/sequence/slide_sequence_list.dart';
import 'components/service_plan/missing_translations_dialog.dart';
import 'components/service_plan/run_of_show_panel.dart';
import 'components/service_plan/service_plan_manager_dialog.dart';
import 'components/shaders/shader_builder_dialog.dart';
import 'controllers/slide_formatting_controller.dart';
import '../settings/services/settings_controller.dart';
import '../settings/ui/output_layout_designer_dialog.dart';
import 'workspaces/settings_workspace.dart';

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
  final LicenseController? licenseController;
  final AppUpdateController? updateController;

  const StudioShell({
    super.key,
    required this.hub,
    required this.repository,
    this.bibleService,
    this.playlist,
    this.displayManager,
    this.settingsController,
    this.licenseController,
    this.updateController,
  });

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  // Navigation & View state
  StudioWorkspace _workspace = StudioWorkspace.live;
  SettingsSection _settingsSection = SettingsSection.bibles;
  bool _railCollapsed = false;
  bool _overlayLayout = false;
  bool _quickJumpOpen = false;
  bool _recordingSettingsShortcut = false;
  bool _liveScripturePanelOpen = false;
  LiveScriptureController? _liveScriptureController;
  final _toasts = StudioToastController();
  bool _gridCues = false;
  bool _compactCues = false;
  int _cueScale = 1;
  TextAlign _cueAlignment = TextAlign.left;
  PresentationDeck? _editorDeck;
  int _editorSession = 0;
  int _selectedLibraryTab = 0; // 0 = Songs, 1 = Scripture, 2 = Media

  // Search & Content state
  String _bibleSearchQuery = '';
  String? _bibleSearchMessage;
  String? _submittedBibleKeywords;
  ({String key, PlaylistItem item})? _lastBibleSearchPreview;
  String _otherLibrarySearchQuery = '';
  static const _bibleTab = 2;

  String get _searchQuery => _selectedLibraryTab == _bibleTab
      ? _bibleSearchQuery
      : _otherLibrarySearchQuery;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final FocusScopeNode _shellFocusScopeNode = FocusScopeNode(
    debugLabel: 'StudioShellScope',
  );
  final FocusNode _shellFocusNode = FocusNode(debugLabel: 'StudioShellRoot');
  late final ServicePlaylist _playlist;
  late final BibleService _bibleService;

  // Shortcuts & Action Controller (Milestone 11)
  late final ShortcutController _shortcutController;
  WindowsGlobalHotkeys? _windowsGlobalHotkeys;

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

  // Modular WYSIWYG Cue Editor controller (Songs, Bibles, text cues)
  late final CueEditorController _cueEditorController;
  String? _editingDeckSlideId;
  Timer? _songLibrarySaveTimer;
  PlaylistItem? _pendingSongSaveItem;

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
  late (String, String?) _configuredShader;
  late final MediaStorageService _mediaStorageService;

  ProjectionSlide? get _currentSlide {
    final item = _currentPlaylistItem;
    if (item == null || item.slides.isEmpty) return null;
    final slideIdx = _activeSlideIndex.clamp(0, item.slides.length - 1);
    return item.slides[slideIdx];
  }

  void _scheduleEvaluationReminderIfNeeded() {
    final controller = widget.licenseController;
    if (controller == null || !controller.state.shouldPromptOnStartup) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.state.shouldPromptOnStartup) return;
      _openLicenseDialog();
    });
  }

  void _openLicenseDialog() {
    final controller = widget.licenseController;
    if (controller == null) return;
    EvaluationReminderDialog.show(
      context: context,
      licenseController: controller,
      onOpenLicenseSettings: () =>
          _openSettingsSection(SettingsSection.license),
    );
  }

  Future<void> _openLicensePurchaseDirect() async {
    final opened = await openLicensePurchase();
    if (!mounted || opened) return;
    _toast('Copied license checkout URL to clipboard');
  }

  void _scheduleUpdateCheckIfNeeded() {
    final controller = widget.updateController;
    if (controller == null || !controller.state.autoCheckEnabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final release = await controller.checkForUpdates(silent: true);
      if (!mounted || release == null || !controller.shouldPromptUser) return;
      // Church-safe: never interrupt if outputs are already live.
      if (_displayManager.isProjectorLive || widget.hub.ndiOutputEnabled) {
        return;
      }
      await UpdateAvailableDialog.show(
        context: context,
        controller: controller,
      );
    });
  }

  Future<void> _checkForUpdatesManually() async {
    final controller = widget.updateController;
    if (controller == null) return;
    final release = await controller.checkForUpdates(silent: false);
    if (!mounted) return;
    if (release != null) {
      await UpdateAvailableDialog.show(
        context: context,
        controller: controller,
      );
      return;
    }
    final err = controller.state.errorMessage;
    _toast(err ?? 'Zestage is up to date.');
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleGlobalKey);
    _formattingController = SlideFormattingController();
    _formattingController.addListener(_onFormattingChanged);
    _cueEditorController = CueEditorController(
      onBeforeUnlockEdit: _confirmUnlockBibleCueBlock,
      onBlockCued: (index, _) => _selectSlide(index),
      onBlockTextChanged: _handleCueBlockTextChanged,
      onBlockSpansChanged: _handleCueBlockSpansChanged,
    );
    _playlist =
        widget.playlist ?? ServicePlaylist(name: 'Sunday Morning Service');
    _bibleService = widget.bibleService ?? BibleService();
    _mediaStorageService = MediaStorageService(repository: widget.repository);
    _displayManager = widget.displayManager ?? DisplayManager();
    _settingsController =
        widget.settingsController ??
        SettingsController(displayManager: _displayManager);
    _settingsController.attachDisplayManager(_displayManager);
    _scheduleEvaluationReminderIfNeeded();
    _scheduleUpdateCheckIfNeeded();
    final settings = _settingsController.settings;
    _configuredShader = (
      settings.defaultShaderPreset,
      settings.defaultCustomShaderId,
    );
    _settingsController.addListener(_onSettingsChanged);
    _shortcutController = ShortcutController(
      initialRawJson: _settingsController.settings.customShortcutsJson,
    );
    if (WindowsGlobalHotkeys.isSupported) {
      _windowsGlobalHotkeys = WindowsGlobalHotkeys(
        _shortcutController,
        _handleBackgroundShortcut,
      );
    }

    // Startup Session Restoration: Restore last active service plan if autosave enabled
    if (widget.playlist == null &&
        _settingsController.settings.autoSaveService) {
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
        _hydratePlaylistFromLibrary();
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
    _syncCustomShadersToHub();
    _syncContentLayoutsToHub();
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
      _projectPlaylistSlide(initialSlide, nextSlide: nextSlide);
    }
    _syncCueEditorDocument();

    _syncMarkdownOutput();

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
        _hydratePlaylistFromLibrary();
        setState(() {
          _activePlanId = plan.id;
          _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;
          _activeSlideIndex = 0;
        });
        _syncCueEditorDocument();
        _settingsController.updateSettings(
          _settingsController.settings.copyWith(
            lastActiveServicePlanId: plan.id,
          ),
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
    if (_settingsController.settings.autoSaveService &&
        _playlist.items.isNotEmpty) {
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
    _syncCueEditorDocument();
    _settingsController.updateSettings(
      _settingsController.settings.copyWith(lastActiveServicePlanId: newId),
    );
    _toasts.show('Created new service plan');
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
    _toasts.show('Saved "${plan.title}"');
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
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
        _settingsController.settings.copyWith(
          lastActiveServicePlanId: newPlan.id,
        ),
      );
      if (mounted) {
        _toasts.show('Saved plan as "$title"');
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textSecondary),
              ),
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
      _hydratePlaylistFromLibrary();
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
      _syncCueEditorDocument();
    } else {
      plan.applyTo(_playlist);
      _hydratePlaylistFromLibrary();
      _activePlanId = plan.id;
      _settingsController.updateSettings(
        _settingsController.settings.copyWith(lastActiveServicePlanId: plan.id),
      );
      setState(() {
        _activeItemIndex = _playlist.items.isNotEmpty ? 0 : -1;
        _activeSlideIndex = 0;
        _warningItemIndices = const {};
      });
      _syncCueEditorDocument();
    }
  }

  void _onFormattingChanged() {
    widget.hub.setTypography(
      BroadcastTypographySpec(
        fontFamily: _formattingController.fontFamily,
        fontSize: _formattingController.fontSize,
        outlineThickness: _settingsController.settings.outlineThickness,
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
    final configuredShader = (s.defaultShaderPreset, s.defaultCustomShaderId);
    if (_configuredShader != configuredShader) {
      _configuredShader = configuredShader;
      final targetBg = _defaultBroadcastBackground();
      if (active.selectionKey != targetBg.selectionKey) {
        widget.hub.setBackground(targetBg);
      }
    }
    if (_formattingController.fontFamily != s.defaultFontFamily) {
      _formattingController.setFontFamily(s.defaultFontFamily);
    } else {
      widget.hub.setTypography(
        widget.hub.typography.copyWith(outlineThickness: s.outlineThickness),
      );
    }
    widget.hub.setEcoMode(_settingsController.isEcoMode);
    widget.hub.setBroadcastLayout(s.broadcastLayout);
    widget.hub.setOverlayLayout(s.overlayLayout);
    _syncCustomShadersToHub();
    _syncContentLayoutsToHub();
    _syncMarkdownOutput();
    final rawShortcuts = s.customShortcutsJson;
    if (rawShortcuts != null && rawShortcuts.trim().isNotEmpty) {
      if (_shortcutController.toRawJson() != rawShortcuts) {
        _shortcutController.loadFromRawJson(rawShortcuts);
      }
    } else if (_shortcutController.isAnyCustomized) {
      _shortcutController.resetAllToDefaults();
    }
  }

  void _syncCustomShadersToHub() {
    widget.hub.setCustomShaders(widget.repository.getAllCustomShaders());
  }

  void _syncContentLayoutsToHub() {
    final s = _settingsController.settings;
    widget.hub.setContentLayouts(
      songBroadcast: s.findLayoutTemplateById(
        s.songBroadcastLayoutId,
        overlay: false,
      ),
      bibleBroadcast: s.findLayoutTemplateById(
        s.bibleBroadcastLayoutId,
        overlay: false,
      ),
      songOverlay: s.findLayoutTemplateById(
        s.songOverlayLayoutId,
        overlay: true,
      ),
      bibleOverlay: s.findLayoutTemplateById(
        s.bibleOverlayLayoutId,
        overlay: true,
      ),
    );
  }

  void _syncMarkdownOutput() {
    final settings = _settingsController.settings;
    widget.hub.configureMarkdownHttp(settings.markdownHttpEnabled);
    widget.hub.configureMarkdownOutput(
      settings.markdownOutputEnabled
          ? _settingsController.markdownOutputDestination
          : null,
    );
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

  void _openSettings() => _openWorkspace(StudioWorkspace.settings);

  void _openSettingsSection(SettingsSection section) {
    setState(() => _settingsSection = section);
    _openWorkspace(StudioWorkspace.settings);
  }

  void _openOutputLayoutDesigner() => _openWorkspace(StudioWorkspace.layouts);

  void _openWorkspace(StudioWorkspace workspace) {
    final leavingSlides =
        _workspace == StudioWorkspace.slides &&
        workspace != StudioWorkspace.slides;
    setState(() => _workspace = workspace);
    if (leavingSlides) {
      _refreshLoadedDeckFromLibrary(_editorDeck?.id);
    }
    if (workspace == StudioWorkspace.stage) {
      _settingsController.refreshBroadcastAddresses();
    }
    // Keep keyboard focus anchored inside StudioShell's Shortcuts subtree
    // when the previous workspace's focused widgets unmount.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_shellFocusScopeNode.hasFocus &&
          !FocusSafeStudioAction.isTextInputFocused()) {
        _shellFocusNode.requestFocus();
      }
    });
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
      _projectPlaylistSlide(slide, nextSlide: nextSlide);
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
    _flushPendingSongSave();
    _songLibrarySaveTimer?.cancel();
    FocusManager.instance.removeEarlyKeyEventHandler(_handleGlobalKey);
    _toasts.dispose();
    _autosaveTimer?.cancel();
    _playlist.removeListener(_onPlaylistModified);
    _settingsController.removeListener(_onSettingsChanged);
    _formattingController.removeListener(_onFormattingChanged);
    _cueEditorController.dispose();
    _searchFocusNode.dispose();
    _shellFocusNode.dispose();
    _shellFocusScopeNode.dispose();
    _searchController.dispose();
    _windowsGlobalHotkeys?.dispose();
    _shortcutController.dispose();
    _liveScriptureController?.dispose();
    _formattingController.dispose();
    super.dispose();
  }

  void _selectLibraryTab(int index) {
    if (_selectedLibraryTab == index) return;
    setState(() => _selectedLibraryTab = index);
    final query = _searchQuery;
    if (_searchController.text == query) return;
    _searchController.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
  }

  void _changeLibrarySearchQuery(String query) {
    if (_searchQuery == query) {
      if (_selectedLibraryTab == _bibleTab) _previewBibleReference(query);
      return;
    }
    setState(() {
      if (_selectedLibraryTab == _bibleTab) {
        _bibleSearchQuery = query;
        _submittedBibleKeywords = null;
        _bibleSearchMessage = null;
      } else {
        _otherLibrarySearchQuery = query;
      }
    });
    if (_selectedLibraryTab == _bibleTab) _previewBibleReference(query);
  }

  LiveScriptureController _ensureLiveScriptureController() {
    return _liveScriptureController ??= LiveScriptureController(
      settingsController: _settingsController,
      bibleService: _bibleService,
      isScreenBlanked: () =>
          widget.hub.isPanicActive(ScreenDisplayState.blackScreen) ||
          widget.hub.isPanicActive(ScreenDisplayState.textCleared) ||
          widget.hub.isPanicActive(ScreenDisplayState.logoScreen),
      onAutoProjectReference: (ref) {
        if (!mounted) return;
        _projectListenerReference(ref, fromAutoProject: true);
      },
    )..addListener(() {
      if (mounted) setState(() {});
    });
  }

  void _toggleLiveScripturePanel() {
    _ensureLiveScriptureController();
    setState(() => _liveScripturePanelOpen = !_liveScripturePanelOpen);
  }

  /// Loads the full chapter containing [reference] into the Preview/Cue Deck
  /// (selecting the exact matched verse) AND syncs the Bible Library panel to
  /// the same book, chapter, and verse so operators can immediately advance
  /// through subsequent verses.
  bool _loadListenerChapterReference(String reference) {
    final passage = ScripturePassage.fromQuery(reference, _bibleService);
    if (passage == null) return false;

    final chapterVerses = _bibleService
        .getChapterVerses(passage.book.number, passage.chapter)
        .toList()
      ..sort((a, b) => a.verse.compareTo(b.verse));
    if (chapterVerses.isEmpty) return false;

    final targetVerseNumber = passage.verses.first.verse;
    final foundIndex = chapterVerses.indexWhere(
      (v) => v.verse == targetVerseNumber,
    );
    final targetSlideIndex = foundIndex >= 0 ? foundIndex : 0;

    final chapterLabel = '${passage.book.name} ${passage.chapter}';
    final chapterKey =
        'listener-chapter:${chapterVerses.first.translationId}:$chapterLabel';
    final chapterItem =
        (_lastBibleSearchPreview?.key == chapterKey &&
                _lastBibleSearchPreview?.item == _standalonePreviewItem)
            ? _standalonePreviewItem!
            : PlaylistItem.fromVerses(chapterVerses, label: chapterLabel);

    _flushPendingSongSave();
    _formattingController.clearSelection();
    setState(() {
      _selectedLibraryTab = _bibleTab;
      _bibleSearchQuery = reference;
      _submittedBibleKeywords = null;
      _bibleSearchMessage = null;
      _searchController.value = TextEditingValue(
        text: reference,
        selection: TextSelection.collapsed(offset: reference.length),
      );
      _lastBibleSearchPreview = (key: chapterKey, item: chapterItem);
      _standalonePreviewItem = chapterItem;
      _activeItemIndex = -1;
      _activeSlideIndex = targetSlideIndex;
      _editingDeckSlideId = null;
    });

    if (targetSlideIndex < chapterItem.slides.length) {
      _formattingController.updateActiveSlideAnnotations(
        chapterItem.slides[targetSlideIndex].annotations,
      );
    }
    _syncCueEditorDocument();
    return true;
  }

  void _previewListenerReference(String reference) {
    if (_loadListenerChapterReference(reference)) {
      if (_workspace != StudioWorkspace.live) {
        setState(() => _workspace = StudioWorkspace.live);
      }
      _toasts.show('Loaded $reference (full chapter) in Preview');
    } else {
      _toasts.show('$reference not found in active Bible translation');
    }
  }

  void _projectListenerReference(
    String reference, {
    bool fromAutoProject = false,
  }) {
    if (_loadListenerChapterReference(reference)) {
      _cueSelected();
      _toasts.show(
        fromAutoProject ? 'Auto-projected $reference' : 'Projected $reference',
      );
    }
  }

  void _addListenerReferenceToPlan(String reference) {
    final passage = ScripturePassage.fromQuery(reference, _bibleService);
    if (passage == null) {
      _toasts.show('$reference not found in active Bible translation');
      return;
    }
    final verses = passage.verses;
    final first = verses.first;
    final label = verses.length == 1
        ? first.reference
        : '${first.reference}-${verses.last.verse}';
    _addItemToPlan(PlaylistItem.fromVerses(verses, label: label));
    _toasts.show('Added $label to service plan');
  }

  bool _previewBibleReference(String query) {
    final passage = ScripturePassage.fromQuery(query, _bibleService);
    if (passage == null) return false;
    final verses = passage.verses;
    final first = verses.first;
    final label = passage.isChapter
        ? '${passage.book.name} ${passage.chapter}'
        : verses.length == 1
        ? first.reference
        : '${first.reference}-${verses.last.verse}';
    _previewBibleResults(
      verses,
      label: label,
      key: 'reference:${first.translationId}:$label',
    );
    return true;
  }

  void _submitBibleSearch(String input) {
    final query = input.trim();
    if (query.isEmpty || _previewBibleReference(query)) return;
    final parsed = SmartSearchParser.parse(
      query,
      referenceParser: _bibleService.referenceParser,
    );
    if (parsed.type == SearchIntentType.scriptureReference ||
        SmartSearchParser.suggestBooks(query).isNotEmpty) {
      if (!parsed.isBookOnly && parsed.chapter != null) {
        setState(() => _bibleSearchMessage = 'No verses match this reference.');
      }
      return;
    }
    _submittedBibleKeywords = query;
    final verses = _bibleService.searchVerses(query);
    setState(() {
      _bibleSearchMessage = verses.isEmpty ? 'No matching verses.' : null;
    });
    if (verses.isEmpty) return;
    _previewBibleResults(
      verses,
      label: 'Matches for “$query”',
      key: 'keywords:${verses.first.translationId}:${query.toLowerCase()}',
    );
  }

  void _changeBibleSearchTranslation() {
    if (_submittedBibleKeywords case final query?) {
      _submitBibleSearch(query);
    } else {
      setState(() => _bibleSearchMessage = null);
      _previewBibleReference(_bibleSearchQuery);
    }
  }

  void _previewBibleResults(
    List<BibleVerseItem> verses, {
    required String label,
    required String key,
  }) {
    final previous = _lastBibleSearchPreview;
    if (previous?.key == key && previous?.item == _currentPlaylistItem) return;
    final item = PlaylistItem.fromVerses(verses, label: label);
    _lastBibleSearchPreview = (key: key, item: item);
    _previewLibraryItem(item);
  }

  void _previewLibraryItem(PlaylistItem item) {
    _flushPendingSongSave();
    _formattingController.clearSelection();
    setState(() {
      _standalonePreviewItem = item;
      _activeItemIndex = -1;
      _activeSlideIndex = 0;
      _editingDeckSlideId = null;
    });
    if (item.slides.isNotEmpty) {
      _formattingController.updateActiveSlideAnnotations(
        item.slides.first.annotations,
      );
    }
    _syncCueEditorDocument();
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
    _syncCueEditorDocument();
    _toasts.show('Added "${item.title}" to Service Plan');
  }

  void _selectPlaylistItem(int itemIndex) {
    if (itemIndex < 0 || itemIndex >= _playlist.items.length) return;
    _flushPendingSongSave();
    final hydrated = _resolveLivePlaylistItem(_playlist.items[itemIndex]);
    if (!identical(hydrated, _playlist.items[itemIndex])) {
      _playlist.updateItem(itemIndex, hydrated);
    }
    _formattingController.clearSelection();
    setState(() {
      _standalonePreviewItem = null;
      _activeItemIndex = itemIndex;
      _activeSlideIndex = 0;
      _editingDeckSlideId = null;
    });
    final slide = _currentSlide;
    if (slide != null) {
      final nextSlide = _computeNextSlide(itemIndex, 0);
      _formattingController.updateActiveSlideAnnotations(slide.annotations);
      _projectPlaylistSlide(slide, nextSlide: nextSlide);
    }
    _syncCueEditorDocument();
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
    _projectPlaylistSlide(slide, nextSlide: nextSlide);
    _syncCueEditorDocument();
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
        _projectPlaylistSlide(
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
        _projectPlaylistSlide(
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
          _projectPlaylistSlide(slide, nextSlide: nextSlide);
        }
      }
    }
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

  void _handleAnnotationsUpdated(List<VerseAnnotation> annotations) {
    final index =
        _formattingController.selectionSlideIndex ?? _activeSlideIndex;
    final item = _currentPlaylistItem;
    if (item == null || index < 0 || index >= item.slides.length) return;
    final slide = item.slides[index];
    final updatedSlide = slide.copyWith(annotations: annotations);
    _updateSlideAtIndex(index, updatedSlide);
    if (widget.hub.liveSlide.id == slide.id) {
      widget.hub.replaceLiveAnnotations(annotations);
    }
    _formattingController.updateActiveSlideAnnotations(annotations);
    setState(() {});
  }

  void _toggleFormatEmphasis(EmphasisType type) {
    if (_cueEditorController.hasSelection) {
      _cueEditorController.toggleEmphasis(emphasisToCueEmphasis(type));
      return;
    }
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

  void _applyHighlightColor(int colorIndex) {
    if (_cueEditorController.hasSelection) {
      switch (colorIndex) {
        case 1:
          _cueEditorController.setHighlightColor(
            StudioColors.highlightGoldArgb,
          );
          return;
        case 2:
          _cueEditorController.setTextColor(StudioColors.textGoldArgb);
          return;
        case 3:
          _cueEditorController.setTextColor(StudioColors.textCyanArgb);
          return;
        case 4:
          _cueEditorController.toggleEmphasis(CueEmphasis.spotlightDim);
          return;
      }
    }
    if (!_formattingController.hasActiveSelection) return;
    final updated = switch (colorIndex) {
      1 => _formattingController.setHighlightColorForSelection(
        StudioColors.highlightGoldArgb,
      ),
      2 => _formattingController.setTextColorForSelection(
        StudioColors.textGoldArgb,
      ),
      3 => _formattingController.setTextColorForSelection(
        StudioColors.textCyanArgb,
      ),
      4 => _formattingController.toggleEmphasisForSelection(
        EmphasisType.spotlightDim,
      ),
      _ => null,
    };
    if (updated != null) _handleAnnotationsUpdated(updated);
  }

  void _togglePastorSpotlight() {
    if (_cueEditorController.hasSelection) {
      _cueEditorController.toggleEmphasis(CueEmphasis.spotlightDim);
      return;
    }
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

  void _handleBackgroundShortcut(StudioAction action) {
    if (!mounted ||
        _recordingSettingsShortcut ||
        _quickJumpOpen ||
        _cheatsheetOpen ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _handleStudioAction(StudioActionIntent(action));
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
            final nextSlide = _computeNextSlide(
              _activeItemIndex,
              _activeSlideIndex,
            );
            _projectPlaylistSlide(slide, nextSlide: nextSlide);
          }
        }
        break;

      // Workspace & Search
      case StudioAction.globalSearch:
        setState(() {
          _workspace = StudioWorkspace.live;
        });
        _selectLibraryTab(0);
        _focusLibrarySearch();
        _searchController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchController.text.length,
        );
        break;
      case StudioAction.newPresentation:
        _showCreateCustomSlideDialog();
        break;
      case StudioAction.saveServicePlan:
        if (!ContextualSaveRegistry.instance.triggerActiveSave()) {
          _handleSaveServicePlan();
        }
        break;
      case StudioAction.openSettings:
        _openSettings();
        break;
    }
  }

  void _showSongbookCatalogDialog() {
    SongbookCatalogDialog.show(
      context: context,
      repository: widget.repository,
      bibleService: _bibleService,
      settingsController: _settingsController,
      onLibraryChanged: () => setState(() {}),
    );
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
      settings: _settingsController,
      hub: widget.hub,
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
          _syncCustomShadersToHub();
          _selectBroadcastBackground(liveShader.toBackgroundSpec());
          setState(() {});
        },
      ),
    ).then((saved) {
      if (saved != null && mounted) {
        widget.repository.saveCustomShader(saved);
        _syncCustomShadersToHub();
        setState(() {});
      }
    });
  }

  void _showCreateCustomSlideDialog({String? presentationId}) {
    setState(() {
      _editorDeck = presentationId == null
          ? null
          : widget.repository.loadPresentation(presentationId);
      _editorSession++;
      _workspace = StudioWorkspace.slides;
    });
  }

  Future<void> _handleShareNetworkUrls() async {
    if (_settingsController.settings.broadcastHost.isEmpty) {
      await _settingsController.refreshBroadcastAddresses();
    }
    if (!mounted) return;
    final stage = _settingsController.broadcastUrl('/stage');
    final overlay = _settingsController.broadcastUrl('/overlay');
    final urlSummary =
        'Stage Monitor: $stage | OBS Overlay: $overlay';
    await Clipboard.setData(ClipboardData(text: urlSummary));
    if (!mounted) return;
    _toasts.show('Copied broadcast endpoints ($urlSummary)');
  }

  void _handleClearServicePlan() {
    _playlist.clear();
    _formattingController.clearSelection();
    setState(() {
      _activeItemIndex = -1;
      _activeSlideIndex = 0;
    });
    _syncCueEditorDocument();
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

  void _addItemToPlan(PlaylistItem item) {
    final wasEmpty = _playlist.items.isEmpty;
    _playlist.addItem(item);
    if (wasEmpty && _standalonePreviewItem == null) _selectPlaylistItem(0);
    _toast('Added "${item.title}" to Service Plan');
  }

  void _toast(String message) {
    _toasts.show(message);
  }

  void _projectPlaylistSlide(
    ProjectionSlide slide, {
    ProjectionSlide? nextSlide,
  }) {
    widget.hub.projectSlide(
      slide,
      nextSlide: nextSlide,
      fromDeck: _currentPlaylistItem?.category == SlideCategory.presentation,
    );
  }

  void _cueSelected() {
    final slide = _currentSlide;
    if (slide == null) return;
    _projectPlaylistSlide(slide);
    widget.hub.setNextSlide(
      _computeNextSlide(_activeItemIndex, _activeSlideIndex),
    );
    _syncCueEditorDocument();
  }

  void _deletePlanItem(int index) {
    if (index < 0 || index >= _playlist.items.length) return;
    setState(() {
      _playlist.removeItem(index);
      if (_playlist.items.isEmpty) {
        _activeItemIndex = -1;
        _activeSlideIndex = 0;
      } else if (index == _activeItemIndex) {
        _activeItemIndex = index.clamp(0, _playlist.items.length - 1);
        _activeSlideIndex = 0;
      } else if (index < _activeItemIndex) {
        _activeItemIndex--;
      }
    });
    _syncCueEditorDocument();
  }

  bool _cheatsheetOpen = false;

  KeyEventResult _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent || _recordingSettingsShortcut) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == false) {
      return KeyEventResult.ignored;
    }
    if (ShortcutBinding.opensQuickJump(
      event.logicalKey,
      control: keyboard.isControlPressed,
      meta: keyboard.isMetaPressed,
      alt: keyboard.isAltPressed,
    )) {
      if (_quickJumpOpen) return KeyEventResult.ignored;
      _openQuickJump();
      return KeyEventResult.handled;
    }

    // Open live Keyboard Shortcuts Cheat Sheet on F1 (unless rebound) or '?'
    final noPrimaryMod =
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed;
    final isF1 =
        event.logicalKey == LogicalKeyboardKey.f1 &&
        noPrimaryMod &&
        !keyboard.isShiftPressed &&
        _shortcutController.findConflict(
              const ShortcutBinding.single(LogicalKeyboardKey.f1),
            ) ==
            null;
    final isQuestionMark =
        noPrimaryMod &&
        !FocusSafeStudioAction.isTextInputFocused() &&
        (event.character == '?' ||
            (event.logicalKey == LogicalKeyboardKey.slash &&
                keyboard.isShiftPressed));
    if ((isF1 || isQuestionMark) && !_quickJumpOpen && !_cheatsheetOpen) {
      _openShortcutCheatsheet();
      return KeyEventResult.handled;
    }

    // Fallback when focus has escaped outside StudioShell's FocusScope (e.g.
    // after unmounting a focused widget or clicking a non-focusable surface),
    // ensuring panic & navigation shortcuts stay responsive on the first press.
    if (!_quickJumpOpen &&
        !_cheatsheetOpen &&
        !_shellFocusScopeNode.hasFocus &&
        !FocusSafeStudioAction.isTextInputFocused()) {
      final matched = _shortcutController.matchKeyEvent(event);
      if (matched != null) {
        _shellFocusNode.requestFocus();
        _handleStudioAction(StudioActionIntent(matched));
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openShortcutCheatsheet() async {
    if (_cheatsheetOpen) return;
    _cheatsheetOpen = true;
    try {
      await ShortcutCheatsheetDialog.show(
        context: context,
        controller: _shortcutController,
        onOpenShortcutSettings: () => _openWorkspace(StudioWorkspace.settings),
      );
    } finally {
      _cheatsheetOpen = false;
    }
  }

  Future<void> _openQuickJump() async {
    if (_quickJumpOpen) return;
    _quickJumpOpen = true;
    final focus = FocusManager.instance.primaryFocus;
    try {
      final command = await showDialog<StudioCommand>(
        context: context,
        builder: (_) => CommandPaletteDialog(search: _commands),
      );
      if (!mounted) return;
      if (focus?.context != null) focus!.requestFocus();
      command?.run();
    } finally {
      _quickJumpOpen = false;
    }
  }

  List<StudioCommand> _commands(String query) {
    final input = query.trim().toLowerCase();
    final commands = <StudioCommand>[
      for (final workspace in StudioWorkspace.values)
        StudioCommand(
          workspace.label,
          'Workspaces',
          () => _openWorkspace(workspace),
        ),
      for (final action in const [
        StudioAction.blackout,
        StudioAction.clearText,
        StudioAction.freeze,
        StudioAction.logo,
        StudioAction.toggleProjector,
        StudioAction.toggleNdi,
      ])
        StudioCommand(
          action.label,
          'Broadcast Actions',
          () => _handleStudioAction(StudioActionIntent(action)),
          shortcutHint: _shortcutController.getShortcutHint(action),
        ),
      StudioCommand(
        'Keyboard Shortcuts Cheat Sheet',
        'System',
        _openShortcutCheatsheet,
        shortcutHint: 'F1 / ?',
      ),
      if (widget.licenseController != null &&
          !widget.licenseController!.isLicensed)
        StudioCommand(
          'Buy Zestage License',
          'License',
          _openLicensePurchaseDirect,
        ),
      StudioCommand(
        'License & About Settings',
        'Settings',
        () => _openSettingsSection(SettingsSection.license),
      ),
      if (widget.updateController != null)
        StudioCommand(
          'Check for Updates',
          'System',
          _checkForUpdatesManually,
        ),
      StudioCommand(
        'Rename Service Plan',
        'Service Plans',
        _handleRenameServicePlan,
      ),
      StudioCommand(
        'Songbook Catalog & Feeds',
        'Library',
        _showSongbookCatalogDialog,
      ),
      StudioCommand(
        'Projector Preview',
        'Broadcast Actions',
        _openProjectorPreview,
      ),
      StudioCommand(
        'Copy network URLs',
        'Broadcast Actions',
        _handleShareNetworkUrls,
      ),
      StudioCommand(
        'Collapse or expand rail',
        'Broadcast Actions',
        _toggleRail,
      ),
      for (final mode in const ['dark', 'light', 'system'])
        StudioCommand(
          '${mode[0].toUpperCase()}${mode.substring(1)} Theme',
          'Broadcast Actions',
          () => _settingsController.setThemeMode(mode),
        ),
      for (final preset in ShaderPreset.values)
        StudioCommand(
          preset.displayName,
          'Live Backdrops',
          () => _selectBroadcastBackground(
            BackgroundSpec.forShaderPreset(preset.id),
          ),
        ),
      for (final shader in widget.repository.getAllCustomShaders())
        StudioCommand(
          shader.name,
          'Live Backdrops',
          () => _selectBroadcastBackground(shader.toBackgroundSpec()),
        ),
    ];
    if (input.isEmpty) {
      return [
        StudioCommand(
          'Browse Scripture & Hymns',
          'Scripture & Hymns',
          _focusLibrarySearch,
        ),
        ...commands,
      ];
    }
    return [
      for (final verse in SmartSearchParser.executeSearch(
        rawQuery: input,
        bibleService: _bibleService,
        repository: widget.repository,
      ).bibleVerses.take(6))
        StudioCommand(
          '${verse.reference} · ${verse.translationAbbrev}',
          'Scripture',
          () {
            _bibleSearchQuery = verse.reference;
            if (_selectedLibraryTab == _bibleTab) {
              _searchController.text = _bibleSearchQuery;
            }
            _cueCommandItem(PlaylistItem.fromVerse(verse));
          },
        ),
      for (final song in widget.repository.searchSongs(input).take(6))
        StudioCommand(
          song.title,
          'Songs',
          () => _cueCommandItem(
            PlaylistItem.fromSong(
              song,
              songFooterFormat: _settingsController.settings.songFooterFormat,
            ),
          ),
        ),
      for (final deck
          in widget.repository.listPresentations(query: input).take(6))
        StudioCommand(deck.title, 'Slide Decks', () {
          final item = widget.repository.loadPresentation(deck.id);
          if (item != null) _cueCommandItem(item.toPlaylistItem());
        }),
      ...commands.where(
        (command) =>
            '${command.title} ${command.group}'.toLowerCase().contains(input),
      ),
    ].take(18).toList();
  }

  void _cueCommandItem(PlaylistItem item) {
    _openWorkspace(StudioWorkspace.live);
    _previewLibraryItem(item);
    _cueSelected();
  }

  void _focusLibrarySearch() {
    _openWorkspace(StudioWorkspace.live);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  void _toggleRail() => setState(() => _railCollapsed = !_railCollapsed);

  static const _layoutPresets = OutputLayoutEditor.presets;

  void _applyProgramLayout(OutputLayoutConfig? layout) {
    if (layout == null) return;
    widget.hub.setBroadcastLayout(layout);
    _settingsController.setBroadcastLayout(layout);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _shortcutController,
        widget.hub,
        _displayManager,
        _settingsController,
        _playlist,
        _bibleService,
      ]),
      builder: (context, _) => Shortcuts(
        shortcuts: {
          const SingleActivator(LogicalKeyboardKey.escape):
              const _ClearCueEmphasisIntent(),
          ..._shortcutController.buildShortcutsMap(),
        },
        child: Actions(
          actions: {
            StudioActionIntent: FocusSafeStudioAction(
              onInvokeAction: _handleStudioAction,
              isSuppressed: () =>
                  _recordingSettingsShortcut ||
                  _quickJumpOpen ||
                  _cheatsheetOpen,
            ),
            _ClearCueEmphasisIntent: CallbackAction<_ClearCueEmphasisIntent>(
              onInvoke: (_) {
                if (!FocusSafeStudioAction.isTextInputFocused()) {
                  if (_cueEditorController.hasAnySpansOnTargetBlock) {
                    _cueEditorController.clearActiveBlockSpans();
                  } else if (_formattingController.hasActiveSelection) {
                    _handleAnnotationsUpdated(const []);
                  }
                }
                return null;
              },
            ),
          },
          child: FocusScope(
            node: _shellFocusScopeNode,
            autofocus: true,
            child: Focus(
              focusNode: _shellFocusNode,
              autofocus: true,
              child: Scaffold(
              backgroundColor: context.studioPalette.page,
              body: CueEyeDropperScope(
                child: StudioToastOverlay(
                  controller: _toasts,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth <= 1200;
                    final narrow = constraints.maxWidth <= 1024;
                    return Stack(
                      children: [
                        SafeArea(
                          child: Column(
                            children: [
                              BroadcastHeaderBar(
                                compact: compact,
                                hub: widget.hub,
                                plans: widget.repository.listServicePlans(),
                                activePlanId: _activePlanId,
                                playlistName: _playlist.name,
                                projectorLive: _displayManager.isProjectorLive,
                                broadcastPort:
                                    _settingsController.settings.broadcastPort,
                                themeMode:
                                    _settingsController.settings.themeMode,
                                shortcutController: _shortcutController,
                                onSelectPlan: _handleSelectRecentPlan,
                                onOpenPlans: _showServicePlanManagerDialog,
                                onOpenQuickJump: _openQuickJump,
                                onToggleProjector: _toggleProjector,
                                onToggleNdi: _toggleNdiStream,
                                onToggleObs: () => widget.hub.toggleObsServer(
                                  port: _settingsController
                                      .settings
                                      .broadcastPort,
                                ),
                                scriptureListenerOpen: _liveScripturePanelOpen,
                                scriptureListenerActive:
                                    _liveScriptureController?.isListening ==
                                    true,
                                onToggleScriptureListener:
                                    _toggleLiveScripturePanel,
                                onTriggerPanic: (action) => _handleStudioAction(
                                  StudioActionIntent(action),
                                ),
                                onThemeChanged: _settingsController.setThemeMode,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    StudioSpacing.bayGap,
                                  ),
                                  child: Row(
                                    children: [
                                      StudioWorkspaceRail(
                                        value: _workspace,
                                        compact: compact,
                                        collapsed: _railCollapsed,
                                        onSelect: _openWorkspace,
                                        onToggle: _toggleRail,
                                        licenseController:
                                            widget.licenseController,
                                        onOpenLicenseDialog: _openLicenseDialog,
                                      ),
                                      const SizedBox(
                                        width: StudioSpacing.bayGap,
                                      ),
                                      Expanded(
                                        child: _buildWorkspace(context, narrow),
                                      ),
                                      RepaintBoundary(
                                        child: AnimatedSize(
                                          duration:
                                              MediaQuery.disableAnimationsOf(
                                                context,
                                              )
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 220,
                                                ),
                                          curve: Curves.easeOutCubic,
                                          alignment: Alignment.centerRight,
                                          child: _liveScripturePanelOpen
                                              ? Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: StudioSpacing
                                                            .bayGap,
                                                      ),
                                                  child: LiveScripturePanel(
                                                    controller:
                                                        _ensureLiveScriptureController(),
                                                    onPreviewReference:
                                                        _previewListenerReference,
                                                    onGoLiveReference: (ref) =>
                                                        _projectListenerReference(
                                                          ref,
                                                        ),
                                                    onAddReferenceToPlan:
                                                        _addListenerReferenceToPlan,
                                                    onFeedback: _toasts.show,
                                                    onOpenSettings: () {
                                                      setState(() {
                                                        _settingsSection =
                                                            SettingsSection
                                                                .scriptureListener;
                                                        _workspace =
                                                            StudioWorkspace
                                                                .settings;
                                                      });
                                                    },
                                                    onClose: () => setState(
                                                      () =>
                                                          _liveScripturePanelOpen =
                                                              false,
                                                    ),
                                                  ),
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              StatusTelemetryBar(
                                hub: widget.hub,
                                projectorActive:
                                    _displayManager.isProjectorLive,
                                licenseController: widget.licenseController,
                                onOpenLicenseDialog: _openLicenseDialog,
                              ),
                            ],
                          ),
                        ),
                        NdiFrameCapturer(
                          hub: widget.hub,
                          sender: widget.hub.ndiSender,
                        ),
                      ],
                    );
                  },
                ),
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildWorkspace(BuildContext context, bool narrow) =>
      switch (_workspace) {
        StudioWorkspace.live => _buildLiveStudio(context, narrow),
        StudioWorkspace.stage => StageMonitorWorkspace(
          hub: widget.hub,
          port: _settingsController.settings.broadcastPort,
          host: _settingsController.resolveBroadcastHost(),
          step: _stepSlide,
        ),
        StudioWorkspace.slides => FloatingBayContainer(
          padding: EdgeInsets.zero,
          child: SlideStudioModal(
            key: ValueKey(_editorSession),
            embedded: true,
            repository: widget.repository,
            bibleService: _bibleService,
            initialDeck: _editorDeck,
            onSaveToService: _addItemToPlan,
            onDeckSaved: (deck) => _refreshLoadedDeckFromLibrary(deck.id),
            onCueLive: (slide) =>
                widget.hub.projectSlide(slide, fromDeck: true),
            onLiveEdit: (slide) =>
                widget.hub.updateLiveSlide(slide, fromDeck: true),
          ),
        ),
        StudioWorkspace.layouts => FloatingBayContainer(
          title: 'Output Layouts',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: StudioSegmentedControl<bool>(
                  labels: const {
                    false: 'Unified Broadcast',
                    true: 'OBS Lower-Third Overlay',
                  },
                  value: _overlayLayout,
                  onChanged: (overlay) =>
                      setState(() => _overlayLayout = overlay),
                ),
              ),
              const SizedBox(height: StudioSpacing.sm),
              Expanded(
                child: _overlayLayout
                    ? OverlayLayoutDialog(
                        embedded: true,
                        hub: widget.hub,
                        settingsController: _settingsController,
                        mediaService: _mediaStorageService,
                      )
                    : BroadcastOutputLayoutDialog(
                        embedded: true,
                        hub: widget.hub,
                        settingsController: _settingsController,
                        mediaService: _mediaStorageService,
                      ),
              ),
            ],
          ),
        ),
        StudioWorkspace.shaders => FloatingBayContainer(
          padding: EdgeInsets.zero,
          child: MediaManagerView(
            hub: widget.hub,
            repository: widget.repository,
            mediaService: _mediaStorageService,
            onAddItemToService: _addItemToPlan,
            onOpenShaderStudio: _showShaderStudioDialog,
            onSelectShader: _selectBroadcastBackground,
            onBackToService: () => _openWorkspace(StudioWorkspace.live),
          ),
        ),
        StudioWorkspace.settings => SettingsWorkspace(
          settingsController: _settingsController,
          displayManager: _displayManager,
          hub: widget.hub,
          shortcutController: _shortcutController,
          onFeedback: _toast,
          bibleService: _bibleService,
          licenseController: widget.licenseController,
          updateController: widget.updateController,
          initialSection: _settingsSection,
          onRecordingChanged: (recording) =>
              _recordingSettingsShortcut = recording,
        ),
      };

  Widget _buildLiveStudio(BuildContext context, bool narrow) {
    const gap = SizedBox(height: StudioSpacing.bayGap);
    final library = FloatingBayContainer(
      title: 'Library',
      padding: EdgeInsets.zero,
      child: ContentLibraryPanel(
        repository: widget.repository,
        bibleService: _bibleService,
        selectedTabIndex: _selectedLibraryTab,
        searchQuery: _searchQuery,
        searchController: _searchController,
        searchFocusNode: _searchFocusNode,
        searchShortcutHint: _shortcutController.getShortcutHint(
          StudioAction.globalSearch,
        ),
        onTabSelected: _selectLibraryTab,
        onSearchQueryChanged: _changeLibrarySearchQuery,
        onBibleSearchSubmitted: _submitBibleSearch,
        onBibleTranslationChanged: _changeBibleSearchTranslation,
        bibleSearchMessage: _bibleSearchMessage,
        onClearSearch: () => _changeLibrarySearchQuery(''),
        onPreviewItem: _previewLibraryItem,
        onAddItemToService: _addItemToPlan,
        onImportPressed: _showImportDialog,
        onOpenSongbookCatalog: _showSongbookCatalogDialog,
        onManageBiblesPressed: _showManageBiblesDialog,
        onOpenSlideStudio: _showCreateCustomSlideDialog,
        onOpenShaderLab: () => _openWorkspace(StudioWorkspace.shaders),
        onSelectBackground: _selectBroadcastBackground,
        pinnedBibleVersions: _settingsController.settings.pinnedBibleVersions,
        songFooterFormat: _settingsController.settings.songFooterFormat,
      ),
    );
    final plan = FloatingBayContainer(
      padding: EdgeInsets.zero,
      child: RunOfShowPanel(
        warningItemIndices: _warningItemIndices,
        onNewPlan: _handleNewServicePlan,
        onOpenPlanManager: _showServicePlanManagerDialog,
        onSavePlan: _handleSaveServicePlan,
        onSavePlanAs: _handleSavePlanAs,
        playlist: _playlist,
        activeItemIndex: _activeItemIndex,
        onItemSelected: _selectPlaylistItem,
        onAddItemPressed: _showCreateCustomSlideDialog,
        onClearServicePressed: _handleClearServicePlan,
        onItemDeleted: _deletePlanItem,
      ),
    );
    final cueDeck = _buildCueDeck(context);
    final program = DarkCalibratedMonitorScope(
      child: FloatingBayContainer(
        title: 'Program',
        child: ListView(
          children: [
            StudioProgramPreview(
              hub: widget.hub,
              projectorActive: _displayManager.isProjectorLive,
            ),
            const SizedBox(height: StudioSpacing.sm),
            StudioTransport(
              step: _stepSlide,
              previousHint: _shortcutController.getShortcutHint(
                StudioAction.previousSlide,
              ),
              nextHint: _shortcutController.getShortcutHint(
                StudioAction.nextSlide,
              ),
            ),
            StudioDropdown<OutputLayoutConfig>(
              isExpanded: true,
              value: _layoutPresets
                  .where((preset) => preset.id == widget.hub.broadcastLayout.id)
                  .firstOrNull,
              hint: const Text('Custom output layout'),
              items: [
                for (final preset in _layoutPresets)
                  DropdownMenuItem(
                    value: preset,
                    child: Text(
                      preset.isLowerThird ? 'Lower-Third' : preset.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _applyProgramLayout,
            ),
            StudioCapsule(
              padding: const EdgeInsets.symmetric(
                horizontal: StudioSpacing.sm,
                vertical: StudioSpacing.xs,
              ),
              child: Text(
                'Up Next · ${widget.hub.nextSlide?.header ?? 'End of current cue list'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
    final secondary = DarkCalibratedMonitorScope(
      child: FloatingBayContainer(
        title: 'Secondary Feed',
        child: SecondaryFeedPreview(hub: widget.hub),
      ),
    );
    if (narrow) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 580;
          return SingleChildScrollView(
            child: Column(
              children: [
                if (columns)
                  SizedBox(
                    height: 320,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: program),
                        const SizedBox(width: StudioSpacing.bayGap),
                        Expanded(child: secondary),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(height: 300, child: program),
                  gap,
                  SizedBox(height: 250, child: secondary),
                ],
                gap,
                if (columns)
                  SizedBox(
                    height: 370,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: library),
                        const SizedBox(width: StudioSpacing.bayGap),
                        Expanded(child: plan),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(height: 380, child: library),
                  gap,
                  SizedBox(height: 280, child: plan),
                ],
                gap,
                SizedBox(height: 540, child: cueDeck),
              ],
            ),
          );
        },
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 88,
          child: Column(
            children: [
              Expanded(flex: 61, child: library),
              gap,
              Expanded(flex: 39, child: plan),
            ],
          ),
        ),
        const SizedBox(width: StudioSpacing.bayGap),
        Expanded(flex: 140, child: cueDeck),
        const SizedBox(width: StudioSpacing.bayGap),
        Expanded(
          flex: 100,
          child: Column(
            children: [
              Expanded(flex: 56, child: program),
              gap,
              Expanded(flex: 44, child: secondary),
            ],
          ),
        ),
      ],
    );
  }

  static const _songStanzaOptions = <CueBlockOption>[
    CueBlockOption(
      id: 'V',
      label: 'Verse',
      description: 'Add a new numbered Verse',
    ),
    CueBlockOption(
      id: 'C',
      label: 'Chorus',
      description: 'Add a Chorus stanza',
    ),
    CueBlockOption(
      id: 'P',
      label: 'Pre-Chorus',
      description: 'Add a Pre-Chorus stanza',
    ),
    CueBlockOption(
      id: 'B',
      label: 'Bridge',
      description: 'Add a Bridge stanza',
    ),
    CueBlockOption(
      id: 'T',
      label: 'Tag',
      description: 'Add a Tag stanza',
    ),
    CueBlockOption(
      id: 'O',
      label: 'Outro',
      description: 'Add an Outro stanza',
    ),
  ];

  /// Resolves the latest Library content for a Service Plan [item] linked via
  /// `presentationDeckId` (Decks) or `songDbId` (Songs), falling back to [item]
  /// if the referenced Library entry does not exist locally.
  PlaylistItem _resolveLivePlaylistItem(PlaylistItem item) {
    if (item.category == SlideCategory.presentation &&
        item.presentationDeckId != null) {
      final deck = widget.repository.loadPresentation(item.presentationDeckId!);
      if (deck != null) {
        return deck.toPlaylistItem().copyWith(id: item.id);
      }
      return item;
    }
    if (item.category == SlideCategory.song && item.songDbId != null) {
      final song = widget.repository.getSongById(item.songDbId!);
      if (song != null) {
        final rebuilt = PlaylistItem.fromSong(
          song,
          songFooterFormat: _settingsController.settings.songFooterFormat,
        ).copyWith(id: item.id);
        final byId = {for (final s in item.slides) s.id: s};
        final mergedSlides = [
          for (final s in rebuilt.slides)
            if (byId[s.id] case final prev?)
              s.copyWith(
                showChords: prev.showChords,
                chordTransposeSemitones: prev.chordTransposeSemitones,
                annotations: prev.body == s.body
                    ? prev.annotations
                    : const [],
              )
            else
              s,
        ];
        return rebuilt.copyWith(slides: mergedSlides);
      }
    }
    return item;
  }

  void _hydratePlaylistFromLibrary() {
    for (var i = 0; i < _playlist.items.length; i++) {
      final current = _playlist.items[i];
      final hydrated = _resolveLivePlaylistItem(current);
      if (!identical(hydrated, current)) {
        _playlist.updateItem(i, hydrated);
      }
    }
  }

  void _syncCueEditorDocument() {
    final item = _currentPlaylistItem;
    if (item == null ||
        item.slides.isEmpty ||
        item.category == SlideCategory.presentation) {
      _cueEditorController.setDocument(const CueDocument(id: 'empty'));
      return;
    }
    final activeIdx = _activeSlideIndex.clamp(0, item.slides.length - 1);
    _cueEditorController.setDocument(
      playlistItemToCueDocument(item),
      activeBlockId: item.slides[activeIdx].id,
      liveBlockId: widget.hub.liveSlide.id,
    );
  }

  Future<bool> _confirmUnlockBibleCueBlock(CueBlock block) {
    return StudioOperationAlertDialog.show(
      context,
      title: 'Edit Scripture in Cue?',
      message:
          'You are about to edit the text of "${block.label}" in the Cue Deck.',
      detailLabel: 'CUE ONLY',
      detailNote:
          'Changes apply to this cue and service plan only. Your installed Bible translation will remain unchanged.',
      tone: StudioAlertTone.warning,
      confirmLabel: 'Edit Cue',
    );
  }

  void _handleCueBlockTextChanged(int index, CueBlock block) {
    final item = _currentPlaylistItem;
    if (item == null || index < 0 || index >= item.slides.length) return;
    final updatedSlide = applyCueBlockToSlide(item.slides[index], block);
    _updateSlideAtIndex(index, updatedSlide);
    if (widget.hub.liveSlide.id == updatedSlide.id) {
      widget.hub.updateLiveSlide(updatedSlide, fromDeck: false);
    }
    if (item.category == SlideCategory.song) {
      final updatedItem = _currentPlaylistItem;
      if (updatedItem != null) {
        _scheduleSongLibrarySync(updatedItem);
      }
    }
    setState(() {});
  }

  void _handleCueBlockSpansChanged(int index, CueBlock block) {
    final item = _currentPlaylistItem;
    if (item == null || index < 0 || index >= item.slides.length) return;
    final updatedSlide = applyCueBlockToSlide(item.slides[index], block);
    _updateSlideAtIndex(index, updatedSlide);
    if (widget.hub.liveSlide.id == updatedSlide.id) {
      widget.hub.replaceLiveAnnotations(updatedSlide.annotations);
    }
    _formattingController.updateActiveSlideAnnotations(
      updatedSlide.annotations,
    );
    setState(() {});
  }

  void _scheduleSongLibrarySync(PlaylistItem item) {
    _pendingSongSaveItem = item;
    _songLibrarySaveTimer?.cancel();
    _songLibrarySaveTimer = Timer(
      const Duration(milliseconds: 400),
      _flushPendingSongSave,
    );
  }

  void _flushPendingSongSave() {
    _songLibrarySaveTimer?.cancel();
    _songLibrarySaveTimer = null;
    final item = _pendingSongSaveItem;
    _pendingSongSaveItem = null;
    if (item == null || item.category != SlideCategory.song) return;
    _persistSongItemToLibrary(item);
  }

  SongItem? _resolveLibrarySong(PlaylistItem item) {
    if (item.songDbId != null) {
      final byId = widget.repository.getSongById(item.songDbId!);
      if (byId != null) return byId;
    }
    final idMatch = RegExp(r'^song_(\d+)_').firstMatch(item.id);
    if (idMatch != null) {
      final parsed = int.tryParse(idMatch.group(1)!);
      if (parsed != null) {
        final byParsed = widget.repository.getSongById(parsed);
        if (byParsed != null) return byParsed;
      }
    }
    final candidates = widget.repository.searchSongs(item.title);
    for (final candidate in candidates) {
      if (candidate.title.toLowerCase() == item.title.toLowerCase()) {
        return candidate;
      }
    }
    return null;
  }

  void _persistSongItemToLibrary(PlaylistItem item) {
    final existing = _resolveLibrarySong(item);
    if (existing == null) return;

    final updatedVerses = <SongVerseItem>[];
    for (var i = 0; i < item.slides.length; i++) {
      final slide = item.slides[i];
      if (i < existing.verses.length) {
        updatedVerses.add(
          existing.verses[i].copyWith(rawLyrics: slide.body),
        );
      } else {
        updatedVerses.add(
          SongVerseItem(
            id: 'v_$i',
            tag: _tagFromStanzaLabel(slide.stanzaTag ?? slide.header, i),
            label: slide.stanzaTag ?? slide.header,
            rawLyrics: slide.body,
          ),
        );
      }
    }

    final updatedSong = existing.copyWith(verses: updatedVerses);
    widget.repository.saveSong(
      songbookId: existing.songbookId ?? 'sb_my_songs',
      song: updatedSong,
      duplicatePolicy: DuplicateSongPolicy.update,
    );
    _syncSongAcrossPlaylist(updatedSong, skipItemId: item.id);
  }

  String _tagFromStanzaLabel(String label, int index) {
    final lower = label.trim().toLowerCase();
    final numMatch = RegExp(r'(\d+)$').firstMatch(lower);
    final numSuffix = numMatch?.group(1) ?? '';
    if (lower.startsWith('pre-chorus') || lower.startsWith('prechorus')) {
      return 'P$numSuffix';
    }
    if (lower.startsWith('chorus')) return 'C$numSuffix';
    if (lower.startsWith('bridge')) return 'B$numSuffix';
    if (lower.startsWith('tag')) return 'T$numSuffix';
    if (lower.startsWith('outro')) return 'O$numSuffix';
    if (lower.startsWith('verse')) {
      return 'V${numSuffix.isEmpty ? index + 1 : numSuffix}';
    }
    return 'V${index + 1}';
  }

  void _syncSongAcrossPlaylist(SongItem savedSong, {String? skipItemId}) {
    final dbId = savedSong.dbId;
    if (dbId == null) return;
    final rebuilt = PlaylistItem.fromSong(
      savedSong,
      songFooterFormat: _settingsController.settings.songFooterFormat,
    );
    for (var i = 0; i < _playlist.items.length; i++) {
      final entry = _playlist.items[i];
      if (entry.songDbId == dbId && entry.id != skipItemId) {
        _playlist.updateItem(i, rebuilt.copyWith(id: entry.id));
      }
    }
    if (_standalonePreviewItem?.songDbId == dbId &&
        _standalonePreviewItem?.id != skipItemId) {
      _standalonePreviewItem = rebuilt.copyWith(id: _standalonePreviewItem!.id);
    }
  }

  void _handleAddSongStanza(CueBlockOption option) {
    final item = _currentPlaylistItem;
    if (item == null || item.category != SlideCategory.song) return;

    final prefix = option.label.toLowerCase();
    final existingCount = item.slides.where((s) {
      final label = (s.stanzaTag ?? s.header).trim().toLowerCase();
      return label == prefix || label.startsWith('$prefix ');
    }).length;

    final nextLabel = option.id == 'V'
        ? 'Verse ${existingCount + 1}'
        : existingCount == 0
        ? option.label
        : '${option.label} ${existingCount + 1}';
    final footer = item.slides.isNotEmpty
        ? item.slides.first.footer
        : item.title;
    final newSlide = ProjectionSlide(
      id: '${item.songDbId ?? item.id}_v_${DateTime.now().microsecondsSinceEpoch}',
      category: SlideCategory.song,
      header: nextLabel,
      body: '',
      footer: footer,
      stanzaTag: nextLabel,
    );

    final updatedItem = item.copyWith(
      slides: [...item.slides, newSlide],
    );
    setState(() {
      if (_standalonePreviewItem?.id == item.id) {
        _standalonePreviewItem = updatedItem;
      } else if (_activeItemIndex >= 0 &&
          _activeItemIndex < _playlist.items.length) {
        _playlist.updateItem(_activeItemIndex, updatedItem);
      }
      _activeSlideIndex = updatedItem.slides.length - 1;
    });

    _syncCueEditorDocument();
    _cueEditorController.focusBlock(newSlide.id);
    _scheduleSongLibrarySync(updatedItem);
  }

  void _handleAddDeckSlide(SlideTemplate template) {
    final item = _currentPlaylistItem;
    if (item == null || item.category != SlideCategory.presentation) return;

    final slideNumber = item.slides.length + 1;
    final defaultHeader = switch (template) {
      SlideTemplate.scriptureCallout => 'Scripture Reference',
      SlideTemplate.keyQuote => 'Key Quote',
      SlideTemplate.twoColumn => 'Comparison',
      _ => 'Slide $slideNumber',
    };
    final deckId = item.presentationDeckId;
    final deck = deckId != null
        ? widget.repository.loadPresentation(deckId)
        : null;
    final inheritedBackground =
        deck?.defaultBackground ??
        (item.slides.isNotEmpty
            ? item.slides.last.background
            : BackgroundSpec.shaderAurora);
    final newSlide = ProjectionSlide(
      id: 'slide_${DateTime.now().microsecondsSinceEpoch}',
      category: SlideCategory.presentation,
      template: template,
      header: defaultHeader,
      body: '',
      footer: item.title,
      bullets: template == SlideTemplate.headingBullets ? const [] : const [],
      background: inheritedBackground,
    );

    final updatedItem = item.copyWith(
      slides: [...item.slides, newSlide],
    );
    setState(() {
      if (_standalonePreviewItem?.id == item.id) {
        _standalonePreviewItem = updatedItem;
      } else if (_activeItemIndex >= 0 &&
          _activeItemIndex < _playlist.items.length) {
        _playlist.updateItem(_activeItemIndex, updatedItem);
      }
      _activeSlideIndex = updatedItem.slides.length - 1;
      _editingDeckSlideId = newSlide.id;
    });

    if (deckId != null && deck != null) {
      widget.repository.savePresentation(
        deck.copyWith(
          slides: [...deck.slides, newSlide],
          updatedAt: DateTime.now(),
        ),
      );
      _refreshLoadedDeckFromLibrary(deckId, skipItemId: item.id);
    }
  }

  Future<void> _openCueSongEditor(PlaylistItem item) async {
    _flushPendingSongSave();
    final existing = _resolveLibrarySong(item);
    final initialSong =
        existing ??
        SongItem(
          id: item.id,
          songbookId: 'sb_my_songs',
          title: item.title,
          author: item.subtitle,
          copyright: 'Public Domain',
          verses: [
            for (var i = 0; i < item.slides.length; i++)
              SongVerseItem(
                id: 'v_$i',
                tag: 'V${i + 1}',
                label: item.slides[i].stanzaTag ?? item.slides[i].header,
                rawLyrics: item.slides[i].body,
              ),
          ],
        );

    await SongEditorDialog.show(
      context: context,
      repository: widget.repository,
      initialSong: initialSong,
      onSaved: (savedSong) {
        if (!mounted) return;
        final wasLive = item.slides.any(
          (s) => s.id == widget.hub.liveSlide.id,
        );
        final rebuilt = PlaylistItem.fromSong(
          savedSong,
          songFooterFormat: _settingsController.settings.songFooterFormat,
        ).copyWith(id: item.id);
        final clampedIdx = rebuilt.slides.isEmpty
            ? 0
            : _activeSlideIndex.clamp(0, rebuilt.slides.length - 1);

        setState(() {
          if (_standalonePreviewItem?.id == item.id) {
            _standalonePreviewItem = rebuilt;
          } else if (_activeItemIndex >= 0 &&
              _activeItemIndex < _playlist.items.length &&
              _playlist.items[_activeItemIndex].id == item.id) {
            _playlist.updateItem(_activeItemIndex, rebuilt);
          }
          _activeSlideIndex = clampedIdx;
        });

        if (wasLive && rebuilt.slides.isNotEmpty) {
          _projectPlaylistSlide(
            rebuilt.slides[clampedIdx],
            nextSlide: _computeNextSlide(_activeItemIndex, clampedIdx),
          );
        }
        _syncSongAcrossPlaylist(savedSong, skipItemId: item.id);
        _syncCueEditorDocument();
        _toasts.show('Updated "${savedSong.title}"');
      },
    );
  }

  void _handleSaveEditedDeckSlide(int slideIndex, ProjectionSlide updatedSlide) {
    final item = _currentPlaylistItem;
    if (item == null || slideIndex < 0 || slideIndex >= item.slides.length) {
      return;
    }
    _updateSlideAtIndex(slideIndex, updatedSlide);
    setState(() => _editingDeckSlideId = null);

    if (widget.hub.liveSlide.id == updatedSlide.id) {
      widget.hub.updateLiveSlide(updatedSlide, fromDeck: true);
    }

    final deckId = item.presentationDeckId;
    if (deckId != null) {
      final deck = widget.repository.loadPresentation(deckId);
      if (deck != null && slideIndex < deck.slides.length) {
        final nextSlides = List<ProjectionSlide>.from(deck.slides);
        nextSlides[slideIndex] = updatedSlide;
        widget.repository.savePresentation(
          deck.copyWith(slides: nextSlides, updatedAt: DateTime.now()),
        );
        _refreshLoadedDeckFromLibrary(deckId, skipItemId: item.id);
        _toasts.show('Saved slide & updated deck in Library');
        return;
      }
    }
    _toasts.show('Updated slide in Cue Deck');
  }

  void _refreshLoadedDeckFromLibrary(String? deckId, {String? skipItemId}) {
    if (deckId == null) return;
    final deck = widget.repository.loadPresentation(deckId);
    if (deck == null) return;
    final rebuilt = deck.toPlaylistItem();

    if (_standalonePreviewItem?.presentationDeckId == deckId &&
        _standalonePreviewItem?.id != skipItemId) {
      setState(() {
        _standalonePreviewItem = rebuilt.copyWith(
          id: _standalonePreviewItem!.id,
        );
        _activeSlideIndex = rebuilt.slides.isEmpty
            ? 0
            : _activeSlideIndex.clamp(0, rebuilt.slides.length - 1);
      });
    }
    for (var i = 0; i < _playlist.items.length; i++) {
      final entry = _playlist.items[i];
      if (entry.presentationDeckId == deckId && entry.id != skipItemId) {
        _playlist.updateItem(
          i,
          rebuilt.copyWith(id: entry.id),
        );
      }
    }
    if (widget.hub.isLiveFromDeck) {
      for (final slide in rebuilt.slides) {
        if (slide.id == widget.hub.liveSlide.id) {
          widget.hub.updateLiveSlide(slide, fromDeck: true);
          break;
        }
      }
    }
  }

  Widget _buildCueDeck(BuildContext context) {
    final item = _currentPlaylistItem;
    final palette = context.studioPalette;
    final cueTheme = cueEditorThemeFromStudio(context);
    final useCueEditor =
        item != null &&
        item.slides.isNotEmpty &&
        item.category != SlideCategory.presentation;

    return FloatingBayContainer(
      title: item == null ? 'Cue Deck' : 'Cue Deck · ${item.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StudioSegmentedControl<int>(
                labels: const {0: 'S', 1: 'M', 2: 'L'},
                value: _cueScale,
                onChanged: (scale) => setState(() => _cueScale = scale),
              ),
              StudioSegmentedControl<TextAlign>(
                labels: const {
                  TextAlign.left: 'Left',
                  TextAlign.center: 'Center',
                  TextAlign.right: 'Right',
                },
                value: _cueAlignment,
                onChanged: (align) => setState(() => _cueAlignment = align),
              ),
              StudioSegmentedControl<bool>(
                labels: const {true: 'Grid', false: 'List'},
                value: _gridCues,
                onChanged: (grid) => setState(() => _gridCues = grid),
              ),
              FilterChip(
                label: const Text('Compact'),
                selected: _compactCues,
                onSelected: (value) => setState(() => _compactCues = value),
              ),
              StudioButton(
                label: 'Cue Selected Live',
                dense: true,
                variant: StudioButtonVariant.danger,
                onPressed: item == null ? null : _cueSelected,
              ),
              if (_standalonePreviewItem != null)
                StudioButton(
                  label: 'Add to Plan',
                  dense: true,
                  onPressed: _addCurrentPreviewItemToService,
                ),
              if (item?.category == SlideCategory.song)
                StudioButton(
                  label: 'Edit Song',
                  icon: Icons.edit_note_rounded,
                  dense: true,
                  tooltip: 'Open full Song Editor (stanzas, chords, metadata)',
                  onPressed: () => _openCueSongEditor(item!),
                ),
              if (item?.category == SlideCategory.presentation)
                StudioButton(
                  label: 'Edit in Studio',
                  icon: Icons.edit_note_rounded,
                  dense: true,
                  tooltip: 'Open full Slide Studio for this deck',
                  onPressed: () => _showCreateCustomSlideDialog(
                    presentationId: item!.presentationDeckId,
                  ),
                ),
              if (item?.category == SlideCategory.song)
                SongChordControlsBar(
                  chordsEnabled: _currentSlide?.showChords == true,
                  transposeSemitones:
                      _currentSlide?.chordTransposeSemitones ?? 0,
                  capoHint: _capoHint(),
                  onToggleChords: _toggleChords,
                  onTranspose: _transpose,
                ),
            ],
          ),
          if (useCueEditor) ...[
            const SizedBox(height: StudioSpacing.sm),
            CueEditorToolbar(
              controller: _cueEditorController,
              theme: cueTheme,
            ),
          ],
          Divider(color: palette.border),
          Expanded(
            child: item == null || item.slides.isEmpty
                ? SingleChildScrollView(
                    child: EmptyWorkspaceState(
                      songCount: widget.repository.database.songCount,
                      installedBiblesCount:
                          _bibleService.installedVersions.length,
                      onImportSongbook: _showImportDialog,
                      onManageBibles: _showManageBiblesDialog,
                      onCreateCustomSlide: _showCreateCustomSlideDialog,
                    ),
                  )
                : useCueEditor
                ? CueEditorView(
                    key: _lastBibleSearchPreview?.item == item
                        ? ValueKey(item.id)
                        : null,
                    controller: _cueEditorController,
                    theme: cueTheme,
                    grid: _gridCues,
                    compact: _compactCues,
                    textAlign: _cueAlignment,
                    textScale: [0.85, 1.0, 1.25][_cueScale],
                    blockSubHeaderBuilder: (_, index, _) {
                      if (index < 0 || index >= item.slides.length) return null;
                      final slide = item.slides[index];
                      if (!slide.showChords) return null;
                      return CueChordPills(slide: slide);
                    },
                    addBlockLabel: 'Add Stanza',
                    addBlockOptions: item.category == SlideCategory.song
                        ? _songStanzaOptions
                        : const [],
                    onAddBlockOption: item.category == SlideCategory.song
                        ? _handleAddSongStanza
                        : null,
                  )
                : SlideSequenceList(
                    slides: item.slides,
                    activeSlideIndex: _activeSlideIndex,
                    controller: _formattingController,
                    onSlideSelected: _selectSlide,
                    grid: _gridCues,
                    compact: _compactCues,
                    textAlign: _cueAlignment,
                    textScale: [0.85, 1.0, 1.25][_cueScale],
                    liveSlideId: widget.hub.liveSlide.id,
                    onAnnotationsUpdated: _handleAnnotationsUpdated,
                    editingSlideId: _editingDeckSlideId,
                    onEditSlideRequested: (index) {
                      if (index >= 0 && index < item.slides.length) {
                        setState(() => _editingDeckSlideId = item.slides[index].id);
                      }
                    },
                    onCancelEdit: () => setState(() => _editingDeckSlideId = null),
                    onSlideEdited: _handleSaveEditedDeckSlide,
                    editScopeHint: 'Syncs to Deck Library',
                    onAddSlideWithTemplate: _handleAddDeckSlide,
                    isDeckItem: item.category == SlideCategory.presentation,
                  ),
          ),
        ],
      ),
    );
  }

  String? _capoHint() {
    final cue = _currentSlide;
    if (cue == null) return null;
    final chords = ChordParser.parseLine(
      cue.body,
      transposeSemitones: cue.chordTransposeSemitones,
    );
    for (final segment in chords) {
      final chord = segment.chord;
      if (chord == null) continue;
      final root = RegExp(r'^[A-G][#b]?').stringMatch(chord);
      if (root == null) continue;
      for (var capo = 0; capo <= 6; capo++) {
        final shape = ChordParser.transposeChord(root, -capo);
        if (const {'G', 'C', 'D', 'E', 'A'}.contains(shape)) {
          return capo == 0 ? 'Open $shape' : 'Capo $capo · $shape shape';
        }
      }
      break;
    }
    return null;
  }

  void _toggleChords() {
    final slide = _currentSlide;
    if (slide != null) {
      _updateCurrentChords(slide.copyWith(showChords: !slide.showChords));
    }
  }

  void _transpose(int delta) {
    final slide = _currentSlide;
    if (slide == null) return;
    _updateCurrentChords(
      slide.copyWith(
        showChords: true,
        chordTransposeSemitones: (slide.chordTransposeSemitones + delta).clamp(
          -6,
          6,
        ),
      ),
    );
  }

  void _updateCurrentChords(ProjectionSlide slide) {
    _updateSlideAtIndex(_activeSlideIndex, slide);
    widget.hub.updateLiveSlide(slide);
    setState(() {});
  }
}

class _ClearCueEmphasisIntent extends Intent {
  const _ClearCueEmphasisIntent();
}
