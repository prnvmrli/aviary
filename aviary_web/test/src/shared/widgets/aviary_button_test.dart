import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/shared/widgets/aviary_button.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child, {bool disableAnimations = false}) {
    return MaterialApp(
      theme: AviaryTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('AviaryButton', () {
    testWidgets('press scales to 0.97 and snaps back on release', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(AviaryButton(label: 'Approve', onPressed: () => tapped = true)),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AviaryButton)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 120));

      final scaleTransition = tester.widget<ScaleTransition>(
        find.descendant(
          of: find.byType(AviaryButton),
          matching: find.byType(ScaleTransition),
        ),
      );
      expect(scaleTransition.scale.value, closeTo(0.97, 0.005));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(scaleTransition.scale.value, 1.0);
      expect(tapped, isTrue);
    });

    testWidgets('busy state disables tap, shows spinner and busyLabel', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        wrap(
          AviaryButton(
            label: 'Approve',
            busyLabel: 'Approving',
            busy: true,
            onPressed: () => tapped = true,
          ),
        ),
      );

      expect(find.text('Approving'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.byType(AviaryButton));
      await tester.pump();
      expect(tapped, isFalse);
    });

    testWidgets('reduced motion omits ScaleTransition', (tester) async {
      await tester.pumpWidget(
        wrap(
          AviaryButton(label: 'Approve', onPressed: () {}),
          disableAnimations: true,
        ),
      );

      expect(
        find.descendant(
          of: find.byType(AviaryButton),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
    });

    testWidgets('hover only activates for mouse pointer', (tester) async {
      await tester.pumpWidget(
        wrap(AviaryButton(label: 'Approve', onPressed: () {})),
      );

      final containerFinder = find.descendant(
        of: find.byType(AviaryButton),
        matching: find.byType(Container),
      );
      final initialBg =
          (tester.widget<Container>(containerFinder).decoration
                  as BoxDecoration)
              .color;
      expect(initialBg, AviaryPalette.light.goldfinch);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(AviaryButton)));
      await tester.pump();

      final hoveredBg =
          (tester.widget<Container>(containerFinder).decoration
                  as BoxDecoration)
              .color;
      expect(hoveredBg, AviaryPalette.light.goldfinchHover);
    });

    testWidgets(
      'keyboard focus draws foregroundDecoration without changing size',
      (tester) async {
        await tester.pumpWidget(
          wrap(AviaryButton(label: 'Approve', onPressed: () {})),
        );

        final beforeSize = tester.getSize(find.byType(AviaryButton));

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        final afterSize = tester.getSize(find.byType(AviaryButton));
        expect(afterSize, beforeSize);

        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(AviaryButton),
            matching: find.byType(Container),
          ),
        );
        final fg = container.foregroundDecoration as BoxDecoration?;
        expect(
          fg?.border,
          Border.all(color: AviaryPalette.light.focus, width: 2),
        );
      },
    );
  });
}
