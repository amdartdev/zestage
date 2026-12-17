import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../data/database/bible_service.dart';
import '../../../domain/models/bible_models.dart';
import '../../../domain/models/projection_slide.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import 'sermon_notes_parser.dart';

/// Live-preview dialog for inserting one or more Scripture Callout slides
/// directly into a presentation deck.
class InsertScriptureDialog extends StatefulWidget {
  final BibleService bibleService;
  final BackgroundSpec defaultBackground;
  final String? initialReference;

  const InsertScriptureDialog({
    super.key,
    required this.bibleService,
    required this.defaultBackground,
    this.initialReference,
  });

  static Future<List<ProjectionSlide>?> show({
    required BuildContext context,
    required BibleService bibleService,
    required BackgroundSpec defaultBackground,
    String? initialReference,
  }) {
    return showDialog<List<ProjectionSlide>>(
      context: context,
      builder: (ctx) => InsertScriptureDialog(
        bibleService: bibleService,
        defaultBackground: defaultBackground,
        initialReference: initialReference,
      ),
    );
  }

  @override
  State<InsertScriptureDialog> createState() => _InsertScriptureDialogState();
}

class _InsertScriptureDialogState extends State<InsertScriptureDialog> {
  late final TextEditingController _refController;
  String? _selectedTranslation;
  bool _splitLongPassages = false;
  bool _isLoading = false;
  List<BibleVerseItem> _previewVerses = const [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _refController = TextEditingController(text: widget.initialReference ?? '');
    final installed = widget.bibleService.installedVersions;
    if (installed.isNotEmpty) {
      _selectedTranslation = installed.first.abbreviation;
    }
    if (_refController.text.trim().isNotEmpty) {
      _lookupPreview(_refController.text.trim());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _refController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _previewVerses = const [];
        _isLoading = false;
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 220),
      () => _lookupPreview(trimmed),
    );
  }

  Future<void> _lookupPreview(String reference) async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final verses = await widget.bibleService.queryReference(
        reference,
        versionAbbr: _selectedTranslation,
      );
      if (!mounted) return;
      setState(() {
        _previewVerses = verses;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _previewVerses = const [];
        _isLoading = false;
      });
    }
  }

  Future<void> _handleInsert() async {
    final ref = _refController.text.trim();
    if (ref.isEmpty) return;

    final slides = await SermonNotesParser.createScriptureSlides(
      reference: ref,
      bibleService: widget.bibleService,
      defaultBackground: widget.defaultBackground,
      translationAbbr: _selectedTranslation,
      maxVersesPerSlide: _splitLongPassages ? 3 : 0,
    );
    if (!mounted) return;
    Navigator.of(context).pop(slides);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final installed = widget.bibleService.installedVersions;
    final slideEstimate = _splitLongPassages && _previewVerses.length > 3
        ? (_previewVerses.length / 3).ceil()
        : 1;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
        child: StudioDialogFrame(
          title: 'Insert Scripture Slide',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Enter a reference (e.g. John 3:16, Rom 8:28, Psalm 23:1-6):',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _refController,
                      autofocus: true,
                      style: TextStyle(fontSize: 13, color: colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. Rom 8:28',
                        prefixIcon: const Icon(
                          Icons.menu_book_rounded,
                          size: 18,
                        ),
                        filled: true,
                        fillColor: colors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(6),
                          borderSide: BorderSide(color: colors.borderLight),
                        ),
                        isDense: true,
                      ),
                      onChanged: _onQueryChanged,
                      onSubmitted: (_) => _handleInsert(),
                    ),
                  ),
                  if (installed.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: StudioDropdown<String>(
                        value: _selectedTranslation,
                        hint: const Text('Translation'),
                        items: [
                          for (final v in installed)
                            DropdownMenuItem(
                              value: v.abbreviation,
                              child: Text(
                                v.abbreviation,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (val) {
                          setState(() => _selectedTranslation = val);
                          final ref = _refController.text.trim();
                          if (ref.isNotEmpty) _lookupPreview(ref);
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: colors.lime,
                title: Text(
                  'Split long passages (max 3 verses per slide)',
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                ),
                value: _splitLongPassages,
                onChanged: (val) =>
                    setState(() => _splitLongPassages = val ?? false),
              ),
              const SizedBox(height: 6),
              // Live verse preview card
              Container(
                constraints: const BoxConstraints(
                  minHeight: 88,
                  maxHeight: 180,
                ),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderLight),
                ),
                child: _isLoading
                    ? const Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _previewVerses.isEmpty
                    ? Center(
                        child: Text(
                          _refController.text.trim().isEmpty
                              ? 'Type a Bible reference to preview verse text.'
                              : 'No matching verses found offline (will insert placeholder).',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  _previewVerses.length == 1
                                      ? '${_previewVerses.first.bookName} ${_previewVerses.first.chapter}:${_previewVerses.first.verse}'
                                      : '${_previewVerses.first.bookName} ${_previewVerses.first.chapter}:${_previewVerses.first.verse}-${_previewVerses.last.verse}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: colors.lime,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '$slideEstimate ${slideEstimate == 1 ? 'slide' : 'slides'}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _previewVerses.map((v) => v.text).join(' '),
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textPrimary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  StudioButton(
                    label: 'Cancel',
                    dense: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  StudioButton(
                    label: slideEstimate > 1
                        ? 'Insert $slideEstimate Slides'
                        : 'Insert',
                    dense: true,
                    variant: StudioButtonVariant.primary,
                    onPressed: _handleInsert,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
