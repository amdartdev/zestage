import 'package:material_ui/material_ui.dart';

import '../controller/cue_editor_controller.dart';
import '../model/cue_document.dart';
import 'cue_color_picker.dart';
import 'cue_editor_primitives.dart';
import 'cue_editor_theme.dart';

/// Unified WYSIWYG formatting toolbar for `cue_editor`.
///
/// Listens to [controller] and dispatches formatting commands (`Bold`, `Italic`,
/// `Underline`, `Strikethrough`, customizable `Highlight` & `Text Color` via
/// [CueColorPickerDialog], `Spotlight Dim`, and `Clear`) without injecting
/// buttons inside individual cue block widgets. Wrapped in [TextFieldTapRegion]
/// so clicking any control preserves the active text selection.
class CueEditorToolbar extends StatefulWidget {
  const CueEditorToolbar({
    super.key,
    required this.controller,
    this.theme,
    this.showShortcutHints = true,
    this.leading = const [],
    this.trailing = const [],
    this.colorPresets = CueColorPicker.defaultPresets,
    this.onPickScreenColor,
  });

  final CueEditorController controller;
  final CueEditorTheme? theme;
  final bool showShortcutHints;
  final List<Widget> leading;
  final List<Widget> trailing;
  final List<Color> colorPresets;
  final Future<Color?> Function(BuildContext context)? onPickScreenColor;

  @override
  State<CueEditorToolbar> createState() => _CueEditorToolbarState();
}

class _CueEditorToolbarState extends State<CueEditorToolbar> {
  int? _preferredHighlightArgb;
  int? _preferredTextColorArgb;

  Future<void> _openHighlightColorPicker(
    BuildContext context,
    CueEditorTheme theme,
    int currentArgb,
  ) async {
    final result = await CueColorPickerDialog.show(
      context,
      initialColor: Color(currentArgb),
      title: 'Highlight Color',
      theme: theme,
      presets: widget.colorPresets,
      allowClear: true,
      onPickScreenColor: widget.onPickScreenColor,
    );
    if (result == null || !mounted) return;
    if (result.cleared) {
      widget.controller.setHighlightColor(null);
      return;
    }
    if (result.color != null) {
      final argb = result.color!.toARGB32();
      setState(() => _preferredHighlightArgb = argb);
      widget.controller.setHighlightColor(argb);
    }
  }

  Future<void> _openTextColorPicker(
    BuildContext context,
    CueEditorTheme theme,
    int currentArgb,
  ) async {
    final result = await CueColorPickerDialog.show(
      context,
      initialColor: Color(currentArgb),
      title: 'Text Color',
      theme: theme,
      presets: widget.colorPresets,
      allowClear: true,
      onPickScreenColor: widget.onPickScreenColor,
    );
    if (result == null || !mounted) return;
    if (result.cleared) {
      widget.controller.setTextColor(null);
      return;
    }
    if (result.color != null) {
      final argb = result.color!.toARGB32();
      setState(() => _preferredTextColorArgb = argb);
      widget.controller.setTextColor(argb);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedTheme = widget.theme ?? CueEditorTheme.of(context);
    final controller = widget.controller;

    return TextFieldTapRegion(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final hasSelection = controller.hasSelection;
          final canClear = controller.hasAnySpansOnTargetBlock;
          final selectionHighlightArgb = controller.selectionHighlightColorArgb;
          final selectionTextArgb = controller.selectionTextColorArgb;

          final activeHighlightArgb =
              selectionHighlightArgb ??
              _preferredHighlightArgb ??
              resolvedTheme.highlightGoldArgb;
          final activeTextArgb =
              selectionTextArgb ??
              _preferredTextColorArgb ??
              resolvedTheme.textGoldArgb;

          final isHighlightActive = controller.isEmphasisActive(
            CueEmphasis.markerHighlight,
          );
          final isTextColorActive = controller.isEmphasisActive(
            CueEmphasis.textColor,
          );

          return Wrap(
            spacing: resolvedTheme.spacingSm,
            runSpacing: resolvedTheme.spacingSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...widget.leading,
              CueToolbarGroup(
                theme: resolvedTheme,
                children: [
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'B',
                    tooltip: 'Bold selected text',
                    active: controller.isEmphasisActive(CueEmphasis.bold),
                    onPressed: hasSelection
                        ? () => controller.toggleEmphasis(CueEmphasis.bold)
                        : null,
                  ),
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'I',
                    tooltip: 'Italicize selected text',
                    active: controller.isEmphasisActive(CueEmphasis.italic),
                    onPressed: hasSelection
                        ? () => controller.toggleEmphasis(CueEmphasis.italic)
                        : null,
                  ),
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'U',
                    tooltip: 'Underline selected text',
                    active: controller.isEmphasisActive(CueEmphasis.underline),
                    onPressed: hasSelection
                        ? () => controller.toggleEmphasis(CueEmphasis.underline)
                        : null,
                  ),
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'S',
                    tooltip: 'Strikethrough selected text',
                    active: controller.isEmphasisActive(
                      CueEmphasis.strikethrough,
                    ),
                    onPressed: hasSelection
                        ? () => controller.toggleEmphasis(
                            CueEmphasis.strikethrough,
                          )
                        : null,
                  ),
                ],
              ),
              CueToolbarGroup(
                theme: resolvedTheme,
                children: [
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'Highlight',
                    swatchColor: Color(activeHighlightArgb),
                    shortcutHint: widget.showShortcutHints ? '1' : null,
                    tooltip: 'Toggle highlight on selected text',
                    active: isHighlightActive,
                    onPressed: hasSelection
                        ? () => controller.setHighlightColor(
                            isHighlightActive ? null : activeHighlightArgb,
                          )
                        : null,
                  ),
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: '',
                    icon: Icons.color_lens_outlined,
                    tooltip: 'Pick custom highlight color (wheel & eyedropper)',
                    onPressed: hasSelection
                        ? () => _openHighlightColorPicker(
                            context,
                            resolvedTheme,
                            activeHighlightArgb,
                          )
                        : null,
                  ),
                ],
              ),
              CueToolbarGroup(
                theme: resolvedTheme,
                children: [
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'Text Color',
                    swatchColor: Color(activeTextArgb),
                    shortcutHint: widget.showShortcutHints ? '2' : null,
                    tooltip: 'Toggle text color on selected text',
                    active: isTextColorActive,
                    onPressed: hasSelection
                        ? () => controller.setTextColor(
                            isTextColorActive ? null : activeTextArgb,
                          )
                        : null,
                  ),
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: '',
                    icon: Icons.color_lens_outlined,
                    tooltip: 'Pick custom text color (wheel & eyedropper)',
                    onPressed: hasSelection
                        ? () => _openTextColorPicker(
                            context,
                            resolvedTheme,
                            activeTextArgb,
                          )
                        : null,
                  ),
                ],
              ),
              CueToolbarGroup(
                theme: resolvedTheme,
                children: [
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'Spotlight Dim',
                    icon: Icons.highlight_rounded,
                    shortcutHint: widget.showShortcutHints ? '4' : null,
                    tooltip: 'Dim unselected words to spotlight selection',
                    active: controller.isEmphasisActive(
                      CueEmphasis.spotlightDim,
                    ),
                    onPressed: hasSelection
                        ? () => controller.toggleEmphasis(
                            CueEmphasis.spotlightDim,
                          )
                        : null,
                  ),
                ],
              ),
              CueToolbarGroup(
                theme: resolvedTheme,
                children: [
                  CueToolbarButton(
                    theme: resolvedTheme,
                    label: 'Clear',
                    icon: Icons.format_clear_rounded,
                    shortcutHint: widget.showShortcutHints ? 'Esc' : null,
                    tooltip: 'Clear formatting on active block',
                    onPressed: canClear
                        ? controller.clearActiveBlockSpans
                        : null,
                  ),
                ],
              ),
              ...widget.trailing,
            ],
          );
        },
      ),
    );
  }
}
