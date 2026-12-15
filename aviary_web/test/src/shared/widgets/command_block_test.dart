import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/shared/widgets/command_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CommandBlock copies, shows Copied for 2s, then reverts', (
    tester,
  ) async {
    String? copiedClipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AviaryTheme.light(),
        home: const Scaffold(
          body: CommandBlock(
            command: 'dart pub add nxt_chart',
            copyLabel: 'Copy command',
            copiedLabel: 'Copied',
          ),
        ),
      ),
    );

    expect(find.text('Copy command'), findsOneWidget);
    expect(find.text('Copied'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('command_block_copy_button')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(copiedClipboard, 'dart pub add nxt_chart');
    expect(find.text('Copied'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);

    // Still showing Copied just before 2s elapses.
    await tester.pump(const Duration(milliseconds: 1800));
    expect(find.text('Copied'), findsOneWidget);

    // Crossfades back after 2s hold + 150ms transition.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Copy command'), findsOneWidget);
    expect(find.text('Copied'), findsNothing);
  });

  testWidgets(
    'CommandBlock shows copyFailedLabel for 2s when clipboard throws',
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            throw PlatformException(code: 'unavailable');
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AviaryTheme.light(),
          home: const Scaffold(
            body: CommandBlock(
              command: 'dart pub add nxt_chart',
              copyLabel: 'Copy command',
              copiedLabel: 'Copied',
              copyFailedLabel: 'Select and copy',
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('command_block_copy_button')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('Select and copy'), findsOneWidget);
      expect(find.text('Copied'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Copy command'), findsOneWidget);
      expect(find.text('Select and copy'), findsNothing);
    },
  );
}
