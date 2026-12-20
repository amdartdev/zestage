import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/models/broadcast_packet.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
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

    test('typographyUpdate serializes and deserializes spec accurately', () {
      const typo = BroadcastTypographySpec(
        fontFamily: 'Montserrat',
        fontSize: 28.0,
        isBold: true,
        isItalic: false,
        isStrikethrough: false,
        textAlign: TextAlign.center,
        customTextColor: Color(0xFFFFFFFF),
      );

      final packet = LiveBroadcastPacket.typographyUpdate(
        sequence: 12,
        typography: typo,
        screenState: ScreenDisplayState.displayed,
      );

      final json = packet.toJson();
      expect(json['type'], equals('TYPOGRAPHY_UPDATE'));
      expect(json['sequence'], equals(12));
      expect(json['typography']['fontFamily'], equals('Montserrat'));
      expect(json['typography']['fontSize'], equals(28.0));
      expect(json['typography']['isBold'], isTrue);

      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.typographyUpdate));
      expect(restored.typography?.fontFamily, equals('Montserrat'));
      expect(restored.typography?.fontSize, equals(28.0));
      expect(restored.typography?.isBold, isTrue);
    });

    test('layoutUpdate serializes and deserializes layout config accurately', () {
      const config = OutputLayoutConfig.lyricsCentered;

      final packet = LiveBroadcastPacket.layoutUpdate(
        sequence: 15,
        layout: config,
        screenState: ScreenDisplayState.displayed,
      );

      final json = packet.toJson();
      expect(json['type'], equals('LAYOUT_UPDATE'));
      expect(json['sequence'], equals(15));
      expect(json['layout']['bodySpec']['alignment'], equals('center'));

      final restored = LiveBroadcastPacket.fromJson(json);
      expect(restored.type, equals(BroadcastPacketType.layoutUpdate));
      expect(restored.layout?.bodySpec.alignment, equals(TextAlign.center));
      expect(restored.layout?.titleSpec.order, equals(0));
    });

    test('layoutUpdate carries plate customization fields for OBS overlay', () {
      final config = OutputLayoutConfig.defaultOverlay.copyWith(
        plateBackgroundColor: const Color(0xFF112233),
        plateBorderColor: const Color(0xFF445566),
        plateBackgroundType: PlateBackgroundType.image,
        plateImagePath: r'C:\media\plate_bg.png',
        plateShaderId: 'worship_silk',
      );
      final packet = LiveBroadcastPacket.layoutUpdate(
        sequence: 16,
        layout: config,
        screenState: ScreenDisplayState.displayed,
      );
      final restored = LiveBroadcastPacket.fromJson(packet.toJson());
      expect(restored.layout, equals(config));
      expect(restored.layout?.plateBackgroundColor, equals(const Color(0xFF112233)));
      expect(restored.layout?.plateBorderColor, equals(const Color(0xFF445566)));
      expect(restored.layout?.plateBackgroundType, equals(PlateBackgroundType.image));
      expect(restored.layout?.plateImagePath, equals(r'C:\media\plate_bg.png'));
      expect(restored.layout?.plateShaderId, equals('worship_silk'));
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
