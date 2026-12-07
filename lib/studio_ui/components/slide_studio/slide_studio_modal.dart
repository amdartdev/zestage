import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/bible_service.dart';
import '../../../data/services/presentation_bundle_service.dart';
import '../../../domain/models/presentation_deck.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/service_playlist.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import 'sermon_notes_parser.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';

/// Full-featured 3-Column Slide & Sermon Notes Studio Modal.
/// Replaces the legacy CustomSlideDialog with WYSIWYG editing,
/// template selection, progressive bullet reveal, and markdown outline parsing.
class SlideStudioModal extends StatefulWidget {
  final bool embedded;
  final ValueChanged<ProjectionSlide>? onCueLive;
  final ValueChanged<ProjectionSlide>? onLiveEdit;
  final LibraryRepository repository;
  final BibleService bibleService;
  final PresentationDeck? initialDeck;
  final ValueChanged<PlaylistItem>? onSaveToService;

  const SlideStudioModal({
    super.key,
    this.embedded = false,
    this.onCueLive,
    this.onLiveEdit,
    required this.repository,
    required this.bibleService,
    this.initialDeck,
    this.onSaveToService,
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
  bool _isParsingOutline = false;
  String _outlineParseStatus = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialDeck != null) {
      _deck = widget.initialDeck!;
    } else {
      _deck = PresentationDeck.create(title: 'Sunday Sermon Notes', speaker: '')
          .copyWith(
            slides: [
              const ProjectionSlide(
                id: 'slide_initial_1',
                category: SlideCategory.custom,
                template: SlideTemplate.titleSubtitle,
                header: 'Sunday Sermon',
                subHeader: 'Walking by Faith',
                body: '',
                footer: '',
                speakerNotes: 'Welcome the congregation and introduce theme.',
              ),
              const ProjectionSlide(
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

  void _updateActiveSlide(
    ProjectionSlide Function(ProjectionSlide current) update,
  ) {
    if (_activeSlide == null) return;
    final updated = update(_activeSlide!);
    final newSlides = List<ProjectionSlide>.from(_deck.slides);
    newSlides[_activeSlideIndex] = updated;
    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
    });
    widget.onLiveEdit?.call(updated);
  }

  void _addSlide({SlideTemplate template = SlideTemplate.headingBullets}) {
    final now = DateTime.now();
    final newSlide = ProjectionSlide(
      id: 'slide_${now.microsecondsSinceEpoch}',
      category: SlideCategory.custom,
      template: template,
      header: template.displayName,
      body: template == SlideTemplate.headingBullets
          ? 'First key point\nSecond key point'
          : '',
      bullets: template == SlideTemplate.headingBullets
          ? ['First key point', 'Second key point']
          : const [],
      totalSteps: template == SlideTemplate.headingBullets ? 2 : 0,
      visibleStep: template == SlideTemplate.headingBullets ? 1 : 0,
      isProgressiveReveal: template == SlideTemplate.headingBullets,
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A presentation must have at least one slide.'),
        ),
      );
      return;
    }
    final newSlides = List<ProjectionSlide>.from(_deck.slides)..removeAt(index);
    final newIndex = _activeSlideIndex >= newSlides.length
        ? newSlides.length - 1
        : _activeSlideIndex;

    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
      _activeSlideIndex = newIndex;
    });
    _syncInspectorWithActiveSlide();
  }

  void _reorderSlides(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final newSlides = List<ProjectionSlide>.from(_deck.slides);
    final moved = newSlides.removeAt(oldIndex);
    newSlides.insert(newIndex, moved);

    setState(() {
      _deck = _deck.copyWith(slides: newSlides, updatedAt: DateTime.now());
      _activeSlideIndex = newIndex;
    });
    _syncInspectorWithActiveSlide();
  }

  Future<void> _handleParseOutline() async {
    final text = _outlineController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isParsingOutline = true;
      _outlineParseStatus = 'Parsing outline and querying scriptures...';
    });

    try {
      final parsedSlides = await SermonNotesParser.parseOutline(
        rawText: text,
        bibleService: widget.bibleService,
        defaultBackground:
            _deck.defaultBackground ?? BackgroundSpec.shaderAurora,
      );

      if (parsedSlides.isNotEmpty) {
        setState(() {
          _deck = _deck.copyWith(
            slides: parsedSlides,
            updatedAt: DateTime.now(),
          );
          _activeSlideIndex = 0;
          _activeTab = 0; // Switch to WYSIWYG view
          _isParsingOutline = false;
        });
        _syncInspectorWithActiveSlide();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Successfully generated ${parsedSlides.length} slides from outline!',
              ),
              backgroundColor: context.studioColors.deepGreen,
            ),
          );
        }
      } else {
        setState(() {
          _isParsingOutline = false;
          _outlineParseStatus = 'No valid headings or points found.';
        });
      }
    } catch (e) {
      setState(() {
        _isParsingOutline = false;
        _outlineParseStatus = 'Parse error: $e';
      });
    }
  }

  Future<void> _handleInsertScriptureDialog() async {
    final refController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Insert Scripture Slide'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a reference (e.g. John 3:16, Rom 8:28, Psalm 23:1-3):',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: refController,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'e.g. Rom 8:28',
                prefixIcon: Icon(Icons.menu_book_rounded),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (val) => Navigator.of(ctx).pop(val),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(refController.text.trim()),
            child: const Text('Insert'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final verses = await widget.bibleService.queryReference(result);
      final now = DateTime.now();
      final bodyText = verses.isNotEmpty
          ? verses.map((v) => v.text).join(' ')
          : 'Scripture text for $result';
      final headerText = verses.isNotEmpty
          ? '${verses.first.bookName} ${verses.first.chapter}:${verses.first.verse}'
          : result;
      final footerText = verses.isNotEmpty
          ? verses.first.translationAbbrev
          : 'Bible';

      final scriptureSlide = ProjectionSlide(
        id: 'slide_scripture_${now.microsecondsSinceEpoch}',
        category: SlideCategory.bible,
        template: SlideTemplate.scriptureCallout,
        header: headerText,
        subHeader: headerText,
        body: bodyText,
        footer: footerText,
        speakerNotes: 'Scripture Reading: $headerText',
        background: _deck.defaultBackground ?? BackgroundSpec.shaderAurora,
      );

      final insertIdx = _activeSlideIndex + 1;
      final newSlides = List<ProjectionSlide>.from(_deck.slides)
        ..insert(insertIdx, scriptureSlide);

      setState(() {
        _deck = _deck.copyWith(slides: newSlides, updatedAt: now);
        _activeSlideIndex = insertIdx;
      });
      _syncInspectorWithActiveSlide();
    }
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "${_deck.title}" to Library'),
        backgroundColor: context.studioColors.deepGreen,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleExportZdeck() async {
    try {
      final cleanTitle = _deck.title
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .trim();
      final suggestedName = cleanTitle.isEmpty
          ? 'presentation.zdeck'
          : '$cleanTitle.zdeck';
      final docsDir = await getApplicationDocumentsDirectory();
      final targetPath =
          '${docsDir.path}${Platform.pathSeparator}$suggestedName';

      await PresentationBundleService.exportZdeck(
        _deck,
        targetPath: targetPath,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Successfully exported .zdeck to $targetPath'),
            backgroundColor: context.studioColors.deepGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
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

    final item = _deck.toPlaylistItem();
    if (widget.onSaveToService != null) {
      widget.onSaveToService!(item);
    }
    if (!widget.embedded) Navigator.of(context).pop(item);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;

    final editor = Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderLight),
        boxShadow: [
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
          if (widget.embedded)
            Padding(
              padding: const EdgeInsets.all(StudioSpacing.sm),
              child: Wrap(
                spacing: StudioSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Slides & Notes'),
                  StudioButton(
                    label: 'Smart Paste',
                    dense: true,
                    onPressed: _openSmartPaste,
                  ),

                  StudioButton(
                    label: 'New Deck',
                    dense: true,
                    onPressed: () {
                      setState(() {
                        _deck = PresentationDeck.create(title: 'Untitled Deck');
                        _activeSlideIndex = 0;
                        _titleController.text = _deck.title;
                        _speakerController.text = _deck.speaker;
                      });
                      _addSlide();
                    },
                  ),
                  if (widget.repository.listPresentations().isNotEmpty)
                    DropdownButton<String>(
                      hint: const Text('Open Deck'),
                      isDense: true,
                      items: [
                        for (final deck
                            in widget.repository.listPresentations())
                          DropdownMenuItem(
                            value: deck.id,
                            child: Text(deck.title),
                          ),
                      ],
                      onChanged: (id) {
                        final deck = id == null
                            ? null
                            : widget.repository.loadPresentation(id);
                        if (deck == null) return;
                        setState(() {
                          _deck = deck;
                          _activeSlideIndex = 0;
                          _titleController.text = _deck.title;
                          _speakerController.text = _deck.speaker;
                          _syncInspectorWithActiveSlide();
                        });
                      },
                    ),
                  StudioButton(
                    label: 'Cue Slide Live',
                    dense: true,
                    variant: StudioButtonVariant.danger,
                    onPressed: _activeSlide == null
                        ? null
                        : () => widget.onCueLive?.call(_activeSlide!),
                  ),
                ],
              ),
            ),
          _buildHeader(colors),
          const Divider(height: 1),
          Expanded(
            child: _activeTab == 0
                ? _buildWysiwygStudio(colors)
                : _buildSmartPasteEditor(colors),
          ),
          const Divider(height: 1),
          _buildFooter(colors),
        ],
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

  Future<void> _openSmartPaste() => showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, refresh) => StudioDialogFrame(
        title: 'Smart Sermon Outline Paste',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Use # headings, - bullets, and /verse John 3:16.'),
            Align(
              alignment: Alignment.centerRight,
              child: StudioButton(
                label: 'Load Sample',
                dense: true,
                onPressed: () {
                  _outlineController.text = '# Sunday Sermon\n\n## Walk by Faith\n- Trust God\n/verse John 3:16';
                },
              ),
            ),
            Expanded(
              child: TextField(
                controller: _outlineController,
                expands: true,
                maxLines: null,
                style: StudioTypography.telemetry,
                decoration: const InputDecoration(
                  hintText: 'Paste sermon outline',
                ),
              ),
            ),
            if (_outlineParseStatus.isNotEmpty) Text(_outlineParseStatus),
            StudioButton(
              label: 'Convert & Add Slides',
              variant: StudioButtonVariant.primary,
              onPressed: _isParsingOutline
                  ? null
                  : () async {
                      final originalCount = _deck.slides.length;
                      final parse = _handleParseOutline();
                      refresh(() {});
                      await parse;
                      if (!dialogContext.mounted) return;
                      if (_deck.slides.length != originalCount ||
                          _outlineParseStatus.isEmpty) {
                        Navigator.of(dialogContext).pop();
                      } else {
                        refresh(() {});
                      }
                    },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildHeader(StudioThemeColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: colors.background,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.deepGreen,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.deepGreenBorder),
            ),
            child: Icon(Icons.co_present_rounded, size: 20, color: colors.lime),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _titleController,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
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
                const SizedBox(width: 12),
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
            ),
          ),
          const SizedBox(width: 16),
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
          const SizedBox(width: 16),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            color: colors.textMuted,
            onPressed: widget.embedded
                ? null
                : () => Navigator.of(context).pop(),
            tooltip: 'Close Studio',
          ),
        ],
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
            // Column 1: Left Thumbnail Strip (240px)
            SizedBox(width: 240, child: _buildThumbnailStrip(colors)),
            VerticalDivider(width: 1, color: colors.borderLight),
            // Column 2: Center 16:9 Canvas (Expanded flex: 6)
            Expanded(flex: 6, child: _buildCanvasArea(colors)),
            VerticalDivider(width: 1, color: colors.borderLight),
            // Column 3: Right Inspector (330px)
            SizedBox(width: 330, child: _buildInspector(colors)),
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
            // ignore: deprecated_member_use
            onReorder: _reorderSlides,
            itemBuilder: (context, index) {
              final slide = _deck.slides[index];
              final isSelected = index == _activeSlideIndex;

              return ReorderableDragStartListener(
                key: ValueKey(slide.id),
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() => _activeSlideIndex = index);
                      _syncInspectorWithActiveSlide();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected ? colors.card : colors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected ? colors.lime : colors.borderLight,
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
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
                                  '${index + 1}'.padLeft(2, '0'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected
                                        ? colors.lime
                                        : colors.textMuted,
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
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  size: 16,
                                  color: colors.textMuted,
                                ),
                                onSelected: (action) {
                                  if (action == 'duplicate') {
                                    _duplicateSlide(index);
                                  } else if (action == 'delete') {
                                    _deleteSlide(index);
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
                                  if (_deck.slides.length > 1)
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
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              height: 65,
                              child: IgnorePointer(
                                child: VirtualSlideCanvas(
                                  slide: slide,
                                  isEcoMode: true,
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
                              if (slide.isProgressiveReveal)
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
                    ),
                  ),
                ),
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
              spacing: StudioSpacing.sm,
              runSpacing: StudioSpacing.xs,
              children: [
                Wrap(
                  spacing: StudioSpacing.sm,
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
                  ],
                ),
                if (!widget.embedded &&
                    slide != null &&
                    slide.isProgressiveReveal)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Preview Step: '),
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded, size: 18),
                        onPressed: slide.visibleStep > 1
                            ? () => _updateActiveSlide(
                                (current) => current.copyWith(
                                  visibleStep: current.visibleStep - 1,
                                ),
                              )
                            : null,
                      ),
                      Text('Step ${slide.visibleStep} of ${slide.totalSteps}'),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded, size: 18),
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
                if (slide != null &&
                    slide.totalSteps > 0 &&
                    slide.isProgressiveReveal)
                  Wrap(
                    spacing: StudioSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Bullet Reveal Step'),
                      StudioSegmentedControl<int>(
                        labels: {
                          for (var step = 1; step <= slide.totalSteps; step++)
                            step: '$step',
                        },
                        value: slide.visibleStep.clamp(1, slide.totalSteps),
                        onChanged: (step) => _updateActiveSlide(
                          (current) => current.copyWith(visibleStep: step),
                        ),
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
                    if (val) {
                      _updateActiveSlide((s) => s.copyWith(template: t));
                    }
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
              decoration: InputDecoration(
                filled: true,
                fillColor: colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              onChanged: (val) {
                _updateActiveSlide((s) => s.copyWith(header: val));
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
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                onChanged: (val) {
                  _updateActiveSlide((s) => s.copyWith(subHeader: val));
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
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.borderLight),
                  ),
                  contentPadding: const EdgeInsets.all(10),
                ),
                onChanged: (val) {
                  _updateActiveSlide((s) => s.copyWith(secondaryBody: val));
                },
              ),
              const SizedBox(height: 12),
            ],

            // Body text / bullets editor
            Text(
              slide.hasBullets ? 'Bullet Points' : 'Body Text',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _bodyController,
              maxLines: 5,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: InputDecoration(
                hintText: slide.hasBullets
                    ? 'Enter each bullet point on a new line'
                    : 'Enter slide text',
                hintStyle: TextStyle(color: colors.textMuted),
                filled: true,
                fillColor: colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
                contentPadding: const EdgeInsets.all(10),
              ),
              onChanged: (val) {
                final bulletList = val
                    .split('\n')
                    .map((l) => l.trim())
                    .where((l) => l.isNotEmpty)
                    .toList();
                _updateActiveSlide(
                  (s) => s.copyWith(
                    body: val,
                    bullets: bulletList,
                    totalSteps: bulletList.isNotEmpty ? bulletList.length : 0,
                  ),
                );
              },
            ),
            const SizedBox(height: 8),

            // Progressive reveal toggle
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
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
            const SizedBox(height: 12),

            // Button to insert scripture
            OutlinedButton.icon(
              onPressed: _handleInsertScriptureDialog,
              icon: const Icon(Icons.menu_book_rounded, size: 16),
              label: const Text('Insert Scripture Slide...'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(36),
                side: BorderSide(color: colors.borderLight),
                foregroundColor: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),

            // Section 3: Background Customization
            _buildSectionHeader('BACKGROUND', colors),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: slide.background.presetIdOrPath ?? 'aurora',
              decoration: InputDecoration(
                filled: true,
                fillColor: colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'aurora',
                  child: Text(
                    'GLSL: Northern Lights Aurora',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                DropdownMenuItem(
                  value: 'bokeh',
                  child: Text(
                    'GLSL: Warm Floating Bokeh',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                DropdownMenuItem(
                  value: 'light_rays',
                  child: Text(
                    'GLSL: Heavenly God Rays',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                DropdownMenuItem(
                  value: 'ocean',
                  child: Text(
                    'GLSL: Deep Ocean Waves',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                DropdownMenuItem(
                  value: 'particles',
                  child: Text(
                    'GLSL: Starlight Particles',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  final newBg = BackgroundSpec(
                    type: BackgroundType.shaderPreset,
                    presetIdOrPath: val,
                  );
                  _updateActiveSlide((s) => s.copyWith(background: newBg));
                }
              },
            ),
            const SizedBox(height: 20),

            // Section 4: Speaker Notes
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
              decoration: InputDecoration(
                hintText:
                    'Private talking points, scripture cues, time reminders...',
                hintStyle: TextStyle(color: colors.textMuted),
                filled: true,
                fillColor: colors.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: colors.borderLight),
                ),
                contentPadding: const EdgeInsets.all(10),
              ),
              onChanged: (val) {
                _updateActiveSlide((s) => s.copyWith(speakerNotes: val));
              },
            ),
          ],
        ),
      ),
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

  Widget _buildSmartPasteEditor(StudioThemeColors colors) {
    return Row(
      children: [
        // Left editor pane
        Expanded(
          flex: 5,
          child: Container(
            color: colors.background,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.notes_rounded, size: 18, color: colors.lime),
                    const SizedBox(width: 8),
                    Text(
                      'Sermon Outline / Markdown Editor',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Format: # Deck Title • ## Point Header • - Bullet point • /verse <reference> • [Note: Speaker note]',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: TextField(
                    controller: _outlineController,
                    maxLines: null,
                    expands: true,
                    style: TextStyle(
                      fontFamily: 'Consolas, monospace',
                      fontSize: 13,
                      color: colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Paste or type sermon outline here...',
                      hintStyle: TextStyle(color: colors.textMuted),
                      filled: true,
                      fillColor: colors.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: colors.borderLight),
                      ),
                      contentPadding: const EdgeInsets.all(14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isParsingOutline ? null : _handleParseOutline,
                      icon: _isParsingOutline
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: const Text('Generate Slides from Outline'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.lime,
                        foregroundColor: colors.panel,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    if (_outlineParseStatus.isNotEmpty)
                      Expanded(
                        child: Text(
                          _outlineParseStatus,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        VerticalDivider(width: 1, color: colors.borderLight),
        // Right preview pane / tips
        Expanded(
          flex: 5,
          child: Container(
            color: colors.panel,
            padding: const EdgeInsets.all(24),
            child: ListView(
              children: [
                Text(
                  'SMART PASTE CHEAT SHEET',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                _buildCheatSheetItem(
                  '# Main Title',
                  'Creates a Title + Subtitle presentation hero slide.',
                  colors,
                ),
                _buildCheatSheetItem(
                  '## Point 1 / POINT I:',
                  'Creates a new slide header. Consecutive bullet points are attached here.',
                  colors,
                ),
                _buildCheatSheetItem(
                  '- Key Point / 1. Item',
                  'Creates progressive bullet points. More than 5 points will auto-paginate into Part 1 and Part 2.',
                  colors,
                ),
                _buildCheatSheetItem(
                  '/verse Rom 8:28',
                  'Fetches the verse text directly from your installed Bible translations and inserts a Scripture Callout slide.',
                  colors,
                ),
                _buildCheatSheetItem(
                  '[Note: Talking point]',
                  'Attaches private speaker notes to the current slide for the Stage Confidence Monitor.',
                  colors,
                ),
                _buildCheatSheetItem(
                  'Point A || Point B',
                  'Creates a Two-Column comparison slide.',
                  colors,
                ),
                _buildCheatSheetItem(
                  '> "Grace is everything" - Author',
                  'Creates a Key Quote slide with author attribution.',
                  colors,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCheatSheetItem(
    String syntax,
    String description,
    StudioThemeColors colors,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: colors.borderLight),
            ),
            child: Text(
              syntax,
              style: TextStyle(
                fontFamily: 'Consolas, monospace',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.lime,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(StudioThemeColors colors) {
    final bulletCount = _deck.slides.fold<int>(
      0,
      (sum, s) => sum + (s.hasBullets ? s.bullets.length : 0),
    );

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.all(StudioSpacing.sm),
        child: Wrap(
          spacing: StudioSpacing.sm,
          runSpacing: StudioSpacing.xs,
          children: [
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
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: colors.background,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                'Slides: ${_deck.slides.length} • Bullets: $bulletCount',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(width: 16),
              OutlinedButton.icon(
                onPressed: _handleExportZdeck,
                icon: const Icon(Icons.archive_outlined, size: 15),
                label: const Text('Export .zdeck'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(120, 34),
                  side: BorderSide(color: colors.borderLight),
                  foregroundColor: colors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _handleSaveToLibrary,
                icon: const Icon(Icons.save_outlined, size: 15),
                label: const Text('Save to Library'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(130, 34),
                  side: BorderSide(color: colors.borderLight),
                  foregroundColor: colors.textSecondary,
                ),
              ),
            ],
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: colors.textMuted),
                ),
              ),
              const SizedBox(width: 12),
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
