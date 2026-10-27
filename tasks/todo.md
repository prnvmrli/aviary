# Tasks: aviary-foundation

## Task 1: Upgrade to Postgres v3 & Implement NamedQuery Extension
**Description:** Implement `NamedQuery` on `Session` in `postgresql_connection.dart` to maintain compatibility with existing query syntax while using `package:postgres` v3. Update type references from v2 (`PostgreSQLConnection`, `PostgreSQLResultRow`) to v3 (`Connection`, `ResultRow`) across stores and tests.
**Acceptance criteria:**
- [x] `unpub/lib/src/postgresql_connection.dart` implements `NamedQuery on Session` using `Sql.named`.
- [x] `openPostgreSqlConnection` returns `Future<Connection>` with UTC timezone and SSL mode config.
- [x] All occurrences of `PostgreSQLConnection` and `PostgreSQLResultRow` are updated.
- [x] `fvm dart analyze unpub` reports 0 errors regarding postgres.
**Verification:**
- [x] Tests pass: `cd unpub && fvm dart test` (33/33 passed)
**Dependencies:** None
**Files likely touched:**
- `unpub/lib/src/postgresql_connection.dart`
- `unpub/lib/src/postgresql_meta_store.dart`
- `unpub/lib/src/postgresql_token_store.dart`
- `unpub/test/utils.dart`
- `unpub/test/auth_session_http_test.dart`
- `unpub/test/unpub_test.dart`
- `unpub/test/upload_get_http_test.dart`
**Estimated scope:** Medium (4-7 files)

---

## Task 2: Remove Legacy Auth Paths & Unused Packages
**Description:** Remove legacy `--download-token`, `--admin-emails`, `--token-database`, Google OAuth upload client (`googleapis`), and the unneeded `unpub_auth` package. Ensure admin authority relies strictly on `users.role = 'admin'`.
**Acceptance criteria:**
- [x] `unpub/bin/unpub.dart` simplified to use single Postgres DB and CLI arguments.
- [x] `App` constructor stripped of `googleapisProxy`, `downloadToken`, `adminEmails`.
- [x] `_isOperatorAdmin` checks `user.role == 'admin'` in database.
- [x] Legacy `unpub_auth/` directory and standalone token CLI tools removed.
- [x] Google APIs dependency removed from `unpub/pubspec.yaml`.
**Verification:**
- [x] Tests pass: `cd unpub && fvm dart test test/auth_session_http_test.dart`
- [x] Grep verify: No references to `googleapisProxy` or `downloadToken` in `unpub/lib/src/app.dart`.
**Dependencies:** Task 1
**Files likely touched:**
- `unpub/bin/unpub.dart`
- `unpub/lib/src/app.dart`
- `unpub/lib/src/token_store.dart`
- `unpub/lib/src/postgresql_token_store.dart`
- `unpub/pubspec.yaml`
- `pubspec.yaml`
**Estimated scope:** Medium (5 files)

---

## Task 3: Rebrand Codebase to Aviary
**Description:** Rename packages and directories from `unpub` to `aviary` (`aviary_server`, `aviary_web`, `aviary_api`, `aviary_aws`). Update package identifiers, library imports, session cookie name (`aviary_session`), tarball directory (`aviary-packages`), and CLI command (`aviary`).
**Acceptance criteria:**
- [x] Directories renamed (`unpub` -> `aviary_server`, `unpub_web` -> `aviary_web`, `unpub_aws` -> `aviary_aws`).
- [x] Root `pubspec.yaml` workspace points to `aviary_server`, `aviary_server/lib/aviary_api`, `aviary_aws`, `aviary_web`.
- [x] All `package:unpub/` references replaced with `package:aviary_server/`.
- [x] Session cookie renamed to `aviary_session`.
- [x] `LICENSE` preserves original Rongjian Zhang notice and appends 2026 Pranav Murali notice.
- [x] `CHANGELOG.md` updated with 4.0.0 release notes.
**Verification:**
- [x] `git grep -i unpub` returns 0 results outside of `LICENSE`, `CHANGELOG.md`, `docs/`, and legacy static bundle.
**Dependencies:** Task 2
**Files likely touched:**
- `pubspec.yaml`
- `aviary_server/pubspec.yaml`
- `aviary_web/pubspec.yaml`
- `aviary_aws/pubspec.yaml`
- `aviary_server/bin/aviary.dart`
- `aviary_server/lib/aviary_server.dart`
- `LICENSE`
- `CHANGELOG.md`
**Estimated scope:** Large (Workspace rename)

---

## Task 4: Code Generation, Static Analysis & Monorepo Verification
**Description:** Regenerate serialization code and localization files. Bootstrap the monorepo and run static analysis across all packages to guarantee 0 errors and 0 warnings.
**Acceptance criteria:**
- [x] `fvm dart run melos bootstrap` succeeds cleanly.
- [x] `build_runner` and `flutter gen-l10n` finish without error.
- [x] `fvm dart run melos analyze` reports 0 errors and 0 warnings across all packages.
- [x] All unit and integration tests pass via `fvm dart run melos run test`.
**Verification:**
- [x] Static analysis: `fvm dart run melos analyze`
- [x] Test execution: `fvm dart run melos run test`
**Dependencies:** Task 3
**Files likely touched:**
- Generated code (`.g.dart`, l10n)
**Estimated scope:** Small (Build & Verify)

---

## Checkpoint: aviary-foundation Complete
- [x] Workspace compiles cleanly on Flutter 3.47.8 / Dart 3.13.7.
- [x] Analyzer reports 0 errors and 0 warnings.
- [x] Database tests pass against PostgreSQL 16.
- [x] Module ready to unblock `auth-tokens` (Module 2).
