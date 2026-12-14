import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

class _FakePackageStore implements aviary.PackageStore {
  final Map<String, List<int>> _files = {};

  @override
  bool supportsDownloadUrl = false;

  @override
  Future<void> upload(String package, String version, List<int> content) async {
    _files['$package-$version'] = content;
  }

  @override
  Stream<List<int>> download(String package, String version) {
    return Stream.value(_files['$package-$version'] ?? [1, 2, 3]);
  }

  @override
  Future<String> downloadUrl(String package, String version) async {
    return '/packages/$package/versions/$version.tar.gz';
  }
}

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlMetaStore metaStore;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_subscription');
    await db.query(
      'DROP TABLE IF EXISTS access_requests, customer_subscriptions, download_logs, sessions, tokens, users, package_stats, packages CASCADE',
    );

    metaStore = aviary.PostgreSqlMetaStore(db);
    tokenStore = aviary.PostgreSqlTokenStore(db);
    await metaStore.ready;
    await tokenStore.ready;

    final app = aviary.App(
      metaStore: metaStore,
      packageStore: _FakePackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDownAll(() async {
    await server.close(force: true);
    await db.query(
      'DROP TABLE IF EXISTS access_requests, customer_subscriptions, download_logs, sessions, tokens, users, package_stats, packages CASCADE',
    );
    await db.close();
  });

  setUp(() async {
    await db.query('DELETE FROM access_requests');
    await db.query('DELETE FROM customer_subscriptions');
    await db.query('DELETE FROM download_logs');
    await db.query('DELETE FROM tokens');
    await db.query('DELETE FROM sessions');
    await db.query('DELETE FROM users');
    await db.query('DELETE FROM package_stats');
    await db.query('DELETE FROM packages');
  });

  aviary.AviaryVersion makeVersion(String name, String version) {
    return aviary.AviaryVersion(
      version,
      {
        'name': name,
        'version': version,
        'description': '$name description',
        'homepage': 'https://aviary.dev/$name',
      },
      'pubspec_yaml',
      'dev@aviary.dev',
      'readme',
      'changelog',
      DateTime.now().toUtc(),
    );
  }

  test('Customer download requires active subscription for catalog package', () async {
    // 1. Seed packages: analytics_engine (catalog) and base_core (dependency)
    await metaStore.addVersion(
      'analytics_engine',
      makeVersion('analytics_engine', '1.0.0'),
    );
    await metaStore.updatePackageVisibility('analytics_engine', 'catalog');

    await metaStore.addVersion('base_core', makeVersion('base_core', '1.0.0'));
    await metaStore.updatePackageVisibility('base_core', 'dependency');

    // 2. Create customer with active subscription to a different package, and token
    final customer = await tokenStore.createUser(
      email: 'acme_client@example.com',
      password: 'password123',
      role: 'customer',
    );
    await tokenStore.setSubscription(
      userId: customer.id,
      packageName: 'other_pkg',
    );
    final customerToken = await tokenStore.createToken(
      ownerName: customer.email,
      name: 'ci_token',
      canDownload: true,
      canPublish: false,
    );

    // 3. Customer attempts to download analytics_engine without subscription -> 403 Forbidden
    final deniedRes = await http.get(
      baseUri.resolve('/packages/analytics_engine/versions/1.0.0.tar.gz'),
      headers: {'Authorization': 'Bearer ${customerToken.token}'},
    );
    expect(deniedRes.statusCode, HttpStatus.forbidden);
    expect(
      deniedRes.headers['www-authenticate'],
      contains('Active subscription required to access analytics_engine.'),
    );

    // Verify denial recorded in download_logs
    final logsAfterDenial = await tokenStore.listDownloads(
      ownerName: customer.email,
    );
    expect(logsAfterDenial.length, 1);
    expect(logsAfterDenial.first.packageName, 'analytics_engine');

    // 4. Customer CAN download dependency package base_core without subscription
    final depRes = await http.get(
      baseUri.resolve('/packages/base_core/versions/1.0.0.tar.gz'),
      headers: {'Authorization': 'Bearer ${customerToken.token}'},
    );
    expect(depRes.statusCode, HttpStatus.ok);

    // 5. Grant subscription to analytics_engine
    await tokenStore.setSubscription(
      userId: customer.id,
      packageName: 'analytics_engine',
      tier: 'enterprise',
      status: 'active',
    );

    // 6. Customer downloads analytics_engine with active subscription -> 200 OK
    final allowedRes = await http.get(
      baseUri.resolve('/packages/analytics_engine/versions/1.0.0.tar.gz'),
      headers: {'Authorization': 'Bearer ${customerToken.token}'},
    );
    expect(allowedRes.statusCode, HttpStatus.ok);

    // 7. Developer token can download without customer subscription
    final dev = await tokenStore.createUser(
      email: 'dev@aviary.dev',
      password: 'password123',
      role: 'developer',
    );
    final devToken = await tokenStore.createToken(
      ownerName: dev.email,
      name: 'dev_token',
      canDownload: true,
      canPublish: true,
    );

    final devRes = await http.get(
      baseUri.resolve('/packages/analytics_engine/versions/1.0.0.tar.gz'),
      headers: {'Authorization': 'Bearer ${devToken.token}'},
    );
    expect(devRes.statusCode, HttpStatus.ok);
  });

  test(
    'Customer metadata inspection requires active subscription for catalog package',
    () async {
      await metaStore.addVersion(
        'analytics_engine',
        makeVersion('analytics_engine', '1.0.0'),
      );
      await metaStore.updatePackageVisibility('analytics_engine', 'catalog');

      final customer = await tokenStore.createUser(
        email: 'acme_meta@example.com',
        password: 'password123',
        role: 'customer',
      );
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'other_pkg',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customer.email,
        name: 'ci_token',
        canDownload: true,
        canPublish: false,
      );

      // Unsubscribed customer gets 403 with WWW-Authenticate on metadata routes
      for (final path in [
        '/api/packages/analytics_engine',
        '/api/packages/analytics_engine/versions/1.0.0',
        '/packages/analytics_engine.json',
      ]) {
        final deniedRes = await http.get(
          baseUri.resolve(path),
          headers: {'Authorization': 'Bearer ${customerToken.token}'},
        );
        expect(deniedRes.statusCode, HttpStatus.forbidden, reason: path);
        expect(
          deniedRes.headers['www-authenticate'],
          contains('Active subscription required to access analytics_engine.'),
          reason: path,
        );
      }

      // Metadata denials should not create download_logs entries
      final logsAfterMetaDenial = await tokenStore.listDownloads(
        ownerName: customer.email,
      );
      expect(logsAfterMetaDenial, isEmpty);

      // Subscribed customer gets 200 on both metadata routes
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        tier: 'enterprise',
        status: 'active',
      );

      for (final path in [
        '/api/packages/analytics_engine',
        '/api/packages/analytics_engine/versions/1.0.0',
        '/packages/analytics_engine.json',
      ]) {
        final allowedRes = await http.get(
          baseUri.resolve(path),
          headers: {'Authorization': 'Bearer ${customerToken.token}'},
        );
        expect(allowedRes.statusCode, HttpStatus.ok, reason: path);
      }
    },
  );

  test('Admin subscription management API lifecycle', () async {
    await tokenStore.createUser(
      email: 'admin@aviary.dev',
      password: 'admin-password',
      role: 'admin',
    );
    final adminLogin = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({
        'email': 'admin@aviary.dev',
        'password': 'admin-password',
      }),
    );
    final adminCookie =
        adminLogin.headers['set-cookie']?.split(';').first ?? '';

    final customer = await tokenStore.createUser(
      email: 'partner@example.com',
      password: 'partner-password',
      role: 'customer',
    );

    // 1. Admin creates subscription
    final createRes = await http.post(
      baseUri.resolve('/admin/subscriptions'),
      headers: {'content-type': 'application/json', 'cookie': adminCookie},
      body: json.encode({
        'userId': customer.id,
        'package': 'auth_sdk',
        'tier': 'growth',
        'status': 'active',
      }),
    );
    expect(createRes.statusCode, HttpStatus.ok);
    final createData = json.decode(createRes.body)['data'];
    expect(createData['package_name'], 'auth_sdk');
    expect(createData['tier'], 'growth');

    // 2. Admin lists subscriptions
    final listRes = await http.get(
      baseUri.resolve('/admin/subscriptions?userId=${customer.id}'),
      headers: {'cookie': adminCookie},
    );
    expect(listRes.statusCode, HttpStatus.ok);
    final listData = json.decode(listRes.body)['data'] as List;
    expect(listData.length, 1);
    expect(listData.first['package_name'], 'auth_sdk');

    // 3. Admin revokes subscription
    final deleteRes = await http.delete(
      baseUri.resolve('/admin/subscriptions/auth_sdk?userId=${customer.id}'),
      headers: {'cookie': adminCookie},
    );
    expect(deleteRes.statusCode, HttpStatus.ok);
    expect(json.decode(deleteRes.body)['data']['revoked'], isTrue);

    // Verify status changed to cancelled
    final verifyList = await tokenStore.listSubscriptions(userId: customer.id);
    expect(verifyList.first.status, 'cancelled');
    expect(verifyList.first.isActive, isFalse);
  });

  test(
    'Package detail view reports isSubscribed status for customer',
    () async {
      await metaStore.addVersion('crm_sdk', makeVersion('crm_sdk', '2.0.0'));
      await metaStore.updatePackageVisibility('crm_sdk', 'catalog');

      final customer = await tokenStore.createUser(
        email: 'crm_user@example.com',
        password: 'password123',
        role: 'customer',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customer.email,
        name: 'app_token',
        canDownload: true,
        canPublish: false,
      );

      // Unsubscribed detail view
      final detailUnsubRes = await http.get(
        baseUri.resolve('/webapi/package/crm_sdk/2.0.0'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(detailUnsubRes.statusCode, HttpStatus.ok);
      final detailUnsubData = json.decode(detailUnsubRes.body)['data'];
      expect(detailUnsubData['isSubscribed'], isFalse);

      // Grant subscription
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'crm_sdk',
        tier: 'enterprise',
        status: 'active',
      );

      // Subscribed detail view
      final detailSubRes = await http.get(
        baseUri.resolve('/webapi/package/crm_sdk/2.0.0'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(detailSubRes.statusCode, HttpStatus.ok);
      final detailSubData = json.decode(detailSubRes.body)['data'];
      expect(detailSubData['isSubscribed'], isTrue);
      expect(detailSubData['subscriptionTier'], 'enterprise');
    },
  );

  test('Customer access request workflow', () async {
    final customer = await tokenStore.createUser(
      email: 'lead_dev@startup.io',
      password: 'password123',
      role: 'customer',
    );
    final customerToken = await tokenStore.createToken(
      ownerName: customer.email,
      name: 'ci_key',
      canDownload: true,
      canPublish: false,
    );

    await tokenStore.createUser(
      email: 'admin2@aviary.dev',
      password: 'admin-password',
      role: 'admin',
    );
    final adminLogin = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({
        'email': 'admin2@aviary.dev',
        'password': 'admin-password',
      }),
    );
    final adminCookie =
        adminLogin.headers['set-cookie']?.split(';').first ?? '';

    // Customer requests access
    final reqRes = await http.post(
      baseUri.resolve('/webapi/packages/analytics_engine/request-access'),
      headers: {
        'content-type': 'application/json',
        'Authorization': 'Bearer ${customerToken.token}',
      },
      body: json.encode({'notes': 'Evaluating for Q4 deployment'}),
    );
    expect(reqRes.statusCode, HttpStatus.ok);
    final reqData = json.decode(reqRes.body)['data'];
    expect(reqData['package_name'], 'analytics_engine');
    expect(reqData['status'], 'pending');
    expect(reqData['notes'], 'Evaluating for Q4 deployment');

    // Admin lists access requests
    final listRes = await http.get(
      baseUri.resolve('/admin/access-requests?status=pending'),
      headers: {'cookie': adminCookie},
    );
    expect(listRes.statusCode, HttpStatus.ok);
    final listData = json.decode(listRes.body)['data'] as List;
    expect(listData.length, 1);
    expect(listData.first['package_name'], 'analytics_engine');
    expect(listData.first['user_email'], 'lead_dev@startup.io');
  });

  test(
    'Customer whose only subscription expired gets 403 on dependency package download with existing token',
    () async {
      await metaStore.addVersion(
        'base_core',
        makeVersion('base_core', '1.0.0'),
      );
      await metaStore.updatePackageVisibility('base_core', 'dependency');

      final customer = await tokenStore.createUser(
        email: 'expired_cust@example.com',
        password: 'password123',
        role: 'customer',
      );
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customer.email,
        name: 'existing_ci_token',
        canDownload: true,
        canPublish: false,
      );

      // Expire the customer's only subscription
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );

      // Tarball download on dependency package -> 403 + failed download_logs row
      final depRes = await http.get(
        baseUri.resolve('/packages/base_core/versions/1.0.0.tar.gz'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(depRes.statusCode, HttpStatus.forbidden);
      expect(
        depRes.headers['www-authenticate'],
        'Bearer realm="pub", error="insufficient_scope", message="No active subscription."',
      );

      final logsAfterTar = await tokenStore.listDownloads(
        ownerName: customer.email,
      );
      expect(logsAfterTar.length, 1);
      expect(logsAfterTar.first.packageName, 'base_core');

      // Metadata route on dependency package -> 403 without creating extra download_logs row
      final metaRes = await http.get(
        baseUri.resolve('/api/packages/base_core'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(metaRes.statusCode, HttpStatus.forbidden);
      expect(
        metaRes.headers['www-authenticate'],
        'Bearer realm="pub", error="insufficient_scope", message="No active subscription."',
      );

      final logsAfterMeta = await tokenStore.listDownloads(
        ownerName: customer.email,
      );
      expect(logsAfterMeta.length, 1);
    },
  );

  test(
    'Customer with active subscription to another package can download dependency package',
    () async {
      await metaStore.addVersion(
        'base_core',
        makeVersion('base_core', '1.0.0'),
      );
      await metaStore.updatePackageVisibility('base_core', 'dependency');

      final customer = await tokenStore.createUser(
        email: 'active_other_cust@example.com',
        password: 'password123',
        role: 'customer',
      );
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        status: 'active',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customer.email,
        name: 'ci_token',
        canDownload: true,
        canPublish: false,
      );

      final depRes = await http.get(
        baseUri.resolve('/packages/base_core/versions/1.0.0.tar.gz'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(depRes.statusCode, HttpStatus.ok);

      final depMetaRes = await http.get(
        baseUri.resolve('/api/packages/base_core'),
        headers: {'Authorization': 'Bearer ${customerToken.token}'},
      );
      expect(depMetaRes.statusCode, HttpStatus.ok);
    },
  );
}
