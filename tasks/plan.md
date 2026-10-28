# Implementation Plan: Module 2 — auth-tokens

## 1. Goal

Implement three-tier RBAC (`customer`, `developer`, `admin`), database-backed session authentication (`sessions` table in PostgreSQL), scoped API tokens (developer vs team download), instant cutoff upon account disablement, and Pub-compliant `WWW-Authenticate` challenge headers.

---

## 2. Proposed Architecture & Data Flow

```
                                      ┌────────────────────────────────┐
                                      │   Web Client (aviary_web)      │
                                      └──────────────┬─────────────────┘
                                                     │ Cookie: aviary_session
                                                     ▼
┌───────────────────────────────┐     ┌────────────────────────────────┐
│ dart pub (Developer / Client) │───▶ │       Aviary Server (App)      │
└───────────────────────────────┘     └──────────────┬─────────────────┘
      Authorization: Bearer <token>                  │
                                                     ▼
                                      ┌────────────────────────────────┐
                                      │     TokenStore / PostgreSQL    │
                                      │  - sessions (id, user_id, exp) │
                                      │  - tokens (prefix, hash, scp)  │
                                      │  - users (role, is_disabled)   │
                                      └────────────────────────────────┘
```

1. **Authentication Resolution:**
   - **Web / Session:** If `Cookie: aviary_session=<sid>` present, query `sessions` table JOIN `users` where `u.is_disabled = FALSE` and `expires_at > NOW()`. If valid, inject `_SessionRecord` into request context.
   - **CLI / Bearer Token:** If `Authorization: Bearer <token>` present, extract 8-hex-char prefix, query `tokens` JOIN `users` where `t.token_prefix = prefix` AND `t.revoked = FALSE` AND `u.is_disabled = FALSE` AND `(t.expires_at IS NULL OR t.expires_at > NOW())`. Constant-time SHA-256 match.

2. **Immediate Disablement Guarantee:**
   - Calling `disableUser(userId)` sets `is_disabled = TRUE`, `disabled_at = NOW()`, and deletes all rows for `userId` from `sessions`.
   - Any active token lookup immediately fails in the database join because `u.is_disabled = FALSE` evaluates to false.

3. **Pub CLI Protocol:**
   - All 401 and 403 responses on protected package/tarball/upload endpoints return:
     `WWW-Authenticate: Bearer realm="pub", message="..."` (with optional `error="invalid_token"` or `error="insufficient_scope"`).
   - This ensures `dart pub` outputs the clean, readable explanation directly in user terminals.

---

## 3. Work Breakdown

- **Task 1: PostgreSQL Schema Migration & Store Core**
  - Migrate enum `user_role` to include `'customer'`.
  - Create `sessions` table with indexes.
  - Add session CRUD methods in `TokenStore` & `PostgreSqlTokenStore`.
  - Add unit tests in `aviary_server/test/auth_token_store_test.dart`.

- **Task 2: Persistent Web Session Auth & User Disablement Cutoff**
  - Wire `TokenStore` session management into `App` (`_sessionFromCookie`, `/auth/login`, `/auth/logout`, `/auth/me`).
  - Wire instant cutoff on user disable (`/admin/users/<id>/disable`).
  - Update integration tests in `aviary_server/test/auth_session_http_test.dart`.

- **Task 3: Pub Error Protocol & RFC 6750 `WWW-Authenticate` Challenges**
  - Standardize 401 / 403 response builder in `App` with `WWW-Authenticate: Bearer realm="pub", message="..."`.
  - Enforce permission checks: customer token attempting package upload receives 403 with `insufficient_scope`.
  - Add integration tests verifying exact challenge headers.

- **Task 4: Scoped Token Management & Web Client Sync**
  - Verify and refine token creation / listing endpoints (`/admin/tokens`, `/admin/tokens/me`).
  - Sync `aviary_web` role handling (`customer`, `client`, `developer`, `admin`).
  - Run `fvm dart format .` and `fvm dart run melos analyze` across all packages.
  - Run full test suite.

---

## 4. Risks & Mitigations

- **Risk:** Backward compatibility with existing tokens and tests that use `ownerName` or email.
  - *Mitigation:* `users` table uses email as username; tests continue to run against Postgres without breaking previous migrations.
- **Risk:** Existing in-memory tests failing if DB is required for sessions.
  - *Mitigation:* `App` already uses `TokenStore` in tests; integration tests connect to the PostgreSQL test instance.
