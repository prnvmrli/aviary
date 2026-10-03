# SDK Subscriptions — Design

Date: 2026-10-03
Status: Approved in brainstorming, pending written-spec review

## Goal

Use unpub as a private pub server to distribute paid SDKs to external customers and to internal developers. Customers browse the full SDK catalog, request the ones they want, and download only what an admin has approved for them.

## Decisions

| Topic | Decision |
|---|---|
| Product name | **Aviary**, everywhere: UI, packages, CLI, repo, folder (see section 0) |
| Roles | `admin`, `developer`, `client` (existing `user_role` enum; `client` = customer, not renamed) |
| Customer account | One `client` user per customer, whether an individual or a company. No org table |
| Customer token | Exactly one live token per client. Generating a new one revokes the old one (rotation). Never expires |
| Developer / admin tokens | Multiple allowed. Optional expiry (current behaviour) |
| Publishing | `developer` role only. Admins and clients never publish |
| Admin | Manages users, subscriptions, and package visibility. Download-only tokens |
| Package visibility | `internal` (default: developers/admins only), `dependency` (hidden from clients' catalog, downloadable by any client token so `dart pub get` resolves it), `catalog` (sold SDK). New packages are invisible to customers until an admin changes this |
| Catalog | Clients see every `catalog` package (name, description, versions, README), each with its subscription status |
| Downloading | Gated per SDK by an active, unexpired subscription |
| Purchase flow | Client clicks **Request access** → `requested` row → admin approves (sets expiry) or rejects |
| Subscription expiry | Hard cut. Nullable `expires_at`; NULL = never expires. After expiry, pub endpoints return 403 for that SDK |
| Onboarding | Admin creates client accounts in the web UI with a temporary password. Admin resets passwords. No self-signup, no email |
| Databases | One Postgres database for metadata, users, tokens, subscriptions (needed for foreign keys) |

Non-goals: deployment and hosting (separate spec), native binaries (Android AAR, iOS XCFramework, JS/npm — future spec; will need subscriptions per product instead of per Dart package), per-developer attribution inside a customer company, version-limited ("perpetual fallback") licences, email notifications, self-signup, automatic dependency-closure computation.

## How clients use it

Roles are never in a pubspec. Everyone uses the same pubspec; the server decides access from the token the machine sends.

```yaml
# customer app
dependencies:
  sdk_payments:
    hosted: https://pub.yourco.com
    version: ^1.2.0
```

```yaml
# an SDK package (developers)
name: sdk_payments
publish_to: https://pub.yourco.com
dependencies:
  sdk_core:            # visibility = 'dependency'
    hosted: https://pub.yourco.com
    version: ^2.0.0
```

```sh
dart pub token add https://pub.yourco.com                      # interactive
dart pub token add https://pub.yourco.com --env-var PUB_TOKEN  # CI
```

Do not recommend `PUB_HOSTED_URL`; it routes pub.dev packages to this server too.

## 0. Rename unpub → Aviary (first, own commit, no behaviour change)

| From | To |
|---|---|
| Package `unpub` (`unpub/`) | `aviary_server` (`aviary_server/`) |
| Package `unpub_web` | `aviary_web` |
| Package `unpub_api` (`unpub/lib/unpub_api`) | `aviary_api` |
| Workspace `unpub_workspace` | `aviary_workspace` |
| CLI executable `unpub` | `aviary` |
| Library `package:unpub/unpub.dart` and all imports | `package:aviary_server/aviary_server.dart` |
| Session cookie `unpub_session`, context key `unpub.session` | `aviary_session`, `aviary.session` (existing sessions log out once) |
| Badge label `unpub` | `aviary` |
| Default tarball dir `unpub-packages` | `aviary-packages` (move the folder on existing installs) |
| UI title, header, login, l10n strings | "Aviary" |
| README, `.github/workflows/*`, Makefile, `.vscode`/`.idea` configs, `*.iml` | Updated paths and names |
| Folder `unpub-master/` | `aviary/` (done last, outside git) |
| GitHub repo `prnvmrli/unpub` | `prnvmrli/aviary` (done 2026-10-03; local `origin` updated) |

`LICENSE`: keep the existing `Copyright (c) 2019 Rongjian Zhang` MIT notice; add the new copyright line below it. CHANGELOGs: keep history, add an entry noting the rename and fork origin.

Packages removed by section 4 (`unpub_auth`) are deleted, not renamed. `unpub_aws` is out of scope; rename it to `aviary_aws` only so the workspace resolves, no other changes.

Done when `dart run melos analyze` and `dart run melos test` pass and `grep -ri unpub` only hits LICENSE, CHANGELOGs and this spec.

File paths in sections 1–5 below use the pre-rename names (e.g. `unpub/lib/src/app.dart` = `aviary_server/lib/src/app.dart` after section 0).

## 1. Data model

Added to the existing schema bootstrap (`_ensureSchema` in `postgresql_meta_store.dart` / `postgresql_token_store.dart`), idempotent:

```sql
ALTER TABLE packages ADD COLUMN IF NOT EXISTS visibility TEXT NOT NULL DEFAULT 'internal'
  CHECK (visibility IN ('internal', 'dependency', 'catalog'));

CREATE TABLE IF NOT EXISTS subscriptions (
  user_id      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  package_name TEXT   NOT NULL,  -- no FK: packages live in the meta store's schema; packages are never deleted
  status       TEXT   NOT NULL DEFAULT 'requested' CHECK (status IN ('requested', 'active')),
  expires_at   TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, package_name)
);
CREATE INDEX IF NOT EXISTS idx_subscriptions_requested ON subscriptions(status) WHERE status = 'requested';
```

`packages.private` is left as is and not reused.

Subscription transitions:

| Action | SQL effect |
|---|---|
| Client requests | `INSERT ... status='requested' ON CONFLICT (user_id, package_name) DO UPDATE SET status='requested', updated_at=NOW() WHERE subscriptions.expires_at IS NOT NULL AND subscriptions.expires_at <= NOW()` (only re-opens expired rows; active or already-requested rows are untouched) |
| Admin approves / grants | Upsert `status='active', expires_at=@expires_at` |
| Admin rejects / revokes | `DELETE` the row |

Derived status shown to clients: `active` (active and unexpired), `expired` (active and expired), `requested`, `none` (no row).

Startup migration (idempotent, same bootstrap):

1. Revoke every live token with `can_publish = TRUE` whose user role is not `developer`.
2. For each `client`, keep the newest live token and revoke the rest.

## 2. Access rules

### Token validation

`validateToken` currently filters revoked/expired/disabled in `WHERE` (`postgresql_token_store.dart:313`), so callers cannot tell why a token failed. Change it to: look up by prefix without those filters, verify the hash, then return a record that carries `role` and a `status` of `ok | expired | revoked | disabled`. Callers deny unless `ok`.

### Error reporting

All 401/403 responses on pub endpoints include `WWW-Authenticate: Bearer realm="pub", message="<text>"` so `dart pub` prints the reason:

| Case | Status | Message |
|---|---|---|
| Missing or unknown token | 401 | `Missing or invalid token. Generate one at https://<host>/dashboard` |
| Token expired | 401 | `Token expired. Generate a new one at https://<host>/dashboard` |
| Token revoked / rotated | 401 | `Token revoked. Generate a new one at https://<host>/dashboard` |
| Account disabled | 401 | `Account disabled. Contact your account manager.` |
| No active subscription | 403 | `No active subscription for <name>. Request access at https://<host>/packages/<name>` |
| Non-developer publishes | 403 | `Only developers can publish` |

`<host>` comes from the existing `_resolveUrl`.

### Pub endpoints (bearer token)

`/api/packages/<name>`, `/api/packages/<name>/versions/<v>`, `/packages/<name>/versions/<v>.tar.gz`, `/packages/<name>.json`:

- `admin`, `developer`: every package.
- `client`: allowed if this returns true, otherwise 403:

```sql
SELECT p.visibility = 'dependency' OR (p.visibility = 'catalog' AND EXISTS (
  SELECT 1 FROM subscriptions s
  WHERE s.user_id = @user_id AND s.package_name = p.name
    AND s.status = 'active' AND (s.expires_at IS NULL OR s.expires_at > NOW())))
FROM packages p WHERE p.name = @name
```

Unknown package: 404 as today.

### Publish endpoints

`/api/packages/versions/new`, `newUpload`, `newUploadFinish`, `POST/DELETE /api/packages/<name>/uploaders...`: token must have `can_publish` **and** its user role must be `developer`, checked on every request. Existing uploader-list checks are unchanged.

### Web endpoints (session cookie)

| Endpoint | client | developer | admin |
|---|---|---|---|
| `GET /webapi/packages` | `catalog` packages only, each with `subscription` field | All | All |
| `GET /webapi/package/<name>/<version>` | Non-`catalog` packages → 404; others include `subscription`; `uploaders` is empty for clients | All | All |
| `POST /webapi/subscriptions/<name>` | Request / renew. 404 for non-`catalog` or unknown packages | 403 | 403 |
| `GET /webapi/subscriptions` | Own subscriptions (dashboard table) | Own (empty) | Own (empty) |
| `POST /admin/tokens` | Revoke existing live token and create a new one in one transaction. Forced `can_download=true, can_publish=false, expires_at=NULL`; body fields ignored. Own account only | As today; `can_publish` honoured | Forced `can_publish=false`. May create for other existing users |
| `POST /admin/users` | 403 | 403 | Create user `{email, password, role}` |
| `POST /admin/users/<id>/password` | 403 | 403 | Reset password `{password}` |
| `GET /admin/subscriptions?status=requested` | 403 | 403 | List (all if no filter) |
| `PUT /admin/subscriptions/<user_id>/<name>` | 403 | 403 | Approve / grant `{expires_at: ISO-8601 or null}` |
| `DELETE /admin/subscriptions/<user_id>/<name>` | 403 | 403 | Reject / revoke |
| `PUT /admin/packages/<name>/visibility` | 403 | 403 | `{visibility: 'internal' \| 'dependency' \| 'catalog'}` |

`can_publish` is only ever stored as TRUE for `developer` users, enforced in `createToken` regardless of caller.

### First admin

Only admins can create users, so the first one is bootstrapped: on startup, if `ADMIN_EMAIL` and `ADMIN_PASSWORD` environment variables are set and no `admin` user exists, create one. If an admin already exists, ignore them (never overwrite a password from env).

`PostgreSqlTokenStore.createToken` currently auto-creates a `developer` user for an unknown owner (`postgresql_token_store.dart:396`). Remove that: it takes an existing user id and fails for an unknown user.

## 3. Web UI (`unpub_web`)

Visual direction: **A, "familiar"**, a pub.dev-style layout carried through every page. Navy top bar with the Aviary logo, search and account menu. Packages as a vertical list (name, status badge, latest version, age, one-line description). Package page with Readme / Install / Changelog / Versions tabs and a metadata sidebar. Admin pages use the same bar with an `ADMIN` tag and tabs: Packages / Users / Subscriptions (pending-count badge) / Tokens. Mockups: `.superpowers/brainstorm/*/content/direction-a-inside.html` (not committed).

Unsubscribed package page: README, changelog and versions stay readable. The install section is replaced by a locked panel, with **Request access** in the page header.

Customer `/dashboard`: masked token with last-used time and **Rotate token**, setup commands (interactive + CI `--env-var PUB_TOKEN`), and a table of the customer's subscriptions with status and expiry.

| Where | Change |
|---|---|
| Package list + detail | Clients: subscription badge (active / requested / expired / none) and **Request access** button when not active. Install snippet only when the client has access. Admin: visibility chip + three-way selector (Internal / Dependency / Catalog) |
| `/dashboard`, client | Single token card: **Generate / Rotate**. Token shown once with a copy button and `dart pub token add https://<host>` |
| `/dashboard`, developer | Unchanged, except "Can publish" checkbox remains |
| `/dashboard`, admin | Token list without "Can publish". New **Users** tab: create, reset password, disable. New **Subscriptions** tab: pending requests with approve (`showDatePicker` or "Never expires") / reject, plus a direct-grant form |

## 4. Cleanup (in scope: auth code this work replaces)

- Remove `--download-token`, `--admin-emails`, `--token-database` from `unpub/bin/unpub.dart` and their code paths in `app.dart` (`downloadToken`, `adminEmails`, `_isAdmin`). The token store uses the `--database` connection.
- Remove the Google OAuth upload path in `_getUploaderEmail` (`googleapisProxy`, `Oauth2Api`), the `googleapis` dependency, and the `unpub_auth/` package (and its workspace entry).
- Remove `isValidToken()` and `ownerByToken()` from `TokenStore` and `PostgreSqlTokenStore` (no callers).
- Delete `unpub-tokens.db` and `../unpub_sqlite-master/`.
- Delete `tool/create_token.dart` and `tool/revoke_token.dart` (they relied on auto-creating developer users; the admin UI and first-admin bootstrap replace them).
- Update `README.md` auth section to match this design.

Out of scope, separate follow-up: the legacy embedded UI (`unpub/lib/src/static/`, ~17.8k lines) and `unpub_aws/`.

## 5. Tests

New `unpub/test/subscription_http_test.dart`, same harness as `auth_session_http_test.dart` (docker-compose Postgres):

1. Client without subscription → 403 + message; active → 200; expired → 403.
2. `dependency` package → 200 for any client; hidden from client's `/webapi/packages`. `internal` package → 403 for clients, hidden; 200 for developers. Newly published package defaults to `internal`.
3. Client and admin each request `can_publish: true` → download-only token; publish attempts → 403.
4. Client rotates token → old token 401 "revoked", new token 200.
5. Expired developer token → 401 "expired".
6. Request flow: client requests → admin sees it pending → approve → client downloads; reject removes the row.
7. First-admin bootstrap: env set + no admin → admin created; admin exists → env ignored, password unchanged.

Update existing tests that use `downloadToken` or `adminEmails`. `overrideUploaderEmail` stays as a test hook.

`unpub_web`: one cubit test for **Request access**.

Verification: `dart run melos analyze`, `dart run melos test`, `fvm flutter analyze`, `fvm dart format .` — no new errors or warnings.
