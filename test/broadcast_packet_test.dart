import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/models/broadcast_packet.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/verse_annotation.dart';

void main() {
  group('LiveBroadcastPacket Serialization Tests', () {
    test('slideUpdate serializes and deserializes accurately', () {
      const slide = ProjectionSlide(
        id: 'verse_john_3_16',
        category: SlideCategory.bible,
        header: 'John 3:16 (KJV)',
        body: 'For God so loved the world, that he gave his only begotten Son.',
        footer: 'King James Version',
        verseNumber: 16,
        showChords: true,
        chordTransposeSemitones: 2,
      );

      final packet = LiveBroadcastPacket.slideUpdate(
        sequence: 42,
        slide: slide,
        screenState: ScreenDisplayState.displayed,
      );

      expect(packet.type, equals(BroadcastPacketType.slideUpdate));
      expect(packet.sequence, equals(42));

      final json = packet.toJson();
      expect(json['type'], equals('SLIDE_UPDATE'));
      expect(json['sequence'], equals(42));
      expect(json['screenState'], equals('DISPLAYED'));
      expect(json['slide']['id'], equals('verse_john_3_16'));
      expect(json['slide']['showChords'], isTrue);
      expect(json['slide']['chordTransposeSemitones'], equals(2));

      final jsonStr = packet.toJsonString();
      expect(jsonStr, contains('verse_john_3_16'));

      // Deserialization round-trip
      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.slideUpdate));
      expect(restored.sequence, equals(42));
      expect(restored.slide?.id, equals('verse_john_3_16'));
      expect(restored.slide?.header, equals('John 3:16 (KJV)'));
      expect(restored.slide?.body, equals(slide.body));
      expect(restored.slide?.showChords, isTrue);
      expect(restored.slide?.chordTransposeSemitones, equals(2));
    });

    test('annotationDelta serializes compact payload without full slide data', () {
      final annotations = [
        VerseAnnotation(
          id: 'ann_test',
          startOffset: 4,
          endOffset: 12,
          types: const {EmphasisType.markerHighlight, EmphasisType.bold},
          customHighlightColorArgb: 0xFFF59E0B,
          createdAt: DateTime(2026),
        ),
      ];

      final packet = LiveBroadcastPacket.annotationDelta(
        sequence: 101,
        annotations: annotations,
        screenState: ScreenDisplayState.displayed,
      );

      final json = packet.toJson();
      expect(json['type'], equals('ANNOTATION_DELTA'));
      expect(json['sequence'], equals(101));
      expect(json.containsKey('slide'), isFalse);
      expect(json['annotations'].length, equals(1));
      expect(json['annotations'][0]['startOffset'], equals(4));
      expect(json['annotations'][0]['endOffset'], equals(12));
      expect(json['annotations'][0]['types'], contains('markerHighlight'));
      expect(json['annotations'][0]['types'], contains('bold'));

      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.annotationDelta));
      expect(restored.slide, isNull);
      expect(restored.annotations.length, equals(1));
      expect(restored.annotations[0].types.contains(EmphasisType.markerHighlight), isTrue);
      expect(restored.annotations[0].types.contains(EmphasisType.bold), isTrue);
    });

    test('alert packet serializes stage alert banner message', () {
      final packet = LiveBroadcastPacket.alert(
        sequence: 7,
        message: 'Nursery Alert: Child #402',
        screenState: ScreenDisplayState.displayed,
      );

      final json = packet.toJson();
      expect(json['type'], equals('ALERT'));
      expect(json['alert'], equals('Nursery Alert: Child #402'));

      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.alert));
      expect(restored.alertMessage, equals('Nursery Alert: Child #402'));
    });

    test('supports backward-compatible legacy type names without underscores', () {
      final legacySlide = LiveBroadcastPacket.fromJson({
        'type': 'SLIDEUPDATE',
        'sequence': 1,
        'screenState': 'DISPLAYED',
      });
      expect(legacySlide.type, equals(BroadcastPacketType.slideUpdate));

      final legacyDelta = LiveBroadcastPacket.fromJson({
        'type': 'ANNOTATIONDELTA',
        'sequence': 2,
        'screenState': 'DISPLAYED',
      });
      expect(legacyDelta.type, equals(BroadcastPacketType.annotationDelta));
    });
  });
}
