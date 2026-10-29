import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/shared/widgets/top_header.dart';

class _FakeAuthSession extends AuthSession {
  _FakeAuthSession({this.loggedIn = false, this.name, this.role})
    : super(ApiClient());

  final bool loggedIn;
  final String? name;
  final String? role;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  String? get ownerName => name;

  @override
  String? get userRole => role;

  @override
  bool get isAdmin => role == 'admin';
}

Widget _wrap(Widget child) {
  return BlocProvider(
    create: (_) => ThemeCubit(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AviaryTheme.light(),
      darkTheme: AviaryTheme.dark(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'TopHeader renders brand lockup, search, and Sign In button when logged out',
    (tester) async {
      final authSession = _FakeAuthSession(loggedIn: false);
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? submittedQuery;
      await tester.pumpWidget(
        _wrap(
          TopHeader(
            authSession: authSession,
            searchQuery: null,
            onSearch: (q) => submittedQuery = q,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aviary'), findsOneWidget);
      expect(find.text('REGISTRY'), findsOneWidget);
      expect(find.text('Packages'), findsOneWidget);
      expect(find.text('Documentation'), findsOneWidget);
      expect(find.text('Tokens'), findsOneWidget);
      expect(find.text('⌘K'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      // Enter search query
      await tester.enterText(find.byType(TextField), 'logger');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      expect(submittedQuery, 'logger');
    },
  );

  testWidgets('TopHeader renders user name and role when logged in', (
    tester,
  ) async {
    final authSession = _FakeAuthSession(
      loggedIn: true,
      name: 'alice@company.com',
      role: 'admin',
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        TopHeader(
          authSession: authSession,
          searchQuery: null,
          onSearch: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('alice@company.com'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
  });
}
