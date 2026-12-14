import 'dart:io';
import 'package:args/args.dart';
import 'package:aviary_server/aviary_server.dart' as aviary;

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption(
      'database',
      abbr: 'd',
      defaultsTo:
          'postgresql://postgres:postgres@localhost:5432/dart_pub?sslmode=disable',
    );

  final results = parser.parse(args);
  final dbUri = results['database'] as String;

  const allowedHosts = {'localhost', '127.0.0.1', '::1'};
  final host = Uri.tryParse(dbUri.trim())?.host.toLowerCase() ?? '';
  if (!allowedHosts.contains(host)) {
    stderr.writeln(
      'Error: seed.dart refuses non-local database host '
      '"${host.isEmpty ? '(empty)' : host}". '
      'Only localhost, 127.0.0.1, or ::1 are allowed.',
    );
    exit(64);
  }

  print('Connecting to database $dbUri...');
  final db = await aviary.openPostgreSqlConnection(dbUri);

  final metaStore = aviary.PostgreSqlMetaStore(db);
  await metaStore.ready;
  final tokenStore = aviary.PostgreSqlTokenStore(db);
  await tokenStore.ready;

  print('Seeding users...');
  final users = [
    {'email': 'admin@aviary.dev', 'password': 'password123', 'role': 'admin'},
    {'email': 'dev@aviary.dev', 'password': 'password123', 'role': 'developer'},
    {
      'email': 'sarah.chen@acme.com',
      'password': 'password123',
      'role': 'customer',
    },
    {
      'email': 'alex.rivera@fintech.io',
      'password': 'password123',
      'role': 'customer',
    },
  ];

  final createdUsers = <String, aviary.UserRecord>{};

  for (final u in users) {
    final existing = await tokenStore.findUserByEmail(u['email']!);
    if (existing != null) {
      createdUsers[u['email']!] = existing;
      print('  User already exists: ${u['email']} (${existing.role})');
    } else {
      final user = await tokenStore.createUser(
        email: u['email']!,
        password: u['password']!,
        role: u['role']!,
      );
      createdUsers[u['email']!] = user;
      print('  Created user: ${u['email']} (${u['role']})');
    }
  }

  print('Seeding packages...');
  final packages = [
    {
      'name': 'analytics_engine',
      'version': '2.4.0',
      'visibility': 'catalog',
      'description':
          'Real-time telemetry and user event tracking pipeline for Flutter apps.',
    },
    {
      'name': 'payments_secure_sdk',
      'version': '3.1.0',
      'visibility': 'catalog',
      'description':
          'PCI-DSS 4.0 compliant cryptographic checkout and payment gateway SDK.',
    },
    {
      'name': 'cloud_sync',
      'version': '1.5.2',
      'visibility': 'catalog',
      'description':
          'Offline-first CRDT database synchronizer and conflict resolver.',
    },
    {
      'name': 'internal_crypto_vault',
      'version': '1.0.0',
      'visibility': 'dependency',
      'description':
          'Low-level hardware security module and elliptic curve primitives.',
    },
    {
      'name': 'enterprise_auth_guard',
      'version': '4.0.1',
      'visibility': 'internal',
      'description': 'Strict zero-trust OAuth 2.1 & mTLS authorization engine.',
    },
  ];

  for (final p in packages) {
    final name = p['name']!;
    final ver = p['version']!;
    final desc = p['description']!;
    final vis = p['visibility']!;

    final existing = await metaStore.queryPackage(name);
    if (existing == null) {
      await metaStore.addVersion(
        name,
        aviary.AviaryVersion(
          ver,
          {
            'name': name,
            'version': ver,
            'description': desc,
            'environment': {'sdk': '^3.11.0'},
          },
          'name: $name\nversion: $ver\ndescription: $desc\n',
          'admin@aviary.dev',
          '# $name\n\n$desc\n\n## Usage\n\nAdd this to your `pubspec.yaml`:\n\n```yaml\ndependencies:\n  $name: ^$ver\n```\n',
          null,
          DateTime.now().toUtc().subtract(const Duration(days: 3)),
        ),
      );
      await metaStore.updatePackageVisibility(name, vis);
      print('  Created package: $name @ $ver ($vis)');
    } else {
      print('  Package already exists: $name');
    }
  }

  print('Seeding subscriptions and access requests...');
  final sarah = createdUsers['sarah.chen@acme.com'];
  final alex = createdUsers['alex.rivera@fintech.io'];

  if (sarah != null) {
    // Sarah subscribed to analytics_engine
    await tokenStore.setSubscription(
      userId: sarah.id,
      packageName: 'analytics_engine',
      tier: 'enterprise',
      status: 'active',
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 365)),
    );
    print('  Subscribed sarah.chen@acme.com to analytics_engine');

    // Sarah pending request for payments_secure_sdk
    final existingRequests = await tokenStore.listAccessRequests(
      status: 'pending',
    );
    if (!existingRequests.any(
      (r) => r.userId == sarah.id && r.packageName == 'payments_secure_sdk',
    )) {
      await tokenStore.createAccessRequest(
        userId: sarah.id,
        packageName: 'payments_secure_sdk',
        notes:
            'Required for PCI-DSS 4.0 compliant checkout flow migration in Q3 mobile sprint.',
      );
      print('  Created pending request for payments_secure_sdk');
    }
  }

  if (alex != null) {
    final existingRequests = await tokenStore.listAccessRequests(
      status: 'pending',
    );
    if (!existingRequests.any(
      (r) => r.userId == alex.id && r.packageName == 'cloud_sync',
    )) {
      await tokenStore.createAccessRequest(
        userId: alex.id,
        packageName: 'cloud_sync',
        notes:
            'Renewing production offline CRDT sync library for field operations application.',
      );
      print('  Created pending request for cloud_sync');
    }
  }

  print('Database seeding complete!');
  exit(0);
}
