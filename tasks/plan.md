# Implementation Plan: aviary-foundation

## Objective
Establish the core codebase identity as **Aviary**, upgrade the entire workspace to Flutter 3.47.8 / Dart 3.13.7, migrate to Postgres v3 via `NamedQuery` extension, remove deprecated Google OAuth / legacy token mechanisms, rebrand packages to `aviary_*`, and achieve 0 errors / 0 warnings on analyzer.

---

## 1. Components & Dependencies

```
[Flutter 3.47.8 & Postgres v3 Driver]
            │
            ▼
[NamedQuery on Session (unpub/lib/src/postgresql_connection.dart)]
            │
            ▼
[PostgreSqlMetaStore & PostgreSqlTokenStore Type Updates]
            │
            ▼
[Remove Legacy Auth Paths (unpub_auth, googleapis, static tokens)]
            │
            ▼
[Rebrand Packages to Aviary (aviary_server, aviary_web, aviary_api, aviary_aws)]
            │
            ▼
[Verification: Code Generation, Melos Analyze & Tests]
```

---

## 2. Implementation Order

1. **Task 1: Postgres v3 Migration & Type Alignment**
   - Implement `NamedQuery` extension on `Session` in `postgresql_connection.dart`.
   - Update `openPostgreSqlConnection` to return `Future<Connection>`.
   - Update `PostgreSQLConnection` -> `Connection` and `PostgreSQLResultRow` -> `ResultRow` across stores and tests.
   - Verify unpub unit tests run against local PostgreSQL container.

2. **Task 2: Strip Legacy Auth Paths & Deprecated Packages**
   - Remove Google OAuth proxy (`googleapis`, `_googleapisClient`).
   - Remove static `--download-token`, `--admin-emails`, and `--token-database`.
   - Ensure role-based auth (`users.role = 'admin'`) governs administrative capabilities.
   - Delete legacy `unpub_auth` package, `tool/create_token.dart`, `tool/revoke_token.dart`.

3. **Task 3: Rebrand Codebase to Aviary**
   - Rename directories: `unpub` -> `aviary_server`, `unpub/lib/unpub_api` -> `aviary_server/lib/aviary_api`, `unpub_web` -> `aviary_web`, `unpub_aws` -> `aviary_aws`.
   - Update workspace definitions in `pubspec.yaml`.
   - Bulk update imports (`package:unpub/` -> `package:aviary_server/`, `unpub_api` -> `aviary_api`).
   - Update entrypoints (`bin/aviary.dart`, `aviary_server.dart`, `aviary_app.dart`).
   - Update cookie (`aviary_session`) and env (`AVIARY_TEST_DB_URI`).
   - Preserve `LICENSE` attribution while appending 2026 copyright.

4. **Task 4: Code Generation, Static Analysis & Test Verification**
   - Run `build_runner` and `flutter gen-l10n`.
   - Run `fvm dart run melos analyze` across all packages (0 errors, 0 warnings).
   - Run `fvm dart run melos run test` against local PostgreSQL container.

---

## 3. Risks & Mitigations

- **Risk: Postgres v3 "superfluous variables" error**:
  - *Mitigation:* `package:postgres` v3 strictly throws if a variable in `substitutionValues` is not referenced in the query. All query parameter maps must only contain keys actually used in the query.
- **Risk: Postgres parameter type inference in INSERT ... SELECT**:
  - *Mitigation:* Explicitly cast parameters when Postgres cannot infer types (e.g. `CAST(@expires_at AS timestamptz)`).
- **Risk: Breaking imports across packages during rename**:
  - *Mitigation:* Use atomic `git mv` and bulk text replacement followed immediately by `fvm dart run melos bootstrap` and `fvm dart run melos analyze`.

---

## 4. Verification Checkpoints

- **Checkpoint 1 (After Task 1):** `unpub` analyzes clean with no postgres v2 references; database integration tests pass.
- **Checkpoint 2 (After Task 2):** `unpub_auth` and googleapis removed; session-based auth test passes.
- **Checkpoint 3 (After Task 3 & 4):** All packages renamed to `aviary_*`; `fvm dart run melos analyze` passes with 0 errors and 0 warnings; all unit tests pass.
