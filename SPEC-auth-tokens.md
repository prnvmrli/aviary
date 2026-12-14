# Spec: Module 2 — auth-tokens

## 1. Objective

Implement enterprise-grade identity, token management, and access control for Aviary:
1. **Three-Tier Role-Based Access Control (RBAC):**
   - `admin`: Full administrative access to users, tokens, subscriptions, and registry configuration.
   - `developer`: Internal engineering access to publish packages via `dart pub publish`, manage own developer tokens, and download packages.
   - `customer`: Closed client distribution access to download permitted packages via `dart pub get` with team tokens; strictly forbidden from publishing. (Note: `'client'` supported as backward-compatible synonym).
2. **Persistent Web Session Authentication:**
   - Database-backed `sessions` table in PostgreSQL.
   - Cookie name: `aviary_session` (`HttpOnly`, `SameSite=Lax`, `Path=/`, `Max-Age=30 days`).
   - Session endpoints: `/auth/login`, `/auth/logout`, `/auth/me`.
3. **Scoped API Token Engine:**
   - **Admin & Developer Tokens (`can_publish: true`, `can_download: true`):** Admin and developer tokens always allow both downloading and publishing regardless of request or stored flags; used in CI/CD or local CLI for `dart pub publish` and `dart pub get`.
   - **Customer Download Tokens (`can_publish: false`, `can_download: true`):** Distributed to client accounts (`customer` or legacy `client`) to resolve dependencies via `dart pub get`. Customer tokens are strictly download-only, may be created or rotated only while the customer holds at least one active subscription (otherwise HTTP 403 `'No active subscription. Request access to a package first.'`, even when created by an admin), and revoking remains allowed at any time. Customers with no active subscription receive HTTP 403 on every package, including `dependency` packages.
   - Token format: `<prefix>_<secret>` (8-character hex prefix for index lookup, 32-byte secure random payload, SHA-256 hashed at rest).
4. **Instant Account Disablement & Token Revocation:**
   - When an account is disabled (`is_disabled = true`), all active sessions and API tokens associated with the user must be terminated immediately. No cached authorization bypass.
5. **Standardized Pub Error Protocol & `WWW-Authenticate` Challenges:**
   - Deliver RFC 6750 / Pub-compliant `WWW-Authenticate: Bearer realm="pub", message="..."` headers on HTTP 401 and 403 responses so that `dart pub` prints informative error messages directly in developer terminals.

---

## 2. Tech Stack & Dependencies

- **Dart SDK:** `^3.13.7` (Flutter `3.47.8`)
- **Database Driver:** `postgres: ^3.5.18` (v3 with `NamedQuery on Session`)
- **Server Framework:** `shelf: ^1.4.2`, `shelf_router: ^1.1.4`
- **Password Hashing:** `bcrypt: ^1.1.3`
- **Crypto & Encoding:** `crypto: ^3.0.7` (SHA-256), `dart:convert` (base64url)
- **Monorepo Management:** `melos: ^8.9.0`

---

## 3. Commands

- **Melos Bootstrap:** `fvm dart run melos bootstrap`
- **Analyze:** `fvm dart run melos analyze`
- **Format:** `fvm dart format .`
- **Run Unit/Integration Tests:** `cd aviary_server && export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable' && fvm dart test`
- **Run Web Tests:** `cd aviary_web && fvm flutter test`

---

## 4. Database Schema & Data Models

### 4.1 Schema Migration (`postgresql_token_store.dart`)

```sql
-- Ensure user_role enum supports customer (with client alias)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
    CREATE TYPE user_role AS ENUM ('admin', 'developer', 'customer', 'client');
  ELSE
    BEGIN
      ALTER TYPE user_role ADD VALUE IF NOT EXISTS 'customer';
    EXCEPTION
      WHEN duplicate_object THEN NULL;
    END;
  END IF;
END $$;

-- Users table
CREATE TABLE IF NOT EXISTS users (
  id BIGSERIAL PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT,
  role user_role NOT NULL DEFAULT 'customer',
  is_disabled BOOLEAN NOT NULL DEFAULT FALSE,
  disabled_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Sessions table (New: replaces in-memory session map)
CREATE TABLE IF NOT EXISTS sessions (
  id TEXT PRIMARY KEY,
  user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at);

-- Tokens table
CREATE TABLE IF NOT EXISTS tokens (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  token_prefix TEXT NOT NULL UNIQUE,
  token_hash TEXT NOT NULL,
  can_download BOOLEAN NOT NULL DEFAULT TRUE,
  can_publish BOOLEAN NOT NULL DEFAULT FALSE,
  expires_at TIMESTAMPTZ,
  revoked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_used_at TIMESTAMPTZ,
  CHECK (can_download OR can_publish)
);

CREATE INDEX IF NOT EXISTS idx_tokens_user_id ON tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_tokens_active_lookup ON tokens(token_prefix, revoked, expires_at);

-- Download Audit Logs
CREATE TABLE IF NOT EXISTS download_logs (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT REFERENCES users(id) ON DELETE SET NULL,
  token_id BIGINT REFERENCES tokens(id) ON DELETE SET NULL,
  package_name TEXT NOT NULL,
  package_version TEXT,
  downloaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  client_ip INET,
  user_agent TEXT,
  success BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX IF NOT EXISTS idx_download_logs_user_downloaded_at ON download_logs(user_id, downloaded_at DESC);
CREATE INDEX IF NOT EXISTS idx_download_logs_token_id ON download_logs(token_id);
CREATE INDEX IF NOT EXISTS idx_download_logs_package_version ON download_logs(package_name, package_version);
```

### 4.2 Data Models (`token_store.dart`)

- **`UserRecord`:** `id`, `email`, `role`, `isDisabled`, `disabledAt`, `createdAt`, `updatedAt`.
- **`SessionRecord`:** `id`, `userId`, `createdAt`, `expiresAt`.
- **`ApiKeyRecord`:** `id`, `name`, `token` (masked or raw on create), `userId`, `ownerName`, `status`, `canDownload`, `canPublish`, `revoked`, `createdAt`, `expiresAt`, `lastUsedAt`.
- **`TokenValidationRecord`:** `tokenId`, `userId`, `ownerName`, `role`, `canDownload`, `canPublish`.

---

## 5. API Contracts & Endpoints

### 5.1 Authentication Routes (`/auth/*`)

| Endpoint | Method | Auth | Body / Params | Description |
|---|---|---|---|---|
| `/auth/login` | POST | None | `{"email": "...", "password": "..."}` or `{"token": "..."}` | Authenticates user, creates DB session, sets `aviary_session` cookie |
| `/auth/logout` | POST | Session | None | Deletes session from DB, expires `aviary_session` cookie |
| `/auth/me` | GET | Session / Bearer | None | Returns authenticated user profile |

### 5.2 Token Management Routes (`/admin/tokens/*` & `/api/tokens`)

| Endpoint | Method | Auth | Description |
|---|---|---|---|
| `POST /admin/tokens` | POST | Authenticated (admin/developer always get `can_download: true`, `can_publish: true`; customer/client: download-only, 403 on `can_publish: true`, requires at least one active subscription even when created by an admin; revoke stays allowed always) | Create a new token (specifying `name`, `can_publish`, `can_download`, `expires_at`) |
| `GET /admin/tokens/me` | GET | Authenticated | List all active tokens owned by current user |
| `GET /admin/tokens` | GET | Admin | List all tokens in the registry with pagination |
| `DELETE /admin/tokens/<id>` | DELETE | Owner or Admin | Instantly revoke token |

### 5.3 User Administration Routes (`/admin/users/*`)

| Endpoint | Method | Auth | Description |
|---|---|---|---|
| `GET /admin/users` | GET | Admin | List users with role and disabled status |
| `POST /admin/users` | POST | Admin | Create user with email, initial password, and role |
| `POST /admin/users/<id>/disable` | POST | Admin | Disable user: deletes all user sessions and prevents any token authentication |
| `POST /admin/users/<id>/enable` | POST | Admin | Re-enable user |

---

## 6. HTTP Error Handling & `WWW-Authenticate` Protocol

When requests fail authentication or authorization, responses must include the standard RFC 6750 `WWW-Authenticate` challenge header formatted for `dart pub`:

### 6.1 Status Codes & Headers

1. **Missing or Malformed Credentials (HTTP 401 Unauthorized):**
   ```http
   HTTP/1.1 401 Unauthorized
   WWW-Authenticate: Bearer realm="pub", message="Authentication required. Provide an Aviary bearer token."
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "Authentication required. Provide an Aviary bearer token."
     }
   }
   ```

2. **Expired Token (HTTP 401 Unauthorized):**
   ```http
   HTTP/1.1 401 Unauthorized
   WWW-Authenticate: Bearer realm="pub", error="invalid_token", message="The provided Aviary token has expired."
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "The provided Aviary token has expired."
     }
   }
   ```

3. **Disabled User Account (HTTP 401 Unauthorized):**
   ```http
   HTTP/1.1 401 Unauthorized
   WWW-Authenticate: Bearer realm="pub", error="invalid_token", message="Account has been disabled. Contact your registry administrator."
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "Account has been disabled. Contact your registry administrator."
     }
   }
   ```

4. **Forbidden / Insufficient Permissions (HTTP 403 Forbidden):**
   - E.g. A client token attempts `dart pub publish`:
   ```http
   HTTP/1.1 403 Forbidden
   WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Publishing packages requires developer permissions."
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "Publishing packages requires developer permissions."
     }
   }
   ```

---

## 7. Testing Strategy

1. **Unit & Database Store Tests (`aviary_server/test/auth_token_store_test.dart`):**
   - Test user creation, password bcrypt verification, and role assignments (`customer`, `developer`, `admin`).
   - Test session creation in DB, expiration enforcement, and deletion on logout.
   - Test token generation with 8-character hex prefix and collision-free lookup.
   - Test instant revocation: disabling a user causes `validateToken` and `findSession` to immediately return `null`.
2. **HTTP Integration Tests (`aviary_server/test/auth_session_http_test.dart`):**
   - Cookie-based session lifecycle (`/auth/login`, `/auth/me`, `/auth/logout`).
   - Bearer token authentication against `/api/packages/<name>` and package tarball downloads.
   - Verify exact `WWW-Authenticate: Bearer realm="pub", message="..."` header presence and formatting on 401/403 responses.
   - Verify permission boundary: tokens with `can_publish = false` cannot upload packages.
   - Verify instant cutoff: disabling user via `/admin/users/<id>/disable` immediately rejects subsequent requests with existing tokens/sessions.
3. **Web Client Tests (`aviary_web/test/...`):**
   - Verify `AuthSession` handles role parsing (`admin`, `developer`, `customer`, `client`).
   - Test login / logout state transitions with error handling.

---

## 8. Boundaries

- **Always:** Use `fvm` for all command executions.
- **Always:** Hash tokens using SHA-256 before storing; hash passwords with BCrypt.
- **Always:** Use constant-time equality check (`_constantTimeEquals`) when verifying hashes.
- **Always:** Include `WWW-Authenticate: Bearer realm="pub", message="..."` on 401/403 endpoints accessed by `dart pub`.
- **Never:** Return unmasked raw tokens from listing endpoints (`GET /admin/tokens` or `GET /admin/tokens/me`). Raw tokens are returned strictly once upon creation (`POST /admin/tokens`).
- **Never:** Cache user disabled status in memory without database invalidation.

---

## 9. Success Criteria

1. Database migration creates `sessions` table and supports `customer` role.
2. Sessions are persisted in PostgreSQL, expiring after configured TTL or upon logout.
3. Disabling an account immediately revokes all active sessions and tokens with zero delay.
4. HTTP 401 and 403 responses return `WWW-Authenticate: Bearer realm="pub", message="..."` headers readable by `dart pub`.
5. 100% of integration and unit tests pass against PostgreSQL 16.
6. `fvm dart run melos analyze` reports 0 errors and 0 warnings.
