import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AviaryTheme & AviaryPalette', () {
    testWidgets(
      'light theme resolves AviaryPalette.light and Schibsted Grotesk',
      (tester) async {
        late AviaryPalette resolved;
        late ThemeData theme;

        await tester.pumpWidget(
          MaterialApp(
            theme: AviaryTheme.light(),
            home: Builder(
              builder: (context) {
                resolved = context.palette;
                theme = Theme.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(resolved.paper, const Color(0xFFEEF2EF));
        expect(resolved.leaf, const Color(0xFFFFFFFF));
        expect(resolved.ink, const Color(0xFF14212B));
        expect(resolved.mossInk, const Color(0xFF5B6B66));
        expect(resolved.rule, const Color(0x1F14212B));
        expect(resolved.goldfinch, const Color(0xFFE8B520));
        expect(resolved.onGoldfinch, const Color(0xFF14212B));
        expect(resolved.kingfisher, const Color(0xFF0F6F80));
        expect(resolved.rust, const Color(0xFFA8402B));
        expect(resolved.moss, const Color(0xFF3E7D4F));
        expect(resolved.commandBg, const Color(0xFF14212B));
        expect(resolved.commandFg, const Color(0xFFEEF2EF));
        expect(resolved.goldfinchHover, const Color(0xFFD6A514));
        expect(resolved.focus, const Color(0xFF14212B));

        expect(theme.scaffoldBackgroundColor, resolved.paper);
        expect(theme.dividerColor, resolved.rule);
        expect(theme.visualDensity, VisualDensity.standard);
        expect(theme.colorScheme.primary, resolved.ink);
        expect(theme.colorScheme.onPrimary, resolved.paper);
        expect(theme.colorScheme.onError, Colors.white);
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Schibsted Grotesk');
        expect(theme.textTheme.bodyMedium?.fontSize, 15);
        expect(theme.textTheme.bodyMedium?.height, 1.45);
        expect(theme.textTheme.headlineLarge?.fontSize, 36);
        expect(theme.textTheme.headlineMedium?.fontSize, 24);
        expect(theme.textTheme.titleMedium?.fontSize, 18);
        expect(theme.textTheme.bodySmall?.fontSize, 13);

        final cardShape = theme.cardTheme.shape as RoundedRectangleBorder;
        expect(cardShape.borderRadius, BorderRadius.circular(10));

        final focusedBorder =
            theme.inputDecorationTheme.focusedBorder as OutlineInputBorder;
        expect(focusedBorder.borderRadius, BorderRadius.circular(4));
        expect(focusedBorder.borderSide.color, resolved.focus);
        expect(focusedBorder.borderSide.width, 2);
      },
    );

    testWidgets(
      'dark theme resolves AviaryPalette.dark and Schibsted Grotesk',
      (tester) async {
        late AviaryPalette resolved;
        late ThemeData theme;

        await tester.pumpWidget(
          MaterialApp(
            theme: AviaryTheme.dark(),
            home: Builder(
              builder: (context) {
                resolved = context.palette;
                theme = Theme.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(resolved.paper, const Color(0xFF10181F));
        expect(resolved.leaf, const Color(0xFF18232C));
        expect(resolved.ink, const Color(0xFFE4EAE6));
        expect(resolved.mossInk, const Color(0xFF8FA19B));
        expect(resolved.rule, const Color(0x1FE4EAE6));
        expect(resolved.goldfinch, const Color(0xFFE8B520));
        expect(resolved.onGoldfinch, const Color(0xFF14212B));
        expect(resolved.kingfisher, const Color(0xFF5BB8C6));
        expect(resolved.rust, const Color(0xFFE07A62));
        expect(resolved.moss, const Color(0xFF6FBF84));
        expect(resolved.commandBg, const Color(0xFF0A1016));
        expect(resolved.commandFg, const Color(0xFFE4EAE6));
        expect(resolved.goldfinchHover, const Color(0xFFF0C43E));
        expect(resolved.focus, const Color(0xFFE4EAE6));

        expect(theme.scaffoldBackgroundColor, resolved.paper);
        expect(theme.dividerColor, resolved.rule);
        expect(theme.colorScheme.primary, resolved.ink);
        expect(theme.colorScheme.onPrimary, resolved.paper);
        expect(theme.colorScheme.onError, resolved.paper);
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Schibsted Grotesk');
      },
    );

    test('AviaryPalette copyWith and lerp work', () {
      final copied = AviaryPalette.light.copyWith(paper: Colors.red);
      expect(copied.paper, Colors.red);
      expect(copied.ink, AviaryPalette.light.ink);

      final mid = AviaryPalette.light.lerp(AviaryPalette.dark, 0.5);
      expect(
        mid.paper,
        Color.lerp(AviaryPalette.light.paper, AviaryPalette.dark.paper, 0.5),
      );
      expect(AviaryPalette.light.lerp(null, 0.5), AviaryPalette.light);
    });
  });
}
