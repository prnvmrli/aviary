import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/admin/presentation/pages/admin_tokens_page.dart';

class _FakeAuthSession extends AuthSession {
  _FakeAuthSession({required this.role}) : super(ApiClient());

  final String role;

  @override
  bool get isLoggedIn => true;

  @override
  String? get ownerName => 'user@aviary.dev';

  @override
  String? get userRole => role;

  @override
  bool get isAdmin => role == 'admin';

  @override
  bool get isDeveloper => role == 'developer' || role == 'admin';

  @override
  bool get isCustomer => role == 'customer' || role == 'client';
}

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository() : super(ApiClient());

  @override
  Future<List<AdminToken>> listTokens({bool includeAll = false}) async =>
      const [];

  @override
  Future<List<AdminUser>> listUsers() async => const [];

  @override
  Future<List<DownloadLog>> listDownloads({
    bool includeAll = false,
    int limit = 100,
  }) async => const [];
}

class _HeaderAdminRepository extends AdminRepository {
  _HeaderAdminRepository() : super(ApiClient());

  @override
  Future<AdminStats> getAdminStats() async =>
      AdminStats(pendingApprovals: 0, activeSubscriptions: 0, totalPackages: 0);
}

Widget _wrap(Widget child) {
  return RepositoryProvider<AdminRepository>.value(
    value: _HeaderAdminRepository(),
    child: BlocProvider(
      create: (_) => ThemeCubit(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AviaryTheme.light(),
        darkTheme: AviaryTheme.dark(),
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'AdminTokensPage hides scope checkboxes and shows developer help text',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'developer'),
            adminRepository: _FakeAdminRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Download'), findsNothing);
      expect(find.text('Publish'), findsNothing);
      expect(
        find.text('Tokens can download and publish packages.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AdminTokensPage hides scope checkboxes and shows customer help text',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'customer'),
            adminRepository: _FakeAdminRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Download'), findsNothing);
      expect(find.text('Publish'), findsNothing);
      expect(
        find.text('Download-only token. Requires an active subscription.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AdminTokensPage shows role-based help text for admin and client roles',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'admin'),
            adminRepository: _FakeAdminRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        find.text('Tokens can download and publish packages.'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'client'),
            adminRepository: _FakeAdminRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(
        find.text('Download-only token. Requires an active subscription.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'AdminTokensPage displays 403 error message in feedback area on createToken',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const errorMessage =
          'No active subscription. Request access to a package first.';
      final client = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/admin/tokens') {
          return http.Response(
            json.encode({
              'error': {'message': errorMessage},
            }),
            403,
          );
        }
        return http.Response(json.encode({'data': <dynamic>[]}), 200);
      });
      final apiClient = ApiClient(
        baseUrl: 'https://aviary.test/',
        client: client,
      );
      addTearDown(apiClient.close);

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'customer'),
            adminRepository: AdminRepository(apiClient),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Token name'),
        'ci-download',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create token'));
      await tester.pumpAndSettle();

      expect(find.text(errorMessage), findsOneWidget);
    },
  );
}
