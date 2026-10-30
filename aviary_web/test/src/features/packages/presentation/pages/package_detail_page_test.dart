import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aviary_api/models.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';
import 'package:aviary_web/src/features/packages/presentation/pages/package_detail_page.dart';

class _MockAuthSession extends AuthSession {
  _MockAuthSession({this.loggedIn = true, this.role = 'customer'})
    : super(ApiClient());

  final bool loggedIn;
  final String? role;

  @override
  bool get isLoggedIn => loggedIn;

  @override
  String? get ownerName => loggedIn ? 'client@acme.com' : null;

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
  _MockPackagesRepository(this.cannedPackage) : super(ApiClient());

  final WebapiDetailView cannedPackage;
  String? lastRequestedPackage;
  String? lastRequestedNotes;

  @override
  Future<WebapiDetailView> fetchPackage(String name, String version) async {
    return cannedPackage;
  }

  @override
  Future<Map<String, dynamic>> requestAccess({
    required String packageName,
    String? notes,
  }) async {
    lastRequestedPackage = packageName;
    lastRequestedNotes = notes;
    return {'status': 'pending'};
  }
}

Widget _wrap(Widget child) {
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
  final sampleSubscribed = WebapiDetailView(
    'analytics_engine',
    '2.4.0',
    'Real-time telemetry and user event tracking pipeline for Flutter apps.',
    'https://aviary.dev/analytics_engine',
    ['Aviary Core Team'],
    DateTime.parse('2026-10-25T12:00:00Z'),
    'Readme markdown body',
    'Changelog markdown body',
    [
      DetailViewVersion('2.4.0', DateTime.parse('2026-10-25T12:00:00Z')),
      DetailViewVersion('2.3.1', DateTime.parse('2026-10-10T10:00:00Z')),
    ],
    ['Aviary Core Team'],
    ['http', 'uuid', 'intl'],
    ['flutter', 'analytics', 'telemetry'],
    visibility: 'catalog',
    isSubscribed: true,
    subscriptionTier: 'enterprise',
  );

  final sampleGated = WebapiDetailView(
    'analytics_engine',
    '2.4.0',
    'Real-time telemetry and user event tracking pipeline for Flutter apps.',
    'https://aviary.dev/analytics_engine',
    ['Aviary Core Team'],
    DateTime.parse('2026-10-25T12:00:00Z'),
    null,
    null,
    [DetailViewVersion('2.4.0', DateTime.parse('2026-10-25T12:00:00Z'))],
    ['Aviary Core Team'],
    ['http'],
    ['flutter', 'analytics'],
    visibility: 'catalog',
    isSubscribed: false,
  );

  testWidgets(
    'PackageDetailPage renders subscribed package hero, tabs, and installation sidebar',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
      final repo = _MockPackagesRepository(sampleSubscribed);

      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          PackageDetailPage(
            authSession: authSession,
            packagesRepository: repo,
            name: 'analytics_engine',
            version: '2.4.0',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Breadcrumbs & Hero
      expect(find.text('Packages'), findsNWidgets(2)); // header + breadcrumb
      expect(
        find.text('analytics_engine'),
        findsNWidgets(2),
      ); // breadcrumb + hero title

      // Hero
      expect(find.text('v2.4.0'), findsOneWidget);
      expect(find.text('Subscribed (ENTERPRISE)'), findsOneWidget);
      expect(find.text('CATALOG'), findsOneWidget);
      expect(find.text('Copy pubspec'), findsOneWidget);
      expect(find.text('Report Issue'), findsOneWidget);

      // Left documentation pane tabs
      expect(find.text('Readme'), findsOneWidget);
      expect(find.text('Changelog'), findsOneWidget);
      expect(find.text('Example'), findsOneWidget);
      expect(find.text('Versions (2)'), findsOneWidget);
      expect(find.text('Pub Score'), findsOneWidget);

      // Readme section
      expect(find.text('Getting Started'), findsOneWidget);
      expect(find.text('Key Features'), findsOneWidget);
      expect(find.text('Auto Route Telemetry'), findsOneWidget);
      expect(find.text('Encrypted Offline Queue'), findsOneWidget);

      // Right sidebar
      expect(find.text('INSTALLATION'), findsOneWidget);
      expect(find.text('flutter pub add analytics_engine'), findsOneWidget);
      expect(find.text('ACCESS ENTITLEMENT'), findsOneWidget);
      expect(find.text('Active Subscription (ENTERPRISE)'), findsOneWidget);
      expect(find.text('METADATA'), findsOneWidget);
      expect(find.text('DIRECT DEPENDENCIES (3)'), findsOneWidget);
      expect(find.text('Security Check Passed'), findsOneWidget);
    },
  );

  testWidgets(
    'PackageDetailPage renders gated status and allows submitting access request',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
      final repo = _MockPackagesRepository(sampleGated);

      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          PackageDetailPage(
            authSession: authSession,
            packagesRepository: repo,
            name: 'analytics_engine',
            version: '2.4.0',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Gated badges & cards
      expect(find.text('Subscription Required'), findsOneWidget);
      expect(find.text('ACCESS RESTRICTED'), findsOneWidget);
      expect(find.text('Commercial SDK License Required'), findsOneWidget);
      expect(find.text('Request Access'), findsNWidgets(2)); // hero + sidebar

      // Tap Request Access in hero
      await tester.tap(find.text('Request Access').first);
      await tester.pumpAndSettle();

      // Dialog opens
      expect(find.text('Request Access: analytics_engine'), findsOneWidget);
      expect(find.text('Submit Request'), findsOneWidget);

      // Fill in notes and submit
      await tester.enterText(
        find.byType(TextField).last,
        'Evaluating for enterprise rollout',
      );
      await tester.tap(find.text('Submit Request'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.lastRequestedPackage, 'analytics_engine');
      expect(repo.lastRequestedNotes, 'Evaluating for enterprise rollout');
    },
  );

  testWidgets('PackageDetailPage switches documentation tabs on click', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
    final repo = _MockPackagesRepository(sampleSubscribed);

    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        PackageDetailPage(
          authSession: authSession,
          packagesRepository: repo,
          name: 'analytics_engine',
          version: '2.4.0',
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to Changelog tab
    await tester.tap(find.text('Changelog'));
    await tester.pumpAndSettle();
    expect(find.text('Changelog markdown body'), findsOneWidget);

    // Switch to Example tab
    await tester.tap(find.text('Example'));
    await tester.pumpAndSettle();
    expect(find.text('Complete Example Application'), findsOneWidget);

    // Switch to Versions tab
    await tester.tap(find.text('Versions (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Published Versions (2)'), findsOneWidget);
    expect(find.text('Copy CLI'), findsNWidgets(2));

    // Switch to Pub Score tab
    await tester.tap(find.text('Pub Score'));
    await tester.pumpAndSettle();
    expect(find.text('Package Quality Score'), findsOneWidget);
    expect(find.text('140 / 140'), findsOneWidget);
    expect(find.text('140/140'), findsOneWidget);
  });
}
