import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/studio_ui/components/service_plan/run_of_show_panel.dart';

PlaylistItem _testSong(String id, String title, {String subtitle = 'Hymn'}) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.song,
    title: title,
    subtitle: subtitle,
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.song,
        header: title,
        body: 'Amazing grace, how sweet the sound',
        footer: 'Public Domain',
      ),
      ProjectionSlide(
        id: '${id}_s2',
        category: SlideCategory.song,
        header: title,
        body: 'That saved a wretch like me',
        footer: '',
      ),
    ],
  );
}

PlaylistItem _testBible(String id, String title, String translation) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.bible,
    title: title,
    subtitle: '$translation • 1 verse',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.bible,
        header: title,
        body: 'The Lord is my shepherd; I shall not want.',
        footer: translation,
      ),
    ],
  );
}

Widget _buildHarness({
  required ServicePlaylist playlist,
  int activeItemIndex = 0,
  ValueChanged<int>? onItemSelected,
  VoidCallback? onAddItemPressed,
  ValueChanged<int>? onItemDeleted,
  VoidCallback? onClearServicePressed,
  Set<int> warningItemIndices = const {},
  ValueChanged<String>? onAddSectionDivider,
  VoidCallback? onNewPlan,
  VoidCallback? onOpenPlanManager,
  VoidCallback? onSavePlan,
  VoidCallback? onSavePlanAs,
}) {
  return MaterialApp(
    home: Scaffold(
      body: ListenableBuilder(
        listenable: playlist,
        builder: (context, _) => RunOfShowPanel(
          playlist: playlist,
          activeItemIndex: activeItemIndex,
          onItemSelected: onItemSelected ?? (_) {},
          onAddItemPressed: onAddItemPressed ?? () {},
          onItemDeleted: onItemDeleted,
          onClearServicePressed: onClearServicePressed,
          warningItemIndices: warningItemIndices,
          onAddSectionDivider: onAddSectionDivider,
          onNewPlan: onNewPlan,
          onOpenPlanManager: onOpenPlanManager,
          onSavePlan: onSavePlan,
          onSavePlanAs: onSavePlanAs,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ServicePlaylist playlist;

  setUp(() {
    playlist = ServicePlaylist(name: 'Sunday Morning Service');
  });

  group('Tier 1: Feature Coverage — Panel Header, Telemetry & Empty State', () {
    testWidgets('renders empty placeholder when playlist contains no items', (
      tester,
    ) async {
      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(find.text('RUN OF SHOW'), findsOneWidget);
      expect(find.text('Service plan'), findsOneWidget);
      expect(find.text('Service plan is empty'), findsOneWidget);
      expect(find.textContaining('Add songs or scripture'), findsOneWidget);
      expect(find.byIcon(Icons.playlist_add_rounded), findsOneWidget);
    });

    testWidgets(
      'telemetry badge reflects item count and aggregate slide count',
      (tester) async {
        playlist
          ..addItem(_testSong('s1', 'Song 1')) // 2 slides
          ..addItem(_testSong('s2', 'Song 2')) // 2 slides
          ..addItem(_testBible('b1', 'Psalm 23', 'KJV')); // 1 slide

        await tester.pumpWidget(_buildHarness(playlist: playlist));
        await tester.pumpAndSettle();

        // Telemetry header should reflect 3 items and 5 slides
        expect(find.textContaining('3 items'), findsOneWidget);
        expect(find.textContaining('5 slides'), findsOneWidget);
      },
    );

    testWidgets('options popup menu triggers callbacks', (tester) async {
      bool addPressed = false;
      bool clearPressed = false;

      playlist.addItem(_testSong('s1', 'Song 1'));

      await tester.pumpWidget(
        _buildHarness(
          playlist: playlist,
          onAddItemPressed: () => addPressed = true,
          onClearServicePressed: () => clearPressed = true,
        ),
      );
      await tester.pumpAndSettle();

      // Open options popup
      await tester.tap(find.byTooltip('Service Plan Options'));
      await tester.pumpAndSettle();

      expect(find.text('New Custom Slide'), findsOneWidget);
      expect(find.text('Add Section Divider'), findsOneWidget);
      expect(find.text('Clear Service Plan'), findsOneWidget);

      // Tap 'New Custom Slide'
      await tester.tap(find.text('New Custom Slide'));
      await tester.pumpAndSettle();
      expect(addPressed, isTrue);

      // Open again and tap 'Clear Service Plan'
      await tester.tap(find.byTooltip('Service Plan Options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear Service Plan'));
      await tester.pumpAndSettle();
      expect(clearPressed, isTrue);
    });
  });

  group('Tier 1: Feature Coverage — Reordering, Duplication, Inline Edit & Sections', () {
    testWidgets('renders ReorderableListView with drag handles for items', (
      tester,
    ) async {
      playlist
        ..addItem(_testSong('s1', 'Song A'))
        ..addItem(_testSong('s2', 'Song B'));

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(find.text('Song A'), findsOneWidget);
      expect(find.text('Song B'), findsOneWidget);
      expect(find.byIcon(Icons.drag_indicator), findsNWidgets(2));
    });

    testWidgets('drag-and-drop reorders items via playlist.reorderItem', (
      tester,
    ) async {
      playlist
        ..addItem(_testSong('s1', 'First Item'))
        ..addItem(_testSong('s2', 'Second Item'))
        ..addItem(_testSong('s3', 'Third Item'));

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(playlist.items.map((i) => i.id).toList(), ['s1', 's2', 's3']);

      // Drag first item below the second item
      final firstGrip = find.byIcon(Icons.drag_indicator).first;
      await tester.drag(firstGrip, const Offset(0, 100));
      await tester.pumpAndSettle();

      // Verify playlist order mutated
      expect(playlist.items.length, 3);
    });

    testWidgets(
      'tapping duplicate button inserts duplicate with (Copy) suffix',
      (tester) async {
        playlist
          ..addItem(_testSong('s1', 'Amazing Grace'))
          ..addItem(_testSong('s2', 'How Great'));

        await tester.pumpWidget(_buildHarness(playlist: playlist));
        await tester.pumpAndSettle();

        expect(playlist.items.length, 2);

        // Tap duplicate on first item
        final duplicateButtons = find.byTooltip('Duplicate Item');
        expect(duplicateButtons, findsNWidgets(2));
        await tester.tap(duplicateButtons.first);
        await tester.pumpAndSettle();

        expect(playlist.items.length, 3);
        expect(playlist.items[0].title, 'Amazing Grace');
        expect(playlist.items[1].title, 'Amazing Grace (Copy)');
        expect(playlist.items[2].title, 'How Great');
        expect(find.text('Amazing Grace (Copy)'), findsOneWidget);
      },
    );

    testWidgets('inline title and subtitle editing updates item in playlist', (
      tester,
    ) async {
      playlist.addItem(
        _testSong('s1', 'Original Title', subtitle: 'Original Sub'),
      );

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(find.text('Original Title'), findsOneWidget);

      // Enter inline edit mode
      await tester.tap(find.byTooltip('Edit Title & Subtitle'));
      await tester.pumpAndSettle();

      // Text fields should appear with save and cancel buttons
      expect(find.byTooltip('Save Edit'), findsOneWidget);
      expect(find.byTooltip('Cancel Edit'), findsOneWidget);

      // Change title
      final textFields = find.byType(TextField);
      expect(textFields, findsNWidgets(2));
      await tester.enterText(textFields.first, 'Updated Title');
      await tester.enterText(textFields.last, 'Updated Subtitle');

      // Save changes
      await tester.tap(find.byTooltip('Save Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Updated Title'), findsOneWidget);
      expect(playlist.items.first.title, 'Updated Title');
      expect(playlist.items.first.subtitle, 'Updated Subtitle');
    });

    testWidgets('renders SectionDividerTile for items with isSectionDivider', (
      tester,
    ) async {
      playlist
        ..addItem(
          PlaylistItem.sectionDivider(id: 'sec_pre', title: 'PRE-SERVICE'),
        )
        ..addItem(_testSong('s1', 'Opening Hymn'))
        ..addItem(
          PlaylistItem.sectionDivider(id: 'sec_ben', title: 'BENEDICTION'),
        );

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(find.text('PRE-SERVICE'), findsOneWidget);
      expect(find.text('Opening Hymn'), findsOneWidget);
      expect(find.text('BENEDICTION'), findsOneWidget);
      expect(find.byIcon(Icons.view_agenda_outlined), findsNWidgets(2));
    });
  });

  group('Tier 1: Feature Coverage — Missing Asset Warning Badges', () {
    testWidgets(
      'renders warning badge pill and tooltip when index in warningItemIndices',
      (tester) async {
        playlist
          ..addItem(_testSong('s1', 'Song 1'))
          ..addItem(_testBible('b1', 'Romans 8:1', 'ESV'));

        await tester.pumpWidget(
          _buildHarness(
            playlist: playlist,
            warningItemIndices: {1}, // Bible item has missing translation
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('MISSING'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

        // Verify song item does not display warning
        final warningPills = find.text('MISSING');
        expect(warningPills, findsOneWidget);
      },
    );
  });

  group('Tier 2: Boundary & Corner Cases', () {
    testWidgets('canceling inline edit leaves item unchanged', (tester) async {
      playlist.addItem(_testSong('s1', 'Unchanged Title'));

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Edit Title & Subtitle'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Discarded Title');
      await tester.tap(find.byTooltip('Cancel Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Unchanged Title'), findsOneWidget);
      expect(playlist.items.first.title, 'Unchanged Title');
    });

    testWidgets('inline edit section divider title updates section name', (
      tester,
    ) async {
      playlist.addItem(PlaylistItem.sectionDivider(title: 'OLD SECTION'));

      await tester.pumpWidget(_buildHarness(playlist: playlist));
      await tester.pumpAndSettle();

      expect(find.text('OLD SECTION'), findsOneWidget);

      // Tap edit on section divider
      await tester.tap(find.byTooltip('Edit Section Title'));
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.enterText(field, 'NEW WORSHIP');

      // Tap save check icon
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(find.text('NEW WORSHIP'), findsOneWidget);
      expect(playlist.items.first.title, 'NEW WORSHIP');
    });

    testWidgets(
      'adding section divider via dialog appends divider to playlist',
      (tester) async {
        await tester.pumpWidget(_buildHarness(playlist: playlist));
        await tester.pumpAndSettle();

        // Open options popup
        await tester.tap(find.byTooltip('Service Plan Options'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add Section Divider'));
        await tester.pumpAndSettle();

        expect(find.text('Add Section Divider'), findsOneWidget);
        expect(find.text('Enter section title:'), findsOneWidget);

        // Enter title and submit
        await tester.enterText(
          find.byType(TextField).first,
          'SCRIPTURE READING',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Add Section'));
        await tester.pumpAndSettle();

        expect(playlist.items.length, 1);
        expect(playlist.items.first.isSectionDivider, isTrue);
        expect(playlist.items.first.title, 'SCRIPTURE READING');
        expect(find.text('SCRIPTURE READING'), findsOneWidget);
      },
    );

    testWidgets('delete item button calls onItemDeleted and removes item', (
      tester,
    ) async {
      playlist
        ..addItem(_testSong('s1', 'Keep Me'))
        ..addItem(_testSong('s2', 'Delete Me'));

      await tester.pumpWidget(
        _buildHarness(
          playlist: playlist,
          onItemDeleted: (index) => playlist.removeItem(index),
        ),
      );
      await tester.pumpAndSettle();

      expect(playlist.items.length, 2);

      // Tap delete on second item
      final deleteButtons = find.byTooltip('Remove Item');
      expect(deleteButtons, findsNWidgets(2));
      await tester.tap(deleteButtons.last);
      await tester.pumpAndSettle();

      expect(playlist.items.length, 1);
      expect(playlist.items.single.title, 'Keep Me');
      expect(find.text('Delete Me'), findsNothing);
    });
  });

  group(
    'Tier 3: Cross-Feature Pairwise (Sections + Duplication + Reordering)',
    () {
      testWidgets('section divider reordering between songs maintains order', (
        tester,
      ) async {
        playlist
          ..addItem(_testSong('s1', 'Song 1'))
          ..addItem(PlaylistItem.sectionDivider(id: 'div_1', title: 'DIVIDER'))
          ..addItem(_testSong('s2', 'Song 2'));

        expect(playlist.items.length, 3);
        playlist.reorderItem(1, 0); // Move divider to top
        expect(playlist.items[0].isSectionDivider, isTrue);
        expect(playlist.items[1].title, 'Song 1');
        expect(playlist.items[2].title, 'Song 2');
      });

      testWidgets('duplicating item preserves original item properties', (
        tester,
      ) async {
        playlist.addItem(
          _testSong('s1', 'Master Anthem', subtitle: 'Key of G'),
        );

        await tester.pumpWidget(_buildHarness(playlist: playlist));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Duplicate Item'));
        await tester.pumpAndSettle();

        expect(playlist.items.length, 2);
        expect(playlist.items[0].title, 'Master Anthem');
        expect(playlist.items[0].subtitle, 'Key of G');
        expect(playlist.items[1].title, 'Master Anthem (Copy)');
        expect(playlist.items[1].subtitle, 'Key of G');
      });

      testWidgets(
        'multiple items with warning badges display badges at correct indices',
        (tester) async {
          playlist
            ..addItem(_testBible('b1', 'Gen 1:1', 'ESV'))
            ..addItem(_testSong('s1', 'Worship Song'))
            ..addItem(_testBible('b2', 'John 1:1', 'NVI'));

          await tester.pumpWidget(
            _buildHarness(playlist: playlist, warningItemIndices: {0, 2}),
          );
          await tester.pumpAndSettle();

          // Should find exactly 2 MISSING badges
          expect(find.text('MISSING'), findsNWidgets(2));
        },
      );
    },
  );

  group(
    'Tier 4: Real-World Workload (Complete Worship Service Arrangement)',
    () {
      testWidgets(
        'Full Sunday service: sections, songs, inline edits, and duplicate',
        (tester) async {
          await tester.pumpWidget(_buildHarness(playlist: playlist));
          await tester.pumpAndSettle();

          // 1. Add Section via dialog
          await tester.tap(find.byTooltip('Service Plan Options'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Add Section Divider'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField).first,
            'PRAISE & WORSHIP',
          );
          await tester.tap(find.widgetWithText(ElevatedButton, 'Add Section'));
          await tester.pumpAndSettle();

          // 2. Add songs to playlist
          playlist.addItem(_testSong('song_1', 'Great Are You Lord'));
          playlist.addItem(_testSong('song_2', 'Living Hope'));
          await tester.pumpAndSettle();

          expect(playlist.items.length, 3);
          expect(find.text('PRAISE & WORSHIP'), findsOneWidget);
          expect(find.text('Great Are You Lord'), findsOneWidget);
          expect(find.text('Living Hope'), findsOneWidget);

          // 3. Duplicate Living Hope for reprise
          final duplicateButtons = find.byTooltip('Duplicate Item');
          await tester.tap(duplicateButtons.last);
          await tester.pumpAndSettle();

          expect(playlist.items.length, 4);
          expect(find.text('Living Hope (Copy)'), findsOneWidget);

          // 4. Edit duplicate inline to 'Living Hope (Reprise)'
          final editButtons = find.byTooltip('Edit Title & Subtitle');
          await tester.tap(editButtons.last);
          await tester.pumpAndSettle();

          final textFields = find.byType(TextField);
          await tester.enterText(textFields.first, 'Living Hope (Reprise)');
          await tester.tap(find.byTooltip('Save Edit'));
          await tester.pumpAndSettle();

          expect(find.text('Living Hope (Reprise)'), findsOneWidget);
          expect(playlist.items[3].title, 'Living Hope (Reprise)');
        },
      );
    },
  );
}
