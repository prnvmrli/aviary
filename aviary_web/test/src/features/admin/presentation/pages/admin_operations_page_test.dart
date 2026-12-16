import 'package:aviary_api/models.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/admin/presentation/pages/admin_operations_page.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';
import 'package:aviary_web/src/shared/widgets/top_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAuthSession extends AuthSession {
  _MockAuthSession() : super(ApiClient());

  @override
  bool get isLoggedIn => true;

  @override
  String? get ownerName => 'admin@aviary.dev';

  @override
  String? get userRole => 'admin';

  @override
  bool get isAdmin => true;

  @override
  bool get isDeveloper => true;

  @override
  bool get isCustomer => false;
}

class _MockAdminRepository extends AdminRepository {
  _MockAdminRepository({
    required this.cannedStats,
    required this.cannedRequests,
  }) : super(ApiClient());

  final AdminStats cannedStats;
  final List<AdminAccessRequest> cannedRequests;

  int? approvedId;
  String? approvedTier;
  int? approvedDurationDays;

  int? declinedId;

  String? updatedPackageName;
  String? updatedPackageVisibility;

  @override
  Future<AdminStats> getAdminStats() async => cannedStats;

  @override
  Future<List<AdminAccessRequest>> listAccessRequests({String? status}) async =>
      List.from(cannedRequests);

  @override
  Future<Map<String, dynamic>> approveAccessRequest(
    int id, {
    String tier = 'enterprise',
    int durationDays = 365,
  }) async {
    approvedId = id;
    approvedTier = tier;
    approvedDurationDays = durationDays;
    return {'status': 'approved'};
  }

  @override
  Future<Map<String, dynamic>> declineAccessRequest(int id) async {
    declinedId = id;
    return {'status': 'declined'};
  }

  @override
  Future<void> updatePackageVisibility(
    String packageName,
    String visibility,
  ) async {
    updatedPackageName = packageName;
    updatedPackageVisibility = visibility;
  }
}

class _MockPackagesRepository extends PackagesRepository {
  _MockPackagesRepository(this.cannedPackages) : super(ApiClient());

  final List<ListApiPackage> cannedPackages;

  @override
  Future<ListApi> fetchPackages({
    int size = 15,
    int page = 0,
    String? query,
    String? visibility,
    String? access,
    String? sort,
  }) async {
    return ListApi(cannedPackages.length, cannedPackages);
  }
}

Widget _wrap(Widget child, {ThemeMode mode = ThemeMode.light}) {
  final headerRepo = _MockAdminRepository(
    cannedStats: AdminStats(
      pendingApprovals: 0,
      activeSubscriptions: 0,
      totalPackages: 0,
    ),
    cannedRequests: const [],
  );
  return RepositoryProvider<AdminRepository>.value(
    value: headerRepo,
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
  final sampleStats = AdminStats(
    pendingApprovals: 3,
    activeSubscriptions: 18,
    totalPackages: 24,
  );

  final sampleRequests = [
    AdminAccessRequest(
      id: 1,
      userId: 10,
      userEmail: 'sarah.chen@acme.com',
      packageName: 'payments_secure_sdk',
      status: 'pending',
      notes:
          'Required for PCI-DSS 4.0 compliant checkout flow migration in Q3 mobile sprint.',
      createdAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().toUtc().subtract(const Duration(days: 2)),
    ),
    AdminAccessRequest(
      id: 2,
      userId: 11,
      userEmail: 'alex.rivera@fintech.io',
      packageName: 'cloud_sync',
      status: 'pending',
      notes:
          'Renewing production offline CRDT sync library for field operations application.',
      createdAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      updatedAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
    ),
  ];

  final samplePackages = [
    ListApiPackage(
      'analytics_engine',
      'Telemetry pipeline',
      ['analytics', 'flutter'],
      '2.4.0',
      DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      visibility: 'catalog',
    ),
    ListApiPackage(
      'internal_crypto_lib',
      'Low level crypto vault',
      ['crypto', 'vault'],
      '1.0.0',
      DateTime.now().toUtc().subtract(const Duration(days: 14)),
      visibility: 'dependency',
    ),
  ];

  testWidgets(
    'AdminOperationsPage renders stat strip, access requests, and visibility table',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockAdmin = _MockAdminRepository(
        cannedStats: sampleStats,
        cannedRequests: sampleRequests,
      );
      final mockPackages = _MockPackagesRepository(samplePackages);
      final authSession = _MockAuthSession();

      await tester.pumpWidget(
        _wrap(
          AdminOperationsPage(
            authSession: authSession,
            adminRepository: mockAdmin,
            packagesRepository: mockPackages,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header & stat strip
      expect(find.text('Admin'), findsAtLeastNWidgets(2));
      expect(find.text('3 requests waiting'), findsOneWidget);
      expect(find.text('18 active subscriptions'), findsOneWidget);
      expect(find.text('24 packages'), findsOneWidget);
      expect(find.text('PENDING APPROVALS'), findsNothing);

      // Access requests queue
      expect(find.text('Access requests'), findsOneWidget);
      expect(
        find.text('sarah.chen@acme.com wants payments_secure_sdk'),
        findsOneWidget,
      );
      expect(
        find.text('alex.rivera@fintech.io wants cloud_sync'),
        findsOneWidget,
      );
      expect(find.text('Approve'), findsNWidgets(2));
      expect(find.text('Decline'), findsNWidgets(2));

      // Visibility table
      expect(find.text('Who can see each package'), findsOneWidget);
      expect(find.text('Package'), findsOneWidget);
      expect(find.text('Latest'), findsOneWidget);
      expect(find.text('Visibility'), findsOneWidget);
      expect(find.text('analytics_engine'), findsOneWidget);
      expect(find.text('internal_crypto_lib'), findsOneWidget);
      expect(find.text('2.4.0'), findsOneWidget);
      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.text('Catalog'), findsOneWidget);
      expect(find.text('Dependency'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminOperationsPage approves inline, collapses row, and updates header badge',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockAdmin = _MockAdminRepository(
        cannedStats: sampleStats,
        cannedRequests: sampleRequests,
      );
      final mockPackages = _MockPackagesRepository(samplePackages);
      final authSession = _MockAuthSession();

      await tester.pumpWidget(
        _wrap(
          AdminOperationsPage(
            authSession: authSession,
            adminRepository: mockAdmin,
            packagesRepository: mockPackages,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headerFinder = find.byType(TopHeader);
      expect(
        tester.widget<TopHeader>(headerFinder).pendingRequestsCount,
        equals(3),
      );
      expect(find.text('3'), findsOneWidget);

      // Change first request's tier from Enterprise to Growth
      await tester.tap(find.text('Enterprise').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Growth').last);
      await tester.pumpAndSettle();

      // Tap first Approve button
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();

      expect(mockAdmin.approvedId, equals(1));
      expect(mockAdmin.approvedTier, equals('growth'));
      expect(mockAdmin.approvedDurationDays, equals(365));

      // Row collapsed and removed; header badge updated to 2
      expect(
        find.text('sarah.chen@acme.com wants payments_secure_sdk'),
        findsNothing,
      );
      expect(
        tester.widget<TopHeader>(headerFinder).pendingRequestsCount,
        equals(2),
      );
      expect(find.text('2'), findsOneWidget);
      expect(find.text('2 requests waiting'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminOperationsPage declines inline, collapses row, and updates header badge',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockAdmin = _MockAdminRepository(
        cannedStats: sampleStats,
        cannedRequests: sampleRequests,
      );
      final mockPackages = _MockPackagesRepository(samplePackages);
      final authSession = _MockAuthSession();

      await tester.pumpWidget(
        _wrap(
          AdminOperationsPage(
            authSession: authSession,
            adminRepository: mockAdmin,
            packagesRepository: mockPackages,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Decline').first);
      await tester.pumpAndSettle();

      expect(mockAdmin.declinedId, equals(1));
      expect(
        find.text('sarah.chen@acme.com wants payments_secure_sdk'),
        findsNothing,
      );
      expect(
        tester.widget<TopHeader>(find.byType(TopHeader)).pendingRequestsCount,
        equals(2),
      );
      expect(find.text('2 requests waiting'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminOperationsPage updates package visibility via inline menu',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockAdmin = _MockAdminRepository(
        cannedStats: sampleStats,
        cannedRequests: sampleRequests,
      );
      final mockPackages = _MockPackagesRepository(samplePackages);
      final authSession = _MockAuthSession();

      await tester.pumpWidget(
        _wrap(
          AdminOperationsPage(
            authSession: authSession,
            adminRepository: mockAdmin,
            packagesRepository: mockPackages,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Catalog').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catalog').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Internal').last);
      await tester.pumpAndSettle();

      expect(mockAdmin.updatedPackageName, equals('analytics_engine'));
      expect(mockAdmin.updatedPackageVisibility, equals('internal'));
    },
  );

  testWidgets(
    'AdminOperationsPage uses stacked compact layout at 390px phone width',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final mockAdmin = _MockAdminRepository(
        cannedStats: sampleStats,
        cannedRequests: sampleRequests,
      );
      final mockPackages = _MockPackagesRepository(samplePackages);
      final authSession = _MockAuthSession();

      await tester.pumpWidget(
        _wrap(
          AdminOperationsPage(
            authSession: authSession,
            adminRepository: mockAdmin,
            packagesRepository: mockPackages,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tierRect = tester.getRect(find.text('Enterprise').first);
      final durationRect = tester.getRect(find.text('12 months').first);
      final approveRect = tester.getRect(find.text('Approve').first);

      // Selects sit side by side on phone
      expect((tierRect.top - durationRect.top).abs(), lessThan(4));
      expect(durationRect.left, greaterThan(tierRect.right));

      // Approve sits below selects
      expect(approveRect.top, greaterThan(tierRect.bottom));
    },
  );

  testWidgets('AdminOperationsPage renders cleanly in dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockAdmin = _MockAdminRepository(
      cannedStats: sampleStats,
      cannedRequests: sampleRequests,
    );
    final mockPackages = _MockPackagesRepository(samplePackages);
    final authSession = _MockAuthSession();

    await tester.pumpWidget(
      _wrap(
        AdminOperationsPage(
          authSession: authSession,
          adminRepository: mockAdmin,
          packagesRepository: mockPackages,
        ),
        mode: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Access requests'), findsOneWidget);
    expect(find.text('Who can see each package'), findsOneWidget);
  });

  testWidgets('AdminOperationsPage lays out at 320 and 720px, light and dark', (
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
            AdminOperationsPage(
              key: ValueKey('$width-$brightness'),
              authSession: _MockAuthSession(),
              adminRepository: _MockAdminRepository(
                cannedStats: sampleStats,
                cannedRequests: sampleRequests,
              ),
              packagesRepository: _MockPackagesRepository(samplePackages),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width $brightness');
      }
    }
  });
}
