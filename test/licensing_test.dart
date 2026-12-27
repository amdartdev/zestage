import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/core/licensing/license_config.dart';
import 'package:zestage/core/licensing/license_controller.dart';
import 'package:zestage/core/licensing/license_models.dart';
import 'package:zestage/core/licensing/license_verifier.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/studio_ui/components/licensing/evaluation_reminder_dialog.dart';
import 'package:zestage/studio_ui/components/licensing/license_purchase.dart';
import 'package:zestage/studio_ui/components/navigation/studio_workspace_rail.dart';
import 'package:zestage/studio_ui/workspaces/settings_license.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LicenseConfig (Dev/Test vs Release/Live isolation)', () {
    test('release mode is locked to live docs URL and production public key', () {
      final config = LicenseConfig.resolve(
        isReleaseMode: true,
        envOverride: 'test',
        testCheckoutUrlOverride: 'https://evil.example',
        testPublicKeyOverride: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
      );
      expect(config.environment, LicenseEnvironment.live);
      expect(config.isLiveMode, isTrue);
      expect(config.isTestMode, isFalse);
      expect(config.purchaseUrl, LicenseConfig.liveDocsLicenseUrl);
      expect(config.publicKeyBase64, LicenseVerifier.defaultPublicKeyBase64);
    });

    test('dev mode defaults to test checkout URL and test public key', () {
      final config = LicenseConfig.resolve(isReleaseMode: false);
      expect(config.environment, LicenseEnvironment.test);
      expect(config.isTestMode, isTrue);
      expect(config.purchaseUrl, LicenseConfig.defaultTestCheckoutUrl);
      expect(config.publicKeyBase64, LicenseConfig.defaultTestPublicKeyBase64);
    });

    test('dev mode supports explicit live override and custom test overrides', () {
      final liveInDev = LicenseConfig.resolve(
        isReleaseMode: false,
        envOverride: 'live',
      );
      expect(liveInDev.isLiveMode, isTrue);
      expect(liveInDev.purchaseUrl, LicenseConfig.liveDocsLicenseUrl);
      expect(liveInDev.publicKeyBase64, LicenseVerifier.defaultPublicKeyBase64);

      final customTest = LicenseConfig.resolve(
        isReleaseMode: false,
        testCheckoutUrlOverride: 'https://custom-test.example',
        testPublicKeyOverride: 'custom-test-key',
      );
      expect(customTest.isTestMode, isTrue);
      expect(customTest.purchaseUrl, 'https://custom-test.example');
      expect(customTest.publicKeyBase64, 'custom-test-key');
    });
  });

  group('LicenseVerifier (Offline Ed25519)', () {
    test('verifies an interoperable checkout service license key', () async {
      final fixture = jsonDecode(
        File('services/license_checkout/test/fixtures/interop.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final key = fixture['key'] as String;
      final verifier = LicenseVerifier(
        publicKeyBase64: fixture['publicKey'] as String,
      );
      final result = await verifier.verifyKey(key);
      expect(result.success, isTrue);
      expect(result.payload!.licenseId, 'ZST-STRIPE-INTEROP');
      expect(result.payload!.licensee, 'Grace Church');
      expect(result.payload!.tier, LicenseTier.church);
      expect((await LicenseVerifier().verifyKey(key)).success, isFalse);
    });

    test('signs and verifies a valid license payload offline', () async {
      final pair = await LicenseVerifier.generateKeyPair();
      final payload = LicensePayload(
        licenseId: 'ZST-2026-001',
        licensee: 'Grace Community Church',
        email: 'media@grace.org',
        tier: LicenseTier.church,
        issuedAt: DateTime.utc(2026, 12, 16, 10, 0),
      );

      final signedKey = await LicenseVerifier.signPayload(
        payload: payload,
        privateSeedBase64: pair.privateSeedBase64,
      );
      expect(signedKey.startsWith('ZESTAGE-LIC1.'), isTrue);

      final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
      final result = await verifier.verifyKey(signedKey);

      expect(result.success, isTrue);
      expect(result.payload, isNotNull);
      expect(result.payload!.licenseId, 'ZST-2026-001');
      expect(result.payload!.licensee, 'Grace Community Church');
      expect(result.payload!.email, 'media@grace.org');
      expect(result.payload!.tier, LicenseTier.church);
      expect(result.payload!.issuedAt, DateTime.utc(2026, 12, 16, 10, 0));

      // Whitespace/newlines wrapped around a pasted key should still verify.
      final wrapped =
          '  ${signedKey.substring(0, 20)}\n${signedKey.substring(20)}  ';
      final wrappedResult = await verifier.verifyKey(wrapped);
      expect(wrappedResult.success, isTrue);
    });

    test('rejects tampered, wrong-key, empty, and malformed keys', () async {
      final pairA = await LicenseVerifier.generateKeyPair();
      final pairB = await LicenseVerifier.generateKeyPair();
      final payload = LicensePayload(
        licenseId: 'ZST-002',
        licensee: 'New Hope Fellowship',
        email: 'booth@newhope.org',
        tier: LicenseTier.multiCampus,
        issuedAt: DateTime.utc(2026, 12, 16),
      );
      final keyFromA = await LicenseVerifier.signPayload(
        payload: payload,
        privateSeedBase64: pairA.privateSeedBase64,
      );

      final verifierA = LicenseVerifier(publicKeyBase64: pairA.publicKeyBase64);
      final verifierB = LicenseVerifier(publicKeyBase64: pairB.publicKeyBase64);

      expect((await verifierA.verifyKey('')).success, isFalse);
      expect((await verifierA.verifyKey('NOT-A-KEY')).success, isFalse);
      expect((await verifierB.verifyKey(keyFromA)).success, isFalse);

      // Tamper with payload segment
      final parts = keyFromA.split('.');
      final tampered =
          '${parts[0]}.${parts[1].substring(0, parts[1].length - 1)}A.${parts[2]}';
      expect((await verifierA.verifyKey(tampered)).success, isFalse);
    });

    test('rejects validly signed keys whose licenseId hash is revoked offline', () async {
      final pair = await LicenseVerifier.generateKeyPair();
      final payload = LicensePayload(
        licenseId: 'ZST-REFUNDED-001',
        licensee: 'Refunded Church',
        email: 'refund@example.org',
        tier: LicenseTier.church,
        issuedAt: DateTime.utc(2026, 12, 26),
      );
      final signedKey = await LicenseVerifier.signPayload(
        payload: payload,
        privateSeedBase64: pair.privateSeedBase64,
      );
      final hash = await LicenseVerifier.hashLicenseId('  ZST-REFUNDED-001  ');
      expect(hash, hasLength(64));
      expect(hash, await LicenseVerifier.hashLicenseId('ZST-REFUNDED-001'));

      final activeVerifier = LicenseVerifier(
        publicKeyBase64: pair.publicKeyBase64,
        revokedLicenseIdHashes: const <String>{},
      );
      expect((await activeVerifier.verifyKey(signedKey)).success, isTrue);

      final revokedVerifier = LicenseVerifier(
        publicKeyBase64: pair.publicKeyBase64,
        revokedLicenseIdHashes: {hash},
      );
      final result = await revokedVerifier.verifyKey(signedKey);
      expect(result.success, isFalse);
      expect(result.isRevoked, isTrue);
      expect(result.errorMessage, contains('revoked'));
    });
  });

  group('LicenseController (40-Day WinRAR Evaluation & Persistence)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('zestage_license_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('tracks 40-day evaluation window, persists activation, and clears cleanly', () async {
      final pair = await LicenseVerifier.generateKeyPair();
      final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
      var now = DateTime.utc(2026, 1, 1);

      final controller = LicenseController(
        verifier: verifier,
        clock: () => now,
      );
      await controller.initialize(customDirectory: tempDir);

      expect(controller.state.status, EvaluationStatus.evaluating);
      expect(controller.state.daysRemaining, 40);
      expect(controller.state.shouldPromptOnStartup, isFalse);

      // Advance 45 days on a fresh startup -> evaluationEnded, prompts once
      now = DateTime.utc(2026, 2, 15);
      final expiredController = LicenseController(
        verifier: verifier,
        clock: () => now,
      );
      await expiredController.initialize(customDirectory: tempDir);

      expect(expiredController.state.status, EvaluationStatus.evaluationEnded);
      expect(expiredController.state.daysRemaining, 0);
      expect(expiredController.state.shouldPromptOnStartup, isTrue);

      // Activate a valid offline key
      final key = await LicenseVerifier.signPayload(
        payload: LicensePayload(
          licenseId: 'ZST-CHURCH-1',
          licensee: 'Calvary Sanctuary',
          email: 'admin@calvary.org',
          tier: LicenseTier.church,
          issuedAt: now,
        ),
        privateSeedBase64: pair.privateSeedBase64,
      );
      final res = await expiredController.activateKey(key);
      expect(res.success, isTrue);
      expect(expiredController.isLicensed, isTrue);
      expect(expiredController.state.shouldPromptOnStartup, isFalse);

      // Reload from disk on a brand-new controller -> stays licensed offline
      final reloaded = LicenseController(verifier: verifier, clock: () => now);
      await reloaded.initialize(customDirectory: tempDir);
      expect(reloaded.isLicensed, isTrue);
      expect(reloaded.state.payload?.licensee, 'Calvary Sanctuary');

      // Clear license -> returns to evaluationEnded
      await reloaded.clearLicense();
      expect(reloaded.isLicensed, isFalse);
      expect(reloaded.state.status, EvaluationStatus.evaluationEnded);

      controller.dispose();
      expiredController.dispose();
      reloaded.dispose();
    });

    test('multi-campus keys carry the extra campus count', () async {
      final pair = await LicenseVerifier.generateKeyPair();
      final verifier = LicenseVerifier(
        publicKeyBase64: pair.publicKeyBase64,
      );
      final key = await LicenseVerifier.signPayload(
        payload: LicensePayload(
          licenseId: 'ZST-CAMPUS-3',
          licensee: 'Grace Church',
          email: 'media@grace.org',
          tier: LicenseTier.multiCampus,
          issuedAt: DateTime.utc(2026, 5, 1),
          extraCampuses: 2,
        ),
        privateSeedBase64: pair.privateSeedBase64,
      );
      final result = await verifier.verifyKey(key);
      expect(result.success, isTrue);
      expect(result.payload?.extraCampuses, 2);
      expect(result.payload?.campusesCovered, 3);
    });

    test('startup gracefully reverts to evaluation mode if stored key is revoked', () async {
      final pair = await LicenseVerifier.generateKeyPair();
      final now = DateTime.utc(2026, 1, 10);
      final key = await LicenseVerifier.signPayload(
        payload: LicensePayload(
          licenseId: 'ZST-REVOKE-STARTUP',
          licensee: 'Grace Church',
          email: 'media@grace.org',
          tier: LicenseTier.church,
          issuedAt: now,
        ),
        privateSeedBase64: pair.privateSeedBase64,
      );

      // Initially activate with an unrevoked verifier
      final initialController = LicenseController(
        verifier: LicenseVerifier(
          publicKeyBase64: pair.publicKeyBase64,
          revokedLicenseIdHashes: const <String>{},
        ),
        clock: () => now,
      );
      await initialController.initialize(customDirectory: tempDir);
      expect((await initialController.activateKey(key)).success, isTrue);
      expect(initialController.isLicensed, isTrue);
      initialController.dispose();

      // Simulate upgrading to a release whose offline revocation list includes this key
      final revokedHash = await LicenseVerifier.hashLicenseId('ZST-REVOKE-STARTUP');
      final upgradedController = LicenseController(
        verifier: LicenseVerifier(
          publicKeyBase64: pair.publicKeyBase64,
          revokedLicenseIdHashes: {revokedHash},
        ),
        clock: () => now,
      );
      await upgradedController.initialize(customDirectory: tempDir);
      expect(upgradedController.isLicensed, isFalse);
      expect(upgradedController.storedRawKey, isNull);
      expect(upgradedController.state.status, EvaluationStatus.evaluating);
      upgradedController.dispose();
    });
  });

  group('Licensing UI Widgets', () {
    testWidgets('opens the checkout and copies the link if launching fails', (
      tester,
    ) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      Uri? launched;
      expect(
        await openLicensePurchase(
          launch: (uri) async {
            launched = uri;
            return true;
          },
        ),
        isTrue,
      );
      expect(launched.toString(), LicenseController.purchaseUrl);
      expect(copied, isEmpty);
      expect(await openLicensePurchase(launch: (_) async => false), isFalse);
      expect(copied, [LicenseController.purchaseUrl]);
    });

    testWidgets(
      'EvaluationReminderDialog allows instant dismissal and inline key activation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pair = await LicenseVerifier.generateKeyPair();
        final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
        final now = DateTime.utc(2026, 3, 1);
        final controller = LicenseController(
          verifier: verifier,
          clock: () => now,
          initialFirstRunAt: DateTime.utc(2026, 1, 1),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => EvaluationReminderDialog.show(
                    context: ctx,
                    licenseController: controller,
                  ),
                  child: const Text('Open Reminder'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Reminder'));
        await tester.pumpAndSettle();
        expect(find.text('Support Zestage'), findsOneWidget);
        expect(find.text('Continue Evaluating'), findsOneWidget);

        // Expand inline key entry and test invalid key error
        await tester.tap(find.text('Enter License Key'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'bad-key');
        await tester.tap(find.text('Activate Key'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Invalid key format'), findsOneWidget);

        // Activate a valid signed key
        final validKey = await LicenseVerifier.signPayload(
          payload: LicensePayload(
            licenseId: 'ZST-UI-1',
            licensee: 'Grace Chapel',
            email: 'tech@gracechapel.org',
            tier: LicenseTier.supporter,
            issuedAt: now,
          ),
          privateSeedBase64: pair.privateSeedBase64,
        );
        await tester.enterText(find.byType(TextField), validKey);
        await tester.tap(find.text('Activate Key'));
        await tester.pumpAndSettle();

        expect(controller.isLicensed, isTrue);
        expect(find.text('Support Zestage'), findsNothing);
      },
    );

    testWidgets(
      'SettingsLicenseSection activates a key and removes it with confirmation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pair = await LicenseVerifier.generateKeyPair();
        final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
        final now = DateTime.utc(2026, 1, 10);
        final controller = LicenseController(
          verifier: verifier,
          clock: () => now,
          initialFirstRunAt: DateTime.utc(2026, 1, 1),
        );
        addTearDown(controller.dispose);
        final feedback = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: SettingsLicenseSection(
                  controller: controller,
                  onFeedback: feedback.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('EVALUATION · 31 DAYS LEFT'), findsOneWidget);

        final key = await LicenseVerifier.signPayload(
          payload: LicensePayload(
            licenseId: 'ZST-SET-1',
            licensee: 'Faith Tabernacle',
            email: 'media@faithtab.org',
            tier: LicenseTier.multiCampus,
            issuedAt: now,
          ),
          privateSeedBase64: pair.privateSeedBase64,
        );

        await tester.enterText(find.byType(TextField), key);
        await tester.tap(find.text('Activate License'));
        await tester.pumpAndSettle();

        expect(find.text('LICENSED'), findsOneWidget);
        expect(find.text('Licensed to Faith Tabernacle'), findsOneWidget);
        expect(feedback, contains('Activated license for Faith Tabernacle'));

        // Remove license with confirmation dialog
        await tester.tap(find.text('Remove License'));
        await tester.pumpAndSettle();
        expect(find.text('Remove License From This PC?'), findsOneWidget);
        await tester.tap(find.text('Remove License').last);
        await tester.pumpAndSettle();

        expect(controller.isLicensed, isFalse);
        expect(find.text('EVALUATION · 31 DAYS LEFT'), findsOneWidget);
      },
    );

    testWidgets(
      'EvaluationReminderDialog supports purchasing and opening settings during 40-day evaluation',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pair = await LicenseVerifier.generateKeyPair();
        final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
        final now = DateTime.utc(2026, 1, 11);
        final controller = LicenseController(
          verifier: verifier,
          clock: () => now,
          initialFirstRunAt: DateTime.utc(2026, 1, 1),
        );
        addTearDown(controller.dispose);
        var openedSettings = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => EvaluationReminderDialog.show(
                    context: ctx,
                    licenseController: controller,
                    onOpenLicenseSettings: () => openedSettings = true,
                  ),
                  child: const Text('Open Support'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Support'));
        await tester.pumpAndSettle();

        expect(find.text('EVALUATION · 30 DAYS LEFT'), findsOneWidget);
        expect(
          find.text('Support Zestage anytime during your evaluation.'),
          findsOneWidget,
        );
        expect(find.text('Buy License'), findsOneWidget);
        expect(find.text('Close'), findsOneWidget);

        await tester.tap(find.text('License Settings'));
        await tester.pumpAndSettle();
        expect(openedSettings, isTrue);
        expect(find.text('Support Zestage'), findsNothing);
      },
    );

    testWidgets(
      'StudioWorkspaceRail and StatusTelemetryBar show Buy License during evaluation and hide once licensed',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final pair = await LicenseVerifier.generateKeyPair();
        final verifier = LicenseVerifier(publicKeyBase64: pair.publicKeyBase64);
        final now = DateTime.utc(2026, 1, 11);
        final controller = LicenseController(
          verifier: verifier,
          clock: () => now,
          initialFirstRunAt: DateTime.utc(2026, 1, 1),
        );
        final hub = BroadcastHub(
          initialSlide: const ProjectionSlide(
            id: 'eval_test_slide',
            category: SlideCategory.custom,
            header: 'Welcome',
            body: 'Sunday Service',
            footer: '',
          ),
        );
        addTearDown(() {
          controller.dispose();
          hub.dispose();
        });
        var dialogOpens = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: StudioTheme.darkTheme,
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        StudioWorkspaceRail(
                          value: StudioWorkspace.live,
                          collapsed: false,
                          compact: false,
                          onSelect: (_) {},
                          onToggle: () {},
                          licenseController: controller,
                          onOpenLicenseDialog: () => dialogOpens++,
                        ),
                      ],
                    ),
                  ),
                  StatusTelemetryBar(
                    hub: hub,
                    projectorActive: false,
                    clock: () => now,
                    licenseController: controller,
                    onOpenLicenseDialog: () => dialogOpens++,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('rail-buy-license')), findsOneWidget);
        expect(find.byKey(const ValueKey('status-buy-license')), findsOneWidget);
        expect(find.text('Eval · 30d left · Buy License'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('rail-buy-license')));
        await tester.tap(find.byKey(const ValueKey('status-buy-license')));
        expect(dialogOpens, 2);

        final key = await LicenseVerifier.signPayload(
          payload: LicensePayload(
            licenseId: 'ZST-EVAL-BUY-1',
            licensee: 'Grace Church',
            email: 'media@grace.org',
            tier: LicenseTier.church,
            issuedAt: now,
          ),
          privateSeedBase64: pair.privateSeedBase64,
        );
        final activation = await controller.activateKey(key);
        expect(activation.success, isTrue);
        await tester.pump();

        expect(find.byKey(const ValueKey('rail-buy-license')), findsNothing);
        expect(find.byKey(const ValueKey('status-buy-license')), findsNothing);
      },
    );
  });
}
