import 'package:material_ui/material_ui.dart';

import 'src/controller/cue_editor_controller.dart';
import 'src/model/cue_document.dart';
import 'src/widgets/cue_editor_theme.dart';
import 'src/widgets/cue_editor_toolbar.dart';
import 'src/widgets/cue_editor_view.dart';
import 'src/widgets/cue_eye_dropper.dart';

export 'src/controller/attributed_text_editing_controller.dart';
export 'src/controller/cue_editor_controller.dart';
export 'src/model/cue_document.dart';
export 'src/widgets/cue_color_picker.dart';
export 'src/widgets/cue_editor_primitives.dart';
export 'src/widgets/cue_editor_theme.dart';
export 'src/widgets/cue_editor_toolbar.dart';
export 'src/widgets/cue_editor_view.dart';
export 'src/widgets/cue_eye_dropper.dart';

/// Drop-in composite WYSIWYG Cue Editor combining [CueEditorToolbar] and
/// [CueEditorView] in a single reusable widget.
///
/// Hosts that need custom layouts can also mount [CueEditorToolbar] and
/// [CueEditorView] separately while sharing the same [CueEditorController].
class CueEditor extends StatelessWidget {
  const CueEditor({
    super.key,
    required this.controller,
    this.theme,
    this.grid = false,
    this.compact = false,
    this.textAlign = TextAlign.left,
    this.textScale = 1.0,
    this.showShortcutHints = true,
    this.toolbarLeading = const [],
    this.toolbarTrailing = const [],
    this.emptyBuilder,
    this.blockSubHeaderBuilder,
    this.addBlockLabel = 'Add Block',
    this.addBlockOptions = const [],
    this.onAddBlockOption,
  });

  final CueEditorController controller;
  final CueEditorTheme? theme;
  final bool grid;
  final bool compact;
  final TextAlign textAlign;
  final double textScale;
  final bool showShortcutHints;
  final List<Widget> toolbarLeading;
  final List<Widget> toolbarTrailing;
  final WidgetBuilder? emptyBuilder;
  final Widget? Function(BuildContext context, int index, CueBlock block)?
  blockSubHeaderBuilder;
  final String addBlockLabel;
  final List<CueBlockOption> addBlockOptions;
  final ValueChanged<CueBlockOption>? onAddBlockOption;

  @override
  Widget build(BuildContext context) {
    final resolvedTheme = theme ?? CueEditorTheme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CueEditorToolbar(
          controller: controller,
          theme: resolvedTheme,
          showShortcutHints: showShortcutHints,
          leading: toolbarLeading,
          trailing: toolbarTrailing,
        ),
        Divider(height: 16, color: resolvedTheme.border),
        Expanded(
          child: CueEditorView(
            controller: controller,
            theme: resolvedTheme,
            grid: grid,
            compact: compact,
            textAlign: textAlign,
            textScale: textScale,
            emptyBuilder: emptyBuilder,
            blockSubHeaderBuilder: blockSubHeaderBuilder,
            addBlockLabel: addBlockLabel,
            addBlockOptions: addBlockOptions,
            onAddBlockOption: onAddBlockOption,
          ),
        ),
      ],
    );

    if (CueEyeDropperScope.isAvailable(context)) return content;
    return CueEyeDropperScope(child: content);
  }
}
