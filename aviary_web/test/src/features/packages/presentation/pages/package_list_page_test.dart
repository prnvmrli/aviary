import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviary_api/models.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';
import 'package:aviary_web/src/features/packages/presentation/pages/package_list_page.dart';

class _MockAuthSession extends AuthSession {
  _MockAuthSession({this.loggedIn = true, this.role = 'admin'})
    : super(ApiClient());

  final bool loggedIn;
  final String? role;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  String? get ownerName => loggedIn ? 'admin@aviary.dev' : null;

  @override
  String? get userRole => role;

  @override
  bool get isAdmin => role == 'admin';

  @override
  bool get isDeveloper => role == 'developer' || role == 'admin';

  @override
  bool get isCustomer => role == 'customer' || role == 'client';
}

class _MockPackagesRepository extends PackagesRepository {
  _MockPackagesRepository(this.cannedResponse) : super(ApiClient());

  final ListApi cannedResponse;
  String? lastVisibility;
  String? lastSort;
  int callCount = 0;

  @override
  Future<ListApi> fetchPackages({
    int size = 15,
    int page = 0,
    String? query,
    String? visibility,
    String? sort,
  }) async {
    callCount++;
    lastVisibility = visibility;
    lastSort = sort;
    if (visibility == null || visibility.isEmpty) {
      return cannedResponse;
    }
    final filtered = cannedResponse.packages
        .where((p) => p.visibility == visibility)
        .toList();
    return ListApi(filtered.length, filtered);
  }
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
  final samplePackages = [
    ListApiPackage(
      'aviary_core',
      'Core runtime utilities and telemetry SDK for Aviary client applications.',
      ['sdk', 'analytics'],
      '2.4.0',
      DateTime.parse('2026-10-25T12:00:00Z'),
      visibility: 'catalog',
    ),
    ListApiPackage(
      'aviary_crypto',
      'Internal encryption primitives and secure enclave bridge for client auth.',
      ['security', 'internal'],
      '1.1.0',
      DateTime.parse('2026-10-20T10:00:00Z'),
      visibility: 'internal',
    ),
    ListApiPackage(
      'aviary_protobuf',
      'Generated protocol buffer contracts shared across enterprise dependencies.',
      ['protocol', 'rpc'],
      '0.8.2',
      DateTime.parse('2026-10-15T08:00:00Z'),
      visibility: 'dependency',
    ),
  ];

  testWidgets(
    'PackageListPage renders quickstart banner, package items with badges, and metadata',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'admin');
      final repo = _MockPackagesRepository(ListApi(3, samplePackages));

      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          PackageListPage(
            authSession: authSession,
            packagesRepository: repo,
            page: 0,
            searchQuery: null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Quickstart banner
      expect(find.text('TEAM ACCESS TOKEN'), findsOneWidget);
      expect(find.text('REGISTRY QUICKSTART'), findsOneWidget);
      expect(
        find.text('dart pub token add https://sdk.aviary.dev'),
        findsOneWidget,
      );
      expect(find.text('Copy Token'), findsOneWidget);
      expect(find.text('Copy CLI'), findsOneWidget);

      // Package rows
      expect(find.text('aviary_core'), findsOneWidget);
      expect(find.text('v2.4.0'), findsOneWidget);
      expect(find.text('CATALOG'), findsOneWidget);

      expect(find.text('aviary_crypto'), findsOneWidget);
      expect(find.text('v1.1.0'), findsOneWidget);
      expect(find.text('INTERNAL'), findsOneWidget);

      expect(find.text('aviary_protobuf'), findsOneWidget);
      expect(find.text('v0.8.2'), findsOneWidget);
      expect(find.text('DEPENDENCY'), findsOneWidget);

      // Tags
      expect(find.text('sdk'), findsOneWidget);
      expect(find.text('analytics'), findsOneWidget);
      expect(find.text('security'), findsOneWidget);

      // Actions
      expect(find.text('Copy pubspec'), findsNWidgets(3));
      expect(find.text('View docs'), findsNWidgets(3));
    },
  );

  testWidgets(
    'PackageListPage displays filter pills for privileged users and filters packages on pill click',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'developer');
      final repo = _MockPackagesRepository(ListApi(3, samplePackages));

      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          PackageListPage(
            authSession: authSession,
            packagesRepository: repo,
            page: 0,
            searchQuery: null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check privileged filter pills exist
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Catalog'), findsOneWidget);
      expect(find.text('Dependency'), findsOneWidget);
      expect(find.text('Internal'), findsOneWidget);

      // Click 'Internal' pill
      await tester.tap(find.text('Internal'));
      await tester.pumpAndSettle();

      expect(repo.lastVisibility, 'internal');
      expect(find.text('aviary_crypto'), findsOneWidget);
      expect(find.text('aviary_core'), findsNothing);
      expect(find.text('aviary_protobuf'), findsNothing);
    },
  );

  testWidgets('PackageListPage hides filter pills for unprivileged customers', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
    final repo = _MockPackagesRepository(ListApi(1, [samplePackages[0]]));

    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        PackageListPage(
          authSession: authSession,
          packagesRepository: repo,
          page: 0,
          searchQuery: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Privileged filter pills should NOT be rendered
    expect(find.text('Catalog'), findsNothing);
    expect(find.text('Dependency'), findsNothing);
    expect(find.text('Internal'), findsNothing);

    // Catalog package is visible
    expect(find.text('aviary_core'), findsOneWidget);
  });

  testWidgets('PackageListPage renders empty state when no packages exist', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: false);
    final repo = _MockPackagesRepository(ListApi(0, []));

    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        PackageListPage(
          authSession: authSession,
          packagesRepository: repo,
          page: 0,
          searchQuery: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No packages found'), findsOneWidget);
    expect(
      find.text('No packages found matching the selected visibility filter.'),
      findsOneWidget,
    );
  });

  testWidgets('PackageListPage renders action buttons on package card', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: true, role: 'developer');
    final repo = _MockPackagesRepository(ListApi(1, [samplePackages[0]]));

    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        PackageListPage(
          authSession: authSession,
          packagesRepository: repo,
          page: 0,
          searchQuery: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Copy pubspec'), findsOneWidget);
    expect(find.text('View docs'), findsOneWidget);
  });
}
