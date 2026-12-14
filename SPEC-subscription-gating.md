# Spec: Module 4 — subscription-gating

## 1. Objective

Implement enterprise customer subscription gating, real-time `dart pub` download authorization, access request workflows, and audit logging for Aviary:
1. **Subscription & Entitlement Data Model:**
   - Associate customer accounts (`user_role == 'customer'`) with package-level subscriptions and commercial tiers (`starter`, `growth`, `enterprise`).
   - Support wildcards (`package_name == '*'`) for enterprise all-access licenses, as well as specific package entitlements (e.g. `'analytics_engine'`).
   - Track active subscription lifecycles, expiration dates (`expires_at`), and statuses (`active`, `expired`, `suspended`, `cancelled`).
2. **Real-Time `dart pub` Download Authorization:**
   - Enforce real-time subscription verification in `_downloadAuthMiddleware` across all package requests.
   - Admin and Developer tokens always have universal download and publish access across all packages.
   - Customer (`customer` or legacy `client`) tokens are download-only and may be created (or rotated via create new + revoke old) only while the customer has at least one active subscription; revoking stays allowed always.
   - A customer with no active subscription receives HTTP 403 Forbidden (`WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="No active subscription."`) on every package, including `dependency` packages.
   - Customer tokens with at least one active subscription requesting downloads or inspecting metadata for `catalog` packages must hold an active, non-expired entitlement for that package (or `*`), or are rejected with HTTP 403 Forbidden and standard RFC 6750 challenge header:
     `WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Active subscription required to access <package>."`.
   - `dependency` packages remain resolvable transitively only by customers holding at least one active subscription to prevent build breaking during `dart pub get`.
3. **Download Audit Logging:**
   - Every download attempt (allowed or denied) is recorded in `download_logs` with `user_id`, `token_id`, `package_name`, `package_version`, `client_ip`, `user_agent`, and `success` flag.
4. **Subscription Management & Access Request APIs:**
   - Admin endpoints to view and manage customer subscriptions:
     - `GET /admin/subscriptions`: List customer subscriptions with optional user/package filtering.
     - `POST /admin/subscriptions`: Grant or update subscription entitlements.
     - `DELETE /admin/subscriptions/<id>`: Revoke a customer subscription.
   - Customer endpoints:
     - `POST /webapi/packages/<name>/request-access`: Customer request for package access.
     - `GET /webapi/package/<name>/<version>`: Return subscription status and entitlements for the authenticated operator.
5. **Customer Package Detail & Entitlement UI (Stitch Screens 3A & 3B):**
   - Implement the asymmetric 8:4 grid layout:
     - Package Hero with title, version, subscription status pill (`Subscribed` vs `Requires Subscription`), tags, and actions (`Copy pubspec`, `Report Issue`).
     - Left Column (8 cols): Tab bar (`Readme`, `Changelog`, `Example`, `Versions`, `Pub Score`), markdown viewer, feature cards, code syntax snippets.
     - Right Sidebar (4 cols): Installation Card (CLI command & hosted `pubspec.yaml`), Subscription Status / Gate Card, Metadata Card (Publisher, License, Repo, SDK Compatibility, Uploaded), Dependencies Card, Security & Compliance Status Box.
     - Request Access modal/action for non-subscribed customers.

---

## 2. Tech Stack & Dependencies

- **Dart SDK:** `^3.13.7` (Flutter `3.47.8`)
- **Database Driver:** `postgres: ^3.5.18` (v3 with `NamedQuery on Session`)
- **Server Framework:** `shelf: ^1.4.2`, `shelf_router: ^1.1.4`
- **Serialization:** `json_serializable: ^6.14.1`, `json_annotation: ^4.9.0`
- **Monorepo Management:** `melos: ^8.9.0`
- **Frontend State Management:** `flutter_bloc: ^9.1.1`

---

## 3. Database Schema & Data Models

### 3.1 Schema Migration (`postgresql_token_store.dart`)

```sql
CREATE TABLE IF NOT EXISTS customer_subscriptions (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  package_name TEXT NOT NULL,
  tier TEXT NOT NULL DEFAULT 'enterprise',
  status TEXT NOT NULL DEFAULT 'active',
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT uq_customer_package UNIQUE(user_id, package_name)
);

CREATE TABLE IF NOT EXISTS access_requests (
  id BIGSERIAL PRIMARY KEY,
  user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  package_name TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_subscriptions_user_id ON customer_subscriptions(user_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_lookup ON customer_subscriptions(user_id, package_name, status, expires_at);
CREATE INDEX IF NOT EXISTS idx_subscriptions_package ON customer_subscriptions(package_name);
CREATE INDEX IF NOT EXISTS idx_access_requests_pending ON access_requests(status, created_at DESC);
```

### 3.2 Data Models

- **`CustomerSubscription` (`aviary_server/lib/src/models.dart` & `token_store.dart`):**
  ```dart
  class CustomerSubscription {
    final int id;
    final int userId;
    final String packageName;
    final String tier;
    final String status;
    final DateTime startsAt;
    final DateTime? expiresAt;
    final DateTime createdAt;
    final DateTime updatedAt;
    ...
  }
  ```

- **`WebapiDetailView` (`aviary_server/lib/aviary_api/lib/models.dart`):**
  - Add `final bool isSubscribed;` (default `false`)
  - Add `final String? subscriptionTier;`
  - Add `final DateTime? subscriptionExpiresAt;`

---

## 4. API Contracts & Endpoints

### 4.1 Subscription Management Endpoints

| Endpoint | Method | Auth | Body / Params | Description |
|---|---|---|---|---|
| `/admin/subscriptions` | GET | Admin | `?userId=<id>&package=<name>` | Lists active and historical customer subscriptions |
| `/admin/subscriptions` | POST | Admin | `{"userId": 1, "package": "analytics_engine", "tier": "enterprise", "expiresAt": null}` | Upserts a customer subscription entitlement |
| `/admin/subscriptions/<id>` | DELETE | Admin | None | Revokes or cancels a subscription |
| `/webapi/packages/<name>/request-access` | POST | Customer / Dev | `{"notes": "Requesting access for iOS analytics rollout"}` | Submits an entitlement request for admin review |
| `/webapi/package/<name>/<version>` | GET | Optional | None | Returns package detail view with `isSubscribed` flag |

### 4.2 Real-Time Authorization Gate

In `_downloadAuthMiddleware`:
```
If request target is catalog package:
  If operator is Developer or Admin:
    ALLOW
  Else (Customer token):
    Query active subscription for (userId, packageName) OR (userId, '*'):
      If active and (expires_at is null OR expires_at > now):
        ALLOW and log success in download_logs
      Else:
        DENY (HTTP 403 Forbidden)
        WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Active subscription required to access <package>."
        Log denial in download_logs
```

---

## 5. UI Implementation (Stitch Screens 3A & 3B)

- **`PackageDetailPage` (`aviary_web/lib/src/features/packages/presentation/pages/package_detail_page.dart`):**
  - **Hero Card:**
    - Monospace package title with version badge.
    - Entitlement status:
      - Active: Emerald pill (`● Subscribed`).
      - Inactive: Amber/Slate pill (`🔒 Subscription Required`).
    - Quick actions: `Copy pubspec` button and `Report Issue`.
  - **Left Column (8 cols):**
    - Nav tabs: `Readme`, `Changelog`, `Example`, `Versions`, `Pub Score`.
    - Markdown renderer for README / Changelog.
    - Feature summary cards and code sample boxes.
  - **Right Sidebar (4 cols):**
    - Installation Card: CLI command (`flutter pub add <pkg>`) and hosted `pubspec.yaml` snippet.
    - Subscription Entitlement Card:
      - If subscribed: Tier badge, status indicator, expiration note.
      - If not subscribed: "Subscription Required" gate with "Request Access" action button.
    - Metadata Card: Publisher, License, Repository, SDK Compatibility, Uploaded relative time.
    - Direct Dependencies Card: List of dependencies with constraints.
    - Security Status Card: "Security Check Passed: Zero CVE vulnerabilities detected in static graph audit."

---

## 6. Verification Plan

1. **Database Schema & Store Tests (`aviary_server/test/customer_subscription_store_test.dart`):**
   - Test granting wildcard (`*`) and package-specific subscriptions.
   - Test expiration logic: active subscription vs expired subscription.
   - Test revoking and status toggling (`active` -> `suspended`).
2. **Download Authorization HTTP Tests (`aviary_server/test/subscription_gating_http_test.dart`):**
   - Customer with active subscription downloads catalog package: HTTP 200/302, logged in `download_logs`.
   - Customer without subscription downloads catalog package: HTTP 403 Forbidden with `insufficient_scope`.
   - Customer downloads dependency package: allowed transitively.
   - Developer token downloads catalog package without customer subscription: allowed.
3. **Web API Tests (`aviary_server/test/subscription_webapi_test.dart`):**
   - `GET /webapi/package/<name>/<version>` returns `isSubscribed: true` for subscribed customers.
   - `POST /webapi/packages/<name>/request-access` records pending access request.
4. **Flutter Web Widget Tests (`aviary_web/test/src/features/packages/presentation/pages/package_detail_page_test.dart`):**
   - Test rendering subscribed state: emerald pill, copyable pubspec snippet.
   - Test rendering gated state: subscription required card, request access button.
   - Test tab switching (Readme <-> Changelog <-> Versions).
   - Test responsive layout (narrow mobile vs wide desktop).
