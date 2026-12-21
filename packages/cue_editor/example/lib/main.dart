import 'package:cue_editor/cue_editor.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const CueEditorExampleApp());

class CueEditorExampleApp extends StatefulWidget {
  const CueEditorExampleApp({super.key});

  @override
  State<CueEditorExampleApp> createState() => _CueEditorExampleAppState();
}

class _CueEditorExampleAppState extends State<CueEditorExampleApp> {
  bool _darkMode = true;
  bool _grid = false;
  int _sampleIndex = 0;
  CueBlock? _liveBlock;

  late final CueEditorController _controller;

  static final CueDocument _songDoc = CueDocument(
    id: 'song_amazing_grace',
    title: 'Amazing Grace',
    blocks: [
      CueBlock(
        id: 'v1',
        label: 'Verse 1',
        text:
            'Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now am found\nWas blind, but now I see',
        spans: const [
          CueTextSpan(
            id: 'init_1',
            start: 15,
            end: 34,
            emphases: {CueEmphasis.markerHighlight},
            highlightColorArgb: 0xFFFACC15,
          ),
        ],
      ),
      const CueBlock(
        id: 'v2',
        label: 'Verse 2',
        text:
            '\'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed',
      ),
    ],
  );

  static const CueDocument _bibleDoc = CueDocument(
    id: 'bible_john_3',
    title: 'John 3:16-17 (KJV)',
    blocks: [
      CueBlock(
        id: 'jn_3_16',
        label: 'John 3:16',
        readOnly: true,
        text:
            'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
      ),
      CueBlock(
        id: 'jn_3_17',
        label: 'John 3:17',
        readOnly: true,
        text:
            'For God sent not his Son into the world to condemn the world; but that the world through him might be saved.',
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    _controller = CueEditorController(
      initialDocument: _songDoc,
      activeBlockId: _songDoc.blocks.first.id,
      liveBlockId: _songDoc.blocks.first.id,
      onBlockCued: (_, block) => setState(() => _liveBlock = block),
      onBlockTextChanged: (_, block) {
        if (_liveBlock?.id == block.id) {
          setState(() => _liveBlock = block);
        }
      },
      onBlockSpansChanged: (_, block) {
        if (_liveBlock?.id == block.id) {
          setState(() => _liveBlock = block);
        }
      },
    );
    _liveBlock = _songDoc.blocks.first;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _switchSample(int idx) {
    final doc = idx == 0 ? _songDoc : _bibleDoc;
    setState(() {
      _sampleIndex = idx;
      _liveBlock = doc.blocks.first;
    });
    _controller.setDocument(
      doc,
      activeBlockId: doc.blocks.first.id,
      liveBlockId: doc.blocks.first.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final editorTheme = _darkMode
        ? CueEditorTheme.dark()
        : CueEditorTheme.light();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _darkMode ? ThemeData.dark() : ThemeData.light(),
      home: Builder(
        builder: (context) {
          _controller.onBeforeUnlockEdit = (block) async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Edit Scripture in Cue?'),
                content: Text(
                  'You are about to edit "${block.label}" in the Cue Deck.\n\n'
                  'Changes apply to this cue only. The original Bible translation remains unchanged.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('Edit Cue'),
                  ),
                ],
              ),
            );
            return confirmed == true;
          };

          return CueEyeDropperScope(
            child: Scaffold(
            backgroundColor: editorTheme.surface,
            appBar: AppBar(
              title: Text('cue_editor · ${_controller.document.title}'),
              actions: [
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Song')),
                    ButtonSegment(value: 1, label: Text('Bible (Guarded)')),
                  ],
                  selected: {_sampleIndex},
                  onSelectionChanged: (s) => _switchSample(s.first),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: _grid ? 'List view' : 'Grid view',
                  icon: Icon(_grid ? Icons.view_agenda : Icons.grid_view),
                  onPressed: () => setState(() => _grid = !_grid),
                ),
                IconButton(
                  tooltip: 'Toggle theme',
                  icon: Icon(_darkMode ? Icons.light_mode : Icons.dark_mode),
                  onPressed: () => setState(() => _darkMode = !_darkMode),
                ),
              ],
            ),
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: CueEditor(
                      controller: _controller,
                      theme: editorTheme,
                      grid: _grid,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: _SimulatedLiveMonitor(
                      block: _liveBlock,
                      theme: editorTheme,
                    ),
                  ),
                ],
              ),
            ),
          ),
          );
        },
      ),
    );
  }
}

class _SimulatedLiveMonitor extends StatelessWidget {
  const _SimulatedLiveMonitor({required this.block, required this.theme});

  final CueBlock? block;
  final CueEditorTheme theme;

  @override
  Widget build(BuildContext context) {
    final current = block;
    final segments = current == null
        ? const <ResolvedCueSegment>[]
        : resolveCueTextSegments(current.text, current.spans);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF060913),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.live, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CueStatusPill(
                theme: theme,
                label: 'SIMULATED ON AIR',
                tone: CuePillTone.live,
                showDot: true,
              ),
              const SizedBox(width: 8),
              if (current != null)
                Text(
                  current.label,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: current == null
                  ? const Text(
                      'Click any block header to go On Air',
                      style: TextStyle(color: Colors.white54),
                    )
                  : Text.rich(
                      TextSpan(
                        children: [
                          for (final seg in segments)
                            TextSpan(
                              text: seg.text,
                              style: TextStyle(
                                fontSize: 22,
                                height: 1.45,
                                fontWeight: seg.isBold
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                fontStyle: seg.isItalic
                                    ? FontStyle.italic
                                    : FontStyle.normal,
                                color:
                                    (seg.foregroundColorArgb != null
                                            ? Color(seg.foregroundColorArgb!)
                                            : Colors.white)
                                        .withValues(
                                          alpha: seg.isDimmedBySpotlight
                                              ? 0.35
                                              : 1.0,
                                        ),
                                backgroundColor: seg.isHighlighted
                                    ? Color(
                                        seg.highlightColorArgb ?? 0xFFFACC15,
                                      ).withValues(alpha: 0.35)
                                    : null,
                                decoration: TextDecoration.combine([
                                  if (seg.isUnderlined)
                                    TextDecoration.underline,
                                  if (seg.isStrikethrough)
                                    TextDecoration.lineThrough,
                                ]),
                              ),
                            ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
