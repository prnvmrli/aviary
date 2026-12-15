import 'package:flutter/material.dart';

/// Viewport width threshold below which pages switch to compact phone layouts.
const double kCompactWidth = 720;

/// Primary UI font family bundled under `assets/fonts/`.
const String kUiFontFamily = 'Schibsted Grotesk';

/// Monospace font family for code, versions, and tokens.
const String kMonoFontFamily = 'IBM Plex Mono';

/// Field-register colour tokens for light and dark themes.
@immutable
class AviaryPalette extends ThemeExtension<AviaryPalette> {
  const AviaryPalette({
    required this.paper,
    required this.leaf,
    required this.ink,
    required this.mossInk,
    required this.rule,
    required this.goldfinch,
    required this.onGoldfinch,
    required this.kingfisher,
    required this.rust,
    required this.moss,
    required this.commandBg,
    required this.commandFg,
    required this.goldfinchHover,
    required this.focus,
  });

  final Color paper;
  final Color leaf;
  final Color ink;
  final Color mossInk;
  final Color rule;
  final Color goldfinch;
  final Color onGoldfinch;
  final Color kingfisher;
  final Color rust;
  final Color moss;
  final Color commandBg;
  final Color commandFg;
  final Color goldfinchHover;
  final Color focus;

  static const light = AviaryPalette(
    paper: Color(0xFFEEF2EF),
    leaf: Color(0xFFFFFFFF),
    ink: Color(0xFF14212B),
    mossInk: Color(0xFF5B6B66),
    rule: Color(0x1F14212B),
    goldfinch: Color(0xFFE8B520),
    onGoldfinch: Color(0xFF14212B),
    kingfisher: Color(0xFF0F6F80),
    rust: Color(0xFFA8402B),
    moss: Color(0xFF3E7D4F),
    commandBg: Color(0xFF14212B),
    commandFg: Color(0xFFEEF2EF),
    goldfinchHover: Color(0xFFD6A514),
    focus: Color(0xFF14212B),
  );

  static const dark = AviaryPalette(
    paper: Color(0xFF10181F),
    leaf: Color(0xFF18232C),
    ink: Color(0xFFE4EAE6),
    mossInk: Color(0xFF8FA19B),
    rule: Color(0x1FE4EAE6),
    goldfinch: Color(0xFFE8B520),
    onGoldfinch: Color(0xFF14212B),
    kingfisher: Color(0xFF5BB8C6),
    rust: Color(0xFFE07A62),
    moss: Color(0xFF6FBF84),
    commandBg: Color(0xFF0A1016),
    commandFg: Color(0xFFE4EAE6),
    goldfinchHover: Color(0xFFF0C43E),
    focus: Color(0xFFE4EAE6),
  );

  @override
  AviaryPalette copyWith({
    Color? paper,
    Color? leaf,
    Color? ink,
    Color? mossInk,
    Color? rule,
    Color? goldfinch,
    Color? onGoldfinch,
    Color? kingfisher,
    Color? rust,
    Color? moss,
    Color? commandBg,
    Color? commandFg,
    Color? goldfinchHover,
    Color? focus,
  }) {
    return AviaryPalette(
      paper: paper ?? this.paper,
      leaf: leaf ?? this.leaf,
      ink: ink ?? this.ink,
      mossInk: mossInk ?? this.mossInk,
      rule: rule ?? this.rule,
      goldfinch: goldfinch ?? this.goldfinch,
      onGoldfinch: onGoldfinch ?? this.onGoldfinch,
      kingfisher: kingfisher ?? this.kingfisher,
      rust: rust ?? this.rust,
      moss: moss ?? this.moss,
      commandBg: commandBg ?? this.commandBg,
      commandFg: commandFg ?? this.commandFg,
      goldfinchHover: goldfinchHover ?? this.goldfinchHover,
      focus: focus ?? this.focus,
    );
  }

  @override
  AviaryPalette lerp(covariant ThemeExtension<AviaryPalette>? other, double t) {
    if (other is! AviaryPalette) return this;
    return AviaryPalette(
      paper: Color.lerp(paper, other.paper, t)!,
      leaf: Color.lerp(leaf, other.leaf, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      mossInk: Color.lerp(mossInk, other.mossInk, t)!,
      rule: Color.lerp(rule, other.rule, t)!,
      goldfinch: Color.lerp(goldfinch, other.goldfinch, t)!,
      onGoldfinch: Color.lerp(onGoldfinch, other.onGoldfinch, t)!,
      kingfisher: Color.lerp(kingfisher, other.kingfisher, t)!,
      rust: Color.lerp(rust, other.rust, t)!,
      moss: Color.lerp(moss, other.moss, t)!,
      commandBg: Color.lerp(commandBg, other.commandBg, t)!,
      commandFg: Color.lerp(commandFg, other.commandFg, t)!,
      goldfinchHover: Color.lerp(goldfinchHover, other.goldfinchHover, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
    );
  }
}

/// Convenience accessor for the active [AviaryPalette] on [BuildContext].
extension AviaryPaletteContext on BuildContext {
  AviaryPalette get palette {
    final theme = Theme.of(this);
    return theme.extension<AviaryPalette>() ??
        (theme.brightness == Brightness.dark
            ? AviaryPalette.dark
            : AviaryPalette.light);
  }
}

// Legacy palette retained until T9 so existing pages continue to compile.
class AviaryColors {
  // Brand
  static const primary = Color(0xFF4F46E5);
  static const primaryHover = Color(0xFF4338CA);
  static const primaryAccent = Color(0xFF6366F1);
  static const primaryLight = Color(0xFFEEF2FF);
  static const primaryDarkContainer = Color(0xFF1E1B4B);

  // Light Mode Surfaces & Text
  static const lightCanvas = Color(0xFFF8FAFC);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFE2E8F0);
  static const lightInputBg = Color(0xFFF1F5F9);
  static const lightTextPrimary = Color(0xFF0F172A);
  static const lightTextSecondary = Color(0xFF64748B);
  static const lightTextMuted = Color(0xFF94A3B8);

  // Dark Mode Surfaces & Text
  static const darkCanvas = Color(0xFF0F172A);
  static const darkCard = Color(0xFF1E293B);
  static const darkBorder = Color(0xFF334155);
  static const darkInputBg = Color(0xFF0F172A);
  static const darkTextPrimary = Color(0xFFF8FAFC);
  static const darkTextSecondary = Color(0xFF94A3B8);
  static const darkTextMuted = Color(0xFF64748B);

  // Status & Telemetry
  static const statusOperational = Color(0xFF10B981);
  static const statusWarning = Color(0xFFF59E0B);
  static const statusError = Color(0xFFEF4444);
}

class AviaryTheme {
  static ThemeData light() => _buildTheme(Brightness.light);

  static ThemeData dark() => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final p = isDark ? AviaryPalette.dark : AviaryPalette.light;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: p.ink,
      onPrimary: p.paper,
      secondary: p.kingfisher,
      onSecondary: isDark ? p.paper : Colors.white,
      error: p.rust,
      onError: isDark ? p.paper : Colors.white,
      surface: p.leaf,
      onSurface: p.ink,
      outline: p.rule,
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: p.rule, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      visualDensity: VisualDensity.standard,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.paper,
      canvasColor: p.paper,
      dividerColor: p.rule,
      dividerTheme: DividerThemeData(color: p.rule, thickness: 1, space: 1),
      fontFamily: kUiFontFamily,
      extensions: [p],
      cardTheme: CardThemeData(
        color: p.leaf,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.rule, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.leaf,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: p.focus, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: p.rust, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide(color: p.rust, width: 2),
        ),
        hintStyle: TextStyle(
          color: p.mossInk,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        labelStyle: TextStyle(
          color: p.mossInk,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.goldfinch,
          foregroundColor: p.onGoldfinch,
          minimumSize: const Size(0, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          minimumSize: const Size(0, 40),
          side: BorderSide(color: p.rule, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.mossInk,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(
            fontFamily: kUiFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 36,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          height: 1.15,
          color: p.ink,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          height: 1.2,
          color: p.ink,
        ),
        titleMedium: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          height: 1.35,
          color: p.ink,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: p.ink,
        ),
        bodyMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: p.ink,
        ),
        bodySmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: p.mossInk,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        labelMedium: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: p.mossInk,
        ),
        labelSmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: p.mossInk,
        ),
      ),
    );
  }
}
