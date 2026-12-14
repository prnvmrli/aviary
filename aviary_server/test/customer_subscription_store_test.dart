import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb();
    tokenStore = aviary.PostgreSqlTokenStore(db);
    await tokenStore.ready;
  });

  tearDownAll(() async {
    await db.query(
      'DROP TABLE IF EXISTS access_requests, customer_subscriptions, download_logs, tokens, sessions, users CASCADE',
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
  });

  test(
    'setSubscription creates, upserts, and lists customer subscriptions',
    () async {
      final customer = await tokenStore.createUser(
        email: 'acme@example.com',
        password: 'password123',
        role: 'customer',
      );

      // Initial subscription
      final sub = await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        tier: 'growth',
        status: 'active',
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
      );

      expect(sub.userId, customer.id);
      expect(sub.packageName, 'analytics_engine');
      expect(sub.tier, 'growth');
      expect(sub.status, 'active');
      expect(sub.isActive, isTrue);

      // Upsert subscription to enterprise
      final updated = await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        tier: 'enterprise',
        status: 'active',
      );

      expect(updated.id, sub.id);
      expect(updated.tier, 'enterprise');

      final list = await tokenStore.listSubscriptions(userId: customer.id);
      expect(list.length, 1);
      expect(list.first.tier, 'enterprise');
    },
  );

  test(
    'hasActiveEntitlement verifies specific package and wildcard entitlements',
    () async {
      final customer = await tokenStore.createUser(
        email: 'client@example.com',
        password: 'password123',
        role: 'customer',
      );

      // No subscription yet
      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'analytics_engine',
        ),
        isFalse,
      );

      // Specific subscription
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'analytics_engine',
        tier: 'starter',
      );

      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'analytics_engine',
        ),
        isTrue,
      );
      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'billing_sdk',
        ),
        isFalse,
      );

      // Wildcard subscription grant
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: '*',
        tier: 'enterprise',
      );

      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'billing_sdk',
        ),
        isTrue,
      );
      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'any_random_pkg',
        ),
        isTrue,
      );
    },
  );

  test(
    'expired and cancelled subscriptions are not active entitlements',
    () async {
      final customer = await tokenStore.createUser(
        email: 'corp@example.com',
        password: 'password123',
        role: 'customer',
      );

      // Expired subscription in the past
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'payments_sdk',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(hours: 1)),
      );

      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'payments_sdk',
        ),
        isFalse,
      );

      // Active subscription then revoked/cancelled
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'payments_sdk',
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 10)),
      );

      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'payments_sdk',
        ),
        isTrue,
      );

      final revoked = await tokenStore.revokeSubscription(
        userId: customer.id,
        packageName: 'payments_sdk',
      );
      expect(revoked, isTrue);

      expect(
        await tokenStore.hasActiveEntitlement(
          userId: customer.id,
          packageName: 'payments_sdk',
        ),
        isFalse,
      );
    },
  );

  test('createAccessRequest and listAccessRequests records workflow', () async {
    final customer = await tokenStore.createUser(
      email: 'requester@example.com',
      password: 'password123',
      role: 'customer',
    );

    final req = await tokenStore.createAccessRequest(
      userId: customer.id,
      packageName: 'analytics_engine',
      notes: 'Need this for the upcoming mobile client release',
    );

    expect(req.userId, customer.id);
    expect(req.userEmail, 'requester@example.com');
    expect(req.packageName, 'analytics_engine');
    expect(req.status, 'pending');
    expect(req.notes, contains('upcoming mobile client release'));

    final pendingList = await tokenStore.listAccessRequests(status: 'pending');
    expect(pendingList.length, 1);
    expect(pendingList.first.id, req.id);
  });

  test(
    'hasAnyActiveSubscription reflects active, expired, cancelled, and wildcard subscriptions',
    () async {
      final customer = await tokenStore.createUser(
        email: 'any_sub@example.com',
        password: 'password123',
        role: 'customer',
      );

      expect(await tokenStore.hasAnyActiveSubscription(customer.id), isFalse);

      // Expired subscription does not count
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'expired_sdk',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );
      expect(await tokenStore.hasAnyActiveSubscription(customer.id), isFalse);

      // Active subscription counts
      await tokenStore.setSubscription(
        userId: customer.id,
        packageName: 'active_sdk',
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
      );
      expect(await tokenStore.hasAnyActiveSubscription(customer.id), isTrue);

      // Revoking makes it false again
      await tokenStore.revokeSubscription(
        userId: customer.id,
        packageName: 'active_sdk',
      );
      expect(await tokenStore.hasAnyActiveSubscription(customer.id), isFalse);

      // Wildcard active subscription with null expiresAt counts
      await tokenStore.setSubscription(userId: customer.id, packageName: '*');
      expect(await tokenStore.hasAnyActiveSubscription(customer.id), isTrue);
    },
  );
}
