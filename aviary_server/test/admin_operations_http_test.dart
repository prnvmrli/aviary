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
    db = await openTestDb(databaseName: 'dart_pub_test_admin_ops');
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

  test('GET /admin/stats returns operational metrics for admin', () async {
    // 1. Create admin user and session
    final adminUser = await tokenStore.createUser(
      email: 'admin@aviary.dev',
      role: 'admin',
      password: 'password123',
    );
    final session = await tokenStore.createSession(adminUser.id);

    // 2. Create customer and access requests
    final customer = await tokenStore.createUser(
      email: 'client@acme.com',
      role: 'customer',
      password: 'password123',
    );
    await tokenStore.createAccessRequest(
      userId: customer.id,
      packageName: 'payments_secure_sdk',
      notes: 'PCI-DSS compliance',
    );
    await tokenStore.createAccessRequest(
      userId: customer.id,
      packageName: 'cloud_sync',
      notes: 'Field sync',
    );

    // 3. Create active subscription and packages
    await tokenStore.setSubscription(
      userId: customer.id,
      packageName: 'existing_sdk',
      tier: 'enterprise',
      status: 'active',
    );
    await metaStore.addVersion(
      'payments_secure_sdk',
      aviary.AviaryVersion(
        '1.0.0',
        {'name': 'payments_secure_sdk', 'version': '1.0.0'},
        'pubspec_yaml',
        'dev@aviary.dev',
        'readme',
        'changelog',
        DateTime.now().toUtc(),
      ),
    );
    await metaStore.addVersion(
      'cloud_sync',
      aviary.AviaryVersion(
        '1.0.0',
        {'name': 'cloud_sync', 'version': '1.0.0'},
        'pubspec_yaml',
        'dev@aviary.dev',
        'readme',
        'changelog',
        DateTime.now().toUtc(),
      ),
    );

    // 4. Request stats as admin
    final res = await http.get(
      baseUri.resolve('/admin/stats'),
      headers: {'authorization': 'Bearer ${session.id}'},
    );
    expect(res.statusCode, equals(200));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final data = body['data'] as Map<String, dynamic>;
    expect(data['pending_approvals'], equals(2));
    expect(data['active_subscriptions'], equals(1));
    expect(data['total_packages'], equals(2));
    expect(data.containsKey('storage_used_bytes'), isFalse);
    expect(data.containsKey('storage_formatted'), isFalse);
    expect(data.containsKey('storage_limit_formatted'), isFalse);
    expect(data.containsKey('uptime_percentage'), isFalse);
  });

  test(
    'POST /admin/access-requests/<id>/approve approves and provisions subscription',
    () async {
      // 1. Setup admin and customer
      final adminUser = await tokenStore.createUser(
        email: 'admin@aviary.dev',
        role: 'admin',
        password: 'password123',
      );
      final session = await tokenStore.createSession(adminUser.id);
      final customer = await tokenStore.createUser(
        email: 'client@acme.com',
        role: 'customer',
        password: 'password123',
      );

      final req = await tokenStore.createAccessRequest(
        userId: customer.id,
        packageName: 'ai_vision_agent',
        notes: 'PoC scanner integration',
      );

      // Verify initially no active entitlement
      final initialEntitlement = await tokenStore.hasActiveEntitlement(
        userId: customer.id,
        packageName: 'ai_vision_agent',
      );
      expect(initialEntitlement, isFalse);

      // 2. Admin approves access request with tier and duration
      final approveRes = await http.post(
        baseUri.resolve('/admin/access-requests/${req.id}/approve'),
        headers: {
          'authorization': 'Bearer ${session.id}',
          'content-type': 'application/json',
        },
        body: jsonEncode({'tier': 'growth', 'duration_days': 60}),
      );
      expect(approveRes.statusCode, equals(200));
      final approveBody = jsonDecode(approveRes.body) as Map<String, dynamic>;
      expect(approveBody['data']['status'], equals('approved'));
      expect(
        approveBody['data']['request']['package_name'],
        equals('ai_vision_agent'),
      );
      expect(approveBody['data']['request']['status'], equals('approved'));

      // 3. Verify customer now has active entitlement!
      final activeEntitlement = await tokenStore.hasActiveEntitlement(
        userId: customer.id,
        packageName: 'ai_vision_agent',
      );
      expect(activeEntitlement, isTrue);

      // Verify in subscriptions table
      final subs = await tokenStore.listSubscriptions(
        userId: customer.id,
        packageName: 'ai_vision_agent',
      );
      expect(subs.length, equals(1));
      expect(subs.first.tier, equals('growth'));
      expect(subs.first.status, equals('active'));
      expect(subs.first.expiresAt, isNotNull);
    },
  );

  test(
    'POST /admin/access-requests/<id>/decline rejects request without entitlement',
    () async {
      final adminUser = await tokenStore.createUser(
        email: 'admin@aviary.dev',
        role: 'admin',
        password: 'password123',
      );
      final session = await tokenStore.createSession(adminUser.id);
      final customer = await tokenStore.createUser(
        email: 'client@acme.com',
        role: 'customer',
        password: 'password123',
      );

      final req = await tokenStore.createAccessRequest(
        userId: customer.id,
        packageName: 'payments_secure_sdk',
      );

      final declineRes = await http.post(
        baseUri.resolve('/admin/access-requests/${req.id}/decline'),
        headers: {'authorization': 'Bearer ${session.id}'},
      );
      expect(declineRes.statusCode, equals(200));
      final declineBody = jsonDecode(declineRes.body) as Map<String, dynamic>;
      expect(declineBody['data']['status'], equals('declined'));
      expect(declineBody['data']['request']['status'], equals('declined'));

      // Verify still no entitlement
      final entitlement = await tokenStore.hasActiveEntitlement(
        userId: customer.id,
        packageName: 'payments_secure_sdk',
      );
      expect(entitlement, isFalse);
    },
  );

  test('Unauthenticated or non-admin cannot access admin operations', () async {
    final customer = await tokenStore.createUser(
      email: 'client@acme.com',
      role: 'customer',
      password: 'password123',
    );
    final customerSession = await tokenStore.createSession(customer.id);

    // 1. Unauthenticated stats request -> 401
    final res1 = await http.get(baseUri.resolve('/admin/stats'));
    expect(res1.statusCode, equals(401));

    // 2. Customer user stats request -> 403
    final res2 = await http.get(
      baseUri.resolve('/admin/stats'),
      headers: {'authorization': 'Bearer ${customerSession.id}'},
    );
    expect(res2.statusCode, equals(403));

    // 3. Customer approving access -> 403
    final res3 = await http.post(
      baseUri.resolve('/admin/access-requests/1/approve'),
      headers: {'authorization': 'Bearer ${customerSession.id}'},
    );
    expect(res3.statusCode, equals(403));
  });

  test(
    'POST /admin/subscriptions rejects invalid expiresAt and status without creating rows',
    () async {
      final adminUser = await tokenStore.createUser(
        email: 'admin@aviary.dev',
        role: 'admin',
        password: 'password123',
      );
      final session = await tokenStore.createSession(adminUser.id);
      final customer = await tokenStore.createUser(
        email: 'client@acme.com',
        role: 'customer',
        password: 'password123',
      );

      final badDateRes = await http.post(
        baseUri.resolve('/admin/subscriptions'),
        headers: {
          'authorization': 'Bearer ${session.id}',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'userId': customer.id,
          'package': 'payments_secure_sdk',
          'expiresAt': 'not-a-date',
        }),
      );
      expect(badDateRes.statusCode, equals(400));

      final badStatusRes = await http.post(
        baseUri.resolve('/admin/subscriptions'),
        headers: {
          'authorization': 'Bearer ${session.id}',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'userId': customer.id,
          'package': 'payments_secure_sdk',
          'status': 'suspended',
        }),
      );
      expect(badStatusRes.statusCode, equals(400));

      final subs = await tokenStore.listSubscriptions(userId: customer.id);
      expect(subs, isEmpty);
    },
  );

  test(
    'POST /admin/subscriptions returns 404 for unknown userId or non-customer role',
    () async {
      final adminUser = await tokenStore.createUser(
        email: 'admin@aviary.dev',
        role: 'admin',
        password: 'password123',
      );
      final session = await tokenStore.createSession(adminUser.id);
      final developer = await tokenStore.createUser(
        email: 'dev@aviary.dev',
        role: 'developer',
        password: 'password123',
      );

      final unknownRes = await http.post(
        baseUri.resolve('/admin/subscriptions'),
        headers: {
          'authorization': 'Bearer ${session.id}',
          'content-type': 'application/json',
        },
        body: jsonEncode({'userId': 999999, 'package': 'payments_secure_sdk'}),
      );
      expect(unknownRes.statusCode, equals(404));
      expect(jsonDecode(unknownRes.body), {
        'error': {'message': 'customer not found'},
      });

      final devRes = await http.post(
        baseUri.resolve('/admin/subscriptions'),
        headers: {
          'authorization': 'Bearer ${session.id}',
          'content-type': 'application/json',
        },
        body: jsonEncode({
          'userId': developer.id,
          'package': 'payments_secure_sdk',
        }),
      );
      expect(devRes.statusCode, equals(404));
      expect(jsonDecode(devRes.body), {
        'error': {'message': 'customer not found'},
      });

      final subs = await tokenStore.listSubscriptions();
      expect(subs, isEmpty);
    },
  );

  test('POST /admin/subscriptions accepts legacy client role user', () async {
    final adminUser = await tokenStore.createUser(
      email: 'admin@aviary.dev',
      role: 'admin',
      password: 'password123',
    );
    final session = await tokenStore.createSession(adminUser.id);
    final legacyClient = await tokenStore.createUser(
      email: 'legacy_client@acme.com',
      role: 'client',
      password: 'password123',
    );

    final res = await http.post(
      baseUri.resolve('/admin/subscriptions'),
      headers: {
        'authorization': 'Bearer ${session.id}',
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'userId': legacyClient.id,
        'package': 'payments_secure_sdk',
        'status': 'active',
      }),
    );
    expect(res.statusCode, equals(200));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['data']['user_id'], equals(legacyClient.id));
    expect(body['data']['package_name'], equals('payments_secure_sdk'));
  });
}
