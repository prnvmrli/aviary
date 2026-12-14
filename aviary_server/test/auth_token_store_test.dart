import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  late Connection db;
  late aviary.PostgreSqlTokenStore store;

  setUpAll(() async {
    db = await openTestDb();
    store = aviary.PostgreSqlTokenStore(db);
    await store.ready;
  });

  tearDownAll(() async {
    await db.query(
      'DROP TABLE IF EXISTS download_logs, sessions, tokens, users CASCADE',
    );
    await db.close();
  });

  setUp(() async {
    await db.query('DELETE FROM download_logs');
    await db.query('DELETE FROM sessions');
    await db.query('DELETE FROM tokens');
    await db.query('DELETE FROM users');
  });

  test('creates users with admin, developer, and customer roles', () async {
    final admin = await store.createUser(
      email: 'admin@aviary.dev',
      password: 'password123',
      role: 'admin',
    );
    expect(admin.role, 'admin');
    expect(admin.email, 'admin@aviary.dev');
    expect(admin.isDisabled, isFalse);

    final dev = await store.createUser(
      email: 'dev@aviary.dev',
      password: 'password123',
      role: 'developer',
    );
    expect(dev.role, 'developer');

    final customer = await store.createUser(
      email: 'client@acme.corp',
      password: 'password123',
      role: 'customer',
    );
    expect(customer.role, 'customer');

    // Backward-compatible 'client' role
    final clientLegacy = await store.createUser(
      email: 'legacy@acme.corp',
      password: 'password123',
      role: 'client',
    );
    expect(clientLegacy.role, 'client');
  });

  test(
    'authenticates user with correct password and rejects invalid',
    () async {
      await store.createUser(
        email: 'auth_test@aviary.dev',
        password: 'correct_password',
        role: 'developer',
      );

      final success = await store.authenticateUser(
        email: 'auth_test@aviary.dev',
        password: 'correct_password',
      );
      expect(success, isNotNull);
      expect(success!.email, 'auth_test@aviary.dev');

      final wrongPw = await store.authenticateUser(
        email: 'auth_test@aviary.dev',
        password: 'wrong_password',
      );
      expect(wrongPw, isNull);
    },
  );

  test('manages persistent database sessions lifecycle', () async {
    final user = await store.createUser(
      email: 'session_user@aviary.dev',
      password: 'password123',
      role: 'developer',
    );

    // Create session
    final session = await store.createSession(user.id);
    expect(session.id, isNotEmpty);
    expect(session.userId, user.id);
    expect(session.email, user.email);
    expect(session.role, user.role);
    expect(session.expiresAt.isAfter(DateTime.now().toUtc()), isTrue);

    // Lookup session
    final found = await store.findSession(session.id);
    expect(found, isNotNull);
    expect(found!.id, session.id);
    expect(found.userId, user.id);

    // Delete session (logout)
    final deleted = await store.deleteSession(session.id);
    expect(deleted, isTrue);

    // Lookup after deletion
    final afterDelete = await store.findSession(session.id);
    expect(afterDelete, isNull);
  });

  test('expired session is not returned by findSession', () async {
    final user = await store.createUser(
      email: 'expired_session@aviary.dev',
      password: 'password123',
      role: 'customer',
    );

    // Create session with negative TTL
    final session = await store.createSession(
      user.id,
      ttl: const Duration(seconds: -10),
    );

    final found = await store.findSession(session.id);
    expect(found, isNull);
  });

  test(
    'disabling user instantly deletes sessions and invalidates tokens',
    () async {
      final user = await store.createUser(
        email: 'cutoff_user@aviary.dev',
        password: 'password123',
        role: 'developer',
      );

      final session1 = await store.createSession(user.id);
      final session2 = await store.createSession(user.id);
      final token = await store.createToken(
        ownerName: user.email,
        name: 'cutoff-token',
        canPublish: true,
        canDownload: true,
      );

      // Both sessions and token should be valid
      expect(await store.findSession(session1.id), isNotNull);
      expect(await store.findSession(session2.id), isNotNull);
      expect(await store.validateToken(token.token), isNotNull);

      // Disable the user
      final disabled = await store.disableUser(user.id);
      expect(disabled, isTrue);

      // Instant cutoff check:
      // Sessions must be deleted
      expect(await store.findSession(session1.id), isNull);
      expect(await store.findSession(session2.id), isNull);

      // Token validation must immediately return null because user is_disabled = true
      expect(await store.validateToken(token.token), isNull);

      // Re-enabling user restores account, but previously revoked tokens and deleted sessions stay revoked/deleted
      final enabled = await store.enableUser(user.id);
      expect(enabled, isTrue);

      expect(await store.findSession(session1.id), isNull);
      expect(await store.validateToken(token.token), isNull);

      // User can now create a new token and session
      final freshToken = await store.createToken(
        ownerName: user.email,
        name: 'fresh-token',
      );
      expect(await store.validateToken(freshToken.token), isNotNull);

      final freshSession = await store.createSession(user.id);
      expect(await store.findSession(freshSession.id), isNotNull);
    },
  );

  test(
    'validateToken enforces role permissions regardless of stored token flags',
    () async {
      final admin = await store.createUser(
        email: 'role_admin@aviary.dev',
        password: 'password123',
        role: 'admin',
      );
      final dev = await store.createUser(
        email: 'role_dev@aviary.dev',
        password: 'password123',
        role: 'developer',
      );
      final customer = await store.createUser(
        email: 'role_customer@acme.corp',
        password: 'password123',
        role: 'customer',
      );

      final adminToken = await store.createToken(
        ownerName: admin.email,
        name: 'admin-forced-false',
        canDownload: true,
        canPublish: false,
      );
      final devToken = await store.createToken(
        ownerName: dev.email,
        name: 'dev-forced-false',
        canDownload: true,
        canPublish: false,
      );
      final customerToken = await store.createToken(
        ownerName: customer.email,
        name: 'cust-forced-true',
        canDownload: true,
        canPublish: false,
      );

      await db.query(
        'UPDATE tokens SET can_download = TRUE, can_publish = FALSE WHERE id = @id',
        substitutionValues: {'id': adminToken.id},
      );
      await db.query(
        'UPDATE tokens SET can_download = FALSE, can_publish = TRUE WHERE id = @id',
        substitutionValues: {'id': devToken.id},
      );
      await db.query(
        'UPDATE tokens SET can_publish = TRUE WHERE id = @id',
        substitutionValues: {'id': customerToken.id},
      );

      final validatedAdmin = await store.validateToken(adminToken.token);
      expect(validatedAdmin, isNotNull);
      expect(validatedAdmin!.canDownload, isTrue);
      expect(validatedAdmin.canPublish, isTrue);

      final validatedDev = await store.validateToken(devToken.token);
      expect(validatedDev, isNotNull);
      expect(validatedDev!.canDownload, isTrue);
      expect(validatedDev.canPublish, isTrue);

      final validatedCustomer = await store.validateToken(customerToken.token);
      expect(validatedCustomer, isNotNull);
      expect(validatedCustomer!.canDownload, isTrue);
      expect(validatedCustomer.canPublish, isFalse);
    },
  );
}
