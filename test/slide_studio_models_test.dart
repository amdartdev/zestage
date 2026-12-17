import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/studio_ui/components/slide_studio/slide_studio_history.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/services/presentation_bundle_service.dart';
import 'package:zestage/domain/models/presentation_deck.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_playlist.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SlideTemplate Enum Specifications', () {
    test('contains all 6 required presentation layout templates', () {
      expect(SlideTemplate.values.length, equals(6));
      expect(
        SlideTemplate.values,
        containsAll([
          SlideTemplate.titleSubtitle,
          SlideTemplate.headingBullets,
          SlideTemplate.scriptureCallout,
          SlideTemplate.twoColumn,
          SlideTemplate.keyQuote,
          SlideTemplate.blankCanvas,
        ]),
      );
    });

    test('each template has unique id, non-empty displayName, icon and description', () {
      final ids = <String>{};
      final displayNames = <String>{};

      for (final template in SlideTemplate.values) {
        expect(template.id, isNotEmpty);
        expect(ids.add(template.id), isTrue, reason: 'Duplicate template ID: ${template.id}');

        expect(template.displayName, isNotEmpty);
        expect(displayNames.add(template.displayName), isTrue);

        expect(template.description, isNotEmpty);
        expect(template.icon, isNotNull);
      }
    });

    test('SlideTemplate.fromId parses valid IDs and names correctly', () {
      expect(SlideTemplate.fromId('title_subtitle'), equals(SlideTemplate.titleSubtitle));
      expect(SlideTemplate.fromId('heading_bullets'), equals(SlideTemplate.headingBullets));
      expect(SlideTemplate.fromId('scripture_callout'), equals(SlideTemplate.scriptureCallout));
      expect(SlideTemplate.fromId('two_column'), equals(SlideTemplate.twoColumn));
      expect(SlideTemplate.fromId('key_quote'), equals(SlideTemplate.keyQuote));
      expect(SlideTemplate.fromId('blank_canvas'), equals(SlideTemplate.blankCanvas));

      // Also accepts enum name
      expect(SlideTemplate.fromId('titleSubtitle'), equals(SlideTemplate.titleSubtitle));
      expect(SlideTemplate.fromId('headingBullets'), equals(SlideTemplate.headingBullets));
    });

    test('SlideTemplate.fromId falls back gracefully to headingBullets on null or unknown ID', () {
      expect(SlideTemplate.fromId(null), equals(SlideTemplate.headingBullets));
      expect(SlideTemplate.fromId('non_existent_template'), equals(SlideTemplate.headingBullets));
      expect(SlideTemplate.fromId(''), equals(SlideTemplate.headingBullets));
    });
  });

  group('ProjectionSlide Extended Domain Properties', () {
    test('initializes default values for Milestone 10 fields', () {
      const slide = ProjectionSlide(
        id: 'slide_default',
        category: SlideCategory.custom,
        header: 'Test Header',
        body: 'Test Body',
        footer: 'Test Footer',
      );

      expect(slide.template, equals(SlideTemplate.titleSubtitle));
      expect(slide.subHeader, isNull);
      expect(slide.secondaryBody, isNull);
      expect(slide.speakerNotes, equals(''));
      expect(slide.bullets, isEmpty);
      expect(slide.visibleStep, equals(0));
      expect(slide.totalSteps, equals(0));
      expect(slide.isProgressiveReveal, isFalse);
      expect(slide.hasBullets, isFalse);
      expect(slide.isProgressiveRevealActive, isFalse);
      expect(slide.isFullyRevealed, isTrue);
    });

    test('computed properties accurately reflect progressive reveal state', () {
      final bullets = ['Point 1', 'Point 2', 'Point 3'];

      final slideInitial = ProjectionSlide(
        id: 'slide_prog',
        category: SlideCategory.custom,
        template: SlideTemplate.headingBullets,
        header: 'Points',
        body: bullets.join('\n'),
        bullets: bullets,
        visibleStep: 1,
        totalSteps: 3,
        isProgressiveReveal: true,
        footer: '',
      );

      expect(slideInitial.hasBullets, isTrue);
      expect(slideInitial.isProgressiveRevealActive, isTrue);
      expect(slideInitial.isFullyRevealed, isFalse);

      final slideStep2 = slideInitial.copyWith(visibleStep: 2);
      expect(slideStep2.isProgressiveRevealActive, isTrue);
      expect(slideStep2.isFullyRevealed, isFalse);

      final slideFullyRevealed = slideInitial.copyWith(visibleStep: 3);
      expect(slideFullyRevealed.isProgressiveRevealActive, isFalse);
      expect(slideFullyRevealed.isFullyRevealed, isTrue);
    });

    test('copyWith updates individual and multiple fields cleanly', () {
      const original = ProjectionSlide(
        id: 's1',
        category: SlideCategory.custom,
        header: 'Title',
        body: 'Body',
        footer: 'Footer',
        speakerNotes: 'Original note',
      );

      final updated = original.copyWith(
        template: SlideTemplate.twoColumn,
        subHeader: 'Sub',
        secondaryBody: 'Right Column',
        speakerNotes: 'Updated note',
        bullets: ['B1', 'B2'],
        visibleStep: 1,
        isProgressiveReveal: true,
      );

      expect(updated.id, equals('s1'));
      expect(updated.template, equals(SlideTemplate.twoColumn));
      expect(updated.subHeader, equals('Sub'));
      expect(updated.secondaryBody, equals('Right Column'));
      expect(updated.speakerNotes, equals('Updated note'));
      expect(updated.bullets, equals(['B1', 'B2']));
      expect(updated.totalSteps, equals(2));
      expect(updated.visibleStep, equals(1));
      expect(updated.isProgressiveReveal, isTrue);
    });
  });

  group('ProjectionSlide Serialization & Backward Compatibility', () {
    test('toJson and fromJson full roundtrip with Milestone 10 fields', () {
      const slide = ProjectionSlide(
        id: 'slide_full',
        category: SlideCategory.presentation,
        template: SlideTemplate.headingBullets,
        header: 'Main Heading',
        subHeader: 'Sub Heading',
        body: 'Bullet 1\nBullet 2',
        secondaryBody: 'Secondary text',
        footer: 'Presentation Deck',
        speakerNotes: 'Confidential speaker notes for stage monitor',
        bullets: ['Bullet 1', 'Bullet 2'],
        visibleStep: 2,
        totalSteps: 2,
        isProgressiveReveal: true,
      );

      final json = slide.toJson();
      expect(json['id'], equals('slide_full'));
      expect(json['category'], equals('presentation'));
      expect(json['template'], equals('heading_bullets'));
      expect(json['header'], equals('Main Heading'));
      expect(json['subHeader'], equals('Sub Heading'));
      expect(json['secondaryBody'], equals('Secondary text'));
      expect(json['speakerNotes'], equals('Confidential speaker notes for stage monitor'));
      expect(json['bullets'], equals(['Bullet 1', 'Bullet 2']));
      expect(json['visibleStep'], equals(2));
      expect(json['totalSteps'], equals(2));
      expect(json['isProgressiveReveal'], isTrue);

      final restored = ProjectionSlide.fromJson(json);
      expect(restored.id, equals(slide.id));
      expect(restored.category, equals(SlideCategory.presentation));
      expect(restored.template, equals(SlideTemplate.headingBullets));
      expect(restored.header, equals(slide.header));
      expect(restored.subHeader, equals(slide.subHeader));
      expect(restored.secondaryBody, equals(slide.secondaryBody));
      expect(restored.speakerNotes, equals(slide.speakerNotes));
      expect(restored.bullets, equals(slide.bullets));
      expect(restored.visibleStep, equals(2));
      expect(restored.totalSteps, equals(2));
      expect(restored.isProgressiveReveal, isTrue);
    });

    test('fromJson provides robust backward compatibility for legacy JSON lacking M10 fields', () {
      final legacyJson = {
        'id': 'legacy_slide_42',
        'category': 'song',
        'header': 'Amazing Grace',
        'body': 'How sweet the sound',
        'footer': 'John Newton',
      };

      final restored = ProjectionSlide.fromJson(legacyJson);
      expect(restored.id, equals('legacy_slide_42'));
      expect(restored.category, equals(SlideCategory.song));
      expect(restored.template, equals(SlideTemplate.titleSubtitle));
      expect(restored.subHeader, isNull);
      expect(restored.secondaryBody, isNull);
      expect(restored.speakerNotes, equals(''));
      expect(restored.bullets, isEmpty);
      expect(restored.visibleStep, equals(0));
      expect(restored.totalSteps, equals(0));
      expect(restored.isProgressiveReveal, isFalse);
    });

    test('fromJson infers headingBullets template when bullets list is present in JSON', () {
      final jsonWithBullets = {
        'id': 'inferred_slide',
        'category': 'custom',
        'header': 'Outline',
        'body': 'Item A\nItem B',
        'footer': '',
        'bullets': ['Item A', 'Item B'],
      };

      final restored = ProjectionSlide.fromJson(jsonWithBullets);
      expect(restored.template, equals(SlideTemplate.headingBullets));
      expect(restored.bullets, equals(['Item A', 'Item B']));
      expect(restored.totalSteps, equals(2));
      expect(restored.visibleStep, equals(1));
      expect(restored.isProgressiveReveal, isTrue);
    });

    test('round-trips M10 polish styling fields with safe legacy defaults', () {
      const styled = ProjectionSlide(
        id: 'styled_1',
        category: SlideCategory.custom,
        template: SlideTemplate.headingBullets,
        header: 'Styled Slide',
        body: 'One\nTwo',
        bullets: ['One', 'Two'],
        footer: 'Notes',
        numberedBullets: true,
        dimPreviousBullets: false,
        textAlignOverride: TextAlign.left,
        fontScaleOverride: 1.25,
        backgroundDimOpacity: 0.4,
      );

      final restored = ProjectionSlide.fromJson(styled.toJson());
      expect(restored.numberedBullets, isTrue);
      expect(restored.dimPreviousBullets, isFalse);
      expect(restored.textAlignOverride, equals(TextAlign.left));
      expect(restored.fontScaleOverride, closeTo(1.25, 0.001));
      expect(restored.backgroundDimOpacity, closeTo(0.4, 0.001));

      final legacy = ProjectionSlide.fromJson({
        'id': 'legacy_2',
        'category': 'custom',
        'header': 'Legacy',
        'body': 'Body',
        'footer': '',
      });
      expect(legacy.numberedBullets, isFalse);
      expect(legacy.dimPreviousBullets, isTrue);
      expect(legacy.textAlignOverride, isNull);
      expect(legacy.fontScaleOverride, equals(1.0));
      expect(legacy.backgroundDimOpacity, equals(0.0));
    });
  });

  group('SlideStudioHistory Undo/Redo', () {
    test('records snapshots, supports undo/redo, and coalesces rapid typing', () {
      final history = SlideStudioHistory(
        coalesceWindow: const Duration(seconds: 5),
      );
      final deckA = PresentationDeck.create(title: 'Deck A');
      final deckB = deckA.copyWith(title: 'Deck B');
      final deckC = deckA.copyWith(title: 'Deck C');

      history.recordBeforeChange(
        SlideStudioSnapshot(deck: deckA, activeSlideIndex: 0),
        typingKey: 'title',
      );
      // Coalesced within window
      history.recordBeforeChange(
        SlideStudioSnapshot(deck: deckB, activeSlideIndex: 0),
        typingKey: 'title',
      );
      expect(history.undoCount, equals(1));

      final undone = history.undo(
        SlideStudioSnapshot(deck: deckC, activeSlideIndex: 0),
      );
      expect(undone, isNotNull);
      expect(undone!.deck.title, equals('Deck A'));
      expect(history.canRedo, isTrue);

      final redone = history.redo(undone);
      expect(redone, isNotNull);
      expect(redone!.deck.title, equals('Deck C'));
    });
  });

  group('PlaylistItem Presentation Deck Extensions', () {
    test('fromPresentationDeck creates playlist item with presentation category and deck id', () {
      final deck = PresentationDeck.create(
        title: 'Faith & Works',
        speaker: 'Pastor Paul',
      ).copyWith(
        slides: [
          const ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Faith & Works',
            body: '',
            footer: '',
          ),
          const ProjectionSlide(
            id: 's2',
            category: SlideCategory.custom,
            header: 'Part 1',
            body: 'Living Faith',
            footer: '',
          ),
        ],
      );

      final item = PlaylistItem.fromPresentationDeck(deck);
      expect(item.id, equals('pl_${deck.id}'));
      expect(item.category, equals(SlideCategory.presentation));
      expect(item.title, equals('Faith & Works'));
      expect(item.subtitle, equals('Pastor Paul • 2 slides'));
      expect(item.presentationDeckId, equals(deck.id));
      expect(item.slides.length, equals(2));
      expect(item.isSectionDivider, isFalse);
    });

    test('fromPresentationDeck formats subtitle with slide count only when speaker is empty', () {
      final deck = PresentationDeck.create(
        title: 'Weekly Announcements',
        speaker: '',
      ).copyWith(
        slides: [
          const ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Welcome',
            body: '',
            footer: '',
          ),
        ],
      );

      final item = PlaylistItem.fromPresentationDeck(deck);
      expect(item.subtitle, equals('1 slides'));
      expect(item.presentationDeckId, equals(deck.id));
    });

    test('PlaylistItem toJson and fromJson preserves presentationDeckId', () {
      final item = PlaylistItem(
        id: 'pl_custom_10',
        category: SlideCategory.presentation,
        title: 'Sermon on the Mount',
        subtitle: 'Jesus Christ • 5 slides',
        presentationDeckId: 'deck_mount_42',
        slides: const [],
      );

      final json = item.toJson();
      expect(json['presentationDeckId'], equals('deck_mount_42'));

      final restored = PlaylistItem.fromJson(json);
      expect(restored.presentationDeckId, equals('deck_mount_42'));
      expect(restored.category, equals(SlideCategory.presentation));
      expect(restored.title, equals('Sermon on the Mount'));
    });
  });

  group('PresentationDeck Domain Model', () {
    test('PresentationDeck.create initializes required fields and timestamps', () {
      final deck = PresentationDeck.create(
        title: 'Walking with God',
        speaker: 'Enoch',
        description: 'A study on intimacy with God',
        tags: ['faith', 'prayer'],
      );

      expect(deck.id, startsWith('deck_'));
      expect(deck.title, equals('Walking with God'));
      expect(deck.speaker, equals('Enoch'));
      expect(deck.description, equals('A study on intimacy with God'));
      expect(deck.tags, equals(['faith', 'prayer']));
      expect(deck.slides, isEmpty);
      expect(deck.defaultBackground, isNotNull);
      expect(deck.createdAt, isNotNull);
      expect(deck.updatedAt, isNotNull);
    });

    test('PresentationDeck.fromPlaylistItem extracts properties and slides accurately', () {
      final item = PlaylistItem(
        id: 'pl_deck_999',
        category: SlideCategory.presentation,
        title: 'Grace Abounding',
        subtitle: 'John Bunyan',
        presentationDeckId: 'deck_999',
        slides: const [
          ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Grace',
            body: 'Unmerited Favor',
            footer: '',
          ),
        ],
      );

      final deck = PresentationDeck.fromPlaylistItem(
        item,
        speaker: 'John Bunyan',
        description: 'Autobiographical reflections',
        tags: ['grace'],
      );

      expect(deck.id, equals('deck_999'));
      expect(deck.title, equals('Grace Abounding'));
      expect(deck.speaker, equals('John Bunyan'));
      expect(deck.description, equals('Autobiographical reflections'));
      expect(deck.tags, equals(['grace']));
      expect(deck.slides.length, equals(1));
    });

    test('toPlaylistItem converts deck cleanly to runnable PlaylistItem', () {
      final deck = PresentationDeck.create(
        title: 'Prayer Warriors',
        speaker: 'Daniel',
      ).copyWith(
        slides: const [
          ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Fervent Prayer',
            body: 'Effectual',
            footer: '',
          ),
        ],
      );

      final item = deck.toPlaylistItem();
      expect(item.id, equals('pl_${deck.id}'));
      expect(item.category, equals(SlideCategory.presentation));
      expect(item.title, equals('Prayer Warriors'));
      expect(item.presentationDeckId, equals(deck.id));
      expect(item.slides.length, equals(1));
    });

    test('toJson and fromJson full serialization roundtrip', () {
      final now = DateTime.now();
      final deck = PresentationDeck(
        id: 'deck_roundtrip_test',
        title: 'The Great Commission',
        speaker: 'Apostle Peter',
        description: 'Go into all the world',
        tags: const ['mission', 'evangelism'],
        slides: const [
          ProjectionSlide(
            id: 'slide_comm_1',
            category: SlideCategory.custom,
            template: SlideTemplate.headingBullets,
            header: 'Commission',
            body: 'Go\nMake disciples\nBaptize',
            bullets: ['Go', 'Make disciples', 'Baptize'],
            footer: 'Matthew 28:19',
            speakerNotes: 'Emphasize the universal scope',
          ),
        ],
        defaultBackground: const BackgroundSpec(
          type: BackgroundType.shaderPreset,
          presetIdOrPath: 'aurora',
        ),
        createdAt: now,
        updatedAt: now,
      );

      final json = deck.toJson();
      expect(json['id'], equals('deck_roundtrip_test'));
      expect(json['title'], equals('The Great Commission'));
      expect(json['tags'], equals(['mission', 'evangelism']));
      expect(json['slides'].length, equals(1));
      expect(json['defaultBackground'], isNotNull);

      final restored = PresentationDeck.fromJson(json);
      expect(restored.id, equals(deck.id));
      expect(restored.title, equals(deck.title));
      expect(restored.speaker, equals(deck.speaker));
      expect(restored.description, equals(deck.description));
      expect(restored.tags, equals(deck.tags));
      expect(restored.slides.length, equals(1));
      expect(restored.slides.first.header, equals('Commission'));
      expect(restored.slides.first.speakerNotes, equals('Emphasize the universal scope'));
      expect(restored.defaultBackground?.presetIdOrPath, equals('aurora'));
    });

    test('format and manifest constants match project specifications', () {
      expect(PresentationDeck.zdeckFormat, equals('zestage.presentation.v1'));
      expect(PresentationDeck.manifestFileName, equals('deck.json'));
    });
  });

  group('PresentationBundleService (.zdeck)', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('zdeck_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('exportZdeck generates a valid ZIP archive containing deck.json manifest', () async {
      final deck = PresentationDeck.create(
        title: 'Export Test Deck',
        speaker: 'Tester',
      ).copyWith(
        slides: const [
          ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            template: SlideTemplate.titleSubtitle,
            header: 'Welcome',
            body: '',
            footer: '',
          ),
        ],
      );

      final targetPath = '${tempDir.path}/test_bundle.zdeck';
      final exportedFile = await PresentationBundleService.exportZdeck(
        deck,
        targetPath: targetPath,
      );

      expect(exportedFile.existsSync(), isTrue);
      expect(exportedFile.lengthSync(), greaterThan(0));

      // Inspect ZIP contents
      final bytes = exportedFile.readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestFile = archive.findFile(PresentationDeck.manifestFileName);
      expect(manifestFile, isNotNull);

      final manifestJson = jsonDecode(
        utf8.decode(manifestFile!.content as List<int>),
      ) as Map<String, dynamic>;

      expect(manifestJson['format'], equals(PresentationDeck.zdeckFormat));
      expect(manifestJson['version'], equals(1));
      expect(manifestJson['deck']['title'], equals('Export Test Deck'));
    });

    test('exportZdeck bundles referenced media and importZdeck extracts & remaps paths', () async {
      // Create a dummy image file
      final mediaFile = File('${tempDir.path}/sample_bg.png');
      mediaFile.writeAsStringSync('dummy_image_bytes_content_for_testing');

      final deck = PresentationDeck.create(
        title: 'Deck with Media',
        speaker: 'Media Pastor',
      ).copyWith(
        slides: [
          ProjectionSlide(
            id: 'slide_with_media',
            category: SlideCategory.custom,
            template: SlideTemplate.blankCanvas,
            header: 'Visual Worship',
            body: '',
            footer: '',
            background: BackgroundSpec(
              type: BackgroundType.imageFile,
              presetIdOrPath: mediaFile.path,
            ),
          ),
        ],
      );

      final targetPath = '${tempDir.path}/media_bundle.zdeck';
      await PresentationBundleService.exportZdeck(deck, targetPath: targetPath);

      // Verify asset exists in zip archive
      final bytes = File(targetPath).readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);
      expect(archive.files.any((f) => f.name.startsWith('assets/media/')), isTrue);

      // Import the .zdeck archive into a distinct storage directory override
      final importStorageDir = Directory('${tempDir.path}/imported_storage');
      final importedDeck = await PresentationBundleService.importZdeck(
        File(targetPath),
        asCopy: true,
        storageDirectoryOverride: importStorageDir,
      );

      expect(importedDeck.title, equals('Deck with Media (Imported)'));
      expect(importedDeck.id, isNot(equals(deck.id)));
      expect(importedDeck.slides.length, equals(1));

      // Verify the background path was remapped to the new physical file on disk
      final remappedPath = importedDeck.slides.first.background.presetIdOrPath;
      expect(remappedPath, isNotNull);
      expect(remappedPath, isNot(equals(mediaFile.path)));
      expect(File(remappedPath!).existsSync(), isTrue);
      expect(File(remappedPath).readAsStringSync(), equals('dummy_image_bytes_content_for_testing'));
    });

    test('importZdeck preserves original ID and title when asCopy is false', () async {
      final deck = PresentationDeck.create(
        title: 'Original Deck',
      ).copyWith(
        id: 'deck_fixed_id_123',
      );

      final targetPath = '${tempDir.path}/original.zdeck';
      await PresentationBundleService.exportZdeck(deck, targetPath: targetPath);

      final imported = await PresentationBundleService.importZdeck(
        File(targetPath),
        asCopy: false,
        storageDirectoryOverride: tempDir,
      );

      expect(imported.id, equals('deck_fixed_id_123'));
      expect(imported.title, equals('Original Deck'));
    });

    test('importZdeck throws FormatException on invalid zip or missing manifest', () async {
      final invalidFile = File('${tempDir.path}/corrupt.zdeck');
      invalidFile.writeAsStringSync('this is definitely not a zip file');

      expect(
        () => PresentationBundleService.importZdeck(
          invalidFile,
          storageDirectoryOverride: tempDir,
        ),
        throwsA(isA<Exception>()),
      );

      // Create a ZIP with no deck.json
      final archive = Archive()..addFile(ArchiveFile('dummy.txt', 5, utf8.encode('hello')));
      final zipBytes = ZipEncoder().encode(archive);
      final noManifestFile = File('${tempDir.path}/no_manifest.zdeck');
      noManifestFile.writeAsBytesSync(zipBytes);

      expect(
        () => PresentationBundleService.importZdeck(
          noManifestFile,
          storageDirectoryOverride: tempDir,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('AppDatabase Persistence (Presentations & Slides)', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.inMemory();
    });

    tearDown(() {
      db.close();
    });

    test('upsertPresentation saves deck and retrieves full deck with ordered slides', () {
      final deck = PresentationDeck.create(
        title: 'Saved Deck 1',
        speaker: 'Dr. Luke',
        description: 'Gospel overview',
        tags: ['gospel', 'luke'],
      ).copyWith(
        slides: const [
          ProjectionSlide(
            id: 'slide_1',
            category: SlideCategory.custom,
            template: SlideTemplate.titleSubtitle,
            header: 'The Gospel of Luke',
            subHeader: 'An Orderly Account',
            body: '',
            footer: 'Luke 1:1-4',
            speakerNotes: 'Introduction to Theophilus',
          ),
          ProjectionSlide(
            id: 'slide_2',
            category: SlideCategory.custom,
            template: SlideTemplate.headingBullets,
            header: 'Key Themes',
            body: 'Salvation for all\nCompassion for outcasts\nPrayer and the Holy Spirit',
            bullets: [
              'Salvation for all',
              'Compassion for outcasts',
              'Prayer and the Holy Spirit',
            ],
            footer: '',
            speakerNotes: 'Walk through each point progressively',
            isProgressiveReveal: true,
            visibleStep: 1,
            totalSteps: 3,
          ),
        ],
      );

      db.upsertPresentation(deck);

      final retrieved = db.getPresentationById(deck.id);
      expect(retrieved, isNotNull);
      expect(retrieved!.id, equals(deck.id));
      expect(retrieved.title, equals('Saved Deck 1'));
      expect(retrieved.speaker, equals('Dr. Luke'));
      expect(retrieved.tags, equals(['gospel', 'luke']));
      expect(retrieved.slides.length, equals(2));

      final s1 = retrieved.slides[0];
      expect(s1.id, equals('slide_1'));
      expect(s1.header, equals('The Gospel of Luke'));
      expect(s1.subHeader, equals('An Orderly Account'));
      expect(s1.speakerNotes, equals('Introduction to Theophilus'));

      final s2 = retrieved.slides[1];
      expect(s2.id, equals('slide_2'));
      expect(s2.bullets.length, equals(3));
      expect(s2.isProgressiveReveal, isTrue);
      expect(s2.visibleStep, equals(1));
    });

    test('upsertPresentation updates deck on ID conflict without duplicate rows', () {
      final deck = PresentationDeck.create(
        title: 'Initial Title',
      ).copyWith(
        id: 'deck_conflict_test',
        slides: const [
          ProjectionSlide(
            id: 's1',
            category: SlideCategory.custom,
            header: 'Slide 1',
            body: '',
            footer: '',
          ),
        ],
      );

      db.upsertPresentation(deck);

      final updatedDeck = deck.copyWith(
        title: 'Updated Title',
        speaker: 'New Speaker',
        slides: const [
          ProjectionSlide(
            id: 's1_updated',
            category: SlideCategory.custom,
            header: 'Updated Slide 1',
            body: '',
            footer: '',
          ),
          ProjectionSlide(
            id: 's2_added',
            category: SlideCategory.custom,
            header: 'Slide 2',
            body: '',
            footer: '',
          ),
        ],
      );

      db.upsertPresentation(updatedDeck);

      final retrieved = db.getPresentationById('deck_conflict_test');
      expect(retrieved, isNotNull);
      expect(retrieved!.title, equals('Updated Title'));
      expect(retrieved.speaker, equals('New Speaker'));
      expect(retrieved.slides.length, equals(2));
      expect(retrieved.slides[0].header, equals('Updated Slide 1'));
      expect(retrieved.slides[1].header, equals('Slide 2'));

      final list = db.listPresentations();
      expect(list.where((p) => p.id == 'deck_conflict_test').length, equals(1));
    });

    test('listPresentations filters by query across title, speaker and tags', () {
      final d1 = PresentationDeck.create(
        title: 'Faith in Crisis',
        speaker: 'Habakkuk',
        tags: ['prophecy', 'faith'],
      );
      final d2 = PresentationDeck.create(
        title: 'Living by Wisdom',
        speaker: 'Solomon',
        tags: ['proverbs', 'wisdom'],
      );
      final d3 = PresentationDeck.create(
        title: 'Walking by Faith',
        speaker: 'Abraham',
        tags: ['patriarchs'],
      );

      db.upsertPresentation(d1);
      db.upsertPresentation(d2);
      db.upsertPresentation(d3);

      expect(db.listPresentations().length, equals(3));

      // Query by title keyword
      final faithMatches = db.listPresentations(query: 'Faith');
      expect(faithMatches.length, equals(2));
      expect(faithMatches.map((p) => p.title), containsAll(['Faith in Crisis', 'Walking by Faith']));

      // Query by speaker
      final solomonMatches = db.listPresentations(query: 'Solomon');
      expect(solomonMatches.length, equals(1));
      expect(solomonMatches.first.speaker, equals('Solomon'));

      // Query by tag
      final prophecyMatches = db.listPresentations(query: 'prophecy');
      expect(prophecyMatches.length, equals(1));
      expect(prophecyMatches.first.title, equals('Faith in Crisis'));
    });

    test('deletePresentation removes presentation and cascade deletes presentation_slides', () {
      final deck = PresentationDeck.create(
        title: 'Deck to Delete',
      ).copyWith(
        id: 'deck_delete_me',
        slides: const [
          ProjectionSlide(
            id: 'del_slide_1',
            category: SlideCategory.custom,
            header: 'Delete Slide',
            body: '',
            footer: '',
          ),
        ],
      );

      db.upsertPresentation(deck);
      expect(db.getPresentationById('deck_delete_me'), isNotNull);

      db.deletePresentation('deck_delete_me');
      expect(db.getPresentationById('deck_delete_me'), isNull);

      // Verify listPresentations is empty
      expect(db.listPresentations().where((p) => p.id == 'deck_delete_me'), isEmpty);
    });

    test('duplicatePresentation creates copy with (Copy) title and distinct ID', () {
      final original = PresentationDeck.create(
        title: 'Genesis Overview',
        speaker: 'Moses',
      ).copyWith(
        id: 'deck_genesis_orig',
        slides: const [
          ProjectionSlide(
            id: 'gen_s1',
            category: SlideCategory.custom,
            header: 'In the Beginning',
            body: 'Creation',
            footer: '',
          ),
        ],
      );

      db.upsertPresentation(original);

      final duplicated = db.duplicatePresentation('deck_genesis_orig');
      expect(duplicated, isNotNull);
      expect(duplicated!.id, isNot(equals('deck_genesis_orig')));
      expect(duplicated.title, equals('Genesis Overview (Copy)'));
      expect(duplicated.speaker, equals('Moses'));
      expect(duplicated.slides.length, equals(1));
      expect(duplicated.slides.first.header, equals('In the Beginning'));

      // Ensure both exist in database
      expect(db.getPresentationById('deck_genesis_orig'), isNotNull);
      expect(db.getPresentationById(duplicated.id), isNotNull);
    });
  });
}
