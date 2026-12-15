import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:aviary_server/aviary_server.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_auth');
    await db.query(
      'DROP TABLE IF EXISTS access_requests, customer_subscriptions, download_logs, sessions, tokens, users CASCADE',
    );
    tokenStore = aviary.PostgreSqlTokenStore(db);
    await tokenStore.ready;

    final app = aviary.App(
      metaStore: _MemoryMetaStore(),
      packageStore: _MemoryPackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDownAll(() async {
    await server.close(force: true);
    await db.query(
      'DROP TABLE IF EXISTS access_requests, customer_subscriptions, download_logs, sessions, tokens, users CASCADE',
    );
    await db.close();
  });

  test('session login/me/logout and admin access over cookie', () async {
    await tokenStore.createUser(
      email: 'admin@example.com',
      password: 'admin-password',
      role: 'admin',
    );
    final created = await tokenStore.createToken(
      ownerName: 'admin@example.com',
      name: 'admin-session-token',
    );

    final loginRes = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': created.token}),
    );
    expect(loginRes.statusCode, HttpStatus.ok);
    final setCookie = loginRes.headers['set-cookie'];
    expect(setCookie, isNotNull);
    expect(setCookie, contains('aviary_session='));

    final cookieHeader = setCookie!.split(';').first;

    final meRes = await http.get(
      baseUri.resolve('/auth/me'),
      headers: {'cookie': cookieHeader},
    );
    expect(meRes.statusCode, HttpStatus.ok);
    final meJson = json.decode(meRes.body) as Map<String, dynamic>;
    expect(
      (meJson['data'] as Map<String, dynamic>)['owner_name'],
      'admin@example.com',
    );

    final tokensRes = await http.get(
      baseUri.resolve('/admin/tokens/me?all=1'),
      headers: {'cookie': cookieHeader},
    );
    expect(tokensRes.statusCode, HttpStatus.ok);

    final logoutRes = await http.post(
      baseUri.resolve('/auth/logout'),
      headers: {'cookie': cookieHeader, 'content-type': 'application/json'},
      body: '{}',
    );
    expect(logoutRes.statusCode, HttpStatus.ok);
    expect(logoutRes.headers['set-cookie'], contains('Max-Age=0'));

    final tokensAfterLogout = await http.get(
      baseUri.resolve('/admin/tokens/me'),
      headers: {'cookie': cookieHeader},
    );
    expect(tokensAfterLogout.statusCode, HttpStatus.unauthorized);
  });

  test('admin API still supports bearer token auth', () async {
    await tokenStore.createUser(
      email: 'owner@example.com',
      password: 'owner-password',
      role: 'customer',
    );
    final created = await tokenStore.createToken(
      ownerName: 'owner@example.com',
      name: 'owner-bearer-token',
    );
    final tokensRes = await http.get(
      baseUri.resolve('/admin/tokens/me'),
      headers: {'authorization': 'Bearer ${created.token}'},
    );
    expect(tokensRes.statusCode, HttpStatus.ok);
  });

  test('metadata and tarball routes require bearer token', () async {
    final pkgUser = await tokenStore.createUser(
      email: 'pkg-user@example.com',
      password: 'pkg-user-password',
      role: 'customer',
    );
    await tokenStore.setSubscription(
      userId: pkgUser.id,
      packageName: 'other_pkg',
    );
    final created = await tokenStore.createToken(
      ownerName: 'pkg-user@example.com',
      name: 'pkg-user-token',
    );

    final unauthorizedMeta = await http.get(
      baseUri.resolve('/api/packages/test_pkg'),
    );
    expect(unauthorizedMeta.statusCode, HttpStatus.unauthorized);

    final authorizedMeta = await http.get(
      baseUri.resolve('/api/packages/test_pkg'),
      headers: {'authorization': 'Bearer ${created.token}'},
    );
    expect(authorizedMeta.statusCode, HttpStatus.ok);

    final unauthorizedTar = await http.get(
      baseUri.resolve('/packages/test_pkg/versions/1.0.0.tar.gz'),
    );
    expect(unauthorizedTar.statusCode, HttpStatus.unauthorized);

    final authorizedTar = await http.get(
      baseUri.resolve('/packages/test_pkg/versions/1.0.0.tar.gz'),
      headers: {'authorization': 'Bearer ${created.token}'},
    );
    expect(authorizedTar.statusCode, HttpStatus.ok);
    expect(authorizedTar.bodyBytes, utf8.encode('fake-tarball'));
  });

  test('auth login fails with invalid token', () async {
    final loginRes = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': 'does-not-exist'}),
    );
    expect(loginRes.statusCode, HttpStatus.unauthorized);
  });

  test('session cookie cannot access protected metadata endpoints', () async {
    await tokenStore.createUser(
      email: 'meta-user@example.com',
      password: 'meta-user-password',
      role: 'customer',
    );
    final created = await tokenStore.createToken(
      ownerName: 'meta-user@example.com',
      name: 'meta-user-token',
    );

    final loginRes = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': created.token}),
    );
    expect(loginRes.statusCode, HttpStatus.ok);
    final cookieHeader = loginRes.headers['set-cookie']!.split(';').first;

    final byCookieOnly = await http.get(
      baseUri.resolve('/api/packages/test_pkg'),
      headers: {'cookie': cookieHeader},
    );
    expect(byCookieOnly.statusCode, HttpStatus.unauthorized);
  });

  test('admin endpoint is unauthorized without session or bearer', () async {
    final res = await http.get(baseUri.resolve('/admin/tokens/me'));
    expect(res.statusCode, HttpStatus.unauthorized);
  });

  test(
    'email and password login creates database session and returns user info',
    () async {
      final devUser = await tokenStore.createUser(
        email: 'web_dev@example.com',
        password: 'dev-password-123',
        role: 'developer',
      );

      final loginRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'web_dev@example.com',
          'password': 'dev-password-123',
        }),
      );
      expect(loginRes.statusCode, HttpStatus.ok);
      final setCookie = loginRes.headers['set-cookie']!;
      expect(setCookie, contains('aviary_session='));
      expect(setCookie, contains('HttpOnly'));
      final cookieHeader = setCookie.split(';').first;

      final meRes = await http.get(
        baseUri.resolve('/auth/me'),
        headers: {'cookie': cookieHeader},
      );
      expect(meRes.statusCode, HttpStatus.ok);
      final meJson = json.decode(meRes.body) as Map<String, dynamic>;
      final data = meJson['data'] as Map<String, dynamic>;
      expect(data['owner_name'], 'web_dev@example.com');
      expect(data['user']['id'], devUser.id);
      expect(data['user']['role'], 'developer');
    },
  );

  test(
    'disabling user via admin API instantly revokes active sessions and tokens',
    () async {
      // Create admin user and target developer user
      await tokenStore.createUser(
        email: 'superadmin@example.com',
        password: 'admin-password-123',
        role: 'admin',
      );
      final victim = await tokenStore.createUser(
        email: 'victim@example.com',
        password: 'victim-password-123',
        role: 'developer',
      );

      // Victim logs in via session and generates an API token
      final victimLogin = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'victim@example.com',
          'password': 'victim-password-123',
        }),
      );
      expect(victimLogin.statusCode, HttpStatus.ok);
      final victimCookie = victimLogin.headers['set-cookie']!.split(';').first;

      final victimToken = await tokenStore.createToken(
        ownerName: victim.email,
        name: 'victim-token',
        canPublish: true,
        canDownload: true,
      );

      // Verify victim's session and token are currently active
      final preCheckSession = await http.get(
        baseUri.resolve('/auth/me'),
        headers: {'cookie': victimCookie},
      );
      expect(preCheckSession.statusCode, HttpStatus.ok);

      final preCheckToken = await http.get(
        baseUri.resolve('/api/packages/test_pkg'),
        headers: {'authorization': 'Bearer ${victimToken.token}'},
      );
      expect(preCheckToken.statusCode, HttpStatus.ok);

      // Admin logs in
      final adminLogin = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'superadmin@example.com',
          'password': 'admin-password-123',
        }),
      );
      expect(adminLogin.statusCode, HttpStatus.ok);
      final adminCookie = adminLogin.headers['set-cookie']!.split(';').first;

      // Admin disables victim
      final disableRes = await http.post(
        baseUri.resolve('/admin/users/${victim.id}/disable'),
        headers: {'cookie': adminCookie},
      );
      expect(disableRes.statusCode, HttpStatus.ok);

      // Instant cutoff verification:
      // 1. Victim session must be rejected with 401
      final postCheckSession = await http.get(
        baseUri.resolve('/auth/me'),
        headers: {'cookie': victimCookie},
      );
      expect(postCheckSession.statusCode, HttpStatus.unauthorized);

      // 2. Victim token must be rejected with 401
      final postCheckToken = await http.get(
        baseUri.resolve('/api/packages/test_pkg'),
        headers: {'authorization': 'Bearer ${victimToken.token}'},
      );
      expect(postCheckToken.statusCode, HttpStatus.unauthorized);
    },
  );

  test(
    'WWW-Authenticate header formatting on unauthenticated and forbidden requests',
    () async {
      // 1. Missing bearer token on protected package endpoint
      final unauthRes = await http.get(
        baseUri.resolve('/api/packages/test_pkg'),
      );
      expect(unauthRes.statusCode, HttpStatus.unauthorized);
      final unauthHeader = unauthRes.headers['www-authenticate'];
      expect(unauthHeader, isNotNull);
      expect(unauthHeader, contains('Bearer realm="pub"'));
      expect(
        unauthHeader,
        contains(
          'message="Authentication required. Provide an Aviary bearer token."',
        ),
      );

      // 2. Invalid bearer token
      final invalidRes = await http.get(
        baseUri.resolve('/api/packages/test_pkg'),
        headers: {'authorization': 'Bearer bad_token_12345678'},
      );
      expect(invalidRes.statusCode, HttpStatus.unauthorized);
      final invalidHeader = invalidRes.headers['www-authenticate'];
      expect(invalidHeader, contains('error="invalid_token"'));
      expect(invalidHeader, contains('message="invalid api key"'));

      // 3. Customer download-only token attempting publish endpoint (403 Forbidden)
      final customerUser = await tokenStore.createUser(
        email: 'customer@acme.corp',
        password: 'password123',
        role: 'customer',
      );
      final downloadOnlyToken = await tokenStore.createToken(
        ownerName: customerUser.email,
        name: 'acme-download-only',
        canDownload: true,
        canPublish: false,
      );

      final publishAttemptRes = await http.get(
        baseUri.resolve('/api/packages/versions/new'),
        headers: {'authorization': 'Bearer ${downloadOnlyToken.token}'},
      );
      expect(publishAttemptRes.statusCode, HttpStatus.forbidden);
      final publishHeader = publishAttemptRes.headers['www-authenticate'];
      expect(publishHeader, isNotNull);
      expect(publishHeader, contains('error="insufficient_scope"'));
      expect(
        publishHeader,
        contains(
          'message="Publishing packages requires developer permissions."',
        ),
      );
    },
  );

  test(
    'admin user management lifecycle: create user, disable, enable',
    () async {
      await tokenStore.createUser(
        email: 'admin_lifecycle@aviary.dev',
        password: 'admin-password',
        role: 'admin',
      );
      final adminLogin = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'admin_lifecycle@aviary.dev',
          'password': 'admin-password',
        }),
      );
      final adminCookie = adminLogin.headers['set-cookie']!.split(';').first;

      // Create a new user via POST /admin/users
      final createRes = await http.post(
        baseUri.resolve('/admin/users'),
        headers: {'cookie': adminCookie, 'content-type': 'application/json'},
        body: json.encode({
          'email': 'new_customer@enterprise.com',
          'password': 'customer-pass-99',
          'role': 'customer',
        }),
      );
      expect(createRes.statusCode, HttpStatus.ok);
      final createdUser =
          (json.decode(createRes.body) as Map<String, dynamic>)['data'];
      expect(createdUser['email'], 'new_customer@enterprise.com');
      expect(createdUser['role'], 'customer');
      final newUserId = createdUser['id'] as int;

      // Disable the newly created user
      final disableRes = await http.post(
        baseUri.resolve('/admin/users/$newUserId/disable'),
        headers: {'cookie': adminCookie},
      );
      expect(disableRes.statusCode, HttpStatus.ok);

      // Verify user cannot log in
      final loginWhileDisabled = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'new_customer@enterprise.com',
          'password': 'customer-pass-99',
        }),
      );
      expect(loginWhileDisabled.statusCode, HttpStatus.unauthorized);

      // Re-enable the user via POST /admin/users/<id>/enable
      final enableRes = await http.post(
        baseUri.resolve('/admin/users/$newUserId/enable'),
        headers: {'cookie': adminCookie},
      );
      expect(enableRes.statusCode, HttpStatus.ok);

      // Verify user can now log in
      final loginAfterEnable = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'new_customer@enterprise.com',
          'password': 'customer-pass-99',
        }),
      );
      expect(loginAfterEnable.statusCode, HttpStatus.ok);
    },
  );
}

class _MemoryMetaStore implements aviary.MetaStore {
  final aviary.AviaryPackage _package = aviary.AviaryPackage(
    'test_pkg',
    [
      aviary.AviaryVersion(
        '1.0.0',
        {'name': 'test_pkg', 'version': '1.0.0', 'description': 'test package'},
        null,
        'owner@example.com',
        null,
        null,
        DateTime.now().toUtc(),
      ),
    ],
    true,
    ['owner@example.com'],
    DateTime.now().toUtc(),
    DateTime.now().toUtc(),
    0,
    visibility: 'dependency',
  );

  @override
  Future<void> addUploader(String name, String email) async {}

  @override
  Future<void> addVersion(String name, aviary.AviaryVersion version) async {}

  @override
  Future<List<String>> queryPackageNames({
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
    String? visibility,
  }) async => const [];

  @override
  Future<List<aviary.AviaryPackage>> queryPackagesByNames(
    List<String> names,
  ) async => const [];

  @override
  void increaseDownloads(String name, String version) {}

  @override
  Future<aviary.AviaryPackage?> queryPackage(String name) async {
    return name == 'test_pkg' ? _package : null;
  }

  @override
  Future<void> updatePackageVisibility(String name, String visibility) async {}

  @override
  Future<aviary.AviaryQueryResult> queryPackages({
    required int size,
    required int page,
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
    String? visibility,
  }) async {
    return aviary.AviaryQueryResult(1, [_package]);
  }

  @override
  Future<void> removeUploader(String name, String email) async {}
}

class _MemoryPackageStore extends aviary.PackageStore {
  @override
  Stream<List<int>> download(String name, String version) {
    return Stream.value(utf8.encode('fake-tarball'));
  }

  @override
  Future<void> upload(String name, String version, List<int> content) async {}
}
