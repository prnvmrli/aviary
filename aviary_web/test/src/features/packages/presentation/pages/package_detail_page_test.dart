import 'package:aviary_api/models.dart';
import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/core/auth/auth_session.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/core/theme/aviary_theme.dart';
import 'package:aviary_web/src/core/theme/theme_cubit.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';
import 'package:aviary_web/src/features/packages/presentation/pages/package_detail_page.dart';
import 'package:aviary_web/src/shared/widgets/command_block.dart';
import 'package:aviary_web/src/shared/widgets/panel.dart';
import 'package:aviary_web/src/shared/widgets/register_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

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
  // The install command picks its line breaks by measuring IBM Plex Mono, so
  // load the real font instead of the test font (every glyph 1em wide).
  setUpAll(() async {
    final loader = FontLoader('IBM Plex Mono')
      ..addFont(rootBundle.load('assets/fonts/IBMPlexMono-Regular.ttf'));
    await loader.load();
  });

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
    'PackageDetailPage renders header, tabs, and install panel on desktop',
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

      expect(find.text('All packages'), findsOneWidget);
      expect(find.text('analytics_engine'), findsOneWidget);
      expect(find.text('2.4.0'), findsOneWidget);

      // Tabs
      expect(find.text('Readme'), findsOneWidget);
      expect(find.text('Versions 2'), findsOneWidget);
      expect(find.text('Changelog'), findsOneWidget);
      expect(find.text('Readme markdown body'), findsOneWidget);

      // Install panel with CommandBlock
      expect(find.byType(Panel), findsOneWidget);
      expect(find.byType(CommandBlock), findsOneWidget);
      expect(find.text('Install'), findsOneWidget);
      final commandBlock = tester.widget<CommandBlock>(
        find.byType(CommandBlock),
      );
      expect(commandBlock.command, isNot(contains('aviary.dev')));
      expect(commandBlock.copyText, isNot(contains('aviary.dev')));
      expect(
        commandBlock.command,
        'dart pub add analytics_engine \\\n  --hosted-url http://localhost:8080',
      );
      expect(find.text('Copy command'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Dart SDK'), findsOneWidget);
      expect(find.text('Licence'), findsOneWidget);
      expect(find.text('Uploaded by'), findsOneWidget);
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

      expect(find.text('Request access'), findsOneWidget);

      await tester.tap(find.text('Request access'));
      await tester.pumpAndSettle();

      expect(find.text('Request access: analytics_engine'), findsOneWidget);
      expect(find.text('Submit request'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).last,
        'Evaluating for enterprise rollout',
      );
      await tester.tap(find.text('Submit request'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.lastRequestedPackage, 'analytics_engine');
      expect(repo.lastRequestedNotes, 'Evaluating for enterprise rollout');
      expect(find.text('Requested'), findsOneWidget);
    },
  );

  testWidgets('PackageDetailPage switches tabs immediately with no animation', (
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

    await tester.tap(find.text('Versions 2'));
    await tester.pump();
    expect(find.byType(RegisterRow), findsNWidgets(2));
    expect(find.text('2.3.1'), findsOneWidget);

    await tester.tap(find.text('Changelog'));
    await tester.pump();
    expect(find.text('Changelog markdown body'), findsOneWidget);
  });

  testWidgets(
    'PackageDetailPage moves install panel above tabs and wraps command to 3 lines on phone',
    (tester) async {
      final authSession = _MockAuthSession(loggedIn: true, role: 'customer');
      final repo = _MockPackagesRepository(sampleSubscribed);

      tester.view.physicalSize = const Size(390, 844);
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

      final panelTop = tester.getTopLeft(find.byType(Panel)).dy;
      final tabsTop = tester.getTopLeft(find.text('Readme')).dy;
      expect(panelTop, lessThan(tabsTop));

      expect(
        find.text(
          'dart pub add analytics_engine \\\n  --hosted-url \\\n  http://localhost:8080',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'narrow desktop side panel breaks the command onto 3 lines, not mid-URL',
    (tester) async {
      tester.view.physicalSize = const Size(720, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          PackageDetailPage(
            authSession: _MockAuthSession(loggedIn: true, role: 'customer'),
            packagesRepository: _MockPackagesRepository(sampleSubscribed),
            name: 'analytics_engine',
            version: '2.4.0',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'dart pub add analytics_engine \\\n  --hosted-url \\\n  http://localhost:8080',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('PackageDetailPage lays out at 320 and 720px, light and dark', (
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
            PackageDetailPage(
              key: ValueKey('$width-$brightness'),
              authSession: _MockAuthSession(loggedIn: true, role: 'customer'),
              packagesRepository: _MockPackagesRepository(sampleSubscribed),
              name: 'analytics_engine',
              version: '2.4.0',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width $brightness');
      }
    }
  });
}
