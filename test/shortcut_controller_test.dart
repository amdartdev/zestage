import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/shortcuts/shortcut_binding.dart';
import 'package:zestage/core/shortcuts/shortcut_controller.dart';
import 'package:zestage/core/shortcuts/studio_action.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShortcutBinding Unit Tests', () {
    test('Formats display label correctly for single keys and modifiers', () {
      const spaceBinding = ShortcutBinding.single(LogicalKeyboardKey.space);
      expect(spaceBinding.displayLabel(isMacOS: false), equals('Space'));

      const saveBinding = ShortcutBinding.primary(LogicalKeyboardKey.keyS);
      expect(saveBinding.displayLabel(isMacOS: false), equals('Ctrl+S'));
      expect(saveBinding.displayLabel(isMacOS: true), equals('⌘S'));

      const complexBinding = ShortcutBinding(
        trigger: LogicalKeyboardKey.keyP,
        control: true,
        shift: true,
        alt: true,
      );
      expect(complexBinding.displayLabel(isMacOS: false), equals('Ctrl+Alt+Shift+P'));
      expect(complexBinding.displayLabel(isMacOS: true), equals('⌃⌥⇧P'));
    });

    test('toSingleActivator produces matching SingleActivator', () {
      const binding = ShortcutBinding.primary(LogicalKeyboardKey.keyK);

      final winActivator = binding.toSingleActivator(isMacOS: false);
      expect(winActivator.trigger, equals(LogicalKeyboardKey.keyK));
      expect(winActivator.control, isTrue);
      expect(winActivator.meta, isFalse);

      final macActivator = binding.toSingleActivator(isMacOS: true);
      expect(macActivator.trigger, equals(LogicalKeyboardKey.keyK));
      expect(macActivator.control, isFalse);
      expect(macActivator.meta, isTrue);
    });

    test('JSON serialization round-trip', () {
      const binding = ShortcutBinding(
        trigger: LogicalKeyboardKey.f5,
        control: true,
        shift: true,
      );
      final json = binding.toJson();
      final restored = ShortcutBinding.fromJson(json);

      expect(restored, equals(binding));
      expect(restored.trigger, equals(LogicalKeyboardKey.f5));
      expect(restored.control, isTrue);
      expect(restored.shift, isTrue);
      expect(restored.alt, isFalse);
    });
  });

  group('ShortcutController Unit Tests', () {
    test('Initializes with comprehensive defaults for all studio actions', () {
      final controller = ShortcutController();

      for (final action in StudioAction.values) {
        final bindings = controller.getBindings(action);
        expect(bindings, isNotEmpty, reason: 'Action ${action.id} should have default bindings');
      }

      // Check specific expected defaults
      expect(
        controller.getPrimaryBinding(StudioAction.globalSearch),
        equals(const ShortcutBinding.primary(LogicalKeyboardKey.keyF)),
      );
      expect(
        controller.getPrimaryBinding(StudioAction.blackout),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.keyB)),
      );
      expect(
        controller.getPrimaryBinding(StudioAction.toggleProjector),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.f5)),
      );
    });

    test('Conflict detection accurately identifies colliding bindings', () {
      final controller = ShortcutController();

      // Binding already used by Blackout ('B')
      const bBinding = ShortcutBinding.single(LogicalKeyboardKey.keyB);
      expect(controller.findConflict(bBinding), equals(StudioAction.blackout));
      expect(
        controller.findConflict(bBinding, excludingAction: StudioAction.blackout),
        isNull,
      );

      // Binding already used by Save ('Ctrl+S')
      const saveBinding = ShortcutBinding.primary(LogicalKeyboardKey.keyS);
      expect(controller.findConflict(saveBinding), equals(StudioAction.saveServicePlan));

      // Completely unassigned binding ('Ctrl+Alt+Shift+Z')
      const unusedBinding = ShortcutBinding(
        trigger: LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
        alt: true,
      );
      expect(controller.findConflict(unusedBinding), isNull);
    });

    test('Adding, removing, and setting bindings updates state and notifies listeners', () {
      final controller = ShortcutController();
      int notifyCount = 0;
      controller.addListener(() => notifyCount++);

      const newBinding = ShortcutBinding(
        trigger: LogicalKeyboardKey.keyF,
        control: true,
      );

      // Add binding
      controller.addBinding(StudioAction.globalSearch, newBinding);
      expect(controller.getBindings(StudioAction.globalSearch), contains(newBinding));
      expect(notifyCount, equals(1));
      expect(controller.isCustomized(StudioAction.globalSearch), isTrue);

      // Remove binding
      controller.removeBinding(StudioAction.globalSearch, newBinding);
      expect(controller.getBindings(StudioAction.globalSearch), isNot(contains(newBinding)));
      expect(notifyCount, equals(2));
      expect(controller.isCustomized(StudioAction.globalSearch), isFalse);

      // Set bindings
      controller.setBindings(StudioAction.blackout, [const ShortcutBinding.single(LogicalKeyboardKey.keyQ)]);
      expect(controller.getBindings(StudioAction.blackout).length, equals(1));
      expect(controller.getPrimaryBinding(StudioAction.blackout)?.trigger, equals(LogicalKeyboardKey.keyQ));
      expect(notifyCount, equals(3));
      expect(controller.isCustomized(StudioAction.blackout), isTrue);

      // Reset single action to default
      controller.resetToDefault(StudioAction.blackout);
      expect(controller.getPrimaryBinding(StudioAction.blackout)?.trigger, equals(LogicalKeyboardKey.keyB));
      expect(controller.isCustomized(StudioAction.blackout), isFalse);
      expect(notifyCount, equals(4));
    });

    test('Reset all restores complete default configuration', () {
      final controller = ShortcutController();

      controller.setBindings(StudioAction.blackout, []);
      controller.setBindings(StudioAction.saveServicePlan, []);
      expect(controller.isCustomized(StudioAction.blackout), isTrue);
      expect(controller.isCustomized(StudioAction.saveServicePlan), isTrue);

      controller.resetAllToDefaults();
      expect(controller.isCustomized(StudioAction.blackout), isFalse);
      expect(controller.isCustomized(StudioAction.saveServicePlan), isFalse);
      expect(controller.getBindings(StudioAction.blackout), isNotEmpty);
      expect(controller.getBindings(StudioAction.saveServicePlan), isNotEmpty);
    });

    test('buildShortcutsMap produces complete mapping for Shortcuts widget', () {
      final controller = ShortcutController();
      final map = controller.buildShortcutsMap(isMacOS: false);

      expect(map, isNotEmpty);
      // Verify intent mapping
      final intents = map.values.whereType<StudioActionIntent>().map((i) => i.action).toSet();
      for (final action in StudioAction.values) {
        expect(intents, contains(action), reason: 'Map should contain Intent for action ${action.id}');
      }
    });

    test('Full JSON serialization and deserialization round-trip', () {
      final controller = ShortcutController();
      // Customize an action
      const customBinding = ShortcutBinding(
        trigger: LogicalKeyboardKey.keyM,
        control: true,
        alt: true,
      );
      controller.setBindings(StudioAction.globalSearch, [customBinding]);

      final json = controller.toJson();
      final restoredController = ShortcutController(initialJson: json);

      expect(
        restoredController.getBindings(StudioAction.globalSearch),
        equals([customBinding]),
      );
      expect(restoredController.isCustomized(StudioAction.globalSearch), isTrue);
      expect(restoredController.isCustomized(StudioAction.blackout), isFalse);
    });

    test('reassignBinding removes conflicting key from prior owner atomically', () {
      final controller = ShortcutController();
      const bKey = ShortcutBinding.single(LogicalKeyboardKey.keyB);

      expect(controller.findConflict(bKey), equals(StudioAction.blackout));
      controller.reassignBinding(StudioAction.freeze, bKey);

      expect(controller.getBindings(StudioAction.freeze), equals([bKey]));
      expect(controller.getBindings(StudioAction.blackout), isEmpty);
      expect(controller.findConflict(bKey), equals(StudioAction.freeze));
    });

    test('swapBindings exchanges primary bindings cleanly between two actions', () {
      final controller = ShortcutController();
      controller.swapBindings(StudioAction.blackout, StudioAction.freeze);

      expect(
        controller.getPrimaryBinding(StudioAction.blackout),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.keyF)),
      );
      expect(
        controller.getPrimaryBinding(StudioAction.freeze),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.keyB)),
      );
    });

    test('clearBindings unassigns an action and applyPreset switches profiles', () {
      final controller = ShortcutController();
      controller.clearBindings(StudioAction.logo);
      expect(controller.getBindings(StudioAction.logo), isEmpty);
      expect(controller.getShortcutHint(StudioAction.logo), isEmpty);

      controller.applyPreset(ShortcutPreset.proPresenterStyle);
      expect(
        controller.getPrimaryBinding(StudioAction.blackout),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.f1)),
      );
      expect(
        controller.getPrimaryBinding(StudioAction.clearText),
        equals(const ShortcutBinding.single(LogicalKeyboardKey.f2)),
      );

      controller.applyPreset(ShortcutPreset.worshipMinimal);
      expect(controller.getBindings(StudioAction.pastorSpotlight), isEmpty);
      expect(controller.getBindings(StudioAction.nextSlide), isNotEmpty);
    });

    test('FocusSafeStudioAction respects isSuppressed callback', () {
      var invoked = false;
      var suppressed = true;
      final action = FocusSafeStudioAction(
        onInvokeAction: (_) => invoked = true,
        isSuppressed: () => suppressed,
      );

      expect(
        action.isEnabled(const StudioActionIntent(StudioAction.blackout)),
        isFalse,
      );
      suppressed = false;
      expect(
        action.isEnabled(const StudioActionIntent(StudioAction.blackout)),
        isTrue,
      );
      action.invoke(const StudioActionIntent(StudioAction.blackout));
      expect(invoked, isTrue);
    });
  });
}

