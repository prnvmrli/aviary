import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/shared/widgets/panel.dart';
import 'package:aviary_web/src/shared/widgets/register_row.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Panel uses 10px radius, leaf fill, and 1px rule border', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AviaryTheme.light(),
        home: const Scaffold(body: Panel(child: Text('Install'))),
      ),
    );

    final container = tester.widget<Container>(
      find.descendant(of: find.byType(Panel), matching: find.byType(Container)),
    );
    final decoration = container.decoration as BoxDecoration;
    expect(decoration.color, AviaryPalette.light.leaf);
    expect(decoration.borderRadius, BorderRadius.circular(10));
    expect(
      decoration.border,
      Border.all(color: AviaryPalette.light.rule, width: 1),
    );
  });

  testWidgets('RegisterRow has radius 0 and mouse-only leaf hover fill', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AviaryTheme.light(),
        home: Scaffold(
          body: RegisterRow(
            onTap: () => tapped = true,
            child: const Text('nxt_chart'),
          ),
        ),
      ),
    );

    final containerFinder = find.descendant(
      of: find.byType(RegisterRow),
      matching: find.byType(Container),
    );
    var decoration =
        tester.widget<Container>(containerFinder).decoration as BoxDecoration;
    expect(decoration.borderRadius, isNull);
    expect(decoration.color, Colors.transparent);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(RegisterRow)));
    await tester.pump();

    decoration =
        tester.widget<Container>(containerFinder).decoration as BoxDecoration;
    expect(decoration.color, AviaryPalette.light.leaf);

    await tester.tap(find.byType(RegisterRow));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
