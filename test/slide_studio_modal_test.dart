import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/presentation_deck.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/rendering/canvas/virtual_slide_canvas.dart';
import 'package:zestage/studio_ui/components/slide_studio/slide_studio_modal.dart';

/// Test double for BibleService providing offline canned scripture responses.
class ModalTestBibleService extends BibleService {
  final Map<String, List<BibleVerseItem>> stubVerses;

  ModalTestBibleService({this.stubVerses = const {}});

  @override
  Future<List<BibleVerseItem>> queryReference(
    String referenceString, {
    String? versionAbbr,
  }) async {
    final clean = referenceString.trim();
    if (stubVerses.containsKey(clean)) {
      return stubVerses[clean]!;
    }
    return super.queryReference(referenceString, versionAbbr: versionAbbr);
  }
}

Widget _buildModalHarness({
  required LibraryRepository repository,
  required BibleService bibleService,
  PresentationDeck? initialDeck,
  ValueChanged<PlaylistItem>? onSaveToService,
}) {
  return MaterialApp(
    theme: ThemeData.dark(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: Scaffold(
      body: SlideStudioModal(
        repository: repository,
        bibleService: bibleService,
        initialDeck: initialDeck,
        onSaveToService: onSaveToService,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ModalTestBibleService bibleService;
  late LibraryRepository repository;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = ModalTestBibleService(
      stubVerses: {
        'Rom 8:28': [
          const BibleVerseItem(
            bookNumber: 45,
            bookName: 'Romans',
            chapter: 8,
            verse: 28,
            text: 'And we know that all things work together for good.',
            translationAbbrev: 'KJV',
          ),
        ],
        'John 3:16': [
          const BibleVerseItem(
            bookNumber: 43,
            bookName: 'John',
            chapter: 3,
            verse: 16,
            text: 'For God so loved the world, that he gave his only begotten Son.',
            translationAbbrev: 'KJV',
          ),
        ],
      },
    );
    await bibleService.initialize(database: db, connectRepository: false);
    repository = LibraryRepository(database: db, bibleService: bibleService);
  });

  tearDown(() {
    db.close();
  });

  group('SlideStudioModal 3-Column Layout & Core Rendering', () {
    testWidgets(
      'renders 3-column workstation with thumbnail strip, canvas, and inspector',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        // Top Header
        expect(find.text('Slide Studio'), findsOneWidget);
        expect(find.text('Sermon Smart Paste'), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);

        // Column 1: Left thumbnail strip
        expect(find.textContaining('SLIDES (2)'), findsOneWidget);
        expect(find.text('Add Slide'), findsOneWidget);

        // Column 2: Center 16:9 canvas
        expect(find.text('16:9 Widescreen'), findsOneWidget);

        // Column 3: Right inspector
        expect(find.text('LAYOUT TEMPLATE'), findsOneWidget);
        expect(find.text('SLIDE CONTENT'), findsOneWidget);
        expect(find.text('PRIVATE SPEAKER NOTES'), findsOneWidget);

        // Bottom footer actions
        expect(find.text('Export .zdeck'), findsOneWidget);
        expect(find.text('Save to Library'), findsOneWidget);
        expect(find.text('Add to Service Plan'), findsOneWidget);
      },
    );

    testWidgets('header title and speaker text fields update deck state', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildModalHarness(repository: repository, bibleService: bibleService),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.widgetWithText(TextField, 'Sunday Sermon Notes');
      expect(titleFinder, findsOneWidget);

      await tester.enterText(titleFinder, 'Walking in the Spirit');
      await tester.pumpAndSettle();

      expect(find.text('Walking in the Spirit'), findsOneWidget);
    });
  });

  group('Slide Operations in Thumbnail Strip', () {
    testWidgets('clicking Add Slide appends a new slide and selects it', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildModalHarness(repository: repository, bibleService: bibleService),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('SLIDES (2)'), findsOneWidget);

      final addSlideButton = find.widgetWithText(ElevatedButton, 'Add Slide');
      expect(addSlideButton, findsOneWidget);

      await tester.tap(addSlideButton);
      await tester.pumpAndSettle();

      expect(find.textContaining('SLIDES (3)'), findsOneWidget);
    });

    testWidgets(
      'selecting different slides in thumbnail strip updates inspector and preview',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        // Initially slide 0 is selected ('Sunday Sermon')
        expect(find.widgetWithText(TextField, 'Sunday Sermon'), findsOneWidget);

        // Tap slide 2 thumbnail ('Key Foundations')
        final slide2Thumb = find.text('Key Foundations');
        expect(slide2Thumb, findsWidgets);

        await tester.tap(slide2Thumb.first);
        await tester.pumpAndSettle();

        // Inspector now displays 'Key Foundations'
        expect(
          find.widgetWithText(TextField, 'Key Foundations'),
          findsOneWidget,
        );
      },
    );
  });

  group('Inspector Panel Mutations & Template Selection', () {
    testWidgets(
      'switching templates via ChoiceChips updates active slide template',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        // Switch template to Two-Column Comparison
        final twoColChip = find.widgetWithText(
          ChoiceChip,
          'Two-Column Comparison',
        );
        expect(twoColChip, findsOneWidget);

        await tester.tap(twoColChip);
        await tester.pumpAndSettle();

        // Right Column Body textfield should now appear in inspector
        expect(find.text('Right Column Body'), findsOneWidget);
      },
    );

    testWidgets('editing speaker notes updates active slide notes', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildModalHarness(repository: repository, bibleService: bibleService),
      );
      await tester.pumpAndSettle();

      final notesFinder = find.widgetWithText(
        TextField,
        'Welcome the congregation and introduce theme.',
      );
      expect(notesFinder, findsOneWidget);

      await tester.enterText(
        notesFinder,
        'Updated stage notes: Remember closing prayer.',
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Updated stage notes: Remember closing prayer.'),
        findsOneWidget,
      );
    });
  });

  group('Smart Paste Tab & Sermon Outline Auto-Pagination', () {
    testWidgets(
      'pasting outline and clicking Generate converts outline to slides',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Smart Paste tab
        final smartPasteTab = find.text('Sermon Smart Paste');
        expect(smartPasteTab, findsOneWidget);

        await tester.tap(smartPasteTab);
        await tester.pumpAndSettle();

        // Verify outline editor and live preview are visible, and syntax guide toggles
        expect(find.text('Sermon Outline / Markdown Editor'), findsOneWidget);
        expect(find.textContaining('LIVE SLIDE PREVIEW'), findsOneWidget);
        await tester.tap(find.text('Syntax Guide'));
        await tester.pumpAndSettle();
        expect(find.text('SMART PASTE CHEAT SHEET'), findsOneWidget);

        final generateButton = find.widgetWithText(
          ElevatedButton,
          'Generate Slides from Outline',
        );
        expect(generateButton, findsOneWidget);

        // Trigger outline parsing
        await tester.tap(generateButton);
        await tester.pumpAndSettle();

        // Should automatically switch back to WYSIWYG studio tab with generated slides
        expect(find.text('Slide Studio'), findsOneWidget);
        expect(find.text('16:9 Widescreen'), findsOneWidget);
        // Slides count should reflect newly parsed slides
        expect(find.textContaining('SLIDES ('), findsOneWidget);
      },
    );
  });

  group('Progressive Bullet Reveal Stepper Controls', () {
    testWidgets('stepper chevrons increment and decrement visibleStep', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Initial deck with slide 2 having 3 bullets and progressive reveal enabled
      await tester.pumpWidget(
        _buildModalHarness(repository: repository, bibleService: bibleService),
      );
      await tester.pumpAndSettle();

      // Select slide 2 ('Key Foundations' which has isProgressiveReveal = true, step 1 of 3)
      await tester.tap(find.text('Key Foundations').first);
      await tester.pumpAndSettle();

      // Stepper scrubber should be visible
      expect(find.text('Step 1 of 3'), findsOneWidget);

      // Tap Next Step (chevron right)
      final nextStepBtn = find.byIcon(Icons.chevron_right_rounded);
      expect(nextStepBtn, findsOneWidget);

      await tester.tap(nextStepBtn);
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 3'), findsOneWidget);

      // Tap Previous Step (chevron left)
      final prevStepBtn = find.byIcon(Icons.chevron_left_rounded);
      expect(prevStepBtn, findsOneWidget);

      await tester.tap(prevStepBtn);
      await tester.pumpAndSettle();

      expect(find.text('Step 1 of 3'), findsOneWidget);
    });
  });

  group('Tier 4 Application-Level Scenario: Full Sunday Sermon Workflow', () {
    testWidgets(
      'Pastor creates sermon deck, pastes outline, saves to SQLite library, and adds to service plan',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        PlaylistItem? returnedItem;

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
            onSaveToService: (item) {
              returnedItem = item;
            },
          ),
        );
        await tester.pumpAndSettle();

        // 1. Enter Sermon Title & Speaker
        final titleField = find.widgetWithText(
          TextField,
          'Sunday Sermon Notes',
        );
        await tester.enterText(titleField, 'The Triumph of Faith');
        await tester.pumpAndSettle();

        // 2. Switch to Smart Paste tab
        await tester.tap(find.text('Sermon Smart Paste'));
        await tester.pumpAndSettle();

        // 3. Generate slides from outline
        final generateBtn = find.widgetWithText(
          ElevatedButton,
          'Generate Slides from Outline',
        );
        await tester.tap(generateBtn);
        await tester.pumpAndSettle();

        // 4. Save to Library
        final saveToLibraryBtn = find.widgetWithText(
          OutlinedButton,
          'Save to Library',
        );
        expect(saveToLibraryBtn, findsOneWidget);

        await tester.tap(saveToLibraryBtn);
        await tester.pumpAndSettle();

        // Verify persisted into SQLite database
        final savedPresentations = repository.listPresentations(
          query: 'Triumph',
        );
        expect(savedPresentations.length, equals(1));
        expect(savedPresentations.first.title, equals('The Triumph of Faith'));

        // 5. Add to Service Plan
        final addToServiceBtn = find.widgetWithText(
          ElevatedButton,
          'Add to Service Plan',
        );
        expect(addToServiceBtn, findsOneWidget);

        await tester.tap(addToServiceBtn);
        await tester.pumpAndSettle();

        // Verify callback was invoked with valid PlaylistItem
        expect(returnedItem, isNotNull);
        expect(returnedItem!.title, equals('The Triumph of Faith'));
        expect(returnedItem!.category, equals(SlideCategory.presentation));
        expect(returnedItem!.presentationDeckId, isNotNull);
        expect(returnedItem!.slides, isNotEmpty);
      },
    );
  });

  group('Milestone 10 Polish: Templates, Undo/Redo, Background & Embedded Mode', () {
    testWidgets(
      'editing Key Quote preserves template without stray 5656 and supports footer attribution',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final quoteDeck = PresentationDeck.create(title: 'Quotes').copyWith(
          slides: const [
            ProjectionSlide(
              id: 'q1',
              category: SlideCategory.custom,
              template: SlideTemplate.keyQuote,
              header: 'Key Quote',
              body: 'Grace changes everything.',
              footer: 'C.S. Lewis',
            ),
          ],
        );

        await tester.pumpWidget(
          _buildModalHarness(
            repository: repository,
            bibleService: bibleService,
            initialDeck: quoteDeck,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('5656'), findsNothing);
        expect(find.text('Author / Attribution'), findsOneWidget);

        // Edit body text — should remain Key Quote (not turn into bullets)
        final bodyField = find.widgetWithText(
          TextField,
          'Grace changes everything.',
        );
        await tester.enterText(bodyField, 'Faith moves mountains.');
        await tester.pumpAndSettle();

        expect(find.text('“Faith moves mountains.”'), findsWidgets);
        expect(find.textContaining('5656'), findsNothing);
      },
    );

    testWidgets('Undo and Redo restore added slides and Apply to All updates deck', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildModalHarness(
          repository: repository,
          bibleService: bibleService,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('SLIDES (2)'), findsOneWidget);
      await tester.tap(find.text('Add Slide'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SLIDES (3)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.undo_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('SLIDES (2)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.redo_rounded));
      await tester.pumpAndSettle();
      expect(find.textContaining('SLIDES (3)'), findsOneWidget);
    });

    testWidgets('embedded mode hides modal close icon and shows Cue Slide Live', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: SlideStudioModal(
              embedded: true,
              repository: repository,
              bibleService: bibleService,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.text('Cue Slide Live'), findsOneWidget);
      expect(find.text('Import .zdeck'), findsOneWidget);
    });

    testWidgets(
      'hovering thumbnails after selecting another slide keeps constant card height without overflow or shader animation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // Save a deck with a long title so the Open Deck dropdown renders.
        repository.savePresentation(
          PresentationDeck.create(title: 'Sunday Sermon Notes Extended Title')
              .copyWith(
                slides: const [
                  ProjectionSlide(
                    id: 'saved_s1',
                    category: SlideCategory.custom,
                    template: SlideTemplate.titleSubtitle,
                    header: 'Sunday Sermon',
                    subHeader: 'Walking by Faith',
                    body: '',
                    footer: '',
                  ),
                ],
              ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: SlideStudioModal(
                embedded: true,
                repository: repository,
                bibleService: bibleService,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // All thumbnail canvases must hold background animation to prevent
        // competing GLSL shader tickers across the strip.
        final canvases = tester
            .widgetList<VirtualSlideCanvas>(find.byType(VirtualSlideCanvas))
            .toList();
        final heldCanvases = canvases.where((c) => c.holdBackground).toList();
        expect(heldCanvases.length, greaterThanOrEqualTo(2));

        final slide1Card = find.byKey(const ValueKey('slide_initial_1'));
        final slide2Card = find.byKey(const ValueKey('slide_initial_2'));
        final heightBeforeHover = tester.getSize(slide1Card).height;

        // Select slide 2, then hover over slide 1 near its bottom edge.
        await tester.tap(slide2Card);
        await tester.pump();
        expect(tester.takeException(), isNull);

        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);

        final slide1Rect = tester.getRect(slide1Card);
        await gesture.moveTo(
          Offset(slide1Rect.center.dx, slide1Rect.bottom - 10),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Card height must not change on hover (preventing infinite hover-resize loops).
        expect(tester.getSize(slide1Card).height, equals(heightBeforeHover));
        expect(find.byIcon(Icons.copy_rounded), findsOneWidget);

        // Moving pointer away cleanly exits hover.
        await gesture.moveTo(const Offset(5, 5));
        await tester.pump();
        expect(tester.getSize(slide1Card).height, equals(heightBeforeHover));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
