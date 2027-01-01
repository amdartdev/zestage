import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scripture_listener/scripture_listener.dart';
import 'package:zestage/core/scripture_listener/live_scripture_controller.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/settings/models/app_settings.dart';
import 'package:zestage/settings/services/settings_controller.dart';
import 'package:zestage/studio_ui/components/scripture_listener/auto_project_controls.dart';

void main() {
  group('AppSettings Live Transcription & Auto-Project defaults', () {
    test('defaults to Parakeet offline, Auto-Project OFF, and 90% base confidence', () {
      const defaults = AppSettings.defaults;
      expect(defaults.asrEngineMode, 'parakeet');
      expect(defaults.defaultLocalSpeechModelId, 'parakeet-tdt-0.6b-v2-int8');
      expect(defaults.scriptureListenerAutoProject, isFalse);
      expect(defaults.scriptureListenerAutoProjectConfidence, 0.90);
      expect(defaults.scriptureListenerAutoProjectFollowUps, isFalse);
      expect(defaults.scriptureListenerUseLoopback, isFalse);

      final updated = defaults.copyWith(
        asrEngineMode: 'auto',
        scriptureListenerAutoProject: true,
        scriptureListenerAutoProjectConfidence: 0.85,
        scriptureListenerAutoProjectFollowUps: true,
        scriptureListenerUseLoopback: true,
      );
      final restored = AppSettings.fromJson(updated.toJson());
      expect(restored.asrEngineMode, 'auto');
      expect(restored.scriptureListenerAutoProject, isTrue);
      expect(restored.scriptureListenerAutoProjectConfidence, 0.85);
      expect(restored.scriptureListenerAutoProjectFollowUps, isTrue);
      expect(restored.scriptureListenerUseLoopback, isTrue);
    });
  });

  group('LiveScriptureController Auto-Project Gate', () {
    ScriptureListenerEngine createSampleEngine() =>
        ScriptureListenerEngine(const [
          IndexedBibleVerse(
            book: 'John',
            chapter: 3,
            verse: 16,
            text:
                'For God so loved the world that He gave His only begotten Son, that whoever believes in Him should not perish but have everlasting life.',
          ),
          IndexedBibleVerse(
            book: 'Psalms',
            chapter: 23,
            verse: 4,
            text:
                'Yea, though I walk through the valley of the shadow of death, I will fear no evil; for You are with me.',
          ),
        ]);

    test('never auto-projects when Auto-Project is OFF', () {
      final sampleEngine = createSampleEngine();
      final settings = SettingsController();
      final projected = <String>[];
      final ctrl = LiveScriptureController(
        settingsController: settings,
        bibleService: BibleService(),
        isScreenBlanked: () => false,
        onAutoProjectReference: projected.add,
      );
      addTearDown(ctrl.dispose);

      ctrl.handleTranscript(
        'Turn to John 3:16 right now',
        isFinal: true,
        source: 'parakeet',
        engineOverride: sampleEngine,
      );

      expect(projected, isEmpty);
      expect(ctrl.suggestions, hasLength(1));
      expect(ctrl.suggestions.first.reference, 'John 3:16');
      expect(ctrl.suggestions.first.wasAutoProjected, isFalse);
    });

    test('auto-projects exact matches >= 90%, respects cooldown and blackout guard', () async {
      final sampleEngine = createSampleEngine();
      final settings = SettingsController(
        initialSettings: AppSettings.defaults.copyWith(
          scriptureListenerAutoProject: true,
          scriptureListenerAutoProjectConfidence: 0.90,
        ),
      );
      var blanked = false;
      final projected = <String>[];
      final ctrl = LiveScriptureController(
        settingsController: settings,
        bibleService: BibleService(),
        isScreenBlanked: () => blanked,
        onAutoProjectReference: projected.add,
      );
      addTearDown(ctrl.dispose);

      final t0 = DateTime(2026, 12, 30, 10, 0, 0);
      ctrl.handleTranscript(
        'Open your Bibles to John 3:16',
        isFinal: true,
        source: 'parakeet',
        engineOverride: sampleEngine,
        now: t0,
      );
      expect(projected, ['John 3:16']);
      expect(ctrl.suggestions.first.wasAutoProjected, isTrue);

      // Within 3-second cooldown -> queued manually, NOT auto-projected
      ctrl.handleTranscript(
        'Also look at Romans 8:28',
        isFinal: true,
        source: 'parakeet',
        engineOverride: sampleEngine,
        now: t0.add(const Duration(seconds: 1)),
      );
      expect(projected, ['John 3:16']);

      // Lower confidence indirect match (< 90%) -> queued manually, NOT auto-projected
      const lowConfSuggestion = ScriptureSuggestion(
        kind: ScriptureMatchKind.indirectQuote,
        reference: 'Psalms 23:4',
        confidence: 0.82,
        band: ScriptureConfidenceBand.confident,
      );
      expect(
        ctrl.shouldAutoProject(
          lowConfSuggestion,
          screenBlanked: false,
          now: t0.add(const Duration(seconds: 10)),
        ),
        isFalse,
      );

      // Screen blanked (Blackout/Clear) -> blocked even for 100% match after cooldown
      blanked = true;
      ctrl.handleTranscript(
        'Turn to Genesis 1:1',
        isFinal: true,
        source: 'parakeet',
        engineOverride: sampleEngine,
        now: t0.add(const Duration(seconds: 12)),
      );
      expect(projected, ['John 3:16']);
    });

    test('gates contextualFollowUp auto-projection behind opt-in setting, cooldown, and blackout', () async {
      final sampleEngine = createSampleEngine();
      final settings = SettingsController(
        initialSettings: AppSettings.defaults.copyWith(
          scriptureListenerAutoProject: true,
          scriptureListenerAutoProjectConfidence: 0.90,
          scriptureListenerAutoProjectFollowUps: false,
        ),
      );
      var blanked = false;
      final projected = <String>[];
      final ctrl = LiveScriptureController(
        settingsController: settings,
        bibleService: BibleService(),
        isScreenBlanked: () => blanked,
        onAutoProjectReference: projected.add,
      );
      addTearDown(ctrl.dispose);

      const followUp = ScriptureSuggestion(
        kind: ScriptureMatchKind.contextualFollowUp,
        reference: 'John 3:17',
        confidence: 0.85,
        band: ScriptureConfidenceBand.confident,
      );
      const chapterRef = ScriptureSuggestion(
        kind: ScriptureMatchKind.chapterReference,
        reference: 'Romans 8:1',
        confidence: 0.85,
        band: ScriptureConfidenceBand.confident,
      );

      final t0 = DateTime(2026, 12, 30, 10, 0, 0);

      // Follow-up toggle OFF -> blocked
      expect(
        ctrl.shouldAutoProject(followUp, screenBlanked: false, now: t0),
        isFalse,
      );

      // Follow-up toggle ON -> allowed, while chapterReference (0.85 < 0.90) stays blocked
      await settings.updateSettings(
        settings.settings.copyWith(scriptureListenerAutoProjectFollowUps: true),
      );
      expect(
        ctrl.shouldAutoProject(followUp, screenBlanked: false, now: t0),
        isTrue,
      );
      expect(
        ctrl.shouldAutoProject(chapterRef, screenBlanked: false, now: t0),
        isFalse,
      );

      // Blackout guard still blocks follow-ups
      expect(
        ctrl.shouldAutoProject(followUp, screenBlanked: true, now: t0),
        isFalse,
      );

      // Trigger an auto-projection via handleTranscript to arm the 3s cooldown
      ctrl.handleTranscript(
        'Open your Bibles to John 3:16',
        isFinal: true,
        source: 'parakeet',
        engineOverride: sampleEngine,
        now: t0,
      );
      expect(projected, ['John 3:16']);

      // Within 3s cooldown -> follow-up blocked
      expect(
        ctrl.shouldAutoProject(
          followUp,
          screenBlanked: false,
          now: t0.add(const Duration(seconds: 2)),
        ),
        isFalse,
      );

      // After 3s cooldown -> follow-up allowed again
      expect(
        ctrl.shouldAutoProject(
          followUp,
          screenBlanked: false,
          now: t0.add(const Duration(seconds: 4)),
        ),
        isTrue,
      );

      // Turning master Auto-Project OFF blocks follow-ups even if sub-toggle is ON
      await settings.updateSettings(
        settings.settings.copyWith(scriptureListenerAutoProject: false),
      );
      expect(
        ctrl.shouldAutoProject(
          followUp,
          screenBlanked: false,
          now: t0.add(const Duration(seconds: 10)),
        ),
        isFalse,
      );
    });

    test('retains full session transcript history with multi-term search and notes export', () async {
      final ctrl = LiveScriptureController(
        settingsController: SettingsController(),
        bibleService: BibleService(),
        isScreenBlanked: () => false,
        onAutoProjectReference: (_) {},
      );
      addTearDown(ctrl.dispose);

      final base = DateTime(2026, 12, 30, 10, 0, 0);
      for (var i = 0; i < 20; i++) {
        ctrl.handleTranscript(
          i == 5
              ? 'Revelation will bring faith and dissipate fear.'
              : 'Sermon point number $i about grace and truth.',
          isFinal: true,
          source: 'parakeet',
          now: base.add(Duration(seconds: i * 5)),
        );
      }

      // Stopping listening must NOT wipe the open-session transcript history
      await ctrl.stopListening();
      expect(ctrl.sessionTranscripts.length, 20);

      final hits = ctrl.searchTranscripts('faith fear');
      expect(hits, hasLength(1));
      expect(hits.first.text, contains('dissipate fear'));

      final notes = ctrl.formatTranscriptForNotes(filterQuery: 'faith fear');
      expect(
        notes,
        '[10:00:25] Revelation will bring faith and dissipate fear.',
      );
    });

    test('coalesces clipped and overlapped chunks into clean complete sentences', () {
      final ctrl = LiveScriptureController(
        settingsController: SettingsController(),
        bibleService: BibleService(),
        isScreenBlanked: () => false,
        onAutoProjectReference: (_) {},
      );
      addTearDown(ctrl.dispose);

      final t0 = DateTime(2026, 12, 30, 10, 5, 0);
      ctrl.handleTranscript(
        'The bible says in John that who',
        isFinal: true,
        source: 'parakeet',
        now: t0,
      );
      ctrl.handleTranscript(
        'whosoever believes in Him shall not perish.',
        isFinal: true,
        source: 'parakeet',
        now: t0.add(const Duration(seconds: 2)),
      );

      expect(ctrl.sessionTranscripts, hasLength(1));
      expect(
        ctrl.sessionTranscripts.first.text,
        'The bible says in John that whosoever believes in Him shall not perish.',
      );
    });
  });

  group('AutoProjectControls widget', () {
    testWidgets('hides slider and follow-up toggle when OFF and reveals both when toggled ON', (
      tester,
    ) async {
      var enabled = false;
      var confidence = 0.90;
      var followUps = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: StudioTheme.darkTheme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AutoProjectControls(
                enabled: enabled,
                minConfidence: confidence,
                autoProjectFollowUps: followUps,
                onEnabledChanged: (v) => setState(() => enabled = v),
                onConfidenceChanged: (v) => setState(() => confidence = v),
                onAutoProjectFollowUpsChanged: (v) =>
                    setState(() => followUps = v),
              ),
            ),
          ),
        ),
      );

      expect(find.text('MANUAL ONLY'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Auto-project follow-up verses'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('settings-auto-project-switch')));
      await tester.pumpAndSettle();

      expect(find.text('≥ 90%'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('Auto-project follow-up verses'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('settings-auto-project-followups-switch')),
      );
      await tester.pumpAndSettle();
      expect(followUps, isTrue);
    });
  });
}
