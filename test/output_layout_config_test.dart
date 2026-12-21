import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/fonts/font_manager.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/settings/ui/output_layout_designer_dialog.dart';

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

    test('plate styling defaults and legacy JSON stay backward compatible', () {
      const config = OutputLayoutConfig.defaultOverlay;
      expect(
        config.plateBackgroundColor,
        equals(OutputLayoutConfig.defaultPlateBackgroundColor),
      );
      expect(
        config.plateBorderColor,
        equals(OutputLayoutConfig.defaultPlateBorderColor),
      );
      expect(config.plateBackgroundType, equals(PlateBackgroundType.solid));
      expect(config.plateImagePath, isNull);
      expect(config.plateShaderId, isNull);
      expect(config.plateUsesImage, isFalse);
      expect(config.plateUsesShader, isFalse);

      final legacyJson = Map<String, dynamic>.from(config.toJson())
        ..remove('plateBackgroundColor')
        ..remove('plateBorderColor')
        ..remove('plateBackgroundType')
        ..remove('plateImagePath')
        ..remove('plateShaderId');
      final legacy = OutputLayoutConfig.fromJson(legacyJson);
      expect(
        legacy.plateBackgroundColor,
        equals(OutputLayoutConfig.defaultPlateBackgroundColor),
      );
      expect(
        legacy.plateBorderColor,
        equals(OutputLayoutConfig.defaultPlateBorderColor),
      );
      expect(legacy.plateBackgroundType, equals(PlateBackgroundType.solid));
      expect(legacy.plateImagePath, isNull);
      expect(legacy.plateShaderId, isNull);

      final unknownType = OutputLayoutConfig.fromJson({
        ...config.toJson(),
        'plateBackgroundType': 'not-a-real-type',
        'plateImagePath': '   ',
      });
      expect(
        unknownType.plateBackgroundType,
        equals(PlateBackgroundType.solid),
      );
      expect(unknownType.plateImagePath, isNull);
    });

    test('plate styling round-trips image and shader fields through JSON', () {
      final imageConfig = OutputLayoutConfig.defaultOverlay.copyWith(
        plateBackgroundColor: const Color(0xFF102030),
        plateBorderColor: const Color(0xFFA0B0C0),
        plateBackgroundType: PlateBackgroundType.image,
        plateImagePath: '/managed/media/plate_bg.png',
      );
      final restoredImage = OutputLayoutConfig.fromRawJson(
        imageConfig.toRawJson(),
      );
      expect(restoredImage, equals(imageConfig));
      expect(restoredImage.plateBackgroundType, equals(PlateBackgroundType.image));
      expect(restoredImage.plateUsesImage, isTrue);
      expect(restoredImage.plateImagePath, equals('/managed/media/plate_bg.png'));
      expect(restoredImage.plateBackgroundColor, equals(const Color(0xFF102030)));
      expect(restoredImage.plateBorderColor, equals(const Color(0xFFA0B0C0)));

      final shaderConfig = imageConfig.copyWith(
        plateBackgroundType: PlateBackgroundType.shader,
        clearPlateImagePath: true,
        plateShaderId: 'preset_cathedral_glass',
      );
      final restoredShader = OutputLayoutConfig.fromRawJson(
        shaderConfig.toRawJson(),
      );
      expect(restoredShader, equals(shaderConfig));
      expect(restoredShader.plateBackgroundType, equals(PlateBackgroundType.shader));
      expect(restoredShader.plateUsesShader, isTrue);
      expect(restoredShader.plateShaderId, equals('preset_cathedral_glass'));
      expect(restoredShader.plateImagePath, isNull);

      final cleared = shaderConfig.copyWith(clearPlateShaderId: true);
      expect(cleared.plateShaderId, isNull);
      expect(cleared.plateUsesShader, isFalse);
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

    test(
      'AppSettings formats song footer and round-trips saved layout templates and assignments',
      () {
        expect(
          AppSettings.formatSongFooter(
            'Amazing Grace',
            'John Newton',
            AppSettings.songFooterTitleOnly,
          ),
          equals('Amazing Grace'),
        );
        expect(
          AppSettings.formatSongFooter(
            'Amazing Grace',
            'John Newton',
            AppSettings.songFooterTitleAndAuthor,
          ),
          equals('Amazing Grace · John Newton'),
        );
        expect(
          AppSettings.formatSongFooter(
            'Amazing Grace',
            '   ',
            AppSettings.songFooterTitleAndAuthor,
          ),
          equals('Amazing Grace'),
        );

        final customBroadcast = OutputLayoutConfig.lyricsCentered.copyWith(
          id: 'tpl_sunday_worship',
          name: 'Sunday Worship',
          isLowerThird: false,
        );
        final customOverlay = OutputLayoutConfig.defaultOverlay.copyWith(
          id: 'tpl_stream_song',
          name: 'Stream Song Bar',
          isLowerThird: true,
        );

        final original = AppSettings.defaults.copyWith(
          songFooterFormat: AppSettings.songFooterTitleAndAuthor,
          savedLayoutTemplates: [customBroadcast, customOverlay],
          songBroadcastLayoutId: customBroadcast.id,
          bibleBroadcastLayoutId: OutputLayoutConfig.scriptureClassic.id,
          songOverlayLayoutId: customOverlay.id,
          bibleOverlayLayoutId: OutputLayoutConfig.defaultOverlay.id,
        );

        final restored = AppSettings.fromRawJson(original.toRawJson());
        expect(
          restored.songFooterFormat,
          equals(AppSettings.songFooterTitleAndAuthor),
        );
        expect(restored.savedLayoutTemplates.length, equals(2));
        expect(restored.customTemplatesFor(overlay: false).length, equals(1));
        expect(restored.customTemplatesFor(overlay: true).length, equals(1));
        expect(
          restored.findLayoutTemplateById(
            customBroadcast.id,
            overlay: false,
          )?.name,
          equals('Sunday Worship'),
        );
        expect(
          restored.resolveLayoutForCategory(
            SlideCategory.song,
            overlay: false,
          ).id,
          equals('tpl_sunday_worship'),
        );
        expect(
          restored.resolveLayoutForCategory(
            SlideCategory.bible,
            overlay: false,
          ).id,
          equals('scripture_classic'),
        );
        expect(
          restored.resolveLayoutForCategory(
            SlideCategory.song,
            overlay: true,
          ).id,
          equals('tpl_stream_song'),
        );
        expect(
          restored.resolveLayoutForCategory(
            SlideCategory.presentation,
            overlay: false,
          ),
          equals(restored.broadcastLayout),
        );
      },
    );

    test(
      'SettingsController saves, assigns, deletes layout templates (clearing assignments), and persists songFooterFormat',
      () async {
        final controller = SettingsController();
        await controller.initialize(customDirectory: tempDir);

        final tpl = OutputLayoutConfig.lyricsCentered.copyWith(
          id: 'tpl_worship_1',
          name: 'Worship Lyrics',
          isLowerThird: false,
        );
        await controller.saveLayoutTemplate(tpl);
        expect(controller.settings.savedLayoutTemplates.length, equals(1));

        // Upsert updates existing template in place
        final updatedTpl = tpl.copyWith(name: 'Worship Lyrics v2');
        await controller.saveLayoutTemplate(updatedTpl);
        expect(controller.settings.savedLayoutTemplates.length, equals(1));
        expect(
          controller.settings.savedLayoutTemplates.first.name,
          equals('Worship Lyrics v2'),
        );

        // Assign to Songs and set footer format
        await controller.assignContentLayout(
          category: SlideCategory.song,
          templateId: tpl.id,
          overlay: false,
        );
        await controller.setSongFooterFormat(
          AppSettings.songFooterTitleAndAuthor,
        );
        expect(controller.settings.songBroadcastLayoutId, equals(tpl.id));
        expect(
          controller.settings.songFooterFormat,
          equals(AppSettings.songFooterTitleAndAuthor),
        );

        // Deleting the template clears any assignment referencing it
        await controller.deleteLayoutTemplate(tpl.id);
        expect(controller.settings.savedLayoutTemplates, isEmpty);
        expect(controller.settings.songBroadcastLayoutId, isNull);

        // Verify disk persistence
        final reloaded = SettingsController();
        await reloaded.initialize(customDirectory: tempDir);
        expect(reloaded.settings.savedLayoutTemplates, isEmpty);
        expect(
          reloaded.settings.songFooterFormat,
          equals(AppSettings.songFooterTitleAndAuthor),
        );
      },
    );
  });

  group('BroadcastHub Automatic Content-Type Layout Switching', () {
    const bibleSlide = ProjectionSlide(
      id: 'b_1',
      category: SlideCategory.bible,
      header: 'John 3:16 (KJV)',
      body: 'For God so loved the world...',
      footer: 'KJV',
    );
    const songSlide = ProjectionSlide(
      id: 's_1',
      category: SlideCategory.song,
      header: 'Chorus',
      body: 'Amazing grace, how sweet the sound',
      footer: 'Amazing Grace',
      stanzaTag: 'Chorus',
    );
    const deckSlide = ProjectionSlide(
      id: 'd_1',
      category: SlideCategory.presentation,
      header: 'Welcome',
      body: 'Announcements',
      footer: '',
    );

    test(
      'switches broadcast and overlay layouts automatically for Song and Bible slides, but leaves Deck slides untouched',
      () {
        final hub = BroadcastHub(initialSlide: bibleSlide);
        addTearDown(hub.dispose);

        final songOverlay = OutputLayoutConfig.defaultOverlay.copyWith(
          id: 'tpl_song_ov',
          name: 'Song Overlay',
          isLowerThird: true,
        );
        hub.setContentLayouts(
          songBroadcast: OutputLayoutConfig.lyricsCentered,
          bibleBroadcast: OutputLayoutConfig.scriptureClassic,
          songOverlay: songOverlay,
          bibleOverlay: OutputLayoutConfig.defaultOverlay,
        );

        // Live slide was Bible -> immediately applies bibleBroadcast
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.scriptureClassic));

        // Projecting a Song switches both broadcast & overlay layouts
        hub.projectSlide(songSlide);
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.lyricsCentered));
        expect(hub.overlayLayout, equals(songOverlay));

        // Projecting a Deck slide (fromDeck: true) does not overwrite stored
        // broadcastLayout, but projects using the deck's native standard layout
        hub.projectSlide(bibleSlide, fromDeck: true);
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.lyricsCentered));
        expect(hub.projectedBroadcastLayout, equals(OutputLayoutConfig.standard));

        // Projecting a Presentation slide does not apply Song/Bible templates
        // and projects with its native standard layout
        hub.projectSlide(deckSlide);
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.lyricsCentered));
        expect(hub.projectedBroadcastLayout, equals(OutputLayoutConfig.standard));

        // Projecting a Bible slide switches back to scriptureClassic
        hub.projectSlide(bibleSlide);
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.scriptureClassic));
        expect(hub.overlayLayout, equals(OutputLayoutConfig.defaultOverlay));

        // Updating content layouts while frozen does NOT mutate active layout
        hub.setDisplayState(ScreenDisplayState.frozen);
        hub.setContentLayouts(
          bibleBroadcast: OutputLayoutConfig.titleBottom,
        );
        expect(
          hub.projectedBroadcastLayout,
          equals(OutputLayoutConfig.scriptureClassic),
        );
      },
    );

    test(
      'deck slides preserve their own background and standard layout on main outputs without clobbering library state',
      () {
        final hub = BroadcastHub(
          initialSlide: songSlide,
          initialBackground: BackgroundSpec.deepOcean,
          initialBroadcastLayout: OutputLayoutConfig.lyricsCentered,
        );
        addTearDown(hub.dispose);

        final styledDeckSlide = const ProjectionSlide(
          id: 'deck_s1',
          category: SlideCategory.custom,
          template: SlideTemplate.twoColumn,
          header: 'Sermon Point 1',
          body: 'Left side',
          secondaryBody: 'Right side',
          footer: 'Series Title',
          background: BackgroundSpec.warmGoldGlow,
        );

        // Library song uses global background and lyricsCentered layout
        expect(hub.projectedSlide.background, equals(BackgroundSpec.deepOcean));
        expect(
          hub.projectedBroadcastLayout,
          equals(OutputLayoutConfig.lyricsCentered),
        );

        // Projecting a deck slide keeps its own background and standard layout
        hub.projectSlide(styledDeckSlide, fromDeck: true);
        expect(hub.isLiveFromDeck, isTrue);
        expect(hub.isProjectedFromDeck, isTrue);
        expect(
          hub.projectedSlide.background,
          equals(BackgroundSpec.warmGoldGlow),
        );
        expect(hub.projectedBroadcastLayout, equals(OutputLayoutConfig.standard));
        expect(hub.broadcastLayout, equals(OutputLayoutConfig.lyricsCentered));
        expect(hub.activeBackground, equals(BackgroundSpec.deepOcean));

        // Live-editing a deck slide's background updates the projected background
        final updatedBgDeckSlide = styledDeckSlide.copyWith(
          background: BackgroundSpec.shaderStainedGlass,
        );
        hub.updateLiveSlide(updatedBgDeckSlide, fromDeck: true);
        expect(
          hub.projectedSlide.background,
          equals(BackgroundSpec.shaderStainedGlass),
        );

        // Changing global background does not overwrite a live deck slide
        hub.setBackground(BackgroundSpec.royalSanctuary);
        expect(hub.activeBackground, equals(BackgroundSpec.royalSanctuary));
        expect(
          hub.projectedSlide.background,
          equals(BackgroundSpec.shaderStainedGlass),
        );

        // Freezing on a deck slide preserves deck background & standard layout
        hub.setDisplayState(ScreenDisplayState.frozen);
        hub.projectSlide(songSlide);
        expect(hub.isProjectedFromDeck, isTrue);
        expect(
          hub.projectedSlide.background,
          equals(BackgroundSpec.shaderStainedGlass),
        );
        expect(hub.projectedBroadcastLayout, equals(OutputLayoutConfig.standard));

        // Unfreezing reveals the library song with global background & lyricsCentered
        hub.setDisplayState(ScreenDisplayState.frozen);
        expect(hub.isProjectedFromDeck, isFalse);
        expect(
          hub.projectedSlide.background,
          equals(BackgroundSpec.royalSanctuary),
        );
        expect(
          hub.projectedBroadcastLayout,
          equals(OutputLayoutConfig.lyricsCentered),
        );
      },
    );
  });

  group('OutputLayoutEditor Template & Assignment Widget Tests', () {
    testWidgets(
      'saves, assigns, updates, deletes custom templates and toggles Song preview & footer format',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'init',
            category: SlideCategory.bible,
            header: 'John 3:16 (KJV)',
            body: 'For God so loved the world...',
            footer: 'KJV',
          ),
        );
        addTearDown(hub.dispose);
        final settingsController = SettingsController();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: OutputLayoutEditor(
                hub: hub,
                settings: settingsController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Toggle Preview Content from Bible to Song while full 16:9 preview is visible
        await tester.tap(find.text('Song'));
        await tester.pumpAndSettle();

        // Summon floating Templates & Defaults drawer
        expect(find.text('Templates & Defaults'), findsOneWidget);
        await tester.tap(find.text('Templates & Defaults'));
        await tester.pumpAndSettle();

        // Honest empty state before any custom template is saved
        expect(
          find.text(
            'No custom templates saved yet. Adjust any region and click Save as Template.',
          ),
          findsOneWidget,
        );

        // Toggle Song Footer Format to Song Name + Author
        await tester.ensureVisible(find.text('Song Name + Author'));
        await tester.tap(find.text('Song Name + Author'));
        await tester.pumpAndSettle();
        expect(
          settingsController.settings.songFooterFormat,
          equals(AppSettings.songFooterTitleAndAuthor),
        );

        // Save as Template with empty validation check, then valid name
        await tester.ensureVisible(find.text('Save as Template'));
        await tester.tap(find.text('Save as Template'));
        await tester.pumpAndSettle();
        expect(find.text('Save Layout Template'), findsOneWidget);

        await tester.enterText(find.byType(TextField).last, '   ');
        await tester.tap(find.text('Save Template'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a template name before saving.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField).last, 'Sunday Worship');
        await tester.tap(find.text('Save Template'));
        await tester.pumpAndSettle();

        expect(settingsController.settings.savedLayoutTemplates.length, equals(1));
        expect(
          settingsController.settings.savedLayoutTemplates.first.name,
          equals('Sunday Worship'),
        );
        expect(find.text('Update Template'), findsOneWidget);

        // Assign saved template to Songs via controller & verify SONGS badge renders
        final savedId = settingsController.settings.savedLayoutTemplates.first.id;
        await settingsController.assignContentLayout(
          category: SlideCategory.song,
          templateId: savedId,
          overlay: false,
        );
        await tester.pumpAndSettle();
        expect(find.text('SONGS'), findsOneWidget);

        // Delete custom template via confirmation dialog
        await tester.ensureVisible(find.byTooltip('Delete template "Sunday Worship"'));
        await tester.tap(find.byTooltip('Delete template "Sunday Worship"'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Layout Template?'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(settingsController.settings.savedLayoutTemplates, isEmpty);
        expect(settingsController.settings.songBroadcastLayoutId, isNull);
      },
    );

    testWidgets(
      'loads assigned template when switching Bible and Song preview tabs and tucks floating drawer cleanly',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'init',
            category: SlideCategory.bible,
            header: 'John 3:16 (KJV)',
            body: 'For God so loved the world...',
            footer: 'KJV',
          ),
        );
        addTearDown(hub.dispose);
        final settingsController = SettingsController();
        await settingsController.assignContentLayout(
          category: SlideCategory.bible,
          templateId: OutputLayoutConfig.scriptureClassic.id,
          overlay: false,
        );
        await settingsController.assignContentLayout(
          category: SlideCategory.song,
          templateId: OutputLayoutConfig.lyricsCentered.id,
          overlay: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: OutputLayoutEditor(
                hub: hub,
                settings: settingsController,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Floating drawer starts dismissed (not mounted in tree)
        expect(find.text('Templates & Content Defaults'), findsNothing);

        // Bible tab loads Scripture Classic (Title/Header visible -> Header region outline present)
        expect(find.textContaining('HEADER ('), findsOneWidget);

        // Switching to Song tab loads Lyrics Centered (Title/Header hidden -> no Header outline)
        await tester.tap(find.text('Song'));
        await tester.pumpAndSettle();
        expect(find.textContaining('HEADER ('), findsNothing);

        // Switching back to Bible tab restores Scripture Classic
        await tester.tap(find.text('Bible'));
        await tester.pumpAndSettle();
        expect(find.textContaining('HEADER ('), findsOneWidget);

        // Summon floating drawer and close it via close button
        await tester.tap(find.text('Templates & Defaults'));
        await tester.pumpAndSettle();
        expect(find.text('Templates & Content Defaults'), findsOneWidget);

        await tester.tap(find.byTooltip('Hide panel (Esc)'));
        await tester.pumpAndSettle();
        expect(find.text('Templates & Content Defaults'), findsNothing);
      },
    );
  });
}
