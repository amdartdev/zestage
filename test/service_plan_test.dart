import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/service_plan.dart';
import 'package:zestage/domain/models/service_playlist.dart';
import 'package:zestage/domain/models/verse_annotation.dart';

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
}

