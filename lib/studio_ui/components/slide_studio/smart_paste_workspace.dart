import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/bible_service.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../rendering/canvas/virtual_slide_canvas.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import 'sermon_notes_parser.dart';

/// Whether Smart Paste appends generated slides or replaces the current deck.
enum SmartPasteApplyMode { append, replace }

/// Split-pane Smart Paste workspace with a debounced live 16:9 slide preview,
/// translation selector, Append/Replace mode toggle, and collapsible syntax
/// cheat sheet.
class SmartPasteWorkspace extends StatefulWidget {
  final TextEditingController controller;
  final BibleService bibleService;
  final BackgroundSpec defaultBackground;
  final SmartPasteApplyMode initialMode;
  final void Function(List<ProjectionSlide> slides, SmartPasteApplyMode mode)
  onApplySlides;

  const SmartPasteWorkspace({
    super.key,
    required this.controller,
    required this.bibleService,
    required this.defaultBackground,
    this.initialMode = SmartPasteApplyMode.append,
    required this.onApplySlides,
  });

  @override
  State<SmartPasteWorkspace> createState() => _SmartPasteWorkspaceState();
}

class _SmartPasteWorkspaceState extends State<SmartPasteWorkspace> {
  late SmartPasteApplyMode _mode;
  String? _selectedTranslation;
  bool _expandInlineScriptures = false;
  bool _splitLongScriptures = false;
  bool _showCheatSheet = false;
  bool _isParsing = false;
  String _statusMessage = '';
  List<ProjectionSlide> _previewSlides = const [];
  Timer? _debounce;

  static const String _sampleOutline =
      '# Sunday Sermon: Living in Grace\n'
      'Walking in unmerited favor\n'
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
      '- Persevere through trials\n';

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final installed = widget.bibleService.installedVersions;
    if (installed.isNotEmpty) {
      _selectedTranslation = installed.first.abbreviation;
    }
    widget.controller.addListener(_schedulePreview);
    _runPreviewParse();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_schedulePreview);
    super.dispose();
  }

  void _schedulePreview() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), _runPreviewParse);
  }

  Future<void> _runPreviewParse() async {
    final text = widget.controller.text.trim();
    if (text.isEmpty) {
      if (!mounted) return;
      setState(() {
        _previewSlides = const [];
        _isParsing = false;
        _statusMessage = '';
      });
      return;
    }

    if (mounted) {
      setState(() {
        _isParsing = true;
        _statusMessage = 'Parsing outline...';
      });
    }

    try {
      final slides = await SermonNotesParser.parseOutline(
        rawText: text,
        bibleService: widget.bibleService,
        defaultBackground: widget.defaultBackground,
        translationAbbr: _selectedTranslation,
        expandInlineScriptures: _expandInlineScriptures,
        maxVersesPerScriptureSlide: _splitLongScriptures ? 3 : 0,
      );
      if (!mounted) return;
      setState(() {
        _previewSlides = slides;
        _isParsing = false;
        _statusMessage = slides.isEmpty
            ? 'No valid headings or points found.'
            : '${slides.length} ${slides.length == 1 ? 'slide' : 'slides'} ready';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _statusMessage = 'Parse error: $e';
      });
    }
  }

  Future<void> _handleApply() async {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isParsing = true;
      _statusMessage = 'Generating slides...';
    });

    try {
      final slides = await SermonNotesParser.parseOutline(
        rawText: text,
        bibleService: widget.bibleService,
        defaultBackground: widget.defaultBackground,
        translationAbbr: _selectedTranslation,
        expandInlineScriptures: _expandInlineScriptures,
        maxVersesPerScriptureSlide: _splitLongScriptures ? 3 : 0,
      );
      if (!mounted) return;
      setState(() {
        _previewSlides = slides;
        _isParsing = false;
        _statusMessage = slides.isEmpty
            ? 'No valid headings or points found.'
            : '';
      });
      if (slides.isNotEmpty) {
        widget.onApplySlides(slides, _mode);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isParsing = false;
        _statusMessage = 'Parse error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final installed = widget.bibleService.installedVersions;

    return Row(
      children: [
        // Left editor pane
        Expanded(
          flex: 5,
          child: Container(
            color: colors.background,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.notes_rounded, size: 18, color: colors.lime),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sermon Outline / Markdown Editor',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    StudioButton(
                      label: 'Load Sample',
                      dense: true,
                      onPressed: () {
                        widget.controller.text = _sampleOutline;
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Format: # Deck Title • ## Point Header • - Bullet • /verse <ref> • [Note: Private note]',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StudioSegmentedControl<SmartPasteApplyMode>(
                      labels: const {
                        SmartPasteApplyMode.append: 'Append',
                        SmartPasteApplyMode.replace: 'Replace Deck',
                      },
                      value: _mode,
                      onChanged: (m) => setState(() => _mode = m),
                    ),
                    if (installed.isNotEmpty)
                      SizedBox(
                        width: 110,
                        child: StudioDropdown<String>(
                          value: _selectedTranslation,
                          hint: const Text('Bible'),
                          items: [
                            for (final v in installed)
                              DropdownMenuItem(
                                value: v.abbreviation,
                                child: Text(v.abbreviation),
                              ),
                          ],
                          onChanged: (val) {
                            setState(() => _selectedTranslation = val);
                            _runPreviewParse();
                          },
                        ),
                      ),
                    FilterChip(
                      label: const Text(
                        'Auto-expand inline verses',
                        style: TextStyle(fontSize: 11),
                      ),
                      selected: _expandInlineScriptures,
                      selectedColor: colors.deepGreen,
                      checkmarkColor: colors.lime,
                      onSelected: (val) {
                        setState(() => _expandInlineScriptures = val);
                        _runPreviewParse();
                      },
                    ),
                    FilterChip(
                      label: const Text(
                        'Split long passages',
                        style: TextStyle(fontSize: 11),
                      ),
                      selected: _splitLongScriptures,
                      selectedColor: colors.deepGreen,
                      checkmarkColor: colors.lime,
                      onSelected: (val) {
                        setState(() => _splitLongScriptures = val);
                        _runPreviewParse();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isParsing ? null : _handleApply,
                      icon: _isParsing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(
                        _mode == SmartPasteApplyMode.append
                            ? 'Append Slides to Deck'
                            : 'Generate Slides from Outline',
                      ),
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
                    const SizedBox(width: 12),
                    if (_statusMessage.isNotEmpty)
                      Expanded(
                        child: Text(
                          _statusMessage,
                          overflow: TextOverflow.ellipsis,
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
        // Right live preview / cheat sheet pane
        Expanded(
          flex: 5,
          child: Container(
            color: colors.panel,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      _showCheatSheet
                          ? 'SMART PASTE CHEAT SHEET'
                          : 'LIVE SLIDE PREVIEW (${_previewSlides.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                        color: colors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    StudioButton(
                      label: _showCheatSheet ? 'Show Preview' : 'Syntax Guide',
                      dense: true,
                      onPressed: () =>
                          setState(() => _showCheatSheet = !_showCheatSheet),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _showCheatSheet
                      ? _buildCheatSheet(colors)
                      : _buildLivePreviewList(colors),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLivePreviewList(StudioThemeColors colors) {
    if (_previewSlides.isEmpty) {
      return Center(
        child: Text(
          'Start typing or paste a sermon outline on the left to preview slides in real time.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: colors.textMuted),
        ),
      );
    }

    return ListView.separated(
      itemCount: _previewSlides.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final slide = _previewSlides[index];
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.borderLight),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 128,
                  height: 72,
                  child: IgnorePointer(
                    child: VirtualSlideCanvas(
                      slide: slide,
                      isEcoMode: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.deepGreen,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${index + 1}'.padLeft(2, '0'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: colors.lime,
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
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      slide.template.displayName +
                          (slide.isProgressiveReveal
                              ? ' • ${slide.totalSteps} steps'
                              : ''),
                      style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                    ),
                    if (slide.speakerNotes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Note: ${slide.speakerNotes}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontStyle: FontStyle.italic,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCheatSheet(StudioThemeColors colors) {
    return ListView(
      children: [
        _buildCheatSheetItem(
          '# Main Title + Subtitle',
          'Creates a Title + Subtitle hero slide. The first plain line underneath becomes the subtitle.',
          colors,
        ),
        _buildCheatSheetItem(
          '## Point 1 / POINT I:',
          'Creates a new slide header. Consecutive bullet points are attached here.',
          colors,
        ),
        _buildCheatSheetItem(
          '- Key Point / 1) Item',
          'Creates progressive bullet points. More than 5 points auto-paginate into Part 1 and Part 2.',
          colors,
        ),
        _buildCheatSheetItem(
          '/verse Rom 8:28',
          'Fetches verse text from your selected Bible translation and inserts a Scripture Callout slide.',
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
    );
  }

  Widget _buildCheatSheetItem(
    String syntax,
    String description,
    StudioThemeColors colors,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
}
