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
import 'package:aviary_web/src/features/admin/presentation/pages/admin_operations_page.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';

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
    'AdminOperationsPage renders metrics, access requests, and triage table',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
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

      // Verify Title & Subtitle
      expect(find.text('Admin Operations & Approvals'), findsOneWidget);
      expect(
        find.text(
          'Manage client subscriptions, package visibility tiers, and pending package access requests.',
        ),
        findsOneWidget,
      );
      expect(find.text('Audit Logs'), findsOneWidget);
      expect(find.text('Policy Rules'), findsOneWidget);

      // Verify Metric Cards
      expect(find.text('PENDING APPROVALS'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Requires admin review'), findsOneWidget);

      expect(find.text('ACTIVE CLIENT SUBSCRIPTIONS'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('REGISTRY STORAGE'), findsNothing);

      // Verify Pending Requests Queue
      expect(find.text('Pending Access Requests'), findsOneWidget);
      expect(find.text('payments_secure_sdk'), findsOneWidget);
      expect(find.text('cloud_sync'), findsOneWidget);
      expect(find.text('sarah.chen@acme.com'), findsOneWidget);
      expect(find.text('alex.rivera@fintech.io'), findsOneWidget);
      expect(find.text('Approve Access'), findsNWidgets(2));
      expect(find.text('Decline'), findsNWidgets(2));

      // Verify Distribution Tiers Table
      expect(find.text('Package Distribution Tiers'), findsOneWidget);
      expect(find.text('PACKAGE NAME'), findsOneWidget);
      expect(find.text('DISTRIBUTION TIER'), findsOneWidget);
      expect(find.text('RESOLUTION SCOPE'), findsOneWidget);
      expect(find.text('analytics_engine'), findsOneWidget);
      expect(find.text('internal_crypto_lib'), findsOneWidget);
      expect(find.text('Catalog & Dependency'), findsOneWidget);
      expect(find.text('Dependency Only'), findsOneWidget);
      expect(find.text('Configure'), findsNWidgets(2));
    },
  );

  testWidgets('AdminOperationsPage approves access request via dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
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

    // Tap first Approve Access button
    await tester.tap(find.text('Approve Access').first);
    await tester.pumpAndSettle();

    // Verify dialog opened
    expect(find.text('Approve Access: payments_secure_sdk'), findsOneWidget);
    expect(find.text('Confirm Approval'), findsOneWidget);

    // Tap Confirm Approval
    await tester.tap(find.text('Confirm Approval'));
    await tester.pumpAndSettle();

    // Verify mock called with request 1 and enterprise tier
    expect(mockAdmin.approvedId, equals(1));
    expect(mockAdmin.approvedTier, equals('enterprise'));
    expect(mockAdmin.approvedDurationDays, equals(365));

    // Verify snackbar feedback
    expect(
      find.text('Approved access for payments_secure_sdk'),
      findsOneWidget,
    );
  });

  testWidgets('AdminOperationsPage declines access request', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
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

    // Tap first Decline button
    await tester.tap(find.text('Decline').first);
    await tester.pumpAndSettle();

    // Verify mock was called
    expect(mockAdmin.declinedId, equals(1));
    expect(
      find.text('Declined request for payments_secure_sdk'),
      findsOneWidget,
    );
  });

  testWidgets('AdminOperationsPage configures package distribution tier', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1600);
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

    // Ensure Configure is visible and tap on analytics_engine
    await tester.ensureVisible(find.text('Configure').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configure').first);
    await tester.pumpAndSettle();

    // Dialog opened
    expect(find.text('Configure Tier: analytics_engine'), findsOneWidget);
    expect(find.text('Save Tier'), findsOneWidget);

    // Save Tier
    await tester.tap(find.text('Save Tier'));
    await tester.pumpAndSettle();

    expect(mockAdmin.updatedPackageName, equals('analytics_engine'));
    expect(mockAdmin.updatedPackageVisibility, equals('catalog'));
  });

  testWidgets('AdminOperationsPage renders cleanly in dark mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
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

    expect(find.text('Admin Operations & Approvals'), findsOneWidget);
    expect(find.text('Pending Access Requests'), findsOneWidget);
    expect(find.text('Package Distribution Tiers'), findsOneWidget);
  });
}
