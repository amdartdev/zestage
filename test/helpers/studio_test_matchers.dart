import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/core/theme/studio_theme.dart';

void expectNoRenderOverflow(WidgetTester tester, {String? reason}) {
  expect(tester.takeException(), isNull, reason: reason);
}

void expectDarkCalibratedScope(WidgetTester tester, Finder descendantFinder) {
  final element = tester.element(descendantFinder);
  final palette = StudioPalette.of(element);
  expect(palette.isDark, isTrue);
  expect(palette.background, StudioStageColors.ground);
}

void expectTabularFigures(WidgetTester tester, Finder textFinder) {
  final text = tester.widget<Text>(textFinder);
  final features = text.style?.fontFeatures ?? const [];
  expect(
    features.any((feature) => feature.feature == 'tnum' && feature.value == 1),
    isTrue,
    reason: 'Expected FontFeature.tabularFigures() on ${text.data}',
  );
}
