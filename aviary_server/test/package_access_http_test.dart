import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

class _FakePackageStore extends aviary.PackageStore {
  @override
  Future<void> upload(
    String package,
    String version,
    List<int> content,
  ) async {}

  @override
  Stream<List<int>> download(String package, String version) =>
      const Stream.empty();

  @override
  Future<String> downloadUrl(String package, String version) async =>
      '/packages/$package/versions/$version.tar.gz';
}

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlMetaStore metaStore;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_access');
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
    await db.query('DELETE FROM sessions');
    await db.query('DELETE FROM tokens');
    await db.query('DELETE FROM users');
    await db.query('DELETE FROM package_stats');
    await db.query('DELETE FROM packages');
  });

  aviary.AviaryVersion makeVersion(String name, String version) {
    return aviary.AviaryVersion(
      version,
      {'name': name, 'version': version, 'description': 'Description of $name'},
      'pubspec_yaml',
      'dev@aviary.dev',
      'readme',
      'changelog',
      DateTime.now().toUtc(),
    );
  }

  Future<({aviary.UserRecord user, String token})> createCustomer(
    String email,
  ) async {
    final user = await tokenStore.createUser(
      email: email,
      password: 'Password123!',
      role: 'customer',
    );
    final issued = await tokenStore.createToken(
      ownerName: user.email,
      name: 'token-$email',
      canDownload: true,
      canPublish: false,
    );
    return (user: user, token: issued.token);
  }

  test('wildcard subscription marks all catalog packages as active', () async {
    await metaStore.addVersion('pkg_a', makeVersion('pkg_a', '1.0.0'));
    await metaStore.addVersion('pkg_b', makeVersion('pkg_b', '1.0.0'));

    final customer = await createCustomer('wild@aviary.dev');
    await tokenStore.setSubscription(
      userId: customer.user.id,
      packageName: '*',
      status: 'active',
    );

    final res = await http.get(
      baseUri.replace(path: '/webapi/packages'),
      headers: {'authorization': 'Bearer ${customer.token}'},
    );
    expect(res.statusCode, 200);
    final data = (jsonDecode(res.body) as Map)['data'] as Map<String, dynamic>;
    final packages = (data['packages'] as List).cast<Map<String, dynamic>>();
    expect(packages, hasLength(2));
    for (final pkg in packages) {
      expect(pkg['access'], 'active');
    }
    expect(data['counts'], {'all': 2, 'active': 2, 'requestable': 0});
  });

  test('expired subscription is none', () async {
    await metaStore.addVersion('pkg_exp', makeVersion('pkg_exp', '1.0.0'));
    final customer = await createCustomer('exp@aviary.dev');
    await tokenStore.setSubscription(
      userId: customer.user.id,
      packageName: 'pkg_exp',
      status: 'active',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );

    final res = await http.get(
      baseUri.replace(path: '/webapi/packages'),
      headers: {'authorization': 'Bearer ${customer.token}'},
    );
    expect(res.statusCode, 200);
    final data = (jsonDecode(res.body) as Map)['data'] as Map<String, dynamic>;
    final pkg = (data['packages'] as List).single as Map<String, dynamic>;
    expect(pkg['access'], 'none');
    expect(data['counts'], {'all': 1, 'active': 0, 'requestable': 1});
  });

  test('pending request is requested and declined request is none', () async {
    await metaStore.addVersion('pkg_req', makeVersion('pkg_req', '1.0.0'));
    await metaStore.addVersion('pkg_dec', makeVersion('pkg_dec', '1.0.0'));
    final customer = await createCustomer('req@aviary.dev');

    await tokenStore.createAccessRequest(
      userId: customer.user.id,
      packageName: 'pkg_req',
    );
    final declined = await tokenStore.createAccessRequest(
      userId: customer.user.id,
      packageName: 'pkg_dec',
    );
    await tokenStore.resolveAccessRequest(id: declined.id, status: 'declined');

    final res = await http.get(
      baseUri.replace(path: '/webapi/packages'),
      headers: {'authorization': 'Bearer ${customer.token}'},
    );
    expect(res.statusCode, 200);
    final data = (jsonDecode(res.body) as Map)['data'] as Map<String, dynamic>;
    final packages = (data['packages'] as List).cast<Map<String, dynamic>>();
    final byName = {for (final p in packages) p['name']: p['access']};
    expect(byName['pkg_req'], 'requested');
    expect(byName['pkg_dec'], 'none');
    expect(data['counts'], {'all': 2, 'active': 0, 'requestable': 1});

    final reqRes = await http.get(
      baseUri.replace(
        path: '/webapi/packages',
        queryParameters: {'access': 'requestable'},
      ),
      headers: {'authorization': 'Bearer ${customer.token}'},
    );
    expect(reqRes.statusCode, 200);
    final reqData =
        (jsonDecode(reqRes.body) as Map)['data'] as Map<String, dynamic>;
    final reqNames = (reqData['packages'] as List)
        .map((p) => (p as Map)['name'])
        .toList();
    expect(reqNames, ['pkg_dec']);
  });

  test(
    'customer counts exclude non-catalog packages and access filters work',
    () async {
      await metaStore.addVersion(
        'pkg_cat_active',
        makeVersion('pkg_cat_active', '1.0.0'),
      );
      await metaStore.addVersion(
        'pkg_cat_open',
        makeVersion('pkg_cat_open', '1.0.0'),
      );
      await metaStore.addVersion('pkg_dep', makeVersion('pkg_dep', '1.0.0'));
      await metaStore.addVersion('pkg_int', makeVersion('pkg_int', '1.0.0'));
      await metaStore.updatePackageVisibility('pkg_dep', 'dependency');
      await metaStore.updatePackageVisibility('pkg_int', 'internal');

      final customer = await createCustomer('counts@aviary.dev');
      await tokenStore.setSubscription(
        userId: customer.user.id,
        packageName: 'pkg_cat_active',
        status: 'active',
      );
      await tokenStore.setSubscription(
        userId: customer.user.id,
        packageName: 'pkg_int',
        status: 'active',
      );

      final allRes = await http.get(
        baseUri.replace(path: '/webapi/packages'),
        headers: {'authorization': 'Bearer ${customer.token}'},
      );
      expect(allRes.statusCode, 200);
      final allData =
          (jsonDecode(allRes.body) as Map)['data'] as Map<String, dynamic>;
      expect(allData['counts'], {'all': 2, 'active': 1, 'requestable': 1});

      final activeRes = await http.get(
        baseUri.replace(
          path: '/webapi/packages',
          queryParameters: {'access': 'active'},
        ),
        headers: {'authorization': 'Bearer ${customer.token}'},
      );
      expect(activeRes.statusCode, 200);
      final activeData =
          (jsonDecode(activeRes.body) as Map)['data'] as Map<String, dynamic>;
      final activeNames = (activeData['packages'] as List)
          .map((p) => (p as Map)['name'])
          .toList();
      expect(activeNames, ['pkg_cat_active']);

      final reqRes = await http.get(
        baseUri.replace(
          path: '/webapi/packages',
          queryParameters: {'access': 'requestable'},
        ),
        headers: {'authorization': 'Bearer ${customer.token}'},
      );
      expect(reqRes.statusCode, 200);
      final reqData =
          (jsonDecode(reqRes.body) as Map)['data'] as Map<String, dynamic>;
      final reqNames = (reqData['packages'] as List)
          .map((p) => (p as Map)['name'])
          .toList();
      expect(reqNames, ['pkg_cat_open']);
    },
  );

  test('anonymous callers get no access or counts', () async {
    await metaStore.addVersion('pkg_anon', makeVersion('pkg_anon', '1.0.0'));

    final res = await http.get(baseUri.replace(path: '/webapi/packages'));
    expect(res.statusCode, 200);
    final data = (jsonDecode(res.body) as Map)['data'] as Map<String, dynamic>;
    expect(data.containsKey('counts'), isFalse);
    final pkg = (data['packages'] as List).single as Map<String, dynamic>;
    expect(pkg.containsKey('access'), isFalse);
  });

  test('bad access value gets 400 for customer', () async {
    final customer = await createCustomer('bad@aviary.dev');
    final res = await http.get(
      baseUri.replace(
        path: '/webapi/packages',
        queryParameters: {'access': 'bogus'},
      ),
      headers: {'authorization': 'Bearer ${customer.token}'},
    );
    expect(res.statusCode, 400);
  });

  test('size 1000 is clamped to 100', () async {
    for (var i = 0; i < 105; i++) {
      final name = 'pkg_${i.toString().padLeft(3, '0')}';
      await metaStore.addVersion(name, makeVersion(name, '1.0.0'));
    }

    final res = await http.get(
      baseUri.replace(
        path: '/webapi/packages',
        queryParameters: {'size': '1000'},
      ),
    );
    expect(res.statusCode, 200);
    final data = (jsonDecode(res.body) as Map)['data'] as Map<String, dynamic>;
    expect(data['count'], 105);
    expect((data['packages'] as List).length, 100);
  });
}
