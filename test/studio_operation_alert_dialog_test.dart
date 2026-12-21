import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zestage/core/theme/studio_theme.dart';
import 'package:zestage/studio_ui/components/common/studio_surfaces.dart';

void main() {
  Widget wrap(Widget child) {
    return MaterialApp(
      theme: StudioTheme.darkTheme,
      home: Scaffold(body: child),
    );
  }

  testWidgets(
    'StudioOperationAlertDialog renders details and returns confirm/cancel',
    (tester) async {
      bool? lastResult;

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                lastResult = await StudioOperationAlertDialog.show(
                  context,
                  title: 'Edit Scripture in Cue?',
                  message: 'You are about to edit John 3:16 in the Cue Deck.',
                  detailLabel: 'CUE ONLY',
                  detailNote:
                      'Your installed Bible translation will remain unchanged.',
                  tone: StudioAlertTone.warning,
                  confirmLabel: 'Edit Cue',
                );
              },
              child: const Text('Open Alert'),
            ),
          ),
        ),
      );

      // Cancel path
      await tester.tap(find.text('Open Alert'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Scripture in Cue?'), findsOneWidget);
      expect(
        find.text('You are about to edit John 3:16 in the Cue Deck.'),
        findsOneWidget,
      );
      expect(find.text('CUE ONLY'), findsOneWidget);
      expect(
        find.text('Your installed Bible translation will remain unchanged.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);

      // Confirm path
      await tester.tap(find.text('Open Alert'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Cue'));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
    },
  );
}
