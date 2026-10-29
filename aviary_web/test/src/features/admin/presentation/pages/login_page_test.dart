import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/presentation/pages/login_page.dart';

class _MockAuthSession extends AuthSession {
  _MockAuthSession() : super(ApiClient());

  String? lastToken;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<bool> loginWithToken(String token) async {
    lastToken = token;
    return true;
  }

  @override
  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    lastEmail = email;
    lastPassword = password;
    return true;
  }
}

Widget _wrap(Widget child, {required AuthSession authSession}) {
  return BlocProvider(
    create: (_) => ThemeCubit(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AviaryTheme.light(),
      darkTheme: AviaryTheme.dark(),
      home: child,
    ),
  );
}

void main() {
  testWidgets('LoginPage renders monogram, title, and token form by default', (
    tester,
  ) async {
    final authSession = _MockAuthSession();
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        LoginPage(authSession: authSession, from: null),
        authSession: authSession,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to Aviary'), findsOneWidget);
    expect(
      find.text(
        "Access your organization's private Dart & Flutter SDK packages.",
      ),
      findsOneWidget,
    );
    expect(find.text('PERSONAL OR DEPLOY TOKEN'), findsOneWidget);
    expect(find.text('CLI / CI-CD'), findsOneWidget);
    expect(find.text('Authenticate with Token'), findsOneWidget);
    expect(find.text('dart pub token add'), findsOneWidget);
  });

  testWidgets('LoginPage switches between Token and Password tabs', (
    tester,
  ) async {
    final authSession = _MockAuthSession();
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        LoginPage(authSession: authSession, from: null),
        authSession: authSession,
      ),
    );
    await tester.pumpAndSettle();

    // Tap on Email & Password tab
    await tester.tap(find.text('Email & Password'));
    await tester.pumpAndSettle();

    expect(find.text('ACCOUNT EMAIL'), findsOneWidget);
    expect(find.text('PASSWORD'), findsOneWidget);
    expect(find.text('Sign In with Password'), findsOneWidget);

    // Tap back to Access Token
    await tester.tap(find.text('Access Token'));
    await tester.pumpAndSettle();

    expect(find.text('PERSONAL OR DEPLOY TOKEN'), findsOneWidget);
  });

  testWidgets('LoginPage shows error when submitting empty token', (
    tester,
  ) async {
    final authSession = _MockAuthSession();
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        LoginPage(authSession: authSession, from: null),
        authSession: authSession,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Authenticate with Token'));
    await tester.pumpAndSettle();

    expect(
      find.text('Please enter your personal or deploy access token.'),
      findsOneWidget,
    );
  });
}
