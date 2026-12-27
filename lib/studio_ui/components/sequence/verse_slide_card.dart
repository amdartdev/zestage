import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/studio_theme.dart';
import '../../../domain/models/projection_slide.dart';
import '../../../domain/models/song_models.dart';
import '../../../domain/models/verse_annotation.dart';
import '../../controllers/slide_formatting_controller.dart';
import '../common/cue_content.dart';
import '../common/studio_button.dart';
import '../common/studio_primitives.dart';
import '../common/studio_status_badge.dart';

/// Interactive slide card representing an individual deck slide or cue card.
/// Formatting controls live in the unified Cue Deck toolbar (not inside cards)
/// to avoid per-card layout shifts. Supports layout-aware inline editing for
/// structured Presentation Deck slides.
class VerseSlideCard extends StatelessWidget {
  final ProjectionSlide slide;
  final int slideIndex;
  final bool isSelectedInPreview;
  final bool isLiveOnAir;
  final SlideFormattingController controller;
  final VoidCallback onCue;
  final bool compact;
  final TextAlign textAlign;
  final double textScale;
  final ValueChanged<List<VerseAnnotation>>? onAnnotationsUpdated;
  final bool isEditing;
  final VoidCallback? onEditRequested;
  final VoidCallback? onCancelEdit;
  final ValueChanged<ProjectionSlide>? onSlideSaved;
  final String? editScopeHint;
  final bool isDeckSlide;

  const VerseSlideCard({
    super.key,
    required this.slide,
    required this.slideIndex,
    required this.isSelectedInPreview,
    this.isLiveOnAir = false,
    required this.controller,
    required this.onCue,
    this.compact = false,
    this.textAlign = TextAlign.left,
    this.textScale = 1,
    this.onAnnotationsUpdated,
    this.isEditing = false,
    this.onEditRequested,
    this.onCancelEdit,
    this.onSlideSaved,
    this.editScopeHint,
    this.isDeckSlide = false,
  });

  @override
  Widget build(BuildContext context) {
    final slideNumber = (slideIndex + 1).toString().padLeft(2, '0');
    final colors = context.studioColors;
    final isPresentation =
        isDeckSlide || slide.category == SlideCategory.presentation;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasActiveSelectionOnThisSlide =
            controller.selectionSlideId == slide.id &&
            controller.hasActiveSelection;

        final tone = isLiveOnAir
            ? StudioCardTone.live
            : (hasActiveSelectionOnThisSlide || isEditing)
            ? StudioCardTone.accent
            : isSelectedInPreview
            ? StudioCardTone.selected
            : StudioCardTone.normal;

        return StudioCard(
          tone: tone,
          radius: StudioRadii.lg,
          padding: EdgeInsets.all(
            compact ? StudioSpacing.sm : StudioSpacing.md,
          ),
          onTap: isEditing ? null : onCue,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: Slide #, Tag, Template pill, Edit action, Live/Cue status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: StudioSpacing.sm,
                      runSpacing: StudioSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          slideNumber,
                          style: StudioTypography.telemetry.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isLiveOnAir
                                ? colors.liveSoftText
                                : colors.textMuted,
                          ),
                        ),
                        StudioStatusBadge(
                          label: slide.category == SlideCategory.song
                              ? SongVerseItem.resolveCueLabel(
                                  stanzaTag: slide.stanzaTag,
                                  header: slide.header,
                                  slideIndex: slideIndex,
                                )
                              : (slide.stanzaTag ?? slide.header),
                          status: isLiveOnAir
                              ? StudioBadgeStatus.live
                              : StudioBadgeStatus.neutral,
                        ),
                        if (isPresentation)
                          StudioStatusBadge(
                            label: slide.template.displayName,
                            status: StudioBadgeStatus.neutral,
                          ),
                        if (isEditing)
                          const StudioStatusBadge(
                            label: 'Editing',
                            status: StudioBadgeStatus.accent,
                          )
                        else if (hasActiveSelectionOnThisSlide)
                          const StudioStatusBadge(
                            label: 'Selecting',
                            status: StudioBadgeStatus.accent,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: StudioSpacing.sm),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isEditing && onEditRequested != null) ...[
                        StudioButton(
                          label: 'Edit',
                          icon: Icons.edit_outlined,
                          dense: true,
                          variant: StudioButtonVariant.ghost,
                          tooltip: 'Edit slide layout & content inline',
                          onPressed: onEditRequested,
                        ),
                        const SizedBox(width: StudioSpacing.xs),
                      ],
                      if (isLiveOnAir)
                        const StudioStatusBadge(
                          label: 'On Air',
                          status: StudioBadgeStatus.live,
                          showDot: true,
                        )
                      else if (isSelectedInPreview)
                        const StudioStatusBadge(
                          label: 'In preview',
                          status: StudioBadgeStatus.preview,
                        )
                      else
                        StudioButton(
                          label: 'Cue',
                          icon: Icons.arrow_forward,
                          dense: true,
                          variant: StudioButtonVariant.secondary,
                          onPressed: onCue,
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),

              if (isEditing && onSlideSaved != null)
                _InlineDeckSlideEditor(
                  slide: slide,
                  editScopeHint: editScopeHint,
                  onCancel: onCancelEdit ?? () {},
                  onSave: onSlideSaved!,
                )
              else ...[
                CueChordPills(slide: slide),
                if (slide.subHeader != null &&
                    slide.subHeader!.trim().isNotEmpty) ...[
                  Text(
                    slide.subHeader!,
                    style: TextStyle(
                      fontSize: 12 * textScale,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                if (slide.bullets.isEmpty)
                  SelectableText.rich(
                    cueTextSpan(
                      slide,
                      ink: isSelectedInPreview || isLiveOnAir
                          ? colors.textPrimary
                          : colors.textSecondary,
                      fontSize: 13 * textScale,
                      weight: isSelectedInPreview || isLiveOnAir
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                    textAlign: textAlign,
                    cursorColor: colors.telemetry,
                    showCursor: false,
                    style: const TextStyle(height: 1.4),
                    onSelectionChanged: (selection, cause) {
                      if (selection.isValid &&
                          !selection.isCollapsed &&
                          selection.start != selection.end) {
                        controller.setSelection(
                          selection: selection,
                          slideId: slide.id,
                          slideIndex: slideIndex,
                          rawSlideBody: slide.body,
                          isSong: slide.category == SlideCategory.song,
                          annotations: slide.annotations,
                        );
                      } else if (controller.selectionSlideId == slide.id) {
                        controller.clearSelection();
                      }
                    },
                  ),
                if (slide.secondaryBody != null &&
                    slide.secondaryBody!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.panel,
                      borderRadius: BorderRadius.circular(StudioRadii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(StudioSpacing.sm),
                      child: Text(
                        slide.secondaryBody!,
                        style: TextStyle(
                          fontSize: 12 * textScale,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
                if (slide.bullets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (var i = 0; i < slide.bullets.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        slide.numberedBullets
                            ? '${i + 1}. ${slide.bullets[i]}'
                            : '• ${slide.bullets[i]}',
                        style: TextStyle(
                          fontSize: 12 * textScale,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _InlineDeckSlideEditor extends StatefulWidget {
  const _InlineDeckSlideEditor({
    required this.slide,
    required this.onCancel,
    required this.onSave,
    this.editScopeHint,
  });

  final ProjectionSlide slide;
  final VoidCallback onCancel;
  final ValueChanged<ProjectionSlide> onSave;
  final String? editScopeHint;

  @override
  State<_InlineDeckSlideEditor> createState() => _InlineDeckSlideEditorState();
}

class _InlineDeckSlideEditorState extends State<_InlineDeckSlideEditor> {
  late SlideTemplate _template;
  late final TextEditingController _headerController;
  late final TextEditingController _subHeaderController;
  late final TextEditingController _bodyController;
  late final TextEditingController _secondaryBodyController;
  late final TextEditingController _footerController;
  late final TextEditingController _bulletsController;

  @override
  void initState() {
    super.initState();
    _template = widget.slide.template;
    _headerController = TextEditingController(text: widget.slide.header);
    _subHeaderController = TextEditingController(
      text: widget.slide.subHeader ?? '',
    );
    _bodyController = TextEditingController(text: widget.slide.body);
    _secondaryBodyController = TextEditingController(
      text: widget.slide.secondaryBody ?? '',
    );
    _footerController = TextEditingController(text: widget.slide.footer);
    _bulletsController = TextEditingController(
      text: widget.slide.bullets.join('\n'),
    );
  }

  @override
  void dispose() {
    _headerController.dispose();
    _subHeaderController.dispose();
    _bodyController.dispose();
    _secondaryBodyController.dispose();
    _footerController.dispose();
    _bulletsController.dispose();
    super.dispose();
  }

  void _commit() {
    final nextHeader = _headerController.text.trim();
    final nextSubHeader = _subHeaderController.text.trim();
    final nextBody = _bodyController.text;
    final nextSecondary = _secondaryBodyController.text;
    final nextFooter = _footerController.text.trim();

    final usesBullets = _template == SlideTemplate.headingBullets;
    final nextBullets = usesBullets
        ? _bulletsController.text
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList()
        : const <String>[];

    final bodyChanged = nextBody != widget.slide.body;
    final updated = widget.slide.copyWith(
      template: _template,
      header: nextHeader.isEmpty ? widget.slide.header : nextHeader,
      subHeader: nextSubHeader,
      body: nextBody,
      secondaryBody: _template == SlideTemplate.twoColumn ? nextSecondary : '',
      footer: nextFooter.isEmpty ? widget.slide.footer : nextFooter,
      bullets: nextBullets,
      totalSteps: nextBullets.length,
      visibleStep: nextBullets.isNotEmpty ? nextBullets.length : 0,
      isProgressiveReveal: nextBullets.length > 1,
      annotations: bodyChanged ? const [] : widget.slide.annotations,
    );
    widget.onSave(updated);
  }

  InputDecoration _fieldDecoration(StudioPalette colors, String label) {
    return InputDecoration(
      isDense: true,
      labelText: label,
      filled: true,
      fillColor: colors.panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(StudioRadii.sm),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.studioColors;
    final headerLabel = switch (_template) {
      SlideTemplate.scriptureCallout => 'Scripture Reference',
      SlideTemplate.titleSubtitle => 'Slide Title',
      SlideTemplate.keyQuote => 'Quote Heading',
      _ => 'Slide Header',
    };
    final bodyLabel = switch (_template) {
      SlideTemplate.twoColumn => 'Left Column',
      SlideTemplate.scriptureCallout => 'Scripture Text',
      SlideTemplate.keyQuote => 'Key Quote',
      SlideTemplate.blankCanvas => 'Overlay Text (Optional)',
      _ => 'Slide Body',
    };

    return Focus(
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onCancel();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter &&
              (HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed)) {
            _commit();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Layout',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: StudioSpacing.sm),
              Expanded(
                child: StudioDropdown<SlideTemplate>(
                  value: _template,
                  isExpanded: true,
                  items: [
                    for (final t in SlideTemplate.values)
                      DropdownMenuItem(
                        value: t,
                        child: Row(
                          children: [
                            Icon(t.icon, size: 14, color: colors.textSecondary),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                t.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (next) {
                    if (next != null) setState(() => _template = next);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: StudioSpacing.sm),
          TextField(
            controller: _headerController,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
            decoration: _fieldDecoration(colors, headerLabel),
          ),
          if (_template == SlideTemplate.titleSubtitle ||
              _template == SlideTemplate.keyQuote) ...[
            const SizedBox(height: StudioSpacing.sm),
            TextField(
              controller: _subHeaderController,
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
              decoration: _fieldDecoration(
                colors,
                _template == SlideTemplate.keyQuote
                    ? 'Speaker / Attribution'
                    : 'Subtitle',
              ),
            ),
          ],
          const SizedBox(height: StudioSpacing.sm),
          if (_template == SlideTemplate.twoColumn)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _bodyController,
                    autofocus: true,
                    maxLines: null,
                    minLines: 3,
                    style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
                    decoration: _fieldDecoration(colors, 'Left Column'),
                  ),
                ),
                const SizedBox(width: StudioSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: _secondaryBodyController,
                    maxLines: null,
                    minLines: 3,
                    style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
                    decoration: _fieldDecoration(colors, 'Right Column'),
                  ),
                ),
              ],
            )
          else if (_template == SlideTemplate.headingBullets) ...[
            TextField(
              controller: _bulletsController,
              autofocus: true,
              maxLines: null,
              minLines: 3,
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
              decoration: _fieldDecoration(colors, 'Bullet Points (one per line)'),
            ),
            const SizedBox(height: StudioSpacing.sm),
            TextField(
              controller: _bodyController,
              maxLines: null,
              minLines: 1,
              style: TextStyle(fontSize: 12.5, color: colors.textPrimary),
              decoration: _fieldDecoration(colors, 'Intro / Summary (Optional)'),
            ),
          ] else
            TextField(
              controller: _bodyController,
              autofocus: true,
              maxLines: null,
              minLines: 2,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
              decoration: _fieldDecoration(colors, bodyLabel),
            ),
          if (_template == SlideTemplate.scriptureCallout) ...[
            const SizedBox(height: StudioSpacing.sm),
            TextField(
              controller: _footerController,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
              decoration: _fieldDecoration(colors, 'Translation / Citation'),
            ),
          ],
          const SizedBox(height: StudioSpacing.sm),
          Row(
            children: [
              if (widget.editScopeHint != null)
                Expanded(
                  child: Text(
                    widget.editScopeHint!,
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              else
                const Spacer(),
              StudioButton(
                label: 'Cancel',
                dense: true,
                variant: StudioButtonVariant.ghost,
                onPressed: widget.onCancel,
              ),
              const SizedBox(width: StudioSpacing.xs),
              StudioButton(
                label: 'Save',
                dense: true,
                variant: StudioButtonVariant.primary,
                onPressed: _commit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
