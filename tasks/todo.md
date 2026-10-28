# Tasks: auth-tokens

## Task 1: PostgreSQL Schema Migration & Store Core
**Description:** Update `PostgreSqlTokenStore` to support the `'customer'` role enum value and create a persistent `sessions` table. Implement session lifecycle methods (`createSession`, `findSession`, `deleteSession`, `deleteUserSessions`) in `TokenStore` and `PostgreSqlTokenStore`.
**Acceptance criteria:**
- [x] `user_role` enum includes `'customer'` (with `'client'` preserved as backward-compatible alias).
- [x] `sessions` table created in PostgreSQL with `id`, `user_id`, `created_at`, `expires_at` and indexes.
- [x] `TokenStore` interface defines `createSession`, `findSession`, `deleteSession`, `deleteUserSessions`.
- [x] `PostgreSqlTokenStore` implements session methods; `findSession` joins `users` where `u.is_disabled = FALSE` and `expires_at > NOW()`.
- [x] Unit tests pass in `aviary_server/test/auth_token_store_test.dart`.
**Verification:**
- [x] `cd aviary_server && export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable' && fvm dart test test/auth_token_store_test.dart`
**Dependencies:** None
**Files likely touched:**
- `aviary_server/lib/src/token_store.dart`
- `aviary_server/lib/src/postgresql_token_store.dart`
- `aviary_server/test/auth_token_store_test.dart`
**Estimated scope:** Medium (3 files)

---

## Task 2: Persistent Web Session Auth & User Disablement Cutoff
**Description:** Refactor `App` in `aviary_server/lib/src/app.dart` to use the database-backed `TokenStore` for session lookup, login, and logout. Ensure that disabling an account via `disableUser` instantly deletes all active sessions and blocks token lookup.
**Acceptance criteria:**
- [x] `App` removes in-memory `_sessions` map and delegates session storage to `TokenStore`.
- [x] `POST /auth/login` creates a session in PostgreSQL and sets the `aviary_session` cookie (`Max-Age=2592000`, `HttpOnly`, `SameSite=Lax`).
- [x] `POST /auth/logout` deletes the session from PostgreSQL and expires the cookie (`Max-Age=0`).
- [x] `POST /admin/users/<id>/disable` calls `disableUser`, which deletes all active sessions for the user and marks `is_disabled = TRUE`.
- [x] A disabled user's existing session or token immediately yields 401 on next request.
**Verification:**
- [x] `cd aviary_server && export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable' && fvm dart test test/auth_session_http_test.dart`
**Dependencies:** Task 1
**Files likely touched:**
- `aviary_server/lib/src/app.dart`
- `aviary_server/lib/src/postgresql_token_store.dart`
- `aviary_server/test/auth_session_http_test.dart`
**Estimated scope:** Medium (3 files)

---

## Task 3: Pub Error Protocol & RFC 6750 `WWW-Authenticate` Challenges
**Description:** Implement RFC 6750 / Pub-compliant `WWW-Authenticate: Bearer realm="pub", message="..."` header formatting in `App` for 401 and 403 responses, ensuring `dart pub` outputs clear CLI errors for unauthenticated, expired, disabled, or unauthorized requests.
**Acceptance criteria:**
- [x] 401 Unauthorized responses on protected endpoints include `WWW-Authenticate: Bearer realm="pub", message="<reason>"`.
- [x] Expired tokens return 401 with `WWW-Authenticate: Bearer realm="pub", error="invalid_token", message="The provided Aviary token has expired."`.
- [x] Disabled accounts return 401 with `WWW-Authenticate: Bearer realm="pub", error="invalid_token", message="Account has been disabled. Contact your registry administrator."`.
- [x] Download-only tokens attempting to publish packages receive 403 Forbidden with `WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Publishing packages requires developer permissions."`.
- [x] All error responses return standard JSON payload `{"error": {"message": "<reason>"}}`.
**Verification:**
- [x] Integration tests in `aviary_server/test/auth_session_http_test.dart` verify status codes, headers, and body structures.
**Dependencies:** Task 2
**Files likely touched:**
- `aviary_server/lib/src/app.dart`
- `aviary_server/test/auth_session_http_test.dart`
**Estimated scope:** Small (2 files)

---

## Task 4: Scoped Token Management & Web Client Sync
**Description:** Validate scoped token creation and management (`can_publish`, `can_download`), ensure masked token display on listing, and sync `customer` role handling across `aviary_web`.
**Acceptance criteria:**
- [x] `POST /admin/tokens` accepts `can_publish` and `can_download` flags.
- [x] `GET /admin/tokens` and `GET /admin/tokens/me` return masked tokens (`<prefix>_***`).
- [x] `aviary_web` recognizes `customer` role (alongside `client`, `developer`, `admin`).
- [x] `fvm dart run melos analyze` reports 0 errors and 0 warnings across all 4 workspace packages.
- [x] All tests in `aviary_server` and `aviary_web` pass.
**Verification:**
- [x] `fvm dart run melos analyze`
- [x] `cd aviary_server && export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable' && fvm dart test`
- [x] `cd aviary_web && fvm flutter test`
**Dependencies:** Task 3
**Files likely touched:**
- `aviary_server/lib/src/app.dart`
- `aviary_server/lib/src/postgresql_token_store.dart`
- `aviary_web/lib/src/core/auth/auth_session.dart`
- `aviary_web/lib/src/features/admin/data/admin_models.dart`
**Estimated scope:** Medium (4 files)

---

## Checkpoint: auth-tokens Complete
- [x] Database schema migrated with `sessions` table and `customer` role.
- [x] Database-backed session auth working end-to-end.
- [x] Instant cutoff verified on disabled accounts for both sessions and tokens.
- [x] `WWW-Authenticate` headers verified with `dart pub` compatible messages.
- [x] 0 analyzer errors/warnings across monorepo.
- [x] Ready to unblock Module 3 (`package-visibility`).
