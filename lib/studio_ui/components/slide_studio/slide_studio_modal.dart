import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sizer/sizer.dart';

import '../../../core/shortcuts/contextual_save_scope.dart';
import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/services/presentation_bundle_service.dart';
import '../../../domain/models/presentation_deck.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import 'insert_scripture_dialog.dart';
import 'sermon_notes_parser.dart';
import 'slide_background_picker.dart';
import 'slide_studio_history.dart';
import 'smart_paste_workspace.dart';

/// Full-featured 3-Column Slide & Sermon Notes Studio.
///
/// Works both as an embedded workspace inside [StudioShell] (`embedded: true`)
/// and as a standalone modal dialog (`SlideStudioModal.show`).
class SlideStudioModal extends StatefulWidget {
  final bool embedded;
  final ValueChanged<ProjectionSlide>? onCueLive;
  final ValueChanged<ProjectionSlide>? onLiveEdit;
  final LibraryRepository repository;
  final BibleService bibleService;
  final PresentationDeck? initialDeck;
  final ValueChanged<PlaylistItem>? onSaveToService;
  final ValueChanged<PresentationDeck>? onDeckSaved;

  const SlideStudioModal({
    super.key,
    this.embedded = false,
    this.onCueLive,
    this.onLiveEdit,
    required this.repository,
    required this.bibleService,
    this.initialDeck,
    this.onSaveToService,
    this.onDeckSaved,
  });

  /// Displays the modal dialog.
  static Future<PlaylistItem?> show({
    required BuildContext context,
    required LibraryRepository repository,
    required BibleService bibleService,
    PresentationDeck? initialDeck,
    ValueChanged<PlaylistItem>? onSaveToService,
  }) {
    return showDialog<PlaylistItem>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SlideStudioModal(
        repository: repository,
        bibleService: bibleService,
        initialDeck: initialDeck,
        onSaveToService: onSaveToService,
      ),
    );
  }

  @override
  State<SlideStudioModal> createState() => _SlideStudioModalState();
}

class _SlideStudioModalState extends State<SlideStudioModal> {
  late PresentationDeck _deck;
  int _activeSlideIndex = 0;
  int _activeTab = 0; // 0 = WYSIWYG, 1 = Smart Paste

  final SlideStudioHistory _history = SlideStudioHistory();

  // Header controllers
  late TextEditingController _titleController;
  late TextEditingController _speakerController;

  // Inspector controllers
  late TextEditingController _headerController;
  late TextEditingController _subHeaderController;
  late TextEditingController _bodyController;
  late TextEditingController _secondaryBodyController;
  late TextEditingController _notesController;
  late TextEditingController _footerController;

  // Smart Paste controller
  late TextEditingController _outlineController;

  @override
  void initState() {
    super.initState();
    if (widget.initialDeck != null) {
      _deck = widget.initialDeck!;
    } else {
      _deck = PresentationDeck.create(title: 'Sunday Sermon Notes', speaker: '')
          .copyWith(
            slides: const [
              ProjectionSlide(
                id: 'slide_initial_1',
                category: SlideCategory.custom,
                template: SlideTemplate.titleSubtitle,
                header: 'Sunday Sermon',
                subHeader: 'Walking by Faith',
                body: '',
                footer: '',
                speakerNotes: 'Welcome the congregation and introduce theme.',
              ),
              ProjectionSlide(
                id: 'slide_initial_2',
                category: SlideCategory.custom,
                template: SlideTemplate.headingBullets,
                header: 'Key Foundations',
                body: 'Trust in God\nObey His Word\nWalk in Love',
                bullets: ['Trust in God', 'Obey His Word', 'Walk in Love'],
                totalSteps: 3,
                visibleStep: 1,
                isProgressiveReveal: true,
                footer: '',
                speakerNotes: 'Read Proverbs 3:5-6 before unfolding points.',
              ),
            ],
          );
    }

    _titleController = TextEditingController(text: _deck.title);
    _speakerController = TextEditingController(text: _deck.speaker);

    _headerController = TextEditingController();
    _subHeaderController = TextEditingController();
    _bodyController = TextEditingController();
    _secondaryBodyController = TextEditingController();
    _notesController = TextEditingController();
    _footerController = TextEditingController();

    _outlineController = TextEditingController(
      text:
          '# Sunday Sermon: Living in Grace\n'
          'Speaker Note: Opening prayer and announcements\n\n'
          '## 1. The Call to Grace\n'
          '- Grace is unmerited favor\n'
          '- We receive it through faith\n'
          '- It transforms our perspective\n'
          '[Note: Share personal testimony here]\n\n'
          '/verse Rom 8:28\n\n'
          '## 2. Walking Forward in Faith\n'
          '- Fix your eyes on Christ\n'
          '- Do not conform to the world\n'
          '- Persevere through trials\n',
    );

    _syncInspectorWithActiveSlide();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _speakerController.dispose();
    _headerController.dispose();
    _subHeaderController.dispose();
    _bodyController.dispose();
    _secondaryBodyController.dispose();
    _notesController.dispose();
    _footerController.dispose();
    _outlineController.dispose();
    super.dispose();
  }

  ProjectionSlide? get _activeSlide {
    if (_deck.slides.isEmpty) return null;
    if (_activeSlideIndex < 0 || _activeSlideIndex >= _deck.slides.length) {
      return _deck.slides.first;
    }
    return _deck.slides[_activeSlideIndex];
  }

  SlideStudioSnapshot _captureSnapshot() => SlideStudioSnapshot(
    deck: _deck.copyWith(
      title: _titleController.text,
      speaker: _speakerController.text,
    ),
    activeSlideIndex: _activeSlideIndex,
  );

  void _recordHistory({String? typingKey}) {
    _history.recordBeforeChange(_captureSnapshot(), typingKey: typingKey);
  }

  void _handleUndo() {
    final prev = _history.undo(_captureSnapshot());
    if (prev == null) return;
    setState(() {
      _deck = prev.deck;
      _activeSlideIndex = prev.deck.slides.isEmpty
          ? 0
          : prev.activeSlideIndex.clamp(0, prev.deck.slides.length - 1);
      _titleController.text = _deck.title;
      _speakerController.text = _deck.speaker;
    });
    _syncInspectorWithActiveSlide();
    if (_activeSlide != null) {
      widget.onLiveEdit?.call(_activeSlide!);
    }
  }

  void _handleRedo() {
    final next = _history.redo(_captureSnapshot());
    if (next == null) return;
    setState(() {
      _deck = next.deck;
      _activeSlideIndex = next.deck.slides.isEmpty
          ? 0
          : next.activeSlideIndex.clamp(0, next.deck.slides.length - 1);
      _titleController.text = _deck.title;
      _speakerController.text = _deck.speaker;
    });
    _syncInspectorWithActiveSlide();
    if (_activeSlide != null) {
      widget.onLiveEdit?.call(_activeSlide!);
    }
  }

  void _syncInspectorWithActiveSlide() {
    final slide = _activeSlide;
    if (slide == null) return;

    _headerController.text = slide.header;
    _subHeaderController.text = slide.subHeader ?? '';
    _bodyController.text = slide.body;
    _secondaryBodyController.text = slide.secondaryBody ?? '';
    _notesController.text = slide.speakerNotes;
    _footerController.text = slide.footer;
  }

  void _selectSlide(int index) {
    if (_deck.slides.isEmpty) return;
    final clamped = index.clamp(0, _deck.slides.length - 1);
    if (clamped == _activeSlideIndex) return;
    setState(() => _activeSlideIndex = clamped);
    _syncInspectorWithActiveSlide();
  }

  void _updateActiveSlide(
    ProjectionSlide Function(ProjectionSlide current) update, {
    String? typingKey,
  }) {
    final current = _activeSlide;
    if (current == null) return;
    _recordHistory(typingKey: typingKey);
    final updated = update(current);
    final newSlides = List<ProjectionSlide>.from(_deck.slides);
    newSlides[_activeSlideIndex] = updated;
    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
    });
    widget.onLiveEdit?.call(updated);
  }

  void _applyTemplateToActiveSlide(SlideTemplate template) {
    _updateActiveSlide((s) {
      if (template == SlideTemplate.headingBullets) {
        final lines = s.body
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        return s.copyWith(
          template: template,
          bullets: lines,
          totalSteps: lines.length,
          visibleStep: s.isProgressiveReveal && lines.isNotEmpty
              ? s.visibleStep.clamp(1, lines.length)
              : (lines.isNotEmpty ? 1 : 0),
        );
      }
      return s.copyWith(
        template: template,
        bullets: const [],
        totalSteps: 0,
        visibleStep: 0,
        isProgressiveReveal: false,
      );
    });
  }

  void _applyBackgroundToAllSlides() {
    final current = _activeSlide;
    if (current == null) return;
    _recordHistory();
    final bg = current.background;
    final dim = current.backgroundDimOpacity;
    final updatedSlides = _deck.slides
        .map((s) => s.copyWith(background: bg, backgroundDimOpacity: dim))
        .toList();
    setState(() {
      _deck = _deck.copyWith(
        slides: updatedSlides,
        defaultBackground: bg,
        updatedAt: DateTime.now(),
      );
    });
    if (_activeSlide != null) {
      widget.onLiveEdit?.call(_activeSlide!);
    }
    StudioToastOverlay.show(
      context,
      'Applied background to all ${updatedSlides.length} slides',
    );
  }

  void _addSlide({SlideTemplate template = SlideTemplate.headingBullets}) {
    _recordHistory();
    final now = DateTime.now();
    final isBullets = template == SlideTemplate.headingBullets;
    final newSlide = ProjectionSlide(
      id: 'slide_${now.microsecondsSinceEpoch}',
      category: SlideCategory.custom,
      template: template,
      header: template.displayName,
      body: isBullets ? 'First key point\nSecond key point' : '',
      bullets: isBullets
          ? const ['First key point', 'Second key point']
          : const [],
      totalSteps: isBullets ? 2 : 0,
      visibleStep: isBullets ? 1 : 0,
      isProgressiveReveal: isBullets,
      footer: '',
      background: _deck.defaultBackground ?? BackgroundSpec.shaderAurora,
    );

    final newSlides = List<ProjectionSlide>.from(_deck.slides)..add(newSlide);
    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: now);
      _activeSlideIndex = newSlides.length - 1;
    });
    _syncInspectorWithActiveSlide();
  }

  void _duplicateSlide(int index) {
    if (index < 0 || index >= _deck.slides.length) return;
    _recordHistory();
    final source = _deck.slides[index];
    final now = DateTime.now();
    final copy = source.copyWith(
      id: 'slide_${now.microsecondsSinceEpoch}',
      header: '${source.header} (Copy)',
    );

    final newSlides = List<ProjectionSlide>.from(_deck.slides)
      ..insert(index + 1, copy);
    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: now);
      _activeSlideIndex = index + 1;
    });
    _syncInspectorWithActiveSlide();
  }

  void _deleteSlide(int index) {
    if (_deck.slides.length <= 1) {
      StudioToastOverlay.show(
        context,
        'A presentation must have at least one slide.',
      );
      return;
    }
    _recordHistory();
    final newSlides = List<ProjectionSlide>.from(_deck.slides)..removeAt(index);
    final newIndex = _activeSlideIndex >= newSlides.length
        ? newSlides.length - 1
        : (index < _activeSlideIndex
              ? _activeSlideIndex - 1
              : _activeSlideIndex);

    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
      _activeSlideIndex = newIndex;
    });
    _syncInspectorWithActiveSlide();
  }

  void _reorderSlides(int oldIndex, int newIndex) {
    _recordHistory();
    final activeId = _activeSlide?.id;
    final newSlides = List<ProjectionSlide>.from(_deck.slides);
    final moved = newSlides.removeAt(oldIndex);
    newSlides.insert(newIndex, moved);

    final updatedActiveIndex = activeId == null
        ? newIndex
        : newSlides.indexWhere((s) => s.id == activeId);

    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
      _activeSlideIndex = updatedActiveIndex >= 0
          ? updatedActiveIndex
          : newIndex;
    });
    _syncInspectorWithActiveSlide();
  }

  void _handleApplySmartPaste(
    List<ProjectionSlide> parsedSlides,
    SmartPasteApplyMode mode,
  ) {
    if (parsedSlides.isEmpty) return;
    _recordHistory();
    final now = DateTime.now();
    late final List<ProjectionSlide> nextSlides;
    late final int nextIndex;

    if (mode == SmartPasteApplyMode.append && _deck.slides.isNotEmpty) {
      final insertAt = (_activeSlideIndex + 1).clamp(0, _deck.slides.length);
      nextSlides = List<ProjectionSlide>.from(_deck.slides)
        ..insertAll(insertAt, parsedSlides);
      nextIndex = insertAt;
    } else {
      nextSlides = parsedSlides;
      nextIndex = 0;
    }

    setState(() {
      _deck = _deck.copyWith(slides: nextSlides, updatedAt: now);
      _activeSlideIndex = nextIndex;
      _activeTab = 0;
    });
    _syncInspectorWithActiveSlide();

    final verb = mode == SmartPasteApplyMode.append ? 'Appended' : 'Generated';
    StudioToastOverlay.show(
      context,
      '$verb ${parsedSlides.length} ${parsedSlides.length == 1 ? 'slide' : 'slides'} from outline!',
    );
  }

  Future<void> _handleInsertScriptureDialog({String? initialReference}) async {
    final slides = await InsertScriptureDialog.show(
      context: context,
      bibleService: widget.bibleService,
      defaultBackground: _deck.defaultBackground ?? BackgroundSpec.shaderAurora,
      initialReference: initialReference,
    );
    if (!mounted || slides == null || slides.isEmpty) return;
    _insertScriptureSlides(slides);
  }

  Future<void> _handleQuickExpandScripture(String reference) async {
    final slides = await SermonNotesParser.createScriptureSlides(
      reference: reference,
      bibleService: widget.bibleService,
      defaultBackground: _deck.defaultBackground ?? BackgroundSpec.shaderAurora,
    );
    if (!mounted || slides.isEmpty) return;
    _insertScriptureSlides(slides);
    StudioToastOverlay.show(
      context,
      'Inserted ${slides.first.header} after current slide',
    );
  }

  void _insertScriptureSlides(List<ProjectionSlide> slides) {
    _recordHistory();
    final now = DateTime.now();
    final insertIdx = (_activeSlideIndex + 1).clamp(0, _deck.slides.length);
    final newSlides = List<ProjectionSlide>.from(_deck.slides)
      ..insertAll(insertIdx, slides);

    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: now);
      _activeSlideIndex = insertIdx;
    });
    _syncInspectorWithActiveSlide();
  }

  void _handleSaveToLibrary() {
    _deck = _deck.copyWith(
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : 'Untitled Presentation',
      speaker: _speakerController.text.trim(),
      updatedAt: DateTime.now(),
    );
    widget.repository.savePresentation(_deck);
    widget.onDeckSaved?.call(_deck);
    StudioToastOverlay.show(context, 'Saved "${_deck.title}" to Library');
  }

  Future<void> _handleImportZdeck() async {
    try {
      const typeGroup = XTypeGroup(
        label: 'Zestage Presentation Deck',
        extensions: ['zdeck'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null || !mounted) return;
      final imported = await PresentationBundleService.importZdeck(
        File(file.path),
      );
      if (!mounted) return;
      _recordHistory();
      setState(() {
        _deck = imported;
        _activeSlideIndex = 0;
        _titleController.text = _deck.title;
        _speakerController.text = _deck.speaker;
      });
      _syncInspectorWithActiveSlide();
      StudioToastOverlay.show(
        context,
        'Imported "${imported.title}" (${imported.slides.length} slides)',
      );
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Import failed: $e');
      }
    }
  }

  Future<void> _handleExportZdeck() async {
    try {
      final cleanTitle = _deck.title
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim();
      final suggestedName = cleanTitle.isEmpty
          ? 'presentation.zdeck'
          : '$cleanTitle.zdeck';

      String? targetPath;
      try {
        final saveLocation = await getSaveLocation(
          suggestedName: suggestedName,
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'Zestage Presentation Deck',
              extensions: ['zdeck'],
            ),
          ],
        );
        targetPath = saveLocation?.path;
      } catch (_) {
        // Fallback when running headless or in tests without platform dialog.
        final docsDir = await getApplicationDocumentsDirectory();
        targetPath = '${docsDir.path}${Platform.pathSeparator}$suggestedName';
      }

      if (targetPath == null || targetPath.isEmpty) return;

      await PresentationBundleService.exportZdeck(
        _deck.copyWith(
          title: _titleController.text.trim().isNotEmpty
              ? _titleController.text.trim()
              : _deck.title,
          speaker: _speakerController.text.trim(),
        ),
        targetPath: targetPath,
      );
      if (mounted) {
        StudioToastOverlay.show(
          context,
          'Successfully exported .zdeck to $targetPath',
        );
      }
    } catch (e) {
      if (mounted) {
        StudioToastOverlay.show(context, 'Export failed: $e');
      }
    }
  }

  void _handleAddToServicePlan() {
    _deck = _deck.copyWith(
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : 'Untitled Presentation',
      speaker: _speakerController.text.trim(),
      updatedAt: DateTime.now(),
    );
    // Also auto-save to library for persistence
    widget.repository.savePresentation(_deck);
    widget.onDeckSaved?.call(_deck);

    final item = _deck.toPlaylistItem();
    if (widget.onSaveToService != null) {
      widget.onSaveToService!(item);
    }
    if (!widget.embedded) Navigator.of(context).pop(item);
  }

  bool _isTextInputFocused() {
    final focus = FocusManager.instance.primaryFocus;
    return focus?.context?.widget is EditableText;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    final editor = ContextualSaveScope(
      onSave: _handleSaveToLibrary,
      bindLocalShortcut: !widget.embedded,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
            if (!_isTextInputFocused()) _handleUndo();
          },
          const SingleActivator(
            LogicalKeyboardKey.keyZ,
            control: true,
            shift: true,
          ): () {
            if (!_isTextInputFocused()) _handleRedo();
          },
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): () {
            if (!_isTextInputFocused()) _handleRedo();
          },
          const SingleActivator(LogicalKeyboardKey.keyD, control: true): () {
            if (!_isTextInputFocused() && _activeSlide != null) {
              _duplicateSlide(_activeSlideIndex);
            }
          },
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          if (!_isTextInputFocused()) _addSlide();
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () {
          if (_activeSlideIndex > 0) _selectSlide(_activeSlideIndex - 1);
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () {
          if (_activeSlideIndex < _deck.slides.length - 1) {
            _selectSlide(_activeSlideIndex + 1);
          }
        },
      },
      child: Container(
        decoration: BoxDecoration(
          color: colors.panel,
          borderRadius: BorderRadius.circular(widget.embedded ? 0 : 14),
          border: widget.embedded
              ? null
              : Border.all(color: colors.borderLight),
          boxShadow: widget.embedded
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(colors),
            const Divider(height: 1),
            Expanded(
              child: _activeTab == 0
                  ? _buildWysiwygStudio(colors)
                  : SmartPasteWorkspace(
                      controller: _outlineController,
                      bibleService: widget.bibleService,
                      defaultBackground:
                          _deck.defaultBackground ??
                          BackgroundSpec.shaderAurora,
                      initialMode: widget.initialDeck != null
                          ? SmartPasteApplyMode.append
                          : SmartPasteApplyMode.replace,
                      onApplySlides: _handleApplySmartPaste,
                    ),
            ),
            const Divider(height: 1),
            _buildFooter(colors),
          ],
        ),
      ),
    ),
    );
    if (widget.embedded) return Material(color: colors.panel, child: editor);

    final maxDialogHeight = studioSizer(() => 92.h, 720.0);
    final maxDialogWidth = studioSizer(
      () => 1320.0.clamp(320.0, 96.w).toDouble(),
      1320.0,
    );
    final minDialogWidth = studioSizer(
      () => 960.0.clamp(320.0, 96.w).toDouble(),
      960.0,
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: maxDialogHeight,
          minWidth: minDialogWidth,
          minHeight: maxDialogHeight.clamp(0.0, 580.0),
        ),
        child: Material(color: colors.panel, child: editor),
      ),
    );
  }

  Widget _buildHeader(StudioThemeColors colors) {
    final savedDecks = widget.embedded
        ? widget.repository.listPresentations()
        : null;

    final titleFields = Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colors.deepGreen,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.deepGreenBorder),
          ),
          child: Icon(Icons.co_present_rounded, size: 18, color: colors.lime),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: TextField(
            controller: _titleController,
            style: TextStyle(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
            decoration: InputDecoration(
              hintText: 'Presentation / Sermon Title',
              hintStyle: TextStyle(color: colors.textMuted),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: InputBorder.none,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            controller: _speakerController,
            style: TextStyle(color: colors.textSecondary, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Speaker / Preacher Name',
              hintStyle: TextStyle(color: colors.textMuted),
              isDense: true,
              prefixIcon: Icon(
                Icons.person_outline_rounded,
                size: 16,
                color: colors.textMuted,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 24,
                minHeight: 24,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );

    final toolbarActions = Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Undo / Redo buttons
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.undo_rounded, size: 18),
              color: _history.canUndo ? colors.textPrimary : colors.textMuted,
              onPressed: _history.canUndo ? _handleUndo : null,
              tooltip: 'Undo (Ctrl+Z)',
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              icon: const Icon(Icons.redo_rounded, size: 18),
              color: _history.canRedo ? colors.textPrimary : colors.textMuted,
              onPressed: _history.canRedo ? _handleRedo : null,
              tooltip: 'Redo (Ctrl+Y)',
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        // Tab switcher
        Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.borderLight),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTabButton(
                0,
                'Slide Studio',
                Icons.view_quilt_rounded,
                colors,
              ),
              _buildTabButton(
                1,
                'Sermon Smart Paste',
                Icons.auto_awesome_rounded,
                colors,
              ),
            ],
          ),
        ),
        if (widget.embedded) ...[
          StudioButton(
            label: 'New Deck',
            dense: true,
            onPressed: () {
              _recordHistory();
              setState(() {
                _deck = PresentationDeck.create(title: 'Untitled Deck');
                _activeSlideIndex = 0;
                _titleController.text = _deck.title;
                _speakerController.text = _deck.speaker;
              });
              _addSlide();
            },
          ),
          if (savedDecks != null && savedDecks.isNotEmpty)
            SizedBox(
              width: 160,
              child: StudioDropdown<String>(
                value: null,
                isExpanded: true,
                hint: const Text(
                  'Open Deck',
                  overflow: TextOverflow.ellipsis,
                ),
                items: [
                  for (final deck in savedDecks)
                    DropdownMenuItem(
                      value: deck.id,
                      child: Text(
                        deck.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) {
                  final deck = id == null
                      ? null
                      : widget.repository.loadPresentation(id);
                  if (deck == null) return;
                  _recordHistory();
                  setState(() {
                    _deck = deck;
                    _activeSlideIndex = 0;
                    _titleController.text = _deck.title;
                    _speakerController.text = _deck.speaker;
                  });
                  _syncInspectorWithActiveSlide();
                },
              ),
            ),
          StudioButton(
            label: 'Cue Slide Live',
            dense: true,
            variant: StudioButtonVariant.danger,
            onPressed: _activeSlide == null
                ? null
                : () => widget.onCueLive?.call(_activeSlide!),
          ),
        ] else
          IconButton(
            icon: const Icon(Icons.close_rounded),
            color: colors.textMuted,
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Close Studio',
          ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: colors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 1100) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                titleFields,
                const SizedBox(height: 8),
                toolbarActions,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: titleFields),
              const SizedBox(width: 10),
              toolbarActions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildTabButton(
    int index,
    String label,
    IconData icon,
    StudioThemeColors colors,
  ) {
    final isSelected = _activeTab == index;
    return InkWell(
      onTap: () => setState(() => _activeTab = index),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? colors.elevated : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? colors.lime : colors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? colors.textPrimary : colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWysiwygStudio(StudioThemeColors colors) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 850) {
          return ListView(
            children: [
              SizedBox(height: 300, child: _buildThumbnailStrip(colors)),
              SizedBox(height: 420, child: _buildCanvasArea(colors)),
              SizedBox(height: 550, child: _buildInspector(colors)),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Column 1: Left Thumbnail Strip (244px)
            SizedBox(width: 244, child: _buildThumbnailStrip(colors)),
            VerticalDivider(width: 1, color: colors.borderLight),
            // Column 2: Center 16:9 Canvas (Expanded flex: 6)
            Expanded(flex: 6, child: _buildCanvasArea(colors)),
            VerticalDivider(width: 1, color: colors.borderLight),
            // Column 3: Right Inspector (348px)
            SizedBox(width: 348, child: _buildInspector(colors)),
          ],
        );
      },
    );
  }

  Widget _buildThumbnailStrip(StudioThemeColors colors) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: colors.background,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SLIDES (${_deck.slides.length})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: colors.textMuted,
                ),
              ),
              PopupMenuButton<SlideTemplate>(
                tooltip: 'Add Slide with Template',
                icon: Icon(Icons.add_rounded, size: 18, color: colors.lime),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 180),
                onSelected: (template) => _addSlide(template: template),
                itemBuilder: (ctx) => SlideTemplate.values.map((t) {
                  return PopupMenuItem(
                    value: t,
                    child: Row(
                      children: [
                        Icon(t.icon, size: 16, color: colors.lime),
                        const SizedBox(width: 10),
                        Text(
                          t.displayName,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            itemCount: _deck.slides.length,
            onReorderItem: _reorderSlides,
            itemBuilder: (context, index) {
              final slide = _deck.slides[index];
              final isSelected = index == _activeSlideIndex;

              return _SlideThumbnailCard(
                key: ValueKey(slide.id),
                index: index,
                slide: slide,
                isSelected: isSelected,
                canDelete: _deck.slides.length > 1,
                onSelect: () => _selectSlide(index),
                onDuplicate: () => _duplicateSlide(index),
                onDelete: () => _deleteSlide(index),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: ElevatedButton.icon(
            onPressed: () => _addSlide(),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Slide'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(36),
              backgroundColor: colors.card,
              foregroundColor: colors.textPrimary,
              elevation: 0,
              side: BorderSide(color: colors.borderLight),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCanvasArea(StudioThemeColors colors) {
    final slide = _activeSlide;

    return Container(
      color: StudioProjectionColors.canvas,
      child: Column(
        children: [
          // Canvas top control bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: colors.background,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: colors.borderLight),
                  ),
                  child: Text(
                    '16:9 Widescreen',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                if (slide != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.deepGreen,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: colors.deepGreenBorder),
                    ),
                    child: Text(
                      slide.template.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.lime,
                      ),
                    ),
                  ),
                if (slide != null &&
                    slide.isProgressiveReveal &&
                    slide.totalSteps > 0)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: slide.visibleStep > 1
                            ? () => _updateActiveSlide(
                                (current) => current.copyWith(
                                  visibleStep: current.visibleStep - 1,
                                ),
                              )
                            : null,
                      ),
                      Text(
                        'Step ${slide.visibleStep} of ${slide.totalSteps}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: slide.visibleStep < slide.totalSteps
                            ? () => _updateActiveSlide(
                                (current) => current.copyWith(
                                  visibleStep: current.visibleStep + 1,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          // WYSIWYG Viewport
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: DarkCalibratedMonitorScope(
                  child: MonitorFrame16x9(
                    child: slide != null
                        ? VirtualSlideCanvas(slide: slide)
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspector(StudioThemeColors colors) {
    final slide = _activeSlide;
    if (slide == null) {
      return Center(
        child: Text(
          'No slide selected',
          style: TextStyle(color: colors.textMuted),
        ),
      );
    }

    final isBulletsTemplate = slide.template == SlideTemplate.headingBullets;
    final detectedInlineRefs = SermonNotesParser.extractScriptureReferences(
      '${slide.body}\n${slide.speakerNotes}',
    );
    final footerLabel = switch (slide.template) {
      SlideTemplate.keyQuote => 'Author / Attribution',
      SlideTemplate.scriptureCallout => 'Translation / Citation',
      _ => 'Footer / Reference',
    };

    return Material(
      color: colors.background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section 1: Template Picker
            _buildSectionHeader('LAYOUT TEMPLATE', colors),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: SlideTemplate.values.map((t) {
                final isSelected = slide.template == t;
                return ChoiceChip(
                  label: Text(
                    t.displayName,
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected: isSelected,
                  selectedColor: colors.deepGreen,
                  backgroundColor: colors.card,
                  labelStyle: TextStyle(
                    color: isSelected ? colors.lime : colors.textPrimary,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                  side: BorderSide(
                    color: isSelected ? colors.lime : colors.borderLight,
                  ),
                  onSelected: (val) {
                    if (val) _applyTemplateToActiveSlide(t);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Section 2: Slide Content
            _buildSectionHeader('SLIDE CONTENT', colors),
            const SizedBox(height: 8),
            Text(
              'Header / Title',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _headerController,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: _inputDecoration(colors),
              onChanged: (val) {
                _updateActiveSlide(
                  (s) => s.copyWith(header: val),
                  typingKey: 'header:${slide.id}',
                );
              },
            ),
            const SizedBox(height: 12),

            // Subtitle field for titleSubtitle template
            if (slide.template == SlideTemplate.titleSubtitle) ...[
              Text(
                'Subtitle',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _subHeaderController,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: _inputDecoration(colors),
                onChanged: (val) {
                  _updateActiveSlide(
                    (s) => s.copyWith(subHeader: val),
                    typingKey: 'subHeader:${slide.id}',
                  );
                },
              ),
              const SizedBox(height: 12),
            ],

            // Two-column secondary body field
            if (slide.template == SlideTemplate.twoColumn) ...[
              Text(
                'Right Column Body',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _secondaryBodyController,
                maxLines: 4,
                style: TextStyle(fontSize: 13, color: colors.textPrimary),
                decoration: _inputDecoration(colors),
                onChanged: (val) {
                  _updateActiveSlide(
                    (s) => s.copyWith(secondaryBody: val),
                    typingKey: 'secondaryBody:${slide.id}',
                  );
                },
              ),
              const SizedBox(height: 12),
            ],

            // Body text / bullets editor
            Text(
              isBulletsTemplate
                  ? 'Bullet Points'
                  : (slide.template == SlideTemplate.twoColumn
                        ? 'Left Column Body'
                        : 'Body Text'),
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _bodyController,
              maxLines: 5,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: _inputDecoration(
                colors,
                hintText: isBulletsTemplate ? 'Enter each point on a new line' : 'Enter slide text (tip: type Rom 8:28 to quick-insert scripture)',
              ),
              onChanged: (val) {
                if (isBulletsTemplate) {
                  final bulletList = val
                      .split('\n')
                      .map((l) => l.trim())
                      .where((l) => l.isNotEmpty)
                      .toList();
                  _updateActiveSlide(
                    (s) => s.copyWith(
                      body: val,
                      bullets: bulletList,
                      totalSteps: bulletList.length,
                      visibleStep:
                          s.isProgressiveReveal && bulletList.isNotEmpty
                          ? s.visibleStep.clamp(1, bulletList.length)
                          : (bulletList.isNotEmpty ? 1 : 0),
                    ),
                    typingKey: 'body:${slide.id}',
                  );
                } else {
                  _updateActiveSlide(
                    (s) => s.copyWith(body: val),
                    typingKey: 'body:${slide.id}',
                  );
                }
              },
            ),

            // Quick-expand chips for detected scripture references
            if (detectedInlineRefs.isNotEmpty &&
                slide.template != SlideTemplate.scriptureCallout) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final ref in detectedInlineRefs.take(3))
                    ActionChip(
                      avatar: Icon(
                        Icons.menu_book_rounded,
                        size: 13,
                        color: colors.lime,
                      ),
                      label: Text(
                        'Expand $ref',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colors.textPrimary,
                        ),
                      ),
                      backgroundColor: colors.deepGreen,
                      side: BorderSide(color: colors.deepGreenBorder),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _handleQuickExpandScripture(ref),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),

            // Footer / Attribution field
            Text(
              footerLabel,
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _footerController,
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
              decoration: _inputDecoration(
                colors,
                hintText: slide.template == SlideTemplate.keyQuote
                    ? 'e.g. C.S. Lewis'
                    : 'Optional footer or citation',
              ),
              onChanged: (val) {
                _updateActiveSlide(
                  (s) => s.copyWith(footer: val),
                  typingKey: 'footer:${slide.id}',
                );
              },
            ),
            const SizedBox(height: 10),

            // Bullet-specific options
            if (isBulletsTemplate) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'List Style',
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                  StudioSegmentedControl<bool>(
                    labels: const {false: '• Bullets', true: '1. Numbered'},
                    value: slide.numberedBullets,
                    onChanged: (numbered) => _updateActiveSlide(
                      (s) => s.copyWith(numberedBullets: numbered),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Progressive Bullet Reveal',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
                subtitle: Text(
                  'Reveal points one-by-one on Next Slide click',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                value: slide.isProgressiveReveal,
                activeThumbColor: colors.lime,
                onChanged: (val) {
                  _updateActiveSlide(
                    (s) => s.copyWith(
                      isProgressiveReveal: val,
                      visibleStep: val ? 1 : 0,
                    ),
                  );
                },
              ),
              if (slide.isProgressiveReveal)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Dim Previous Points',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    'Highlight only the newest bullet at 100% brightness',
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                  value: slide.dimPreviousBullets,
                  activeThumbColor: colors.lime,
                  onChanged: (val) => _updateActiveSlide(
                    (s) => s.copyWith(dimPreviousBullets: val),
                  ),
                ),
              const SizedBox(height: 8),
            ],

            // Button to insert scripture
            OutlinedButton.icon(
              onPressed: () => _handleInsertScriptureDialog(),
              icon: const Icon(Icons.menu_book_rounded, size: 16),
              label: const Text('Insert Scripture Slide...'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(36),
                side: BorderSide(color: colors.borderLight),
                foregroundColor: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),

            // Section 3: Typography & Alignment
            _buildSectionHeader('TYPOGRAPHY & ALIGNMENT', colors),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Alignment',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                StudioSegmentedControl<TextAlign>(
                  labels: const {
                    TextAlign.left: 'Left',
                    TextAlign.center: 'Center',
                    TextAlign.right: 'Right',
                  },
                  value: slide.textAlignOverride ?? TextAlign.center,
                  onChanged: (align) => _updateActiveSlide(
                    (s) => s.copyWith(textAlignOverride: align),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Font Scale',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                const Spacer(),
                Text(
                  slide.fontScaleOverride == 1.0
                      ? 'Auto (100%)'
                      : '${(slide.fontScaleOverride * 100).round()}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
                if (slide.fontScaleOverride != 1.0)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => _updateActiveSlide(
                      (s) => s.copyWith(fontScaleOverride: 1.0),
                    ),
                    child: Text(
                      'Reset',
                      style: TextStyle(fontSize: 10.5, color: colors.lime),
                    ),
                  ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: slide.fontScaleOverride.clamp(0.7, 1.4),
                min: 0.7,
                max: 1.4,
                divisions: 14,
                activeColor: colors.lime,
                inactiveColor: colors.borderLight,
                onChanged: (val) => _updateActiveSlide(
                  (s) => s.copyWith(fontScaleOverride: val),
                  typingKey: 'fontScale:${slide.id}',
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Section 4: Background Customization
            _buildSectionHeader('BACKGROUND', colors),
            const SizedBox(height: 8),
            SlideBackgroundPicker(
              repository: widget.repository,
              activeBackground: slide.background,
              backgroundDimOpacity: slide.backgroundDimOpacity,
              onSelectBackground: (bg) =>
                  _updateActiveSlide((s) => s.copyWith(background: bg)),
              onDimOpacityChanged: (val) => _updateActiveSlide(
                (s) => s.copyWith(backgroundDimOpacity: val),
                typingKey: 'bgDim:${slide.id}',
              ),
              onApplyToAllSlides: _applyBackgroundToAllSlides,
            ),
            const SizedBox(height: 20),

            // Section 5: Speaker Notes
            _buildSectionHeader('PRIVATE SPEAKER NOTES', colors),
            const SizedBox(height: 4),
            Text(
              'Visible on Stage Monitor (/stage) and Console only. Hidden from audience projector.',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 4,
              minLines: 2,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
              decoration: _inputDecoration(
                colors,
                hintText:
                    'Private talking points, scripture cues, time reminders...',
              ),
              onChanged: (val) {
                _updateActiveSlide(
                  (s) => s.copyWith(speakerNotes: val),
                  typingKey: 'notes:${slide.id}',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    StudioThemeColors colors, {
    String? hintText,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: colors.textMuted, fontSize: 12),
      filled: true,
      fillColor: colors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: colors.borderLight),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }

  Widget _buildSectionHeader(String title, StudioThemeColors colors) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.1,
        color: colors.textMuted,
      ),
    );
  }

  Widget _buildFooter(StudioThemeColors colors) {
    final bulletCount = _deck.slides.fold<int>(
      0,
      (sum, s) => sum + (s.hasBullets ? s.bullets.length : 0),
    );

    if (widget.embedded) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: colors.background,
        child: Wrap(
          spacing: StudioSpacing.sm,
          runSpacing: StudioSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Slides: ${_deck.slides.length} • Bullets: $bulletCount',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textMuted,
              ),
            ),
            Wrap(
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.xs,
              children: [
                StudioButton(
                  label: 'Import .zdeck',
                  dense: true,
                  onPressed: _handleImportZdeck,
                ),
                StudioButton(
                  label: 'Export .zdeck',
                  dense: true,
                  onPressed: _handleExportZdeck,
                ),
                StudioButton(
                  label: 'Save to Library',
                  dense: true,
                  onPressed: _handleSaveToLibrary,
                ),
                StudioButton(
                  label: 'Add to Service Plan',
                  dense: true,
                  variant: StudioButtonVariant.primary,
                  onPressed: _handleAddToServicePlan,
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: colors.background,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: StudioSpacing.sm,
        runSpacing: StudioSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Slides: ${_deck.slides.length} • Bullets: $bulletCount',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textMuted,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _handleImportZdeck,
                icon: const Icon(Icons.file_open_outlined, size: 15),
                label: const Text('Import .zdeck'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(116, 34),
                  side: BorderSide(color: colors.borderLight),
                  foregroundColor: colors.textSecondary,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _handleExportZdeck,
                icon: const Icon(Icons.archive_outlined, size: 15),
                label: const Text('Export .zdeck'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(116, 34),
                  side: BorderSide(color: colors.borderLight),
                  foregroundColor: colors.textSecondary,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _handleSaveToLibrary,
                icon: const Icon(Icons.save_outlined, size: 15),
                label: const Text('Save to Library'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(126, 34),
                  side: BorderSide(color: colors.borderLight),
                  foregroundColor: colors.textSecondary,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: StudioSpacing.sm,
            runSpacing: StudioSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: colors.textMuted),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _handleAddToServicePlan,
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: const Text('Add to Service Plan'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.lime,
                  foregroundColor: colors.panel,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Isolated slide thumbnail card with fixed-height header actions and static
/// (non-animating) background preview.
///
/// Keeping hover state local and clamping the header row to a constant height
/// prevents hover-triggered layout shifts and avoids rebuilding the entire
/// [SlideStudioModal] or live GLSL shaders when moving the pointer across cards.
class _SlideThumbnailCard extends StatefulWidget {
  const _SlideThumbnailCard({
    super.key,
    required this.index,
    required this.slide,
    required this.isSelected,
    required this.canDelete,
    required this.onSelect,
    required this.onDuplicate,
    required this.onDelete,
  });

  final int index;
  final ProjectionSlide slide;
  final bool isSelected;
  final bool canDelete;
  final VoidCallback onSelect;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  State<_SlideThumbnailCard> createState() => _SlideThumbnailCardState();
}

class _SlideThumbnailCardState extends State<_SlideThumbnailCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final slide = widget.slide;
    final isSelected = widget.isSelected;

    return ReorderableDelayedDragStartListener(
      index: widget.index,
      child: MouseRegion(
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: widget.onSelect,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                color: isSelected ? colors.card : colors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected ? colors.lime : colors.borderLight,
                  width: 1.5,
                ),
              ),
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Constant 24px height prevents hover-resize oscillation loops.
                  SizedBox(
                    height: 24,
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: widget.index,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.deepGreen
                                  : colors.elevated,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${widget.index + 1}'.padLeft(2, '0'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? colors.lime
                                    : colors.textMuted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            slide.header.isNotEmpty
                                ? slide.header
                                : slide.template.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        if (_hovered) ...[
                          InkWell(
                            onTap: widget.onDuplicate,
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: Center(
                                child: Icon(
                                  Icons.copy_rounded,
                                  size: 13,
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                          ),
                          if (widget.canDelete)
                            InkWell(
                              onTap: widget.onDelete,
                              borderRadius: BorderRadius.circular(4),
                              child: const SizedBox(
                                width: 22,
                                height: 22,
                                child: Center(
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 14,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ),
                            ),
                        ] else
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            tooltip: 'Slide actions',
                            onSelected: (action) {
                              if (action == 'duplicate') {
                                widget.onDuplicate();
                              } else if (action == 'delete') {
                                widget.onDelete();
                              }
                            },
                            itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'duplicate',
                                child: Row(
                                  children: [
                                    Icon(Icons.copy_rounded, size: 14),
                                    SizedBox(width: 8),
                                    Text(
                                      'Duplicate Slide',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.canDelete)
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        size: 14,
                                        color: Colors.redAccent,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Delete Slide',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: Center(
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 16,
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  RepaintBoundary(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 65,
                        child: IgnorePointer(
                          child: VirtualSlideCanvas(
                            slide: slide,
                            isEcoMode: true,
                            holdBackground: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          slide.template.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (slide.speakerNotes.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Tooltip(
                                message: 'Has private speaker notes',
                                child: Icon(
                                  Icons.sticky_note_2_outlined,
                                  size: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                          if (slide.isProgressiveReveal &&
                              slide.totalSteps > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colors.deepGreen,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                '${slide.totalSteps} steps',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                  color: colors.lime,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
