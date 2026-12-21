import 'package:cue_editor/cue_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shiftSpansForTextEdit', () {
    const baseSpan = CueTextSpan(
      id: 's1',
      start: 6,
      end: 11,
      emphases: {CueEmphasis.bold},
    );

    test('shifts span right when text is inserted before it', () {
      final result = shiftSpansForTextEdit(
        oldText: 'Hello world!',
        newText: 'Oh Hello world!',
        spans: const [baseSpan],
      );
      expect(result, hasLength(1));
      expect(result.first.start, 9);
      expect(result.first.end, 14);
      expect('Oh Hello world!'.substring(9, 14), 'world');
    });

    test('expands span when text is inserted strictly inside it', () {
      final result = shiftSpansForTextEdit(
        oldText: 'Hello world!',
        newText: 'Hello woXXrld!',
        spans: const [baseSpan],
      );
      expect(result, hasLength(1));
      expect(result.first.start, 6);
      expect(result.first.end, 13);
      expect('Hello woXXrld!'.substring(6, 13), 'woXXrld');
    });

    test('keeps span unchanged when text is inserted after it', () {
      final result = shiftSpansForTextEdit(
        oldText: 'Hello world!',
        newText: 'Hello world! Today',
        spans: const [baseSpan],
      );
      expect(result, hasLength(1));
      expect(result.first.start, 6);
      expect(result.first.end, 11);
    });

    test('shrinks span on partial leading overlap deletion', () {
      final result = shiftSpansForTextEdit(
        oldText: 'Hello world',
        newText: 'Helrld',
        spans: const [baseSpan],
      );
      expect(result, hasLength(1));
      expect(result.first.start, 3);
      expect(result.first.end, 6);
      expect('Helrld'.substring(3, 6), 'rld');
    });

    test('drops span when its entire range is deleted', () {
      final result = shiftSpansForTextEdit(
        oldText: 'Hello world!',
        newText: 'Hello !',
        spans: const [baseSpan],
      );
      expect(result, isEmpty);
    });
  });

  group('CueDocument JSON & segment resolution', () {
    test('round-trips CueDocument through JSON', () {
      const doc = CueDocument(
        id: 'doc_1',
        title: 'Amazing Grace',
        blocks: [
          CueBlock(
            id: 'b1',
            label: 'Verse 1',
            text: 'Amazing grace',
            readOnly: true,
            metadata: {'verseNumber': 1},
            spans: [
              CueTextSpan(
                id: 'sp1',
                start: 0,
                end: 7,
                emphases: {CueEmphasis.bold, CueEmphasis.markerHighlight},
                highlightColorArgb: 0xFFFACC15,
              ),
            ],
          ),
        ],
      );

      final decoded = CueDocument.fromJson(doc.toJson());
      expect(decoded.id, 'doc_1');
      expect(decoded.title, 'Amazing Grace');
      expect(decoded.blocks, hasLength(1));
      expect(decoded.blocks.first.readOnly, isTrue);
      expect(decoded.blocks.first.metadata['verseNumber'], 1);
      expect(decoded.blocks.first.spans.first, doc.blocks.first.spans.first);
    });

    test('resolveCueTextSegments dims unselected text in spotlight mode', () {
      final segments = resolveCueTextSegments(
        'For God so loved',
        const [
          CueTextSpan(
            id: 'spot',
            start: 4,
            end: 7,
            emphases: {CueEmphasis.spotlightDim},
          ),
        ],
      );
      expect(segments.map((s) => s.text).toList(), ['For ', 'God', ' so loved']);
      expect(segments[0].isDimmedBySpotlight, isTrue);
      expect(segments[1].isDimmedBySpotlight, isFalse);
      expect(segments[2].isDimmedBySpotlight, isTrue);
    });
  });

  group('CueEditor widget integration', () {
    testWidgets('1-click edits with span shift, toolbar formats, header click cues',
        (tester) async {
      CueBlock? cuedBlock;
      CueBlock? editedBlock;

      final controller = CueEditorController(
        initialDocument: const CueDocument(
          id: 'song_1',
          title: 'Test Song',
          blocks: [
            CueBlock(
              id: 'b1',
              label: 'Verse 1',
              text: 'Hello world',
              spans: [
                CueTextSpan(
                  id: 's1',
                  start: 6,
                  end: 11,
                  emphases: {CueEmphasis.bold},
                ),
              ],
            ),
            CueBlock(
              id: 'b2',
              label: 'Chorus',
              text: 'Second stanza',
            ),
          ],
        ),
        onBlockCued: (_, block) => cuedBlock = block,
        onBlockTextChanged: (_, block) => editedBlock = block,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CueEditor(controller: controller),
          ),
        ),
      );

      // 1-click edit on Verse 1 shifts the existing bold span on "world".
      final firstField = find.byType(TextField).first;
      await tester.tap(firstField);
      await tester.pump();
      await tester.enterText(firstField, 'Say Hello world');
      await tester.pump();

      expect(editedBlock, isNotNull);
      expect(editedBlock!.text, 'Say Hello world');
      expect(editedBlock!.spans.first.start, 10);
      expect(editedBlock!.spans.first.end, 15);
      expect(editedBlock!.text.substring(10, 15), 'world');

      // Select "Say" and apply Highlight from unified CueEditorToolbar.
      controller.runtimeFor('b1').textController.selection =
          const TextSelection(baseOffset: 0, extentOffset: 3);
      await tester.pump();

      await tester.tap(find.text('Highlight'));
      await tester.pump();

      expect(
        controller.blockById('b1')!.spans.any(
          (s) =>
              s.start == 0 &&
              s.end == 3 &&
              s.emphases.contains(CueEmphasis.markerHighlight),
        ),
        isTrue,
      );

      // Open custom Text Color picker dialog, enter hex #00FF88, and apply.
      final pickerIcons = find.byIcon(Icons.color_lens_outlined);
      expect(pickerIcons, findsNWidgets(2));
      await tester.tap(pickerIcons.last);
      await tester.pumpAndSettle();

      expect(find.text('Text Color'), findsWidgets);
      expect(find.byType(CueColorWheel), findsOneWidget);
      expect(find.text('Eyedropper'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '00FF88');
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(
        controller.blockById('b1')!.spans.any(
          (s) =>
              s.start == 0 &&
              s.end == 3 &&
              s.emphases.contains(CueEmphasis.textColor) &&
              s.foregroundColorArgb == 0xFF00FF88,
        ),
        isTrue,
      );

      // Single-click Chorus header sends it On Air immediately.
      await tester.tap(find.text('Chorus'));
      await tester.pumpAndSettle();

      expect(cuedBlock?.id, 'b2');
      expect(controller.liveBlockId, 'b2');
    });

    testWidgets('guarded readOnly block requires onBeforeUnlockEdit confirmation',
        (tester) async {
      var allowUnlock = false;
      var guardCalls = 0;

      final controller = CueEditorController(
        initialDocument: const CueDocument(
          id: 'bible_1',
          title: 'John 3:16',
          blocks: [
            CueBlock(
              id: 'jn316',
              label: 'John 3:16',
              text: 'For God so loved the world',
              readOnly: true,
            ),
          ],
        ),
        onBeforeUnlockEdit: (_) async {
          guardCalls++;
          return allowUnlock;
        },
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CueEditor(controller: controller),
          ),
        ),
      );

      expect(controller.isBlockReadOnly('jn316'), isTrue);

      // First attempt denied -> stays readOnly.
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(guardCalls, 1);
      expect(controller.isBlockReadOnly('jn316'), isTrue);

      // Second attempt approved -> unlocks.
      allowUnlock = true;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(guardCalls, 2);
      expect(controller.isBlockReadOnly('jn316'), isFalse);
      expect(find.text('Cue Edited'), findsOneWidget);
    });

    testWidgets('CueColorPickerDialog supports wheel, eyedropper callback, and reset',
        (tester) async {
      CueColorPickerResult? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await CueColorPickerDialog.show(
                    context,
                    initialColor: const Color(0xFFFACC15),
                    title: 'Stage Accent',
                    allowClear: true,
                    onPickScreenColor: (_) async => const Color(0xFF123456),
                  );
                },
                child: const Text('Pick'),
              ),
            ),
          ),
        ),
      );

      // Eyedropper callback path
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eyedropper'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(picked?.color?.toARGB32(), 0xFF123456);
      expect(picked?.cleared, isFalse);

      // Reset path
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(picked?.cleared, isTrue);
    });

    testWidgets('addBlockOptions renders strip and CueEditorController.addBlock appends',
        (tester) async {
      CueBlockOption? tappedOption;
      CueBlock? addedBlock;

      final controller = CueEditorController(
        initialDocument: const CueDocument(
          id: 'song_add',
          title: 'Add Demo',
          blocks: [
            CueBlock(id: 'v1', label: 'Verse 1', text: 'First verse'),
          ],
        ),
        onBlockAdded: (_, block) => addedBlock = block,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CueEditor(
              controller: controller,
              addBlockLabel: 'Add Stanza',
              addBlockOptions: const [
                CueBlockOption(id: 'V', label: 'Verse'),
                CueBlockOption(id: 'C', label: 'Chorus'),
              ],
              onAddBlockOption: (opt) {
                tappedOption = opt;
                controller.addBlock(
                  const CueBlock(id: 'c1', label: 'Chorus', text: ''),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('Add Stanza'), findsOneWidget);
      await tester.tap(find.text('+ Chorus'));
      await tester.pump();

      expect(tappedOption?.id, 'C');
      expect(addedBlock?.id, 'c1');
      expect(controller.blocks, hasLength(2));
      expect(find.text('Chorus'), findsOneWidget);
    });
  });
}
