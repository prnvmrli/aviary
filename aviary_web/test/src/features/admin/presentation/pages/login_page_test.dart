import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/presentation/pages/login_page.dart';
import 'package:aviary_web/src/shared/widgets/aviary_button.dart';
import 'package:aviary_web/src/shared/widgets/aviary_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAuthSession extends AuthSession {
  _MockAuthSession({this.succeed = true}) : super(ApiClient());

  final bool succeed;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    return succeed;
  }
}

Widget _wrap(Widget child, {ThemeMode mode = ThemeMode.light}) {
  return BlocProvider(
    create: (_) => ThemeCubit(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AviaryTheme.light(),
      darkTheme: AviaryTheme.dark(),
      themeMode: mode,
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'LoginPage renders mark, title, email/password fields, and Sign in',
    (tester) async {
      final authSession = _MockAuthSession();
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(LoginPage(authSession: authSession, from: null)),
      );
      await tester.pump();
      expect(find.byType(AviaryLogoMark), findsOneWidget);
      expect(find.text('Sign in to Aviary'), findsOneWidget);
      expect(
        find.text('Use the account your registry admin set up for you.'),
        findsOneWidget,
      );
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.byType(AviaryButton), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        find.text(
          'Forgot your password or need an account? Ask your registry admin.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('LoginPage shows error when submitting empty credentials', (
    tester,
  ) async {
    final authSession = _MockAuthSession();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(LoginPage(authSession: authSession, from: null)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter both email and password.'), findsOneWidget);
    final semantics = tester.widget<Semantics>(
      find
          .ancestor(
            of: find.text('Enter both email and password.'),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(semantics.properties.liveRegion, isTrue);
    expect(authSession.lastEmail, isNull);
  });

  testWidgets('LoginPage eye button shows and hides the password', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(LoginPage(authSession: _MockAuthSession(), from: null)),
    );
    await tester.pumpAndSettle();

    bool passwordObscured() =>
        tester.widget<TextField>(find.byType(TextField).last).obscureText;

    expect(passwordObscured(), isTrue);
    expect(find.byTooltip('Show password'), findsOneWidget);

    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();

    expect(passwordObscured(), isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();

    expect(passwordObscured(), isTrue);
  });

  testWidgets('LoginPage submits email and password to AuthSession', (
    tester,
  ) async {
    final authSession = _MockAuthSession(succeed: false);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(LoginPage(authSession: authSession, from: null)),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'priya@northwind.capital');
    await tester.enterText(fields.at(1), 'secret123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(authSession.lastEmail, equals('priya@northwind.capital'));
    expect(authSession.lastPassword, equals('secret123'));
    expect(find.text('Invalid email or password.'), findsOneWidget);
  });

  testWidgets('LoginPage renders cleanly at 390px and in dark mode', (
    tester,
  ) async {
    final authSession = _MockAuthSession();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        LoginPage(authSession: authSession, from: null),
        mode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to Aviary'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('LoginPage lays out at 320 and 720px, light and dark', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (final width in [320.0, 720.0]) {
      for (final brightness in Brightness.values) {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await tester.pumpWidget(
          _wrap(
            LoginPage(
              key: ValueKey('$width-$brightness'),
              authSession: _MockAuthSession(),
              from: null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width $brightness');
      }
    }
  });
}
