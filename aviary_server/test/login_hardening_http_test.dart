import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_login_hardening');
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

  test(
    'returns 429 with Retry-After after 5 failed password attempts even with correct password',
    () async {
      await tokenStore.createUser(
        email: 'locked@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      for (var i = 0; i < 5; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode({
            'email': 'locked@example.com',
            'password': 'wrong-password',
          }),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final blockedRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'locked@example.com',
          'password': 'correct-password',
        }),
      );
      expect(blockedRes.statusCode, HttpStatus.tooManyRequests);
      final retryAfter = int.tryParse(blockedRes.headers['retry-after'] ?? '');
      expect(retryAfter, isNotNull);
      expect(retryAfter!, greaterThan(0));
      expect(retryAfter, lessThanOrEqualTo(900));
      expect(json.decode(blockedRes.body), {
        'error': {'message': 'Too many login attempts. Try again later.'},
      });
    },
  );

  test(
    'successful login before hitting limit resets failed attempt count',
    () async {
      await tokenStore.createUser(
        email: 'reset@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      for (var i = 0; i < 4; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode({
            'email': 'reset@example.com',
            'password': 'wrong-password',
          }),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final okRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'reset@example.com',
          'password': 'correct-password',
        }),
      );
      expect(okRes.statusCode, HttpStatus.ok);

      for (var i = 0; i < 4; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode({
            'email': 'reset@example.com',
            'password': 'wrong-password',
          }),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final secondOkRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'reset@example.com',
          'password': 'correct-password',
        }),
      );
      expect(secondOkRes.statusCode, HttpStatus.ok);
    },
  );

  test(
    'token login rate-limits after 5 failures and resets on success',
    () async {
      await tokenStore.createUser(
        email: 'token_ratelimit@example.com',
        password: 'token-password',
        role: 'customer',
      );
      final created = await tokenStore.createToken(
        ownerName: 'token_ratelimit@example.com',
        name: 'token-ratelimit',
      );

      for (var i = 0; i < 4; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode({'token': 'invalid-token-$i'}),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final okRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({'token': created.token}),
      );
      expect(okRes.statusCode, HttpStatus.ok);

      for (var i = 0; i < 5; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode({'token': 'invalid-token-again-$i'}),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final blockedRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({'token': created.token}),
      );
      expect(blockedRes.statusCode, HttpStatus.tooManyRequests);
      expect(
        int.tryParse(blockedRes.headers['retry-after'] ?? ''),
        greaterThan(0),
      );
    },
  );

  test(
    'session cookie includes Secure when X-Forwarded-Proto is https and omits it on plain http',
    () async {
      await tokenStore.createUser(
        email: 'cookie_secure@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      final httpLoginRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'cookie_secure@example.com',
          'password': 'correct-password',
        }),
      );
      expect(httpLoginRes.statusCode, HttpStatus.ok);
      final httpCookie = httpLoginRes.headers['set-cookie']!;
      expect(httpCookie, contains('aviary_session='));
      expect(httpCookie, isNot(contains('; Secure')));

      final httpCookieHeader = httpCookie.split(';').first;
      final httpLogoutRes = await http.post(
        baseUri.resolve('/auth/logout'),
        headers: {
          'cookie': httpCookieHeader,
          'content-type': 'application/json',
        },
        body: '{}',
      );
      expect(httpLogoutRes.statusCode, HttpStatus.ok);
      expect(httpLogoutRes.headers['set-cookie'], isNot(contains('; Secure')));

      final httpsLoginRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {
          'content-type': 'application/json',
          'x-forwarded-proto': 'https',
        },
        body: json.encode({
          'email': 'cookie_secure@example.com',
          'password': 'correct-password',
        }),
      );
      expect(httpsLoginRes.statusCode, HttpStatus.ok);
      final httpsCookie = httpsLoginRes.headers['set-cookie']!;
      expect(httpsCookie, contains('aviary_session='));
      expect(httpsCookie, contains('; Secure'));

      final httpsCookieHeader = httpsCookie.split(';').first;
      final httpsLogoutRes = await http.post(
        baseUri.resolve('/auth/logout'),
        headers: {
          'cookie': httpsCookieHeader,
          'content-type': 'application/json',
          'x-forwarded-proto': 'https',
        },
        body: '{}',
      );
      expect(httpsLogoutRes.statusCode, HttpStatus.ok);
      expect(httpsLogoutRes.headers['set-cookie'], contains('; Secure'));
    },
  );

  test(
    'customer session POST /admin/tokens with can_publish:true gets 403',
    () async {
      await tokenStore.createUser(
        email: 'customer_nopub@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      final loginRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {'content-type': 'application/json'},
        body: json.encode({
          'email': 'customer_nopub@example.com',
          'password': 'correct-password',
        }),
      );
      expect(loginRes.statusCode, HttpStatus.ok);
      final cookie = loginRes.headers['set-cookie']!.split(';').first;

      final tokenRes = await http.post(
        baseUri.resolve('/admin/tokens'),
        headers: {'cookie': cookie, 'content-type': 'application/json'},
        body: json.encode({'name': 'self-escalate', 'can_publish': true}),
      );
      expect(tokenRes.statusCode, HttpStatus.forbidden);
      expect(json.decode(tokenRes.body), {
        'error': {'message': 'Only developers can publish'},
      });
    },
  );

  test(
    'staff POST /admin/tokens with can_publish:false returns can_publish:true and can publish',
    () async {
      await tokenStore.createUser(
        email: 'dev_tok@aviary.dev',
        password: 'dev-password',
        role: 'developer',
      );
      await tokenStore.createUser(
        email: 'admin_tok@aviary.dev',
        password: 'admin-password',
        role: 'admin',
      );

      for (final creds in [
        {'email': 'dev_tok@aviary.dev', 'password': 'dev-password'},
        {'email': 'admin_tok@aviary.dev', 'password': 'admin-password'},
      ]) {
        final loginRes = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {'content-type': 'application/json'},
          body: json.encode(creds),
        );
        expect(loginRes.statusCode, HttpStatus.ok);
        final cookie = loginRes.headers['set-cookie']!.split(';').first;

        final tokenRes = await http.post(
          baseUri.resolve('/admin/tokens'),
          headers: {'cookie': cookie, 'content-type': 'application/json'},
          body: json.encode({
            'name': 'staff-forced-flags',
            'can_publish': false,
            'can_download': false,
          }),
        );
        expect(tokenRes.statusCode, HttpStatus.ok);
        final data =
            (json.decode(tokenRes.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['can_publish'], isTrue);
        expect(data['can_download'], isTrue);

        final rawToken = data['token'] as String;
        final publishRes = await http.get(
          baseUri.resolve('/api/packages/versions/new'),
          headers: {'authorization': 'Bearer $rawToken'},
        );
        expect(publishRes.statusCode, HttpStatus.ok);
      }
    },
  );

  test(
    'customer token creation requires active subscription while revocation stays allowed',
    () async {
      final admin = await tokenStore.createUser(
        email: 'admin_cust_tok@aviary.dev',
        password: 'admin-password',
        role: 'admin',
      );
      final adminSession = await tokenStore.createSession(admin.id);

      final customer = await tokenStore.createUser(
        email: 'sub_cust@acme.corp',
        password: 'cust-password',
        role: 'customer',
      );
      final customerSession = await tokenStore.createSession(customer.id);

      final legacyClient = await tokenStore.createUser(
        email: 'legacy_sub_cust@acme.corp',
        password: 'cust-password',
        role: 'client',
      );
      final legacySession = await tokenStore.createSession(legacyClient.id);

      // Customer with no active subscription gets 403 on self-create
      final selfDeniedRes = await http.post(
        baseUri.resolve('/admin/tokens'),
        headers: {
          'authorization': 'Bearer ${customerSession.id}',
          'content-type': 'application/json',
        },
        body: json.encode({'name': 'ci-key'}),
      );
      expect(selfDeniedRes.statusCode, HttpStatus.forbidden);
      expect(json.decode(selfDeniedRes.body), {
        'error': {
          'message':
              'No active subscription. Request access to a package first.',
        },
      });

      // Admin creating token for customer with no active subscription also gets 403
      final adminDeniedRes = await http.post(
        baseUri.resolve('/admin/tokens'),
        headers: {
          'authorization': 'Bearer ${adminSession.id}',
          'content-type': 'application/json',
        },
        body: json.encode({
          'name': 'admin-issued-key',
          'owner_name': customer.email,
        }),
      );
      expect(adminDeniedRes.statusCode, HttpStatus.forbidden);
      expect(json.decode(adminDeniedRes.body), {
        'error': {
          'message':
              'No active subscription. Request access to a package first.',
        },
      });

      // Grant active subscription to customer and legacy client
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
      );
      await tokenStore.setSubscription(
        userId: legacyClient.id,
        packageName: 'analytics_engine',
      );

      // Customer with active subscription creates token -> 200, can_publish false, can_download true
      final createdRes = await http.post(
        baseUri.resolve('/admin/tokens'),
        headers: {
          'authorization': 'Bearer ${customerSession.id}',
          'content-type': 'application/json',
        },
        body: json.encode({'name': 'ci-key', 'can_download': false}),
      );
      expect(createdRes.statusCode, HttpStatus.ok);
      final createdData =
          (json.decode(createdRes.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(createdData['can_publish'], isFalse);
      expect(createdData['can_download'], isTrue);
      final tokenId = createdData['id'] as int;

      // Legacy client with active subscription also succeeds -> 200, can_publish false
      final legacyCreatedRes = await http.post(
        baseUri.resolve('/admin/tokens'),
        headers: {
          'authorization': 'Bearer ${legacySession.id}',
          'content-type': 'application/json',
        },
        body: json.encode({'name': 'legacy-ci-key'}),
      );
      expect(legacyCreatedRes.statusCode, HttpStatus.ok);
      final legacyData =
          (json.decode(legacyCreatedRes.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(legacyData['can_publish'], isFalse);
      expect(legacyData['can_download'], isTrue);

      // Even after subscription is revoked, revoking existing token stays allowed
      await tokenStore.revokeSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
      );
      final revokeRes = await http.post(
        baseUri.resolve('/admin/tokens/$tokenId/revoke'),
        headers: {'authorization': 'Bearer ${customerSession.id}'},
      );
      expect(revokeRes.statusCode, HttpStatus.ok);
    },
  );

  test(
    'trustProxy false ignores spoofed X-Forwarded-For and shares rate-limit counter',
    () async {
      await tokenStore.createUser(
        email: 'spoof_ff@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      for (var i = 0; i < 5; i++) {
        final res = await http.post(
          baseUri.resolve('/auth/login'),
          headers: {
            'content-type': 'application/json',
            'x-forwarded-for': '203.0.113.${10 + i}',
          },
          body: json.encode({
            'email': 'spoof_ff@example.com',
            'password': 'wrong-password',
          }),
        );
        expect(res.statusCode, HttpStatus.unauthorized);
      }

      final blockedRes = await http.post(
        baseUri.resolve('/auth/login'),
        headers: {
          'content-type': 'application/json',
          'x-forwarded-for': '203.0.113.99',
        },
        body: json.encode({
          'email': 'spoof_ff@example.com',
          'password': 'correct-password',
        }),
      );
      expect(blockedRes.statusCode, HttpStatus.tooManyRequests);
    },
  );

  test(
    'trustProxy true isolates rate-limit counters by X-Forwarded-For',
    () async {
      await tokenStore.createUser(
        email: 'trusted_ff@example.com',
        password: 'correct-password',
        role: 'customer',
      );

      final proxyApp = aviary.App(
        metaStore: _MemoryMetaStore(),
        packageStore: _MemoryPackageStore(),
        tokenStore: tokenStore,
        trustProxy: true,
      );
      final proxyServer = await proxyApp.serve('127.0.0.1', 0);
      final proxyUri = Uri.parse('http://127.0.0.1:${proxyServer.port}');
      try {
        for (var i = 0; i < 5; i++) {
          final res = await http.post(
            proxyUri.resolve('/auth/login'),
            headers: {
              'content-type': 'application/json',
              'x-forwarded-for': '203.0.113.$i, 198.51.100.1',
            },
            body: json.encode({
              'email': 'trusted_ff@example.com',
              'password': 'wrong-password',
            }),
          );
          expect(res.statusCode, HttpStatus.unauthorized);
        }

        final blockedFirstIp = await http.post(
          proxyUri.resolve('/auth/login'),
          headers: {
            'content-type': 'application/json',
            'x-forwarded-for': '203.0.113.99, 198.51.100.1',
          },
          body: json.encode({
            'email': 'trusted_ff@example.com',
            'password': 'correct-password',
          }),
        );
        expect(blockedFirstIp.statusCode, HttpStatus.tooManyRequests);

        final allowedSecondIp = await http.post(
          proxyUri.resolve('/auth/login'),
          headers: {
            'content-type': 'application/json',
            'x-forwarded-for': '203.0.113.0, 198.51.100.2',
          },
          body: json.encode({
            'email': 'trusted_ff@example.com',
            'password': 'correct-password',
          }),
        );
        expect(allowedSecondIp.statusCode, HttpStatus.ok);
      } finally {
        await proxyServer.close(force: true);
      }
    },
  );
}

class _MemoryMetaStore implements aviary.MetaStore {
  @override
  Future<void> addUploader(String name, String email) async {}

  @override
  Future<void> addVersion(String name, aviary.AviaryVersion version) async {}

  @override
  void increaseDownloads(String name, String version) {}

  @override
  Future<aviary.AviaryPackage?> queryPackage(String name) async => null;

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
    return aviary.AviaryQueryResult(0, []);
  }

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
  Future<void> removeUploader(String name, String email) async {}
}

class _MemoryPackageStore extends aviary.PackageStore {
  @override
  Stream<List<int>> download(String name, String version) {
    return const Stream.empty();
  }

  @override
  Future<void> upload(String name, String version, List<int> content) async {}
}
