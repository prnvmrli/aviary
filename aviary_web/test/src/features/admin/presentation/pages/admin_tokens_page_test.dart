import 'dart:convert';

import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/admin/presentation/pages/admin_tokens_page.dart';
import 'package:aviary_web/src/shared/widgets/aviary_button.dart';
import 'package:aviary_web/src/shared/widgets/command_block.dart';
import 'package:aviary_web/src/shared/widgets/panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeAuthSession extends AuthSession {
  _FakeAuthSession({required this.role}) : super(ApiClient());

  final String role;

  @override
  bool get isLoggedIn => true;

  @override
  String? get ownerName => 'Priya Raman';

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
  _FakeAdminRepository({this.tokens = const []}) : super(ApiClient());

  final List<AdminToken> tokens;
  String? createdName;
  int? createdExpiryDays;
  String? revokedTokenId;

  @override
  Future<List<AdminToken>> listTokens({bool includeAll = false}) async =>
      tokens;

  @override
  Future<List<AdminUser>> listUsers() async => const [];

  @override
  Future<List<DownloadLog>> listDownloads({
    bool includeAll = false,
    int limit = 100,
  }) async => const [];

  @override
  Future<String> createToken({
    required String name,
    int? expiryDays,
    bool canDownload = true,
    bool canPublish = false,
  }) async {
    createdName = name;
    createdExpiryDays = expiryDays;
    return 'avy_live_7Hq2mR9xKc41TfZpW0bNe8Ld3sYv';
  }

  @override
  Future<void> revokeToken({required String tokenId}) async {
    revokedTokenId = tokenId;
  }
}

class _HeaderAdminRepository extends AdminRepository {
  _HeaderAdminRepository() : super(ApiClient());

  @override
  Future<AdminStats> getAdminStats() async =>
      AdminStats(pendingApprovals: 0, activeSubscriptions: 0, totalPackages: 0);
}

Widget _wrap(Widget child, {ThemeMode mode = ThemeMode.light}) {
  return RepositoryProvider<AdminRepository>.value(
    value: _HeaderAdminRepository(),
    child: BlocProvider(
      create: (_) => ThemeCubit(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AviaryTheme.light(),
        darkTheme: AviaryTheme.dark(),
        themeMode: mode,
        home: child,
      ),
    ),
  );
}

void main() {
  final sampleTokens = [
    AdminToken(
      id: 1,
      name: 'ci-northwind-main',
      token: 'avy_live_***',
      ownerName: 'Priya Raman',
      status: 'active',
      canDownload: true,
      canPublish: true,
      revoked: false,
      createdAt: '2026-12-10T10:00:00Z',
      expiresAt: '2027-12-15T00:00:00Z',
      lastUsedAt: null,
    ),
    AdminToken(
      id: 2,
      name: 'release-bot',
      token: 'avy_live_***',
      ownerName: 'Platform team (internal)',
      status: 'active',
      canDownload: true,
      canPublish: true,
      revoked: false,
      createdAt: '2026-12-01T10:00:00Z',
      expiresAt: null,
      lastUsedAt: DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 2))
          .toIso8601String(),
    ),
  ];

  testWidgets('AdminTokensPage renders header, issue panel, and register table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        AdminTokensPage(
          authSession: _FakeAuthSession(role: 'admin'),
          adminRepository: _FakeAdminRepository(tokens: sampleTokens),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tokens'), findsAtLeastNWidgets(2));
    expect(
      find.text(
        'Tokens let dart pub and CI download packages. Each token has the access of the person it belongs to.',
      ),
      findsOneWidget,
    );
    expect(find.text('Issue a token'), findsOneWidget);
    expect(find.text('Issue token'), findsOneWidget);

    // Table columns & rows
    expect(find.text('Name'), findsAtLeastNWidgets(2));
    expect(find.text('Belongs to'), findsAtLeastNWidgets(2));
    expect(find.text('Last used'), findsOneWidget);
    expect(find.text('Expires'), findsAtLeastNWidgets(2));
    expect(find.text('ci-northwind-main'), findsAtLeastNWidgets(1));
    expect(find.text('release-bot'), findsOneWidget);
    expect(find.text('Platform team (internal)'), findsOneWidget);
    expect(find.text('Never'), findsNWidgets(3));
    expect(find.text('Revoke'), findsNWidgets(2));
  });

  testWidgets(
    'AdminTokensPage shows created token in CommandBlock and switches Issue token to outlined Issue another',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeAdminRepository(tokens: sampleTokens);

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'admin'),
            adminRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(Panel),
          matching: find.byType(TextField),
        ),
        'ci-northwind-main',
      );
      await tester.tap(find.text('Issue token'));
      await tester.pumpAndSettle();

      expect(repo.createdName, equals('ci-northwind-main'));
      expect(find.byType(CommandBlock), findsOneWidget);
      expect(
        find.text('avy_live_7Hq2mR9xKc41TfZpW0bNe8Ld3sYv'),
        findsOneWidget,
      );
      expect(
        find.text("Copy this token now. It won't be shown again."),
        findsOneWidget,
      );
      expect(find.text('Copy token'), findsOneWidget);

      final issueAnotherFinder = find.ancestor(
        of: find.text('Issue another'),
        matching: find.byType(AviaryButton),
      );
      expect(issueAnotherFinder, findsOneWidget);
      expect(
        tester.widget<AviaryButton>(issueAnotherFinder).variant,
        equals(AviaryButtonVariant.outlined),
      );

      // Tapping Issue another resets back to primary Issue token
      await tester.tap(find.text('Issue another'));
      await tester.pumpAndSettle();

      expect(find.byType(CommandBlock), findsNothing);
      final issueTokenFinder = find.ancestor(
        of: find.text('Issue token'),
        matching: find.byType(AviaryButton),
      );
      expect(
        tester.widget<AviaryButton>(issueTokenFinder).variant,
        equals(AviaryButtonVariant.primary),
      );
    },
  );

  testWidgets('AdminTokensPage confirms before revoking token from table row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _FakeAdminRepository(tokens: sampleTokens);

    await tester.pumpWidget(
      _wrap(
        AdminTokensPage(
          authSession: _FakeAuthSession(role: 'admin'),
          adminRepository: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Clicking Revoke opens confirm dialog and does NOT revoke yet
    await tester.tap(find.text('Revoke').first);
    await tester.pumpAndSettle();

    expect(repo.revokedTokenId, isNull);
    expect(find.text('Revoke ci-northwind-main?'), findsOneWidget);
    expect(
      find.text('Anything using this token stops working right away.'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);

    // Cancel has initial focus: pressing Enter closes without revoking
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Revoke ci-northwind-main?'), findsNothing);
    expect(repo.revokedTokenId, isNull);

    // Re-open and confirm Revoke
    await tester.tap(find.text('Revoke').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();

    expect(repo.revokedTokenId, equals('1'));
  });

  testWidgets(
    'AdminTokensPage shows role-based help text for developer and customer',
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

      expect(
        find.text('Tokens can download and publish packages.'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        _wrap(
          AdminTokensPage(
            authSession: _FakeAuthSession(role: 'customer'),
            adminRepository: _FakeAdminRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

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
        find.descendant(
          of: find.byType(Panel),
          matching: find.byType(TextField),
        ),
        'ci-download',
      );
      await tester.tap(find.text('Issue token'));
      await tester.pumpAndSettle();

      expect(find.textContaining(errorMessage), findsOneWidget);
    },
  );

  testWidgets('AdminTokensPage renders cleanly at 390px phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        AdminTokensPage(
          authSession: _FakeAuthSession(role: 'admin'),
          adminRepository: _FakeAdminRepository(tokens: sampleTokens),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Issue a token'), findsOneWidget);
    expect(find.text('ci-northwind-main'), findsAtLeastNWidgets(1));
  });

  testWidgets('AdminTokensPage renders cleanly in dark mode', (tester) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        AdminTokensPage(
          authSession: _FakeAuthSession(role: 'admin'),
          adminRepository: _FakeAdminRepository(tokens: sampleTokens),
        ),
        mode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Issue a token'), findsOneWidget);
    expect(find.text('ci-northwind-main'), findsAtLeastNWidgets(1));
  });

  testWidgets('AdminTokensPage lays out at 320 and 720px, light and dark', (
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
            AdminTokensPage(
              key: ValueKey('$width-$brightness'),
              authSession: _FakeAuthSession(role: 'admin'),
              adminRepository: _FakeAdminRepository(tokens: sampleTokens),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width $brightness');
      }
    }
  });
}
