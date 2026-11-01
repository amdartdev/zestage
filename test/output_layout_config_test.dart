import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/fonts/font_manager.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OutputLayoutConfig Domain Model Tests', () {
    test('standard preset defines logical 3-element vertical flow', () {
      const config = OutputLayoutConfig.standard;
      final sorted = config.sortedElements;

      expect(sorted.length, equals(3));
      // sortedElements is a List<SlideElement> ordered by priority
      expect(sorted[0], equals(SlideElement.title));
      expect(sorted[1], equals(SlideElement.body));
      expect(sorted[2], equals(SlideElement.footer));

      expect(config.titleSpec.order, equals(0));
      expect(config.bodySpec.order, equals(1));
      expect(config.footerSpec.order, equals(2));

      expect(config.titleSpec.alignment, equals(TextAlign.center));
      expect(config.bodySpec.alignment, equals(TextAlign.center));
      expect(config.footerSpec.alignment, equals(TextAlign.center));
      expect(config.cardBackgroundOpacity, equals(0.0));
      expect(config.showCardBorder, isFalse);
    });

    test('lyricsCentered preset hides header and centers body and footer', () {
      const config = OutputLayoutConfig.lyricsCentered;
      expect(config.titleSpec.visible, isFalse);
      expect(config.bodySpec.alignment, equals(TextAlign.center));
      expect(config.footerSpec.alignment, equals(TextAlign.center));
    });

    test('titleBottom preset positions title after body', () {
      const config = OutputLayoutConfig.titleBottom;
      final sorted = config.sortedElements;

      expect(sorted[0], equals(SlideElement.body));
      expect(sorted[1], equals(SlideElement.footer));
      expect(sorted[2], equals(SlideElement.title));
    });

    test('defaultOverlay preset configures lower-third with card border and opacity', () {
      const config = OutputLayoutConfig.defaultOverlay;
      expect(config.cardBackgroundOpacity, equals(0.85));
      expect(config.showCardBorder, isTrue);
      expect(config.isLowerThird, isTrue);
      expect(config.verticalAlignment, equals(MainAxisAlignment.end));
      expect(config.titleSpec.showAccentBar, isTrue);
    });

    test('serializes and deserializes cleanly through JSON', () {
      const custom = OutputLayoutConfig(
        id: 'custom_layout',
        name: 'Custom Layout',
        titleSpec: ElementBoxSpec(
          order: 2,
          alignment: TextAlign.center,
          fontSizeScale: 1.2,
          visible: true,
          showAccentBar: false,
          spacingAfter: 10.0,
        ),
        bodySpec: ElementBoxSpec(
          order: 0,
          alignment: TextAlign.right,
          fontSizeScale: 1.4,
          visible: true,
          showAccentBar: false,
          spacingAfter: 16.0,
        ),
        footerSpec: ElementBoxSpec(
          order: 1,
          alignment: TextAlign.left,
          fontSizeScale: 0.9,
          visible: false,
          showAccentBar: false,
          spacingAfter: 4.0,
        ),
        cardBackgroundOpacity: 0.85,
        showCardBorder: true,
        isLowerThird: true,
      );

      final json = custom.toJson();
      final restored = OutputLayoutConfig.fromJson(json);

      expect(restored.cardBackgroundOpacity, equals(0.85));
      expect(restored.showCardBorder, isTrue);
      expect(restored.isLowerThird, isTrue);

      final titleSpec = restored.titleSpec;
      expect(titleSpec.order, equals(2));
      expect(titleSpec.alignment, equals(TextAlign.center));
      expect(titleSpec.fontSizeScale, equals(1.2));
      expect(titleSpec.visible, isTrue);
      expect(titleSpec.showAccentBar, isFalse);
      expect(titleSpec.spacingAfter, equals(10.0));

      final bodySpec = restored.bodySpec;
      expect(bodySpec.order, equals(0));
      expect(bodySpec.alignment, equals(TextAlign.right));

      final footerSpec = restored.footerSpec;
      expect(footerSpec.order, equals(1));
      expect(footerSpec.visible, isFalse);

      final sorted = restored.sortedElements;
      expect(sorted[0], equals(SlideElement.body));
      expect(sorted[1], equals(SlideElement.footer));
      expect(sorted[2], equals(SlideElement.title));
    });
  });

  group('FontManager Engine Tests', () {
    test('singleton loads curated typography collection', () {
      final manager = FontManager();
      manager.initialize();

      expect(manager.availableFonts, isNotEmpty);
      expect(FontManager.curatedFonts, isNotEmpty);

      // Verify essential church typography fonts exist
      final fontFamilies = manager.availableFonts.map((f) => f.family).toSet();
      expect(fontFamilies.contains('Inter'), isTrue);
      expect(fontFamilies.contains('Georgia'), isTrue);
      expect(fontFamilies.contains('Calibri'), isTrue);
      expect(fontFamilies.contains('Arial'), isTrue);
    });

    test('categorizes fonts properly', () {
      final manager = FontManager();
      manager.initialize();

      final sans = manager.fontsByCategory(FontCategory.sansSerif);
      expect(sans.any((f) => f.family == 'Inter'), isTrue);

      final serif = manager.fontsByCategory(FontCategory.serif);
      expect(serif.any((f) => f.family == 'Georgia'), isTrue);

      final display = manager.fontsByCategory(FontCategory.display);
      expect(display.any((f) => f.family == 'Impact'), isTrue);
    });

    test('getFontOrDefault returns exact font or safe fallback', () {
      final manager = FontManager();
      manager.initialize();

      final inter = manager.getFontOrDefault('Inter');
      expect(inter.family, equals('Inter'));

      final fallback = manager.getFontOrDefault('NonExistentFont123');
      expect(fallback.family, equals(FontManager.defaultFontFamily));
    });

    test('isCuratedFont identifies built-in presets correctly', () {
      final manager = FontManager();
      manager.initialize();

      expect(manager.isCuratedFont('Inter'), isTrue);
      expect(manager.isCuratedFont('Georgia'), isTrue);
      expect(manager.isCuratedFont('RandomNonCuratedFont'), isFalse);
    });
  });

  group('AppSettings & SettingsController Integration Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('layout_settings_test_');
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('AppSettings defaults contain standard layouts and default font', () {
      const settings = AppSettings.defaults;
      expect(settings.defaultFontFamily, equals('Cormorant Garamond'));
      expect(settings.broadcastLayout, equals(OutputLayoutConfig.standard));
      expect(settings.overlayLayout, equals(OutputLayoutConfig.defaultOverlay));
    });

    test('AppSettings serializes custom broadcast and overlay layouts', () {
      final custom = AppSettings.defaults.copyWith(
        defaultFontFamily: 'Georgia',
        broadcastLayout: OutputLayoutConfig.lyricsCentered,
        overlayLayout: OutputLayoutConfig.titleBottom,
      );

      final json = custom.toJson();
      final restored = AppSettings.fromJson(json);

      expect(restored.defaultFontFamily, equals('Georgia'));
      expect(restored.broadcastLayout, equals(OutputLayoutConfig.lyricsCentered));
      expect(restored.overlayLayout, equals(OutputLayoutConfig.titleBottom));
    });

    test('SettingsController mutates and persists layouts and font', () async {
      final controller = SettingsController();
      await controller.initialize(customDirectory: tempDir);

      expect(controller.settings.defaultFontFamily, equals('Cormorant Garamond'));

      await controller.setDefaultFontFamily('Georgia');
      expect(controller.settings.defaultFontFamily, equals('Georgia'));

      await controller.setBroadcastLayout(OutputLayoutConfig.scriptureClassic);
      expect(controller.settings.broadcastLayout, equals(OutputLayoutConfig.scriptureClassic));

      await controller.setOverlayLayout(OutputLayoutConfig.standard);
      expect(controller.settings.overlayLayout, equals(OutputLayoutConfig.standard));

      // Re-read from disk with a fresh controller
      final controller2 = SettingsController();
      await controller2.initialize(customDirectory: tempDir);

      expect(controller2.settings.defaultFontFamily, equals('Georgia'));
      expect(controller2.settings.broadcastLayout, equals(OutputLayoutConfig.scriptureClassic));
      expect(controller2.settings.overlayLayout, equals(OutputLayoutConfig.standard));
    });
  });
}
