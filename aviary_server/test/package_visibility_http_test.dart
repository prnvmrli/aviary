import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

class _FakePackageStore extends aviary.PackageStore {
  final Map<String, List<int>> _files = {};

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
    db = await openTestDb(databaseName: 'dart_pub_test_visibility');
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

  test(
    'GET /webapi/packages filters by caller visibility permissions',
    () async {
      // 1. Create packages with different visibilities
      await metaStore.addVersion(
        'pkg_sdk_catalog',
        makeVersion('pkg_sdk_catalog', '1.0.0'),
      );
      await metaStore.addVersion(
        'pkg_shared_dep',
        makeVersion('pkg_shared_dep', '1.0.0'),
      );
      await metaStore.addVersion(
        'pkg_secret_tool',
        makeVersion('pkg_secret_tool', '1.0.0'),
      );

      await metaStore.updatePackageVisibility('pkg_shared_dep', 'dependency');
      await metaStore.updatePackageVisibility('pkg_secret_tool', 'internal');

      // 2. Create developer and customer users & tokens
      final devUser = await tokenStore.createUser(
        email: 'dev@aviary.dev',
        password: 'password123',
        role: 'developer',
      );
      final devToken = await tokenStore.createToken(
        ownerName: devUser.email,
        name: 'dev-token',
        canPublish: true,
        canDownload: true,
      );

      final customerUser = await tokenStore.createUser(
        email: 'client@acme.corp',
        password: 'password123',
        role: 'customer',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customerUser.email,
        name: 'customer-token',
        canPublish: false,
        canDownload: true,
      );

      // Unauthenticated request should only see catalog packages
      final unauthRes = await http.get(baseUri.resolve('/webapi/packages'));
      expect(unauthRes.statusCode, HttpStatus.ok);
      final unauthJson = json.decode(unauthRes.body) as Map<String, dynamic>;
      final unauthList = (unauthJson['data']['packages'] as List)
          .cast<Map<String, dynamic>>();
      expect(unauthList.length, 1);
      expect(unauthList.first['name'], 'pkg_sdk_catalog');
      expect(unauthList.first['visibility'], 'catalog');

      // Customer request should only see catalog packages even if asking for all
      final customerRes = await http.get(
        baseUri.resolve('/webapi/packages?visibility=all'),
        headers: {'authorization': 'Bearer ${customerToken.token}'},
      );
      expect(customerRes.statusCode, HttpStatus.ok);
      final customerJson =
          json.decode(customerRes.body) as Map<String, dynamic>;
      final customerList = (customerJson['data']['packages'] as List)
          .cast<Map<String, dynamic>>();
      expect(customerList.length, 1);
      expect(customerList.first['name'], 'pkg_sdk_catalog');

      // Developer request with visibility=all should see all 3 packages
      final devRes = await http.get(
        baseUri.resolve('/webapi/packages?visibility=all'),
        headers: {'authorization': 'Bearer ${devToken.token}'},
      );
      expect(devRes.statusCode, HttpStatus.ok);
      final devJson = json.decode(devRes.body) as Map<String, dynamic>;
      final devList = (devJson['data']['packages'] as List)
          .cast<Map<String, dynamic>>();
      expect(devList.length, 3);
      final names = devList.map((p) => p['name']).toSet();
      expect(
        names,
        containsAll(['pkg_sdk_catalog', 'pkg_shared_dep', 'pkg_secret_tool']),
      );

      // Developer request filtering for dependency only
      final devDepRes = await http.get(
        baseUri.resolve('/webapi/packages?visibility=dependency'),
        headers: {'authorization': 'Bearer ${devToken.token}'},
      );
      expect(devDepRes.statusCode, HttpStatus.ok);
      final devDepJson = json.decode(devDepRes.body) as Map<String, dynamic>;
      final devDepList = (devDepJson['data']['packages'] as List)
          .cast<Map<String, dynamic>>();
      expect(devDepList.length, 1);
      expect(devDepList.first['name'], 'pkg_shared_dep');
      expect(devDepList.first['visibility'], 'dependency');
    },
  );

  test(
    'PATCH /admin/packages/<name>/visibility updates visibility and checks auth',
    () async {
      await metaStore.addVersion(
        'pkg_target',
        makeVersion('pkg_target', '1.0.0'),
      );

      final adminUser = await tokenStore.createUser(
        email: 'admin@aviary.dev',
        password: 'password123',
        role: 'admin',
      );
      final adminToken = await tokenStore.createToken(
        ownerName: adminUser.email,
        name: 'admin-token',
        canPublish: true,
        canDownload: true,
      );

      final customerUser = await tokenStore.createUser(
        email: 'customer@acme.corp',
        password: 'password123',
        role: 'customer',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customerUser.email,
        name: 'customer-token',
        canPublish: false,
        canDownload: true,
      );

      // Unauthenticated -> 401
      final unauthRes = await http.patch(
        baseUri.resolve('/admin/packages/pkg_target/visibility'),
        headers: {'content-type': 'application/json'},
        body: json.encode({'visibility': 'internal'}),
      );
      expect(unauthRes.statusCode, HttpStatus.unauthorized);

      // Customer token -> 403
      final customerRes = await http.patch(
        baseUri.resolve('/admin/packages/pkg_target/visibility'),
        headers: {
          'authorization': 'Bearer ${customerToken.token}',
          'content-type': 'application/json',
        },
        body: json.encode({'visibility': 'internal'}),
      );
      expect(customerRes.statusCode, HttpStatus.forbidden);

      // Invalid visibility value -> 400 Bad Request
      final invalidRes = await http.patch(
        baseUri.resolve('/admin/packages/pkg_target/visibility'),
        headers: {
          'authorization': 'Bearer ${adminToken.token}',
          'content-type': 'application/json',
        },
        body: json.encode({'visibility': 'super_secret'}),
      );
      expect(invalidRes.statusCode, HttpStatus.badRequest);
      expect(invalidRes.body, contains('Invalid visibility'));

      // Admin updates to internal -> 200 OK
      final updateRes = await http.patch(
        baseUri.resolve('/admin/packages/pkg_target/visibility'),
        headers: {
          'authorization': 'Bearer ${adminToken.token}',
          'content-type': 'application/json',
        },
        body: json.encode({'visibility': 'internal'}),
      );
      expect(updateRes.statusCode, HttpStatus.ok);
      final updateJson = json.decode(updateRes.body) as Map<String, dynamic>;
      expect(updateJson['data']['visibility'], 'internal');

      final pkg = await metaStore.queryPackage('pkg_target');
      expect(pkg!.visibility, 'internal');
    },
  );

  test('Customer token cannot download or inspect internal packages', () async {
    await metaStore.addVersion(
      'pkg_confidential',
      makeVersion('pkg_confidential', '1.0.0'),
    );
    await metaStore.updatePackageVisibility('pkg_confidential', 'internal');

    final devUser = await tokenStore.createUser(
      email: 'dev@aviary.dev',
      password: 'password123',
      role: 'developer',
    );
    final devToken = await tokenStore.createToken(
      ownerName: devUser.email,
      name: 'dev-token',
      canPublish: true,
      canDownload: true,
    );

    final customerUser = await tokenStore.createUser(
      email: 'cust@acme.corp',
      password: 'password123',
      role: 'customer',
    );
    await tokenStore.setSubscription(
      userId: customerUser.id,
      packageName: 'other_pkg',
    );
    final customerToken = await tokenStore.createToken(
      ownerName: customerUser.email,
      name: 'cust-token',
      canPublish: false,
      canDownload: true,
    );

    // Customer downloading tarball -> 403 Forbidden with RFC 6750 header
    final custDownloadRes = await http.get(
      baseUri.resolve('/packages/pkg_confidential/versions/1.0.0.tar.gz'),
      headers: {'authorization': 'Bearer ${customerToken.token}'},
    );
    expect(custDownloadRes.statusCode, HttpStatus.forbidden);
    expect(
      custDownloadRes.headers['www-authenticate'],
      'Bearer realm="pub", error="insufficient_scope", message="Package is restricted to internal developers."',
    );

    // Customer querying metadata -> 403 Forbidden
    final custMetaRes = await http.get(
      baseUri.resolve('/api/packages/pkg_confidential'),
      headers: {'authorization': 'Bearer ${customerToken.token}'},
    );
    expect(custMetaRes.statusCode, HttpStatus.forbidden);
    expect(
      custMetaRes.headers['www-authenticate'],
      'Bearer realm="pub", error="insufficient_scope", message="Package is restricted to internal developers."',
    );

    // Developer downloading tarball -> 200 OK
    final devDownloadRes = await http.get(
      baseUri.resolve('/packages/pkg_confidential/versions/1.0.0.tar.gz'),
      headers: {'authorization': 'Bearer ${devToken.token}'},
    );
    expect(devDownloadRes.statusCode, HttpStatus.ok);

    // Developer querying metadata -> 200 OK
    final devMetaRes = await http.get(
      baseUri.resolve('/api/packages/pkg_confidential'),
      headers: {'authorization': 'Bearer ${devToken.token}'},
    );
    expect(devMetaRes.statusCode, HttpStatus.ok);
  });

  test('Customer token cannot publish packages via dart pub publish', () async {
    final devUser = await tokenStore.createUser(
      email: 'dev@aviary.dev',
      password: 'password123',
      role: 'developer',
    );
    final devToken = await tokenStore.createToken(
      ownerName: devUser.email,
      name: 'dev-token',
      canPublish: true,
      canDownload: true,
    );

    final customerUser = await tokenStore.createUser(
      email: 'cust@acme.corp',
      password: 'password123',
      role: 'customer',
    );
    await tokenStore.setSubscription(
      userId: customerUser.id,
      packageName: 'other_pkg',
    );
    final customerToken = await tokenStore.createToken(
      ownerName: customerUser.email,
      name: 'cust-token',
      canPublish: false,
      canDownload: true,
    );

    // Customer accessing /api/packages/versions/new -> 403 Forbidden
    final custPublishRes = await http.get(
      baseUri.resolve('/api/packages/versions/new'),
      headers: {'authorization': 'Bearer ${customerToken.token}'},
    );
    expect(custPublishRes.statusCode, HttpStatus.forbidden);
    expect(
      custPublishRes.headers['www-authenticate'],
      'Bearer realm="pub", error="insufficient_scope", message="Publishing packages requires developer permissions."',
    );

    // Developer accessing /api/packages/versions/new -> 200 OK
    final devPublishRes = await http.get(
      baseUri.resolve('/api/packages/versions/new'),
      headers: {'authorization': 'Bearer ${devToken.token}'},
    );
    expect(devPublishRes.statusCode, HttpStatus.ok);
  });

  test(
    'customer token forced to can_publish=true in DB still gets 403 downloading internal package',
    () async {
      await metaStore.addVersion(
        'pkg_internal_db_guard',
        makeVersion('pkg_internal_db_guard', '1.0.0'),
      );
      await metaStore.updatePackageVisibility(
        'pkg_internal_db_guard',
        'internal',
      );

      final customerUser = await tokenStore.createUser(
        email: 'db_tamper_cust@acme.corp',
        password: 'password123',
        role: 'customer',
      );
      await tokenStore.setSubscription(
        userId: customerUser.id,
        packageName: 'other_pkg',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customerUser.email,
        name: 'cust-tamper-token',
        canPublish: false,
        canDownload: true,
      );

      await db.query(
        'UPDATE tokens SET can_publish = TRUE WHERE id = @id',
        substitutionValues: {'id': customerToken.id},
      );

      final downloadRes = await http.get(
        baseUri.resolve(
          '/packages/pkg_internal_db_guard/versions/1.0.0.tar.gz',
        ),
        headers: {'authorization': 'Bearer ${customerToken.token}'},
      );
      expect(downloadRes.statusCode, HttpStatus.forbidden);
    },
  );

  test(
    'staff token row forced to can_publish=false in DB can still download internal package',
    () async {
      await metaStore.addVersion(
        'pkg_internal_staff_guard',
        makeVersion('pkg_internal_staff_guard', '1.0.0'),
      );
      await metaStore.updatePackageVisibility(
        'pkg_internal_staff_guard',
        'internal',
      );

      final devUser = await tokenStore.createUser(
        email: 'staff_dev@aviary.dev',
        password: 'password123',
        role: 'developer',
      );
      final adminUser = await tokenStore.createUser(
        email: 'staff_admin@aviary.dev',
        password: 'password123',
        role: 'admin',
      );

      final devToken = await tokenStore.createToken(
        ownerName: devUser.email,
        name: 'dev-forced-false',
        canPublish: false,
        canDownload: true,
      );
      final adminToken = await tokenStore.createToken(
        ownerName: adminUser.email,
        name: 'admin-forced-false',
        canPublish: false,
        canDownload: true,
      );

      await db.query(
        'UPDATE tokens SET can_publish = FALSE WHERE id = ANY(@ids)',
        substitutionValues: {
          'ids': [devToken.id, adminToken.id],
        },
      );

      for (final tok in [devToken.token, adminToken.token]) {
        final downloadRes = await http.get(
          baseUri.resolve(
            '/packages/pkg_internal_staff_guard/versions/1.0.0.tar.gz',
          ),
          headers: {'authorization': 'Bearer $tok'},
        );
        expect(downloadRes.statusCode, HttpStatus.ok);

        final metaRes = await http.get(
          baseUri.resolve('/api/packages/pkg_internal_staff_guard'),
          headers: {'authorization': 'Bearer $tok'},
        );
        expect(metaRes.statusCode, HttpStatus.ok);
      }
    },
  );

  test(
    'GET /webapi/package/<name>/<version> hides uploaders from anonymous and customers',
    () async {
      await metaStore.addVersion(
        'pkg_detail_uploaders',
        makeVersion('pkg_detail_uploaders', '1.0.0'),
      );

      final devUser = await tokenStore.createUser(
        email: 'dev@aviary.dev',
        password: 'password123',
        role: 'developer',
      );
      final devToken = await tokenStore.createToken(
        ownerName: devUser.email,
        name: 'dev-token',
        canPublish: true,
        canDownload: true,
      );

      final customerUser = await tokenStore.createUser(
        email: 'cust@acme.corp',
        password: 'password123',
        role: 'customer',
      );
      final customerToken = await tokenStore.createToken(
        ownerName: customerUser.email,
        name: 'cust-token',
        canPublish: false,
        canDownload: true,
      );

      // Anonymous request gets empty uploaders list
      final anonRes = await http.get(
        baseUri.resolve('/webapi/package/pkg_detail_uploaders/1.0.0'),
      );
      expect(anonRes.statusCode, HttpStatus.ok);
      final anonData =
          (json.decode(anonRes.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(anonData['uploaders'], isEmpty);

      // Customer request gets empty uploaders list
      final custRes = await http.get(
        baseUri.resolve('/webapi/package/pkg_detail_uploaders/1.0.0'),
        headers: {'authorization': 'Bearer ${customerToken.token}'},
      );
      expect(custRes.statusCode, HttpStatus.ok);
      final custData =
          (json.decode(custRes.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(custData['uploaders'], isEmpty);

      // Developer request gets uploader emails
      final devRes = await http.get(
        baseUri.resolve('/webapi/package/pkg_detail_uploaders/1.0.0'),
        headers: {'authorization': 'Bearer ${devToken.token}'},
      );
      expect(devRes.statusCode, HttpStatus.ok);
      final devData =
          (json.decode(devRes.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(devData['uploaders'], ['dev@aviary.dev']);
    },
  );
}
