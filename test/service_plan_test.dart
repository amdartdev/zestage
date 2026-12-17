import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/data/services/service_plan_asset_verifier.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_plan.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/song_models.dart';
import 'package:zestage/domain/models/verse_annotation.dart';
import 'package:zestage/settings/models/app_settings.dart';

PlaylistItem _item(String id, String title) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.song,
    title: title,
    subtitle: 'Hymn',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.song,
        header: title,
        body: 'Amazing grace, how sweet the sound',
        footer: 'Public Domain',
        verseNumber: 1,
        stanzaTag: 'V1',
        showChords: true,
        chordTransposeSemitones: 2,
        annotations: [
          VerseAnnotation(
            id: 'a1',
            startOffset: 0,
            endOffset: 7,
            types: {EmphasisType.bold, EmphasisType.markerHighlight},
            customHighlightColorArgb: 0xFFFDE047,
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
        background: const BackgroundSpec(
          type: BackgroundType.shaderPreset,
          presetIdOrPath: 'ocean',
          primaryColor: Color(0xFF020C1B),
          secondaryColor: Color(0xFF0A192F),
          accentColor: Color(0xFF38BDF8),
          speed: 1.4,
          intensity: 0.8,
        ),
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

PlaylistItem _bibleItem(
  String id,
  String title,
  String translation, {
  String? subtitle,
  String? footer,
}) {
  return PlaylistItem(
    id: id,
    category: SlideCategory.bible,
    title: title,
    subtitle: subtitle ?? '$translation • 1 verse',
    slides: [
      ProjectionSlide(
        id: '${id}_s1',
        category: SlideCategory.bible,
        header: title,
        body: 'In the beginning God created the heavens and the earth.',
        footer: footer ?? translation,
        verseNumber: 1,
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Model JSON round-trips', () {
    test('BackgroundSpec preserves colors, speed and intensity', () {
      const spec = BackgroundSpec(
        type: BackgroundType.shaderPreset,
        presetIdOrPath: 'bokeh',
        primaryColor: Color(0xFF111111),
        secondaryColor: Color(0xFF222222),
        accentColor: Color(0xFF333333),
        speed: 2.5,
        intensity: 0.4,
      );
      final restored = BackgroundSpec.fromJson(spec.toJson());
      expect(restored.type, BackgroundType.shaderPreset);
      expect(restored.presetIdOrPath, 'bokeh');
      expect(restored.primaryColor, const Color(0xFF111111));
      expect(restored.accentColor, const Color(0xFF333333));
      expect(restored.speed, 2.5);
      expect(restored.intensity, 0.4);
    });

    test('BackgroundSpec.fromJson tolerates missing fields', () {
      final restored = BackgroundSpec.fromJson({});
      expect(restored.type, BackgroundType.gradient);
      expect(restored.speed, 1.0);
    });

    test('PlaylistItem preserves slides, annotations and backgrounds', () {
      final restored = PlaylistItem.fromJson(_item('i1', 'Grace').toJson());
      expect(restored.title, 'Grace');
      expect(restored.slides.length, 2);

      final s1 = restored.slides.first;
      expect(s1.verseNumber, 1);
      expect(s1.stanzaTag, 'V1');
      expect(s1.showChords, isTrue);
      expect(s1.chordTransposeSemitones, 2);
      expect(s1.annotations.single.types,
          {EmphasisType.bold, EmphasisType.markerHighlight});
      expect(s1.annotations.single.customHighlightColorArgb, 0xFFFDE047);
      expect(s1.background.presetIdOrPath, 'ocean');
      expect(s1.background.speed, 1.4);
    });

    test('ServicePlaylist toJson/loadFromJson restores name and order', () {
      final source = ServicePlaylist(name: 'Easter')
        ..addItem(_item('a', 'One'))
        ..addItem(_item('b', 'Two'));
      final target = ServicePlaylist(name: 'Other')..addItem(_item('z', 'Z'));
      target.loadFromJson(source.toJson());
      expect(target.name, 'Easter');
      expect(target.items.map((i) => i.id), ['a', 'b']);
    });
  });

  group('Section Dividers & SlideCategory.section', () {
    test('PlaylistItem.sectionDivider initializes expected properties', () {
      final divider = PlaylistItem.sectionDivider(
        title: 'Praise & Worship',
        subtitle: 'Band Set',
        id: 'sec_1',
      );
      expect(divider.id, 'sec_1');
      expect(divider.category, SlideCategory.section);
      expect(divider.isSectionDivider, isTrue);
      expect(divider.title, 'Praise & Worship');
      expect(divider.subtitle, 'Band Set');
      expect(divider.slides, isEmpty);
    });

    test('PlaylistItem.sectionDivider generates unique ID when omitted', () {
      final d1 = PlaylistItem.sectionDivider(title: 'Pre-Service');
      final d2 = PlaylistItem.sectionDivider(title: 'Sermon');
      expect(d1.id, isNotEmpty);
      expect(d2.id, isNotEmpty);
      expect(d1.id, isNot(equals(d2.id)));
      expect(d1.isSectionDivider, isTrue);
      expect(d2.isSectionDivider, isTrue);
    });

    test('Section divider round-trips through PlaylistItem JSON serialization', () {
      final original = PlaylistItem.sectionDivider(
        id: 'sec_worship',
        title: 'Worship Segment',
        subtitle: '15 Minutes',
      );
      final json = original.toJson();
      expect(json['category'], 'section');
      expect(json['title'], 'Worship Segment');

      final restored = PlaylistItem.fromJson(json);
      expect(restored.id, 'sec_worship');
      expect(restored.category, SlideCategory.section);
      expect(restored.isSectionDivider, isTrue);
      expect(restored.title, 'Worship Segment');
      expect(restored.subtitle, '15 Minutes');
      expect(restored.slides, isEmpty);
    });

    test('Section divider preserved in ServicePlaylist order alongside songs and scriptures', () {
      final playlist = ServicePlaylist(name: 'Sunday AM')
        ..addItem(PlaylistItem.sectionDivider(id: 'sec_1', title: 'WELCOME'))
        ..addItem(_item('song_1', 'Opening Hymn'))
        ..addItem(PlaylistItem.sectionDivider(id: 'sec_2', title: 'SCRIPTURE'))
        ..addItem(_bibleItem('bible_1', 'Genesis 1:1', 'KJV'))
        ..addItem(PlaylistItem.sectionDivider(id: 'sec_3', title: 'SERMON'));

      expect(playlist.items.length, 5);
      expect(playlist.items[0].isSectionDivider, isTrue);
      expect(playlist.items[1].isSectionDivider, isFalse);
      expect(playlist.items[2].isSectionDivider, isTrue);
      expect(playlist.items[3].isSectionDivider, isFalse);
      expect(playlist.items[4].isSectionDivider, isTrue);

      final json = playlist.toJson();
      final restored = ServicePlaylist(name: 'Restored')..loadFromJson(json);
      expect(restored.items.length, 5);
      expect(restored.items.map((i) => i.id), [
        'sec_1',
        'song_1',
        'sec_2',
        'bible_1',
        'sec_3',
      ]);
      expect(restored.items[0].category, SlideCategory.section);
      expect(restored.items[2].category, SlideCategory.section);
      expect(restored.items[4].category, SlideCategory.section);
    });
  });

  group('.zsp export / import', () {
    test('round-trips a plan and assigns a fresh id by default', () {
      final plan = ServicePlan(
        id: 'plan_x',
        title: 'Christmas Eve',
        serviceDate: DateTime(2026, 12, 24, 18),
        notes: 'Candles at the end',
        items: [_item('a', 'Silent Night')],
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 2),
      );
      final raw = plan.exportZsp();
      expect(raw, contains(ServicePlan.zspFormat));

      final copy = ServicePlan.parseZsp(raw);
      expect(copy.id, isNot('plan_x'));
      expect(copy.title, 'Christmas Eve');
      expect(copy.notes, 'Candles at the end');
      expect(copy.serviceDate, DateTime(2026, 12, 24, 18));
      expect(copy.items.single.slides.length, 2);

      final same = ServicePlan.parseZsp(raw, asCopy: false);
      expect(same.id, 'plan_x');
    });

    test('.zsp exports and imports plans containing section dividers', () {
      final plan = ServicePlan(
        id: 'plan_sections',
        title: 'Liturgical Order',
        items: [
          PlaylistItem.sectionDivider(id: 's1', title: 'CALL TO WORSHIP'),
          _item('song1', 'Holy, Holy, Holy'),
          PlaylistItem.sectionDivider(id: 's2', title: 'BENEDICTION'),
        ],
        createdAt: DateTime(2026, 11, 1),
        updatedAt: DateTime(2026, 11, 2),
      );

      final raw = plan.exportZsp();
      final parsed = ServicePlan.parseZsp(raw, asCopy: false);
      expect(parsed.items.length, 3);
      expect(parsed.items[0].isSectionDivider, isTrue);
      expect(parsed.items[0].title, 'CALL TO WORSHIP');
      expect(parsed.items[1].category, SlideCategory.song);
      expect(parsed.items[2].isSectionDivider, isTrue);
      expect(parsed.items[2].title, 'BENEDICTION');
    });

    test('rejects invalid input', () {
      expect(() => ServicePlan.parseZsp('not json'), throwsFormatException);
      expect(() => ServicePlan.parseZsp('{"format":"other"}'),
          throwsFormatException);
      expect(() => ServicePlan.parseZsp('[]'), throwsFormatException);
    });
  });

  group('SQLite service plan persistence', () {
    late AppDatabase db;
    late LibraryRepository repo;

    setUp(() {
      db = AppDatabase.inMemory();
      repo = LibraryRepository(database: db, bibleService: BibleService());
    });

    tearDown(() => db.close());

    test('saves, lists, loads, updates and deletes plans', () {
      expect(repo.listServicePlans(), isEmpty);

      final plan = ServicePlan(
        id: 'p1',
        title: 'Sunday AM',
        notes: 'n',
        items: [_item('a', 'One'), _item('b', 'Two'), _item('c', 'Three')],
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
      );
      repo.saveServicePlan(plan);

      final list = repo.listServicePlans();
      expect(list.single.title, 'Sunday AM');
      expect(list.single.itemCount, 3);

      final loaded = repo.loadServicePlan('p1')!;
      expect(loaded.items.map((i) => i.id), ['a', 'b', 'c']);
      expect(loaded.items.first.slides.first.annotations, isNotEmpty);

      // Update: reorder + drop an item
      repo.saveServicePlan(plan.copyWith(
        title: 'Sunday AM v2',
        items: [plan.items[2], plan.items[0]],
        updatedAt: DateTime(2026, 5, 2),
      ));
      final updated = repo.loadServicePlan('p1')!;
      expect(updated.title, 'Sunday AM v2');
      expect(updated.items.map((i) => i.id), ['c', 'a']);
      expect(repo.listServicePlans().single.itemCount, 2);

      repo.deleteServicePlan('p1');
      expect(repo.loadServicePlan('p1'), isNull);
      expect(repo.listServicePlans(), isEmpty);
    });

    test('persists section dividers with exact sequence index', () {
      final plan = ServicePlan(
        id: 'p_sections',
        title: 'Sectioned Worship',
        items: [
          PlaylistItem.sectionDivider(id: 'sec_pre', title: 'PRE-SERVICE'),
          _item('song_1', 'Opening'),
          PlaylistItem.sectionDivider(id: 'sec_msg', title: 'MESSAGE'),
          _item('song_2', 'Closing'),
        ],
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
      );

      repo.saveServicePlan(plan);
      final loaded = repo.loadServicePlan('p_sections')!;
      expect(loaded.items.length, 4);
      expect(loaded.items[0].isSectionDivider, isTrue);
      expect(loaded.items[0].title, 'PRE-SERVICE');
      expect(loaded.items[1].isSectionDivider, isFalse);
      expect(loaded.items[2].isSectionDivider, isTrue);
      expect(loaded.items[2].title, 'MESSAGE');
      expect(loaded.items[3].isSectionDivider, isFalse);

      // Duplicate plan with section dividers
      final duplicated = repo.duplicateServicePlan('p_sections')!;
      expect(duplicated.items.length, 4);
      expect(duplicated.items[0].isSectionDivider, isTrue);
      expect(duplicated.items[2].isSectionDivider, isTrue);
    });

    test('duplicateServicePlan creates an independent template copy', () {
      repo.saveServicePlan(ServicePlan(
        id: 'p1',
        title: 'Template',
        items: [_item('a', 'One')],
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
      ));
      final copy = repo.duplicateServicePlan('p1')!;
      expect(copy.id, isNot('p1'));
      expect(copy.title, 'Template (Copy)');
      expect(repo.listServicePlans().length, 2);

      repo.deleteServicePlan('p1');
      expect(repo.loadServicePlan(copy.id)!.items.length, 1);
      expect(repo.duplicateServicePlan('missing'), isNull);
    });

    test('ServicePlan.applyTo loads a saved plan into the live playlist', () {
      final plan = ServicePlan(
        id: 'p1',
        title: 'Loaded Service',
        items: [_item('a', 'One')],
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
      );
      repo.saveServicePlan(plan);

      final playlist = ServicePlaylist(name: 'Scratch')
        ..addItem(_item('old', 'Old'));
      repo.loadServicePlan('p1')!.applyTo(playlist);
      expect(playlist.name, 'Loaded Service');
      expect(playlist.items.single.id, 'a');
      expect(playlist.currentItemIndex, 0);
    });
  });

  group('ServicePlanAssetVerifier & Missing Translation Detection', () {
    late AppDatabase db;
    late BibleService bibleService;
    late Directory tempBiblesDir;

    setUp(() async {
      db = AppDatabase.inMemory();
      tempBiblesDir =
          Directory.systemTemp.createTempSync('zestage_verifier_test_');

      final testDate = DateTime(2026, 1, 1);
      db.upsertBibleMetadataBatch([
        BibleMetadata(
          id: 'kjv',
          abbreviation: 'KJV',
          name: 'King James Version',
          language: 'en',
          languageName: 'English',
          isInstalled: true,
          updatedAt: testDate,
        ),
        BibleMetadata(
          id: 'esv',
          abbreviation: 'ESV',
          name: 'English Standard Version',
          language: 'en',
          languageName: 'English',
          isInstalled: false,
          updatedAt: testDate,
        ),
        BibleMetadata(
          id: 'nvi',
          abbreviation: 'NVI',
          name: 'Nueva Version Internacional',
          language: 'es',
          languageName: 'Spanish',
          isInstalled: false,
          updatedAt: testDate,
        ),
      ]);

      bibleService = BibleService();
      await bibleService.initialize(
        customDirectory: tempBiblesDir,
        database: db,
        connectRepository: false,
      );
    });

    tearDown(() {
      db.close();
      if (tempBiblesDir.existsSync()) {
        tempBiblesDir.deleteSync(recursive: true);
      }
    });

    test('returns empty report when plan contains no Bible items', () {
      final plan = ServicePlan(
        id: 'p_songs_only',
        title: 'Music Only',
        items: [
          PlaylistItem.sectionDivider(title: 'PRE-SERVICE'),
          _item('s1', '10,000 Reasons'),
          _item('s2', 'How Great Is Our God'),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isFalse);
      expect(report.missingTranslations, isEmpty);
      expect(report.affectedItemIndices, isEmpty);
    });

    test('returns empty report when all referenced Bible translations are installed', () {
      final plan = ServicePlan(
        id: 'p_kjv_only',
        title: 'KJV Service',
        items: [
          _bibleItem('b1', 'Psalm 23:1-6', 'KJV'),
          _bibleItem('b2', 'John 3:16', 'kjv'),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isFalse);
      expect(report.missingTranslations, isEmpty);
      expect(report.affectedItemIndices, isEmpty);
    });

    test('detects uninstalled translation referenced in slide footer', () {
      final plan = ServicePlan(
        id: 'p_esv',
        title: 'ESV Service',
        items: [
          _item('s1', 'Song 1'),
          _bibleItem(
            'b1',
            'Romans 8:28',
            'ESV',
            footer: 'ESV',
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.length, 1);
      expect(report.affectedItemIndices, {1});

      final missing = report.missingTranslations.first;
      expect(missing.code, 'esv');
      expect(missing.abbreviation, 'ESV');
      expect(missing.displayName, 'English Standard Version');
      expect(missing.affectedItemIndices, [1]);
    });

    test('detects uninstalled translation from item subtitle', () {
      final plan = ServicePlan(
        id: 'p_nvi',
        title: 'Spanish Service',
        items: [
          PlaylistItem(
            id: 'b_nvi',
            category: SlideCategory.bible,
            title: 'Salmos 91:1-2',
            subtitle: 'NVI • 2 verses',
            slides: [
              const ProjectionSlide(
                id: 's_nvi_1',
                category: SlideCategory.bible,
                header: 'Salmos 91:1',
                body: 'El que habita al abrigo del Altisimo...',
                footer: '',
              ),
            ],
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.single.code, 'nvi');
      expect(report.missingTranslations.single.displayName,
          'Nueva Version Internacional');
      expect(report.affectedItemIndices, {0});
    });

    test('detects uninstalled translation from title parenthesis', () {
      final plan = ServicePlan(
        id: 'p_title_detect',
        title: 'Youth Service',
        items: [
          PlaylistItem(
            id: 'b_par',
            category: SlideCategory.bible,
            title: '1 Corinthians 13:4 (ESV)',
            subtitle: '',
            slides: [
              const ProjectionSlide(
                id: 's_par_1',
                category: SlideCategory.bible,
                header: '1 Corinthians 13:4',
                body: 'Love is patient, love is kind...',
                footer: '',
              ),
            ],
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.single.code, 'esv');
      expect(report.affectedItemIndices, {0});
    });

    test('groups multiple items referencing the same uninstalled translation', () {
      final plan = ServicePlan(
        id: 'p_multi_same',
        title: 'Multi-Item Same Version',
        items: [
          _bibleItem('b1', 'Matthew 5:1', 'ESV'),
          _item('song1', 'Interlude'),
          _bibleItem('b2', 'Matthew 5:2', 'ESV'),
          _bibleItem('b3', 'Matthew 5:3', 'ESV'),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.length, 1);
      expect(report.missingTranslations.first.code, 'esv');
      expect(report.missingTranslations.first.affectedItemIndices, [0, 2, 3]);
      expect(report.affectedItemIndices, {0, 2, 3});
    });

    test('detects distinct multiple uninstalled translations across a plan', () {
      final plan = ServicePlan(
        id: 'p_multi_diff',
        title: 'Parallel Service',
        items: [
          _bibleItem('b_kjv', 'Genesis 1:1', 'KJV'), // installed
          _bibleItem('b_esv', 'Genesis 1:1', 'ESV'), // missing
          _bibleItem('b_nvi', 'Genesis 1:1', 'NVI'), // missing
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      expect(report.missingTranslations.length, 2);
      expect(report.affectedItemIndices, {1, 2});

      final codes = report.missingTranslations.map((m) => m.code).toSet();
      expect(codes, containsAll(['esv', 'nvi']));
    });

    test('handles uncataloged custom translation gracefully', () {
      final plan = ServicePlan(
        id: 'p_custom_version',
        title: 'Custom Translation Service',
        items: [
          _bibleItem('b_custom', 'John 1:1', 'CUSTOM99'),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final report = ServicePlanAssetVerifier.detectMissingTranslations(
        plan,
        bibleService,
      );
      expect(report.hasMissing, isTrue);
      final missing = report.missingTranslations.single;
      expect(missing.code, 'custom99');
      expect(missing.metadata, isNull);
      expect(missing.displayName, 'CUSTOM99');
      expect(missing.abbreviation, 'CUSTOM99');
      expect(report.affectedItemIndices, {0});
    });
  });

  group('Song cue stanza labels (PlaylistItem.fromSong & resolveCueLabel)', () {
    test(
      'PlaylistItem.fromSong maps stanza label to header/stanzaTag and formats song footer',
      () {
        const song = SongItem(
          id: 'song_ag',
          title: 'Amazing Grace',
          author: 'John Newton',
          copyright: 'Public Domain',
          verses: [
            SongVerseItem(
              id: 'v1',
              tag: 'V1',
              label: 'Verse 1',
              rawLyrics: 'Amazing grace, how sweet the sound',
            ),
            SongVerseItem(
              id: 'c1',
              tag: 'C',
              label: '',
              rawLyrics: 'My chains are gone, I have been set free',
            ),
            SongVerseItem(
              id: 'b1',
              tag: 'B',
              label: 'Bridge',
              rawLyrics: 'The earth shall soon dissolve like snow',
            ),
          ],
        );

        final item = PlaylistItem.fromSong(song);
        expect(item.title, 'Amazing Grace');
        expect(item.slides.length, 3);
        expect(item.slides[0].stanzaTag, 'Verse 1');
        expect(item.slides[0].header, 'Verse 1');
        expect(item.slides[0].footer, 'Amazing Grace');
        expect(item.slides[1].stanzaTag, 'Chorus');
        expect(item.slides[1].header, 'Chorus');
        expect(item.slides[1].footer, 'Amazing Grace');
        expect(item.slides[2].stanzaTag, 'Bridge');
        expect(item.slides[2].header, 'Bridge');
        expect(item.slides[2].footer, 'Amazing Grace');

        final withAuthor = PlaylistItem.fromSong(
          song,
          songFooterFormat: AppSettings.songFooterTitleAndAuthor,
        );
        expect(withAuthor.slides[0].header, 'Verse 1');
        expect(withAuthor.slides[0].footer, 'Amazing Grace · John Newton');
      },
    );

    test(
      'SongVerseItem.resolveCueLabel expands compact tags and extracts stanza from legacy song headers',
      () {
        expect(
          SongVerseItem.resolveCueLabel(
            stanzaTag: 'V2',
            header: 'Amazing Grace - Verse 2',
            slideIndex: 1,
          ),
          'Verse 2',
        );
        expect(
          SongVerseItem.resolveCueLabel(
            stanzaTag: 'C',
            header: 'Amazing Grace - Chorus',
            slideIndex: 1,
          ),
          'Chorus',
        );
        expect(
          SongVerseItem.resolveCueLabel(
            stanzaTag: 'PC',
            header: 'Song - Pre-Chorus',
            slideIndex: 1,
          ),
          'Pre-Chorus',
        );
        expect(
          SongVerseItem.resolveCueLabel(
            stanzaTag: null,
            header: 'Amazing Grace - Bridge',
            slideIndex: 2,
          ),
          'Bridge',
        );
        expect(
          SongVerseItem.resolveCueLabel(
            stanzaTag: null,
            header: 'Amazing Grace',
            slideIndex: 3,
          ),
          'Verse 4',
        );
      },
    );
  });
}
