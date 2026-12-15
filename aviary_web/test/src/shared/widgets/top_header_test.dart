import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/shared/widgets/top_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository(this.pendingApprovals) : super(ApiClient());

  final int pendingApprovals;

  @override
  Future<AdminStats> getAdminStats() async {
    return AdminStats(
      pendingApprovals: pendingApprovals,
      activeSubscriptions: 18,
      totalPackages: 24,
    );
  }
}

Widget _wrap(Widget child, {AdminRepository? adminRepo}) {
  return MultiProvider(
    providers: [
      BlocProvider(create: (_) => ThemeCubit()),
      if (adminRepo != null) Provider<AdminRepository>.value(value: adminRepo),
    ],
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
    'TopHeader renders mark, search with / hint, nav, and Sign in when logged out',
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
      expect(find.text('Packages'), findsOneWidget);
      expect(find.text('Tokens'), findsOneWidget);
      expect(find.text('Admin'), findsNothing);
      expect(find.text('/'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'logger');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      expect(submittedQuery, 'logger');
    },
  );

  testWidgets('TopHeader shows Admin badge from stats and hides when zero', (
    tester,
  ) async {
    final adminSession = _FakeAuthSession(
      loggedIn: true,
      name: 'priya@northwind.capital',
      role: 'admin',
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        TopHeader(
          authSession: adminSession,
          searchQuery: null,
          onSearch: (_) {},
        ),
        adminRepo: _FakeAdminRepository(2),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin_pending_badge')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        TopHeader(
          authSession: adminSession,
          searchQuery: null,
          onSearch: (_) {},
        ),
        adminRepo: _FakeAdminRepository(0),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin_pending_badge')), findsNothing);
  });

  testWidgets('TopHeader hides Admin and badge for non-admin users', (
    tester,
  ) async {
    final customerSession = _FakeAuthSession(
      loggedIn: true,
      name: 'marcus@harbour.pay',
      role: 'customer',
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        TopHeader(
          authSession: customerSession,
          searchQuery: null,
          onSearch: (_) {},
        ),
        adminRepo: _FakeAdminRepository(5),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin'), findsNothing);
    expect(find.byKey(const ValueKey('admin_pending_badge')), findsNothing);
  });

  testWidgets(
    'TopHeader renders compact 390px layout with search toggle and pending dot',
    (tester) async {
      final adminSession = _FakeAuthSession(
        loggedIn: true,
        name: 'priya@northwind.capital',
        role: 'admin',
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          TopHeader(
            authSession: adminSession,
            searchQuery: null,
            onSearch: (_) {},
          ),
          adminRepo: _FakeAdminRepository(2),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Aviary'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('compact_search_button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('compact_menu_button')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('compact_menu_pending_dot')),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.byKey(const ValueKey('compact_search_button')));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
    },
  );

  testWidgets('pressing / with focus in page body focuses header search', (
    tester,
  ) async {
    final authSession = _FakeAuthSession(loggedIn: false);
    final bodyFocusNode = FocusNode();
    addTearDown(bodyFocusNode.dispose);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            TopHeader(
              authSession: authSession,
              searchQuery: null,
              onSearch: (_) {},
            ),
            Expanded(
              child: Center(
                child: ElevatedButton(
                  focusNode: bodyFocusNode,
                  onPressed: () {},
                  child: const Text('Body action'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    bodyFocusNode.requestFocus();
    await tester.pump();
    expect(bodyFocusNode.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();

    final searchField = tester.widget<TextField>(find.byType(TextField));
    expect(searchField.focusNode?.hasFocus, isTrue);
  });
}
