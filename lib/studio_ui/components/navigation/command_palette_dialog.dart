import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/studio_theme.dart';
import '../common/keyboard_shortcut_tag.dart';
import '../common/studio_primitives.dart';

class StudioCommand {
  const StudioCommand(
    this.title,
    this.group,
    this.run, {
    this.shortcutHint,
  });
  final String title;
  final String group;
  final VoidCallback run;
  final String? shortcutHint;
}

class CommandPaletteDialog extends StatefulWidget {
  const CommandPaletteDialog({super.key, required this.search});

  final List<StudioCommand> Function(String query) search;

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  int _index = 0;
  String _query = '';
  final _list = ScrollController();

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _execute(StudioCommand command) => Navigator.of(context).pop(command);

  @override
  Widget build(BuildContext context) {
    final results = widget.search(_query);
    return StudioDialogFrame(
      title: 'Quick Jump',
      child: Focus(
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
          if (results.isEmpty) return KeyEventResult.ignored;
          final delta = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowUp => -1,
            LogicalKeyboardKey.arrowDown => 1,
            _ => 0,
          };
          if (delta == 0) return KeyEventResult.ignored;
          setState(
            () => _index = (_index + delta).clamp(0, results.length - 1),
          );
          if (_list.hasClients) {
            const rowHeight = 52.0;
            final top = _index * rowHeight;
            final bottom = top + rowHeight;
            final end = _list.offset + _list.position.viewportDimension;
            if (top < _list.offset || bottom > end) {
              final offset = top < _list.offset
                  ? top
                  : bottom - _list.position.viewportDimension;
              _list.jumpTo(offset.clamp(0, _list.position.maxScrollExtent));
            }
          }
          return KeyEventResult.handled;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText:
                    'Search scripture, songs, decks, workspaces, or commands',
              ),
              onChanged: (query) {
                setState(() {
                  _query = query;
                  _index = 0;
                });
                if (_list.hasClients) _list.jumpTo(0);
              },
              onSubmitted: (_) {
                if (results.isNotEmpty) _execute(results[_index]);
              },
            ),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('No matching results'))
                  : ListView.builder(
                      controller: _list,
                      itemExtent: 52,
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final command = results[index];
                        return ListTile(
                          dense: true,
                          selected: index == _index,
                          selectedTileColor: context.studioPalette.accentSoft,
                          title: Text(
                            command.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(command.group),
                          trailing:
                              command.shortcutHint != null &&
                                  command.shortcutHint!.isNotEmpty
                              ? KeyboardShortcutTag(command.shortcutHint!)
                              : null,
                          onTap: () => _execute(command),
                        );
                      },
                    ),
            ),
            const Text(
              '↑ ↓ Navigate   ·   Enter Cue or Open   ·   Esc Close',
              style: StudioTypography.telemetry,
            ),
          ],
        ),
      ),
    );
  }
}
