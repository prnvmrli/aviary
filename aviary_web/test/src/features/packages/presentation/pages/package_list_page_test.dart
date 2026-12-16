import 'dart:async';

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
import 'package:aviary_web/src/shared/widgets/register_row.dart';
import 'package:aviary_web/src/shared/widgets/top_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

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
  String? lastAccess;
  String? lastSort;
  String? lastRequestedPackage;
  bool failRequestAccess = false;
  int callCount = 0;

  /// When non-empty, each fetch waits for the next completer before answering.
  final List<Completer<void>> holds = [];

  @override
  Future<ListApi> fetchPackages({
    int size = 15,
    int page = 0,
    String? query,
    String? visibility,
    String? access,
    String? sort,
  }) async {
    callCount++;
    if (holds.isNotEmpty) await holds.removeAt(0).future;
    lastVisibility = visibility;
    lastAccess = access;
    lastSort = sort;
    var packages = cannedResponse.packages;
    if (visibility != null && visibility.isNotEmpty) {
      packages = packages.where((p) => p.visibility == visibility).toList();
    }
    if (access == 'active') {
      packages = packages.where((p) => p.access == 'active').toList();
    } else if (access == 'requestable') {
      packages = packages.where((p) => p.access == 'none').toList();
    }
    return ListApi(packages.length, packages, counts: cannedResponse.counts);
  }

  @override
  Future<Map<String, dynamic>> requestAccess({
    required String packageName,
    String? notes,
  }) async {
    lastRequestedPackage = packageName;
    if (failRequestAccess) {
      throw Exception('network error');
    }
    return {'status': 'pending'};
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
  // Alignment checks need real glyph widths, not the 1em-per-glyph test font.
  setUpAll(() async {
    final loader = FontLoader('Schibsted Grotesk')
      ..addFont(rootBundle.load('assets/fonts/SchibstedGrotesk-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/SchibstedGrotesk-Medium.ttf'));
    await loader.load();
  });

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

  testWidgets('PackageListPage renders register table rows immediately', (
    tester,
  ) async {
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
    expect(find.byType(RegisterRow), findsNWidgets(3));

    // Column headers
    expect(find.text('Package'), findsOneWidget);
    expect(find.text('Latest'), findsOneWidget);
    expect(find.text('Tier'), findsOneWidget);
    expect(find.text('Updated'), findsOneWidget);

    // Register rows
    expect(find.text('aviary_core'), findsOneWidget);
    expect(find.text('2.4.0'), findsOneWidget);
    expect(find.text('aviary_crypto'), findsOneWidget);
    expect(find.text('1.1.0'), findsOneWidget);
    expect(find.text('aviary_protobuf'), findsOneWidget);
    expect(find.text('0.8.2'), findsOneWidget);
  });

  testWidgets(
    'PackageListPage displays filter tabs for privileged users and filters packages on click',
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

      expect(find.text('All 3'), findsOneWidget);
      expect(find.text('Catalog'), findsNWidgets(2)); // filter tab + row tier
      expect(find.text('Dependency'), findsNWidgets(2));
      expect(find.text('Internal'), findsNWidgets(2));

      await tester.tap(find.text('Internal').first);
      await tester.pumpAndSettle();

      expect(repo.lastVisibility, 'internal');
      expect(find.text('aviary_crypto'), findsOneWidget);
      expect(find.text('aviary_core'), findsNothing);
      expect(find.text('aviary_protobuf'), findsNothing);
    },
  );

  testWidgets('PackageListPage hides privileged filter tabs for customers', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
    final repo = _MockPackagesRepository(
      ListApi(1, [
        ListApiPackage(
          'aviary_core',
          'Core runtime utilities.',
          ['sdk'],
          '2.4.0',
          DateTime.parse('2026-10-25T12:00:00Z'),
          visibility: 'catalog',
          access: 'active',
        ),
      ], counts: ListAccessCounts(all: 1, active: 1, requestable: 0)),
    );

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

    expect(find.text('Dependency'), findsNothing);
    expect(find.text('Internal'), findsNothing);
    expect(find.text('All 1'), findsOneWidget);
    expect(find.text('My access 1'), findsOneWidget);
    expect(find.text('Can request 0'), findsOneWidget);
    expect(find.text('aviary_core'), findsOneWidget);
  });

  testWidgets('PackageListPage renders stacked rows below 720px', (
    tester,
  ) async {
    final authSession = _MockAuthSession(loggedIn: false, role: null);
    final repo = _MockPackagesRepository(ListApi(1, [samplePackages[0]]));

    tester.view.physicalSize = const Size(390, 844);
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

    // Desktop table headers are hidden on phone.
    expect(find.text('Latest'), findsNothing);
    expect(find.text('Tier'), findsNothing);
    expect(find.text('Updated'), findsNothing);

    expect(find.byType(RegisterRow), findsOneWidget);
    expect(find.text('aviary_core'), findsOneWidget);
    expect(find.text('2.4.0'), findsOneWidget);
    expect(find.text('Catalog'), findsOneWidget);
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
    expect(find.text('Clear filters'), findsOneWidget);
  });

  testWidgets(
    'PackageListPage shows Your access column, sends access= on tab switch, and flips row on Request access',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
      final customerPackages = [
        ListApiPackage(
          'nxt_chart',
          'Financial charts for Flutter.',
          const [],
          '4.2.0',
          DateTime.parse('2026-10-25T12:00:00Z'),
          access: 'active',
        ),
        ListApiPackage(
          'ledger_kit',
          'Double-entry ledger primitives.',
          const [],
          '0.9.1',
          DateTime.parse('2026-10-24T12:00:00Z'),
          access: 'none',
        ),
        ListApiPackage(
          'market_clock',
          'Exchange calendars.',
          const [],
          '1.2.0',
          DateTime.parse('2026-10-23T12:00:00Z'),
          access: 'requested',
        ),
      ];
      final repo = _MockPackagesRepository(
        ListApi(
          3,
          customerPackages,
          counts: ListAccessCounts(all: 3, active: 1, requestable: 1),
        ),
      );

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

      // Customer sees Your access column, not Tier.
      expect(find.text('Your access'), findsOneWidget);
      expect(find.text('Tier'), findsNothing);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Request access'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);

      // Tapping Request access calls endpoint and flips row to Requested.
      await tester.tap(find.text('Request access'));
      await tester.pumpAndSettle();
      expect(repo.lastRequestedPackage, 'ledger_kit');
      expect(find.text('Request access'), findsNothing);
      expect(find.text('Requested'), findsNWidgets(2));
      expect(find.text('Can request 0'), findsOneWidget);

      // Switching tabs sends access=active / access=requestable.
      await tester.tap(find.text('My access 1'));
      await tester.pumpAndSettle();
      expect(repo.lastAccess, 'active');
      expect(find.text('nxt_chart'), findsOneWidget);
      expect(find.text('ledger_kit'), findsNothing);
    },
  );

  testWidgets(
    'PackageListPage shows snackbar and keeps Request access when requestAccess throws',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
      final repo = _MockPackagesRepository(
        ListApi(1, [
          ListApiPackage(
            'ledger_kit',
            'Double-entry ledger primitives.',
            const [],
            '0.9.1',
            DateTime.parse('2026-10-24T12:00:00Z'),
            access: 'none',
          ),
        ], counts: ListAccessCounts(all: 1, active: 0, requestable: 1)),
      )..failRequestAccess = true;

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

      await tester.tap(find.text('Request access'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Failed to submit access request'), findsOneWidget);
      expect(find.text('Request access'), findsOneWidget);
      expect(find.text('Requested'), findsNothing);
    },
  );

  testWidgets('Request access lines up with the other Your access states', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _wrap(
        PackageListPage(
          authSession: _MockAuthSession(loggedIn: true, role: 'customer'),
          packagesRepository: _MockPackagesRepository(
            ListApi(2, [
              ListApiPackage(
                'a_pkg',
                'A.',
                const [],
                '1.0.0',
                DateTime(2026),
                access: 'none',
              ),
              ListApiPackage(
                'b_pkg',
                'B.',
                const [],
                '1.0.0',
                DateTime(2026),
                access: 'active',
              ),
            ], counts: ListAccessCounts(all: 2, active: 1, requestable: 1)),
          ),
          page: 0,
          searchQuery: null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final header = tester.getTopLeft(find.text('Your access')).dx;
    expect(tester.getTopLeft(find.text('Request access')).dx, header);
    // The label starts on the row's first line, like "Active" (within 4px).
    final requestTop = tester.getTopLeft(find.text('Request access')).dy;
    final versionTop = tester.getTopLeft(find.text('1.0.0').first).dy;
    expect((requestTop - versionTop).abs(), lessThanOrEqualTo(4));
  });

  group('customer tab switch', () {
    List<ListApiPackage> customerPackages() => [
      ListApiPackage(
        'nxt_chart',
        'Financial charts for Flutter.',
        const [],
        '4.2.0',
        DateTime.parse('2026-10-25T12:00:00Z'),
        access: 'active',
      ),
      ListApiPackage(
        'ledger_kit',
        'Double-entry ledger primitives.',
        const [],
        '0.9.1',
        DateTime.parse('2026-10-24T12:00:00Z'),
        access: 'none',
      ),
    ];

    Future<_MockPackagesRepository> pumpCustomerList(
      WidgetTester tester,
    ) async {
      final repo = _MockPackagesRepository(
        ListApi(
          2,
          customerPackages(),
          counts: ListAccessCounts(all: 2, active: 1, requestable: 1),
        ),
      );
      tester.view.physicalSize = const Size(1440, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _wrap(
          PackageListPage(
            authSession: _MockAuthSession(loggedIn: true, role: 'customer'),
            packagesRepository: repo,
            page: 0,
            searchQuery: null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('keeps the header and the old rows until new data arrives', (
      tester,
    ) async {
      final repo = await pumpCustomerList(tester);
      final headerState = tester.state(find.byType(TopHeader));
      final hold = Completer<void>();
      repo.holds.add(hold);

      await tester.tap(find.text('My access 1'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('ledger_kit'), findsOneWidget);
      expect(
        identical(tester.state(find.byType(TopHeader)), headerState),
        isTrue,
      );

      hold.complete();
      await tester.pumpAndSettle();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('ledger_kit'), findsNothing);
      expect(find.text('nxt_chart'), findsOneWidget);
    });

    testWidgets('a slow older response does not overwrite a newer one', (
      tester,
    ) async {
      final repo = await pumpCustomerList(tester);
      final slow = Completer<void>();
      final fast = Completer<void>();
      repo.holds.addAll([slow, fast]);

      await tester.tap(find.text('My access 1'));
      await tester.pump();
      await tester.tap(find.text('Can request 1'));
      await tester.pump();

      fast.complete();
      await tester.pump();
      slow.complete();
      await tester.pumpAndSettle();

      expect(find.text('ledger_kit'), findsOneWidget);
      expect(find.text('nxt_chart'), findsNothing);
    });
  });

  testWidgets(
    'PackageListPage (customer) lays out at 320 and 720px, light and dark',
    (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final width in [320.0, 720.0]) {
        for (final brightness in Brightness.values) {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          await tester.pumpWidget(
            _wrap(
              PackageListPage(
                key: ValueKey('$width-$brightness'),
                authSession: _MockAuthSession(loggedIn: true, role: 'customer'),
                packagesRepository: _MockPackagesRepository(
                  ListApi(
                    3,
                    samplePackages,
                    counts: ListAccessCounts(all: 3, active: 1, requestable: 1),
                  ),
                ),
                page: 0,
                searchQuery: null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$width $brightness');
        }
      }
    },
  );
}
