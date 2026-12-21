import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../controller/cue_editor_controller.dart';
import '../model/cue_document.dart';
import 'cue_editor_primitives.dart';
import 'cue_editor_theme.dart';

/// Text body component of `cue_editor`.
///
/// Renders each [CueBlock] as a clean, zero-layout-jump WYSIWYG card:
/// - **1-click on the block header** (or clicking its Cue button) sends it On Air.
/// - **1-click inside text** focuses the block for editing or drag-selection.
/// - Guarded `readOnly` blocks (e.g. Bible verses) allow immediate selection
///   for live highlighting, while edit attempts invoke
///   `CueEditorController.requestUnlockBlock` before unlocking text mutation.
class CueEditorView extends StatelessWidget {
  const CueEditorView({
    super.key,
    required this.controller,
    this.theme,
    this.grid = false,
    this.compact = false,
    this.textAlign = TextAlign.left,
    this.textScale = 1.0,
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
  final WidgetBuilder? emptyBuilder;
  final Widget? Function(BuildContext context, int index, CueBlock block)?
  blockSubHeaderBuilder;
  final String addBlockLabel;
  final List<CueBlockOption> addBlockOptions;
  final ValueChanged<CueBlockOption>? onAddBlockOption;

  @override
  Widget build(BuildContext context) {
    final resolvedTheme = theme ?? CueEditorTheme.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final blocks = controller.blocks;
        if (blocks.isEmpty) {
          if (emptyBuilder != null) return emptyBuilder!(context);
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No cue blocks loaded.',
                style: TextStyle(color: resolvedTheme.textMuted),
              ),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final columns = grid && constraints.maxWidth >= 360 ? 2 : 1;
            final gap = resolvedTheme.spacingSm;
            final cardWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;

            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (var index = 0; index < blocks.length; index++)
                        SizedBox(
                          width: cardWidth,
                          child: _CueBlockTile(
                            key: ValueKey(blocks[index].id),
                            controller: controller,
                            theme: resolvedTheme,
                            block: blocks[index],
                            index: index,
                            compact: compact,
                            textAlign: textAlign,
                            textScale: textScale,
                            subHeader: blockSubHeaderBuilder?.call(
                              context,
                              index,
                              blocks[index],
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (addBlockOptions.isNotEmpty && onAddBlockOption != null) ...[
                    SizedBox(height: gap),
                    _AddBlockStrip(
                      theme: resolvedTheme,
                      label: addBlockLabel,
                      options: addBlockOptions,
                      onSelected: onAddBlockOption!,
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _CueBlockTile extends StatelessWidget {
  const _CueBlockTile({
    super.key,
    required this.controller,
    required this.theme,
    required this.block,
    required this.index,
    required this.compact,
    required this.textAlign,
    required this.textScale,
    this.subHeader,
  });

  final CueEditorController controller;
  final CueEditorTheme theme;
  final CueBlock block;
  final int index;
  final bool compact;
  final TextAlign textAlign;
  final double textScale;
  final Widget? subHeader;

  bool _isEditIntentKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isMetaPressed) {
      return key == LogicalKeyboardKey.keyV || key == LogicalKeyboardKey.keyX;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.enter) {
      return true;
    }
    final char = event.character;
    return char != null && char.isNotEmpty && char.codeUnitAt(0) >= 32;
  }

  @override
  Widget build(BuildContext context) {
    final runtime = controller.runtimeFor(block.id);
    final isLive = controller.liveBlockId == block.id;
    final isActive = controller.activeBlockId == block.id;
    final isLocked = controller.isBlockReadOnly(block.id);
    final wasUnlocked = controller.isBlockUnlocked(block.id);
    final hasSelectionHere =
        controller.selectionBlockId == block.id && controller.hasSelection;

    final tone = isLive
        ? CueSurfaceTone.live
        : hasSelectionHere
        ? CueSurfaceTone.focused
        : isActive
        ? CueSurfaceTone.preview
        : CueSurfaceTone.normal;

    final blockNumber = (index + 1).toString().padLeft(2, '0');
    final bodyColor = isLive || isActive
        ? theme.textPrimary
        : theme.textSecondary;

    return CueSurfaceCard(
      theme: theme,
      tone: tone,
      padding: EdgeInsets.all(compact ? theme.spacingSm : theme.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => controller.cueBlock(index),
                    child: Wrap(
                      spacing: theme.spacingSm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          blockNumber,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isLive
                                ? theme.liveSoftText
                                : theme.textMuted,
                          ),
                        ),
                        CueStatusPill(
                          theme: theme,
                          label: block.label.isEmpty
                              ? 'Block $blockNumber'
                              : block.label,
                          tone: isLive ? CuePillTone.live : CuePillTone.neutral,
                        ),
                        if (wasUnlocked)
                          CueStatusPill(
                            theme: theme,
                            label: 'Cue Edited',
                            icon: Icons.edit_outlined,
                            tone: CuePillTone.accent,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (isLocked) ...[
                const SizedBox(width: 6),
                CueToolbarButton(
                  theme: theme,
                  label: 'Unlock',
                  icon: Icons.lock_outline_rounded,
                  tooltip: 'Unlock block to edit text',
                  onPressed: () => controller.requestUnlockBlock(block.id),
                ),
              ],
              const SizedBox(width: 8),
              if (isLive)
                CueStatusPill(
                  theme: theme,
                  label: 'On Air',
                  tone: CuePillTone.live,
                  showDot: true,
                )
              else
                CueToolbarButton(
                  theme: theme,
                  label: isActive ? 'Go Live' : 'Cue',
                  icon: Icons.play_arrow_rounded,
                  tooltip: 'Send block On Air (or click block header)',
                  onPressed: () => controller.cueBlock(index),
                ),
            ],
          ),
          if (subHeader != null) ...[
            const SizedBox(height: 6),
            subHeader!,
          ],
          const SizedBox(height: 6),
          Focus(
            skipTraversal: true,
            onKeyEvent: (node, event) {
              if (isLocked && _isEditIntentKey(event)) {
                controller.requestUnlockBlock(block.id);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: runtime.textController,
              focusNode: runtime.focusNode,
              undoController: runtime.undoController,
              readOnly: isLocked,
              maxLines: null,
              textAlign: textAlign,
              cursorColor: theme.preview,
              style: TextStyle(
                fontSize: 13 * textScale,
                height: 1.45,
                fontWeight: isLive || isActive
                    ? FontWeight.w600
                    : FontWeight.normal,
                color: bodyColor,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
                onTap: () => controller.setActiveBlockId(block.id),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddBlockStrip extends StatelessWidget {
  const _AddBlockStrip({
    required this.theme,
    required this.label,
    required this.options,
    required this.onSelected,
  });

  final CueEditorTheme theme;
  final String label;
  final List<CueBlockOption> options;
  final ValueChanged<CueBlockOption> onSelected;

  @override
  Widget build(BuildContext context) {
    return CueSurfaceCard(
      theme: theme,
      padding: EdgeInsets.symmetric(
        horizontal: theme.spacingMd,
        vertical: theme.spacingSm,
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_circle_outline_rounded, size: 15, color: theme.accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: theme.textSecondary,
                ),
              ),
            ],
          ),
          for (final option in options)
            CueToolbarGroup(
              theme: theme,
              children: [
                CueToolbarButton(
                  theme: theme,
                  label: '+ ${option.label}',
                  tooltip: option.description ?? 'Add ${option.label}',
                  onPressed: () => onSelected(option),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
