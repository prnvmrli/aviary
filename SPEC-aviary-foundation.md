# Spec: Module aviary-foundation

## Objective

Establish the core codebase identity as **Aviary**, upgrade the entire workspace to the latest stable Dart and Flutter releases alongside latest package dependencies, and migrate database operations to `package:postgres` v3. 

This establishes a clean foundation where all packages compile without errors or warnings and the server connects to PostgreSQL with a reliable query abstraction.

## Tech Stack

- **Flutter SDK:** `3.47.8` (managed via `fvm`)
- **Dart SDK:** `3.13.7` (bundled with Flutter 3.47.8)
- **Monorepo Tool:** `melos: ^8.9.0`
- **Database Driver:** `postgres: ^3.5.18`
- **HTTP Server:** `shelf: ^1.2.0`, `shelf_router: ^1.1.1`
- **Local Infrastructure:** Docker `postgres:16` running on port `5432` (`POSTGRES_DB: dart_pub_test`)

## Commands

```bash
# Set Flutter & Dart SDK to latest stable
fvm use 3.47.8

# Start local PostgreSQL container
docker compose up -d postgres

# Export test database URI
export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable'

# Bootstrap dependencies across monorepo packages
fvm dart run melos bootstrap

# Analyze all packages (must have 0 errors and 0 warnings)
fvm dart run melos analyze

# Format all code
fvm dart format .

# Run test suite
fvm dart run melos run test
```

## Project Structure

Rebrand the packages and directory structure from `unpub` to `aviary`:

```
/
├── CAPABILITY_MAP.md                   → Module index and dependency build order
├── docker-compose.yml                  → Local Postgres service definition
├── pubspec.yaml                        → Root workspace (name: aviary_workspace)
├── aviary_server/                      → Backend Dart Shelf server (renamed from unpub)
│   ├── bin/aviary.dart                 → CLI entrypoint
│   ├── lib/
│   │   ├── aviary.dart                 → Server public exports
│   │   └── src/
│   │       ├── postgresql_connection.dart   → Postgres v3 connection factory & Sql.named helper
│   │       ├── postgresql_meta_store.dart    → Package metadata storage (v3 Connection/Session)
│   │       └── postgresql_token_store.dart   → User & token storage (v3 Connection/Session)
│   └── test/                           → Integration and HTTP unit tests
├── aviary_api/                         → Shared API models (renamed from unpub_api)
│   └── lib/aviary_api.dart
├── aviary_web/                         → Flutter Web frontend (renamed from unpub_web)
│   └── lib/                            → BLoC architecture, typed routing, modern web UI
├── aviary_auth/                        → Session-based authentication utilities (renamed from unpub_auth)
└── aviary_aws/                         → S3 object storage provider (renamed from unpub_aws)
```

## Code Style

- Strict compliance with `flutter_lints` and Effective Dart.
- Postgres v3 queries must use `Sql.named` to maintain parameterized security and prevent SQL injection.
- Unused parameter keys must not be passed into `substitutionValues` (prohibited by `package:postgres` v3).

```dart
import 'package:postgres/postgres.dart';

extension NamedQuery on Session {
  Future<Result> queryNamed(
    String sql, {
    Map<String, Object?> substitutionValues = const {},
  }) {
    if (substitutionValues.isEmpty) {
      return execute(sql);
    }
    return execute(Sql.named(sql), parameters: substitutionValues);
  }
}

Future<Connection> openPostgreSqlConnection(String connectionUri) async {
  final uri = Uri.parse(connectionUri);
  return await Connection.open(
    Endpoint(
      host: uri.host,
      port: uri.port == 0 ? 5432 : uri.port,
      database: uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'postgres',
      username: uri.userInfo.split(':').first,
      password: uri.userInfo.contains(':') ? uri.userInfo.split(':')[1] : null,
    ),
    settings: ConnectionSettings(
      sslMode: uri.queryParameters['sslmode'] == 'disable'
          ? SslMode.disable
          : SslMode.require,
    ),
  );
}
```

## Testing Strategy

- **Framework:** `package:test`
- **Database Tests:** Run against Postgres 16 instance defined in `docker-compose.yml`.
- **Scope:**
  - Verify `Connection.open` connects and initializes tables.
  - Verify `NamedQuery.queryNamed` binds parameters properly using `Sql.named`.
  - Verify existing tests in `aviary_server/test` pass cleanly.

## Boundaries

- **Always do:**
  - Run all commands via `fvm` (`fvm flutter`, `fvm dart`, `fvm dart run melos`).
  - Preserve `Copyright (c) 2019 Rongjian Zhang` in `LICENSE` while updating project branding.
  - Ensure `fvm dart run melos analyze` reports 0 errors and 0 warnings before completing.
- **Ask first:**
  - Deleting legacy packages (`aviary_auth`, `aviary_aws`) if they are no longer needed.
  - Changing table schema column types or constraints.
- **Never do:**
  - Commit compiler errors or broken tests.
  - Use string interpolation to build raw SQL queries.

## Success Criteria

1. Root folder and nested packages are rebranded to `aviary` (`aviary_server`, `aviary_web`, `aviary_api`, `aviary_auth`, `aviary_aws`).
2. `.fvmrc` pins Flutter `3.47.8` (Dart `3.13.7`).
3. `package:postgres` v3 is fully implemented in `postgresql_connection.dart`, `postgresql_meta_store.dart`, and `postgresql_token_store.dart`.
4. `fvm dart run melos analyze` passes with 0 errors and 0 warnings across all workspace packages.
5. All tests in `aviary_server` pass against PostgreSQL 16.

## Decisions

1. **Modular Packages:** Keep and rebrand `unpub_auth` and `unpub_aws` as `aviary_auth` and `aviary_aws` respectively, maintaining modular auth and S3 storage packages in the workspace.
2. **Database Test Variable:** Support `AVIARY_TEST_DB_URI` with fallback to `UNPUB_TEST_DB_URI` for test suite execution.
