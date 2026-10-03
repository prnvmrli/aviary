# Aviary SDK Subscriptions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the unpub fork into "Aviary": a private Dart pub server where customers browse an SDK catalog, request access, and download only the packages an admin has approved for them.

**Architecture:** One Dart `shelf` server (`aviary_server`) serves the pub API and the Flutter web build (`aviary_web`) from one origin. Postgres holds packages (meta store), and users / tokens / subscriptions (token store). Access is decided per request: token → user role → package `visibility` → active subscription.

**Tech Stack:** Dart 3.12 / Flutter 3.47.5 via `fvm`, shelf + shelf_router (+ generator), postgres 3.5.x, json_serializable, flutter_bloc, go_router 18 (+ go_router_builder), flutter_markdown_plus, melos 8.

**Spec:** `docs/superpowers/specs/2026-10-03-sdk-subscriptions-design.md`

## Global Constraints

- Run every Dart/Flutter command through fvm: `fvm dart …`, `fvm flutter …`.
- After every code change: `fvm dart run melos analyze` (from repo root) has no errors, then `fvm dart format .` (from repo root). Do not introduce new warnings.
- Commits: Conventional Commits, single line (`feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `test:`). **Never add a `Co-Authored-By` trailer.**
- Work on branch `feat/aviary-subscriptions` (already created).
- Server tests need Postgres: `docker compose up -d postgres` (repo root) and `export UNPUB_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable'` (renamed to `AVIARY_TEST_DB_URI` in Task 3).
- Roles are exactly `admin`, `developer`, `client`. Only `developer` publishes.
- Package `visibility` is exactly `internal` (default), `dependency`, `catalog`.
- Subscription states shown to users are exactly `active`, `requested`, `expired`, `none`. Stored `status` is `requested` or `active`.
- Pub error messages (sent in `WWW-Authenticate: Bearer realm="pub", message="…"`), verbatim:
  - `Missing or invalid token. Generate one at <origin>/dashboard`
  - `Token expired. Generate a new one at <origin>/dashboard`
  - `Token revoked. Generate a new one at <origin>/dashboard`
  - `Account disabled. Contact your account manager.`
  - `No active subscription for <name>. Request access at <origin>/packages/<name>`
  - `No access to <name>.` (client asking for an `internal` package)
  - `Only developers can publish`
- postgres v3 rules: never pass a key in `substitutionValues` that the SQL does not use (v3 throws "Contains superfluous variables"). In `INSERT … SELECT` and other places where Postgres cannot infer a parameter's type from a column, wrap it: `CAST(@x AS timestamptz)`.
- First admin: env `ADMIN_EMAIL` + `ADMIN_PASSWORD`, only when no admin exists, never overwrites.
- Product name in the UI is "Aviary". `LICENSE` keeps `Copyright (c) 2019 Rongjian Zhang`.

## Deviations from the spec (recorded in the spec too)

1. Order: the dependency upgrade the user kept (postgres v3 etc.) is Task 1 because the server does not compile without it; legacy-auth cleanup (Task 2) runs before the rename (Task 3) so there is less to rename.
2. `subscriptions.package_name` has no foreign key to `packages`: the two tables are created by different stores at independent times, and packages are never deleted.
3. Added `GET /webapi/subscriptions` (the customer's own list) for the dashboard table that spec section 3 requires.
4. `tool/create_token.dart` and `tool/revoke_token.dart` are deleted: they relied on the removed "auto-create developer" behaviour, and the admin UI plus first-admin bootstrap replace them.
5. Customers do not see uploader emails on package pages.

## Review Focus

1. Versions with `+` (e.g. `1.0.0+1`, URL-encoded `%2B`) for a subscribed customer must download like any other version. Test: Task 5, `subscription_http_test.dart` "active subscription allows…".
2. A customer clicking **Request access** twice, or while already subscribed, must not reset an active subscription to `requested`. Test: Task 6, "request → approve → download → revoke".
3. Admin granting a subscription to a non-customer (developer/admin/unknown id) must be refused (404), not silently create a useless row. Test: Task 6, "admins can only grant subscriptions to customers".
4. Approving with `expires_at: null` means never expires, and a past date cuts access immediately. Tests: Task 5 (past date), Task 6 (null approve then download).
5. A disabled account's tokens are revoked by the DB trigger, but `dart pub` must say "Account disabled", not "Token revoked". Test: Task 4, "disabled account gets 401 Account disabled".

---

### Task 1: Upgrade postgres to v3 (and verify go_router 18, melos 8)

The pubspecs already pin `postgres: ^3.5.18`, `go_router: ^18.0.2`, `melos: ^8.9.0`, `cupertino_icons: ^2.0.0`, `googleapis: ^17.0.0`, and `.fvmrc` pins Flutter 3.47.5 (uncommitted). `unpub_web` already analyzes clean; `unpub` has 20 errors because the postgres v2 API (`PostgreSQLConnection`, `substitutionValues`) is gone. Fix with a thin extension so every SQL string stays untouched.

**Files:**
- Modify: `unpub/lib/src/postgresql_connection.dart` (full rewrite)
- Modify: `unpub/lib/src/postgresql_meta_store.dart`, `unpub/lib/src/postgresql_token_store.dart` (type names only)
- Modify: `unpub/test/utils.dart`, `unpub/test/auth_session_http_test.dart`, `unpub/test/unpub_test.dart`, `unpub/test/upload_get_http_test.dart` (type names only)
- Commit also: `.fvmrc`, `pubspec.yaml`, `unpub/pubspec.yaml`, `unpub_web/pubspec.yaml`, `pubspec.lock`

**Interfaces:**
- Produces: `Future<Connection> openPostgreSqlConnection(String connectionUri)`; extension `NamedQuery on Session` with `Future<Result> query(String sql, {Map<String, Object?> substitutionValues = const {}})`. All later tasks call `db.query(...)` / `tx.query(...)` through it.

- [ ] **Step 1: Start Postgres and confirm the failure**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
docker compose up -d postgres
export UNPUB_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable'
fvm dart analyze unpub 2>&1 | grep -c " error "
```
Expected: `20`

- [ ] **Step 2: Rewrite `unpub/lib/src/postgresql_connection.dart`**

```dart
import 'package:postgres/postgres.dart';

/// ponytail: keeps the stores' v2-style `query(sql, substitutionValues:)`
/// calls on postgres v3. Parameters go out untyped, so Postgres infers each
/// one from the column or cast it lands in. Never pass unused keys: v3
/// rejects superfluous variables.
extension NamedQuery on Session {
  Future<Result> query(
    String sql, {
    Map<String, Object?> substitutionValues = const {},
  }) => execute(Sql.named(sql), parameters: substitutionValues);
}

Future<Connection> openPostgreSqlConnection(String connectionUri) {
  final uri = Uri.parse(connectionUri);
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'postgres' && scheme != 'postgresql') {
    throw ArgumentError(
      'Unsupported database scheme "$scheme". Use postgres:// or postgresql://',
    );
  }

  final databaseName = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
  if (databaseName.isEmpty) {
    throw ArgumentError(
      'Database name missing in connection URI: $connectionUri',
    );
  }

  final userInfo = uri.userInfo.split(':');
  final username = userInfo.isNotEmpty && userInfo.first.isNotEmpty
      ? Uri.decodeComponent(userInfo.first)
      : null;
  final password = userInfo.length > 1 && userInfo[1].isNotEmpty
      ? Uri.decodeComponent(userInfo[1])
      : null;

  final sslMode = uri.queryParameters['sslmode']?.toLowerCase();
  final useSsl =
      sslMode != null &&
      sslMode != 'disable' &&
      sslMode != 'allow' &&
      sslMode != 'prefer';

  return Connection.open(
    Endpoint(
      host: uri.host.isEmpty ? 'localhost' : uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: databaseName,
      username: username,
      password: password,
    ),
    settings: ConnectionSettings(
      sslMode: useSsl ? SslMode.require : SslMode.disable,
      timeZone: 'UTC',
    ),
  );
}
```

The old `createPostgreSqlConnection`, `createPostgreSqlConnectionFromEnv`, `openPostgreSqlConnectionFromEnv` and `runPostgreSqlQuery` have no callers and are dropped.

- [ ] **Step 3: Rename the v2 types everywhere else**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
perl -pi -e 's/\bPostgreSQLConnection\b/Connection/g; s/\bPostgreSQLResultRow\b/ResultRow/g' \
  unpub/lib/src/postgresql_meta_store.dart \
  unpub/lib/src/postgresql_token_store.dart \
  unpub/test/utils.dart \
  unpub/test/auth_session_http_test.dart \
  unpub/test/unpub_test.dart \
  unpub/test/upload_get_http_test.dart
```

- [ ] **Step 4: Analyze**

Run: `fvm dart analyze unpub`
Expected: no `error` lines. (Tools in `unpub/tool/` still compile: they only call `openPostgreSqlConnection` and store methods.)

- [ ] **Step 5: Run the server tests**

Run: `cd unpub && fvm dart test`
Expected: all tests pass. If a query fails with "superfluous variables", remove the unused key from that call's map; if it fails with "could not determine data type of parameter", wrap that parameter in `CAST(@name AS <column type>)`.

- [ ] **Step 6: Check the rest of the workspace on the new versions**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart run melos analyze
(cd unpub_web && fvm flutter test)
```
Expected: analyze passes for every package; web tests pass.

- [ ] **Step 7: Format and commit**

```bash
fvm dart format .
git add .fvmrc pubspec.yaml pubspec.lock unpub/pubspec.yaml unpub_web/pubspec.yaml unpub/lib unpub/test
git commit -m "chore: upgrade to postgres 3, go_router 18 and melos 8"
```

---

### Task 2: Remove the legacy auth paths

Delete the static `--download-token`, `--admin-emails`, the separate `--token-database`, the Google OAuth upload path (`googleapis`), the `unpub_auth` package, dead token-store methods, the CLI token tools, and leftover files. After this task the only auth is DB tokens + `users.role`.

**Files:**
- Modify: `unpub/bin/unpub.dart` (full rewrite)
- Modify: `unpub/lib/src/app.dart`
- Modify: `unpub/lib/src/token_store.dart`, `unpub/lib/src/postgresql_token_store.dart`
- Modify: `unpub/pubspec.yaml`, `pubspec.yaml` (root)
- Modify: `unpub/test/auth_session_http_test.dart`
- Delete: `unpub_auth/`, `unpub/tool/create_token.dart`, `unpub/tool/revoke_token.dart`, `unpub-tokens.db` (untracked), `/Users/pranavmurali/Documents/Personal/unpub/unpub_sqlite-master/` (outside the repo)

**Interfaces:**
- Produces: `App(...)` without `googleapisProxy`, `downloadToken`, `adminEmails`. `TokenStore` without `isValidToken` and `ownerByToken`.

- [ ] **Step 1: Update the session test first (it encodes the new behaviour)**

In `unpub/test/auth_session_http_test.dart`:

1. In `setUpAll`, delete the line `adminEmails: {'admin@example.com'},`.
2. At the top of the first test (`'session login/me/logout and admin access over cookie'`), before `tokenStore.createToken(...)`, add:

```dart
    await tokenStore.createUser(
      email: 'admin@example.com',
      password: 'admin-password',
      role: 'admin',
    );
```

3. Delete the whole test `'static download token mode supports auth login and admin bearer'` (lines 169–198).

- [ ] **Step 2: Run it to see the compile failure**

Run: `cd unpub && fvm dart test test/auth_session_http_test.dart`
Expected: PASS for now (the `adminEmails` parameter still exists but is no longer passed). This step only confirms the admin now comes from `users.role`.

- [ ] **Step 3: Rewrite `unpub/bin/unpub.dart`**

```dart
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as path;
import 'package:unpub/unpub.dart' as unpub;

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('host', abbr: 'h', defaultsTo: '0.0.0.0')
    ..addOption('port', abbr: 'p', defaultsTo: '4000')
    ..addOption(
      'database',
      abbr: 'd',
      defaultsTo: 'postgresql://localhost:5432/dart_pub?sslmode=disable',
    )
    ..addOption('proxy-origin', abbr: 'o', defaultsTo: '')
    ..addOption('web-root', defaultsTo: '');

  final results = parser.parse(args);
  if (results.rest.isNotEmpty) {
    print('Got unexpected arguments: "${results.rest.join(' ')}".\n\nUsage:\n');
    print(parser.usage);
    exit(1);
  }

  final proxyOrigin = (results['proxy-origin'] as String).trim();
  final webRoot = (results['web-root'] as String).trim();

  // One database holds packages, users, tokens and subscriptions.
  final db = await unpub.openPostgreSqlConnection(
    results['database'] as String,
  );

  final app = unpub.App(
    metaStore: unpub.PostgreSqlMetaStore(db),
    packageStore: unpub.FileStore(path.absolute('unpub-packages')),
    tokenStore: unpub.PostgreSqlTokenStore(db),
    proxy_origin: proxyOrigin.isEmpty ? null : Uri.parse(proxyOrigin),
    webRoot: webRoot.isEmpty ? null : path.absolute(webRoot),
  );

  final server = await app.serve(
    results['host'] as String,
    int.parse(results['port'] as String),
  );
  print('Serving at http://${server.address.host}:${server.port}');
}
```

- [ ] **Step 4: Strip legacy auth from `unpub/lib/src/app.dart`**

1. Delete the imports `package:http/http.dart`, `package:http/io_client.dart`, `package:googleapis/oauth2/v2.dart` (lines 9–11).
2. Delete the fields `googleapisProxy` (and its doc comment), `downloadToken`, `adminEmails`, and `http.Client? _googleapisClient;`.
3. Replace the constructor with:

```dart
  App({
    required this.metaStore,
    required this.packageStore,
    this.upstream = 'https://pub.dev',
    this.overrideUploaderEmail,
    this.uploadValidator,
    this.proxy_origin,
    this.webRoot,
    this.tokenStore,
    Duration? sessionTtl,
  }) : sessionTtl = sessionTtl ?? const Duration(hours: 12);
```

4. Replace `_getUploaderEmail` with:

```dart
  Future<String> _getUploaderEmail(shelf.Request req) async {
    if (overrideUploaderEmail != null) return overrideUploaderEmail!;

    final token = _extractDownloadToken(req);
    if (token == null || tokenStore == null) {
      throw 'missing authorization header';
    }
    final validated = await tokenStore!.validateToken(token);
    if (validated == null || !validated.canPublish) {
      throw 'invalid publish token';
    }
    await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
    return validated.ownerName;
  }
```

5. Replace `_downloadAuthMiddleware` with:

```dart
  shelf.Middleware _downloadAuthMiddleware() {
    return (innerHandler) {
      return (req) async {
        final resource = _parseProtectedResource(req.requestedUri.path);
        if (resource == null || tokenStore == null) {
          return innerHandler(req);
        }

        void log(bool allowed, int statusCode, String reason) =>
            _logDownloadAccess(
              allowed: allowed,
              req: req,
              packageName: resource.packageName,
              version: resource.version,
              statusCode: statusCode,
              reason: reason,
            );

        final token = _extractDownloadToken(req);
        final validated = token == null
            ? null
            : await tokenStore!.validateToken(token);
        if (validated == null) {
          log(false, HttpStatus.unauthorized, 'missing or unknown token');
          return _badRequest(
            'invalid api key',
            status: HttpStatus.unauthorized,
          );
        }
        if (!validated.canDownload) {
          log(false, HttpStatus.forbidden, 'token missing download permission');
          return _forbidden('missing download permission');
        }

        final res = await innerHandler(req);
        await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
        if (resource.kind == _ProtectedResourceKind.download) {
          await tokenStore!.logDownload(
            tokenId: validated.tokenId,
            userId: validated.userId,
            packageName: resource.packageName,
            version: resource.version,
            ipAddress: _extractClientIp(req),
          );
        }
        log(true, res.statusCode, 'authorized via token db');
        return res;
      };
    };
  }
```

6. Replace `_operatorFromBearerToken` with the version below, delete `_operatorFromGoogleAccessToken`, and make `_authenticateOperator` end with `return _operatorFromBearerToken(req);`:

```dart
  Future<_OperatorIdentity?> _operatorFromBearerToken(shelf.Request req) async {
    final token = _extractDownloadToken(req);
    if (token == null || tokenStore == null) return null;
    final validated = await tokenStore!.validateToken(token);
    if (validated == null) return null;
    return _OperatorIdentity(ownerName: validated.ownerName, token: token);
  }
```

7. Delete `bool _isAdmin(String email) => …;` and replace `_isOperatorAdmin` with:

```dart
  Future<bool> _isOperatorAdmin(String ownerName) async {
    if (tokenStore == null) return false;
    final user = await tokenStore!.findUserByEmail(ownerName);
    return user?.role == 'admin';
  }
```

8. In `login`, replace the block from `String? ownerName;` through the closing `}` of its `else` branch (lines 950–964) with:

```dart
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }
    final validated = await tokenStore!.validateToken(token);
    if (validated == null) return _unauthorized('invalid credentials');
    final ownerName = validated.ownerName;
    await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
```

- [ ] **Step 5: Drop dead token-store methods**

In `unpub/lib/src/token_store.dart` delete `Future<bool> isValidToken(String token);` and `Future<String?> ownerByToken(String token);`. In `unpub/lib/src/postgresql_token_store.dart` delete the two `@override` implementations (`isValidToken`, `ownerByToken`).

- [ ] **Step 6: Dependencies and workspace**

In `unpub/pubspec.yaml`: delete the `googleapis:` line and move `http: ^1.6.0` from `dependencies:` to `dev_dependencies:` (only tests use it now). In root `pubspec.yaml`: delete the `- unpub_auth` workspace line.

- [ ] **Step 7: Delete leftovers**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
git rm -r -q unpub_auth unpub/tool/create_token.dart unpub/tool/revoke_token.dart
rm -f unpub-tokens.db
perl -ni -e 'print unless /^unpub-tokens\.db$/' .gitignore
rm -rf /Users/pranavmurali/Documents/Personal/unpub/unpub_sqlite-master
fvm dart pub get
```

- [ ] **Step 8: Verify**

```bash
fvm dart run melos analyze
(cd unpub && fvm dart test)
git grep -n -E "downloadToken|adminEmails|googleapis|token-database|isValidToken|ownerByToken|unpub_auth" -- unpub pubspec.yaml
```
Expected: analyze clean, all tests pass, grep prints only `unpub/README.md` lines (README is rewritten in Task 9).

- [ ] **Step 9: Format and commit**

```bash
fvm dart format .
git add -A unpub pubspec.yaml pubspec.lock .gitignore
git commit -m "refactor: remove static token, admin-emails and Google OAuth auth paths"
```

---

### Task 3: Rename unpub → Aviary

Mechanical rename, no behaviour change except the session cookie name (everyone logs out once) and the default tarball folder.

**Files:** every tracked text file mentioning `unpub`/`Unpub`, except `LICENSE`, `CHANGELOG.md` files, `docs/`, and the legacy bundle `lib/src/static/`.

**Interfaces:**
- Produces: package `aviary_server` (library `package:aviary_server/aviary_server.dart`, CLI `aviary`), `aviary_api`, `aviary_web`, `aviary_aws`; classes `AviaryVersion`, `AviaryPackage`, `AviaryQueryResult`; `runAviaryApp()` / `AviaryApp`; cookie `aviary_session`; test env `AVIARY_TEST_DB_URI`; default tarball dir `aviary-packages`.

- [ ] **Step 1: Move directories and entry files**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
git mv unpub aviary_server
git mv aviary_server/lib/unpub_api aviary_server/lib/aviary_api
git mv aviary_server/lib/unpub.dart aviary_server/lib/aviary_server.dart
git mv aviary_server/bin/unpub.dart aviary_server/bin/aviary.dart
git mv unpub_web aviary_web
git mv aviary_web/lib/src/app/unpub_app.dart aviary_web/lib/src/app/aviary_app.dart
git mv unpub_aws aviary_aws
ls -d unpub unpub_web unpub_aws 2>/dev/null && rm -rf unpub unpub_web unpub_aws  # untracked leftovers (.dart_tool, build)
```

- [ ] **Step 2: Fix files whose bare `unpub` means a path or package name**

```bash
perl -pi -e 's#\bunpub/#aviary_server/#g; s/cd unpub\b/cd aviary_server/g; s#bin/unpub\.dart#bin/aviary.dart#g; s/"unpub"/"aviary_server"/g' \
  Makefile .vscode/launch.json .github/workflows/lint.yml
perl -pi -e "s#'unpub/lib/src/static'#'aviary_server/lib/src/static'#" aviary_server/tool/pre_publish.dart
perl -pi -e 's#^  - unpub/lib/unpub_api$#  - aviary_server/lib/aviary_api#; s#^  - unpub$#  - aviary_server#' pubspec.yaml
perl -0pi -e 's/^name: unpub$/name: aviary_server/m; s/^version: .*$/version: 4.0.0/m; s#^homepage: .*$#homepage: https://github.com/prnvmrli/aviary#m; s/^description: .*$/description: Aviary, a private Dart package server for distributing SDKs to customers and developers./m; s/executables:\n  unpub: unpub/executables:\n  aviary: aviary/' aviary_server/pubspec.yaml
perl -0pi -e 's/^  unpub: \^3\.0\.0$/  aviary_server: ^4.0.0/m; s/#   unpub:\n#     path: \.\.\/unpub/#   aviary_server:\n#     path: ..\/aviary_server/; s#^homepage: .*$#homepage: https://github.com/prnvmrli/aviary#m; s/deploying unpub/deploying Aviary/' aviary_aws/pubspec.yaml
perl -pi -e 's/Flutter web frontend for unpub\./Flutter web frontend for Aviary./' aviary_web/pubspec.yaml
perl -pi -e 's/"appTitle": "unpub"/"appTitle": "Aviary"/' aviary_web/lib/l10n/app_en.arb
perl -pi -e "s/title: 'unpub'/title: 'Aviary'/" aviary_web/lib/src/app/aviary_app.dart
perl -pi -e "s/'pub\.dev',/'Aviary',/" aviary_web/lib/src/shared/widgets/top_header.dart
```

- [ ] **Step 3: Bulk-replace the rest**

```bash
git grep -lIz -i unpub -- . ':!LICENSE' ':!**/LICENSE' ':!CHANGELOG.md' ':!**/CHANGELOG.md' ':!docs' ':!aviary_server/lib/src/static' \
  | xargs -0 perl -pi -e '
      s/unpub_api/aviary_api/g;
      s/unpub_web/aviary_web/g;
      s/unpub_aws/aviary_aws/g;
      s/unpub_workspace/aviary_workspace/g;
      s#package:unpub/unpub\.dart#package:aviary_server/aviary_server.dart#g;
      s#package:unpub/#package:aviary_server/#g;
      s/unpub-packages/aviary-packages/g;
      s/unpub-http-test-/aviary-http-test-/g;
      s/UNPUB_/AVIARY_/g;
      s/unpub_session/aviary_session/g;
      s/unpub\.session/aviary.session/g;
      s/runUnpubApp/runAviaryApp/g;
      s/Unpub/Aviary/g;
      s/\bunpub\b/aviary/g;
  '
```

The last rule turns import prefixes (`as unpub` → `as aviary`, `unpub.App` → `aviary.App`), the badge label and prose into `aviary`.

- [ ] **Step 4: License and changelog**

Append to `LICENSE` directly under the existing copyright line (keep that line):

```
Copyright (c) 2026 Pranav Murali (Aviary fork)
```

Add at the top of root `CHANGELOG.md` (below its title if it has one):

```markdown
## 4.0.0 (unreleased)

- Renamed the project to Aviary (fork of bytedance/unpub). Packages: `aviary_server` (CLI `aviary`), `aviary_web`, `aviary_api`, `aviary_aws`.
- Session cookie is now `aviary_session` (users log in again once). Default tarball folder is `aviary-packages` (move `unpub-packages` on existing installs).
```

- [ ] **Step 5: Regenerate code**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart pub get
(cd aviary_server && fvm dart run build_runner build --delete-conflicting-outputs)
(cd aviary_web && fvm flutter gen-l10n && fvm dart run build_runner build --delete-conflicting-outputs)
```

- [ ] **Step 6: Verify nothing named unpub remains**

```bash
export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable'
git grep -n -i unpub -- . ':!LICENSE' ':!**/LICENSE' ':!CHANGELOG.md' ':!**/CHANGELOG.md' ':!docs' ':!aviary_server/lib/src/static'
fvm dart run melos analyze
(cd aviary_server && fvm dart test)
(cd aviary_web && fvm flutter test)
```
Expected: grep prints nothing; analyze clean; all tests pass.

- [ ] **Step 7: Format and commit**

```bash
fvm dart format .
git add -A
git commit -m "refactor: rename unpub to Aviary"
```

---

### Task 4: Token checks that explain themselves, developer-only publishing, one token per customer

**Files:**
- Modify: `aviary_server/lib/src/token_store.dart`
- Modify: `aviary_server/lib/src/postgresql_token_store.dart`
- Modify: `aviary_server/lib/src/app.dart`
- Create: `aviary_server/test/support.dart`
- Modify: `aviary_server/test/utils.dart` (add `dropAuthTables`)
- Modify (rewrite): `aviary_server/test/auth_session_http_test.dart`
- Create: `aviary_server/test/token_access_http_test.dart`

**Interfaces:**
- Consumes: `NamedQuery.query` (Task 1).
- Produces:
  - `enum TokenStatus { ok, expired, revoked, disabled }`
  - `TokenValidationRecord { int tokenId; int userId; String ownerName; String role; bool canDownload; bool canPublish; TokenStatus status; bool get isOk; }`
  - `TokenStore.validateToken(String token) → Future<TokenValidationRecord?>` (null = unknown token)
  - `TokenStore.createToken({required int userId, required String name, DateTime? expiresAt, bool canDownload = true, bool canPublish = false}) → Future<ApiKeyRecord>` (throws `ArgumentError` for unknown/disabled users)
  - App helpers: `_pubAuthError(int status, String message)`, `_rejectToken(req, TokenValidationRecord?) → shelf.Response?`, `_jsonBody(req) → Future<Map<String, dynamic>>`, `_OperatorIdentity { String ownerName; int userId; String role; bool get isAdmin; }`
  - Test support: `MemoryMetaStore`, `MemoryPackageStore`, `pubMessage(http.Response) → String?`, `login(Uri, email, password) → Future<String>` (cookie), `dropAuthTables(Connection)`.

- [ ] **Step 1: Add test support**

Append to `aviary_server/test/utils.dart`:

```dart
/// Drops every auth table so a test file starts from an empty token store.
Future<void> dropAuthTables(Connection db) async {
  for (final table in ['subscriptions', 'download_logs', 'tokens', 'users']) {
    await db.query('DROP TABLE IF EXISTS $table');
  }
}
```

Create `aviary_server/test/support.dart`:

```dart
import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;

/// In-memory packages, each with one 1.0.0 version.
class MemoryMetaStore implements aviary.MetaStore {
  MemoryMetaStore([Iterable<String> names = const ['test_pkg']])
    : _names = names.toSet();

  final Set<String> _names;

  aviary.AviaryPackage _package(String name) => aviary.AviaryPackage(
    name,
    [
      aviary.AviaryVersion(
        '1.0.0',
        {'name': name, 'version': '1.0.0', 'description': '$name package'},
        null,
        'owner@example.com',
        '# $name',
        null,
        DateTime.utc(2026, 1, 1),
      ),
    ],
    true,
    ['owner@example.com'],
    DateTime.utc(2026, 1, 1),
    DateTime.utc(2026, 1, 1),
    0,
  );

  @override
  Future<aviary.AviaryPackage?> queryPackage(String name) async =>
      _names.contains(name) ? _package(name) : null;

  @override
  Future<aviary.AviaryQueryResult> queryPackages({
    required int size,
    required int page,
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
  }) async {
    final names = _names.toList()..sort();
    return aviary.AviaryQueryResult(names.length, names.map(_package).toList());
  }

  @override
  Future<void> addUploader(String name, String email) async {}

  @override
  Future<void> addVersion(String name, aviary.AviaryVersion version) async {}

  @override
  void increaseDownloads(String name, String version) {}

  @override
  Future<void> removeUploader(String name, String email) async {}
}

class MemoryPackageStore extends aviary.PackageStore {
  @override
  Stream<List<int>> download(String name, String version) =>
      Stream.value(utf8.encode('fake-tarball'));

  @override
  Future<void> upload(String name, String version, List<int> content) async {}
}

/// The `message` that `dart pub` prints from a `WWW-Authenticate` header.
String? pubMessage(http.Response res) {
  final header = res.headers[HttpHeaders.wwwAuthenticateHeader];
  if (header == null) return null;
  return RegExp(r'message="([^"]*)"').firstMatch(header)?.group(1);
}

/// Password login; returns the `cookie` header value for later requests.
Future<String> login(Uri baseUri, String email, String password) async {
  final res = await http.post(
    baseUri.resolve('/auth/login'),
    headers: {'content-type': 'application/json'},
    body: json.encode({'email': email, 'password': password}),
  );
  if (res.statusCode != HttpStatus.ok) {
    throw StateError('login failed for $email: ${res.body}');
  }
  return res.headers['set-cookie']!.split(';').first;
}
```

- [ ] **Step 2: Write the failing behaviour test**

Create `aviary_server/test/token_access_http_test.dart`:

```dart
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_token_access');
    await dropAuthTables(db);
    tokenStore = aviary.PostgreSqlTokenStore(db);
    final app = aviary.App(
      metaStore: MemoryMetaStore(),
      packageStore: MemoryPackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDownAll(() async {
    await server.close(force: true);
    await dropAuthTables(db);
    await db.close();
  });

  Future<int> user(String email, String role) async => (await tokenStore
          .createUser(email: email, password: 'password-123', role: role))
      .id;

  Future<http.Response> getMeta(String token) => http.get(
    baseUri.resolve('/api/packages/test_pkg'),
    headers: {'authorization': 'Bearer $token'},
  );

  Future<http.Response> publish(String token) => http.post(
    baseUri.resolve('/api/packages/versions/newUpload'),
    headers: {'authorization': 'Bearer $token'},
  );

  test('unknown token gets 401 with a dart pub message', () async {
    final res = await getMeta('nope_nope_nope');
    expect(res.statusCode, HttpStatus.unauthorized);
    expect(
      pubMessage(res),
      startsWith('Missing or invalid token. Generate one at '),
    );
    expect(pubMessage(res), endsWith('/dashboard'));
  });

  test('expired developer token gets 401 "Token expired"', () async {
    final created = await tokenStore.createToken(
      userId: await user('dev-expired@example.com', 'developer'),
      name: 'old',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final res = await getMeta(created.token);
    expect(res.statusCode, HttpStatus.unauthorized);
    expect(pubMessage(res), startsWith('Token expired. Generate a new one at '));
  });

  test('client rotation revokes the previous token', () async {
    final clientId = await user('client-rotate@example.com', 'client');
    final first = await tokenStore.createToken(userId: clientId, name: 'default');
    final second = await tokenStore.createToken(
      userId: clientId,
      name: 'default',
    );

    final old = await getMeta(first.token);
    expect(old.statusCode, HttpStatus.unauthorized);
    expect(pubMessage(old), startsWith('Token revoked. Generate a new one at '));

    final fresh = await http.get(
      baseUri.resolve('/admin/tokens/me'),
      headers: {'authorization': 'Bearer ${second.token}'},
    );
    expect(fresh.statusCode, HttpStatus.ok);
  });

  test('clients and admins never get publish tokens', () async {
    for (final role in ['client', 'admin']) {
      final created = await tokenStore.createToken(
        userId: await user('$role-publish@example.com', role),
        name: 'try-publish',
        canPublish: true,
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
      );
      expect(created.canPublish, isFalse, reason: role);
      if (role == 'client') expect(created.expiresAt, isNull);

      final res = await publish(created.token);
      expect(res.statusCode, HttpStatus.forbidden, reason: role);
      expect(pubMessage(res), 'Only developers can publish');
    }
  });

  test('developer publish token passes the publish gate', () async {
    final created = await tokenStore.createToken(
      userId: await user('dev-publish@example.com', 'developer'),
      name: 'ci',
      canPublish: true,
    );
    final res = await publish(created.token);
    expect(res.statusCode, isNot(HttpStatus.forbidden));
    expect(res.statusCode, isNot(HttpStatus.unauthorized));
  });

  test('disabled account gets 401 "Account disabled"', () async {
    final id = await user('dev-disabled@example.com', 'developer');
    final created = await tokenStore.createToken(userId: id, name: 'x');
    await tokenStore.disableUser(id);
    final res = await getMeta(created.token);
    expect(res.statusCode, HttpStatus.unauthorized);
    expect(pubMessage(res), 'Account disabled. Contact your account manager.');
  });

  test('createToken refuses unknown users instead of creating them', () async {
    await expectLater(
      tokenStore.createToken(userId: 999999, name: 'x'),
      throwsArgumentError,
    );
  });
}
```

- [ ] **Step 3: Rewrite `aviary_server/test/auth_session_http_test.dart` for the new API**

```dart
import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_auth');
    await dropAuthTables(db);
    tokenStore = aviary.PostgreSqlTokenStore(db);
    final app = aviary.App(
      metaStore: MemoryMetaStore(),
      packageStore: MemoryPackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');
  });

  tearDownAll(() async {
    await server.close(force: true);
    await dropAuthTables(db);
    await db.close();
  });

  Future<String> tokenFor(String email, String role) async {
    final user = await tokenStore.createUser(
      email: email,
      password: 'password-123',
      role: role,
    );
    return (await tokenStore.createToken(userId: user.id, name: 'test')).token;
  }

  test('token login/me/logout and admin access over cookie', () async {
    final token = await tokenFor('admin@example.com', 'admin');

    final loginRes = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': token}),
    );
    expect(loginRes.statusCode, HttpStatus.ok);
    expect(loginRes.headers['set-cookie'], contains('aviary_session='));
    final cookie = loginRes.headers['set-cookie']!.split(';').first;

    final meRes = await http.get(
      baseUri.resolve('/auth/me'),
      headers: {'cookie': cookie},
    );
    expect(meRes.statusCode, HttpStatus.ok);
    final me = json.decode(meRes.body)['data'] as Map<String, dynamic>;
    expect(me['owner_name'], 'admin@example.com');
    expect(me['user']['role'], 'admin');

    final allTokens = await http.get(
      baseUri.resolve('/admin/tokens/me?all=1'),
      headers: {'cookie': cookie},
    );
    expect(allTokens.statusCode, HttpStatus.ok);

    final logoutRes = await http.post(
      baseUri.resolve('/auth/logout'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: '{}',
    );
    expect(logoutRes.statusCode, HttpStatus.ok);
    expect(logoutRes.headers['set-cookie'], contains('Max-Age=0'));

    final afterLogout = await http.get(
      baseUri.resolve('/admin/tokens/me'),
      headers: {'cookie': cookie},
    );
    expect(afterLogout.statusCode, HttpStatus.unauthorized);
  });

  test('password login returns the role', () async {
    await tokenStore.createUser(
      email: 'dev-login@example.com',
      password: 'dev-password',
      role: 'developer',
    );
    final cookie = await login(baseUri, 'dev-login@example.com', 'dev-password');
    final me = await http.get(
      baseUri.resolve('/auth/me'),
      headers: {'cookie': cookie},
    );
    expect(json.decode(me.body)['data']['user']['role'], 'developer');
  });

  test('admin API supports bearer token auth', () async {
    final token = await tokenFor('owner@example.com', 'developer');
    final res = await http.get(
      baseUri.resolve('/admin/tokens/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(res.statusCode, HttpStatus.ok);
  });

  test('metadata and tarball routes require a bearer token', () async {
    final token = await tokenFor('pkg-user@example.com', 'developer');

    final noAuthMeta = await http.get(baseUri.resolve('/api/packages/test_pkg'));
    expect(noAuthMeta.statusCode, HttpStatus.unauthorized);

    final meta = await http.get(
      baseUri.resolve('/api/packages/test_pkg'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(meta.statusCode, HttpStatus.ok);

    final noAuthTar = await http.get(
      baseUri.resolve('/packages/test_pkg/versions/1.0.0.tar.gz'),
    );
    expect(noAuthTar.statusCode, HttpStatus.unauthorized);

    final tar = await http.get(
      baseUri.resolve('/packages/test_pkg/versions/1.0.0.tar.gz'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(tar.statusCode, HttpStatus.ok);
    expect(tar.bodyBytes, utf8.encode('fake-tarball'));
  });

  test('login fails with an unknown token', () async {
    final res = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': 'does-not-exist'}),
    );
    expect(res.statusCode, HttpStatus.unauthorized);
  });

  test('a session cookie cannot read pub metadata', () async {
    final token = await tokenFor('meta-user@example.com', 'developer');
    final loginRes = await http.post(
      baseUri.resolve('/auth/login'),
      headers: {'content-type': 'application/json'},
      body: json.encode({'token': token}),
    );
    final cookie = loginRes.headers['set-cookie']!.split(';').first;
    final res = await http.get(
      baseUri.resolve('/api/packages/test_pkg'),
      headers: {'cookie': cookie},
    );
    expect(res.statusCode, HttpStatus.unauthorized);
  });

  test('admin endpoint is unauthorized without session or bearer', () async {
    final res = await http.get(baseUri.resolve('/admin/tokens/me'));
    expect(res.statusCode, HttpStatus.unauthorized);
  });
}
```

- [ ] **Step 4: Run the tests to see them fail**

Run: `cd aviary_server && fvm dart test test/token_access_http_test.dart test/auth_session_http_test.dart`
Expected: compile errors (`createToken` has no `userId`, `TokenStatus` undefined).

- [ ] **Step 5: Token store types (`aviary_server/lib/src/token_store.dart`)**

Replace the `createToken` declaration in `abstract class TokenStore` with:

```dart
  /// Issues a token for an existing, enabled user. Only developers get
  /// publish rights; a client gets a single never-expiring download token
  /// and any older client token is revoked. Throws [ArgumentError] for an
  /// unknown or disabled user.
  Future<ApiKeyRecord> createToken({
    required int userId,
    required String name,
    DateTime? expiresAt,
    bool canDownload = true,
    bool canPublish = false,
  });
```

Replace `class TokenValidationRecord` with:

```dart
enum TokenStatus { ok, expired, revoked, disabled }

class TokenValidationRecord {
  final int tokenId;
  final int userId;
  final String ownerName;
  final String role;
  final bool canDownload;
  final bool canPublish;
  final TokenStatus status;

  const TokenValidationRecord({
    required this.tokenId,
    required this.userId,
    required this.ownerName,
    required this.role,
    required this.canDownload,
    required this.canPublish,
    required this.status,
  });

  bool get isOk => status == TokenStatus.ok;
}
```

- [ ] **Step 6: Token store implementation (`aviary_server/lib/src/postgresql_token_store.dart`)**

1. At the end of `_ensureSchema` (after the trigger) add the one-time-per-start migration:

```dart
    // Only developers may hold publish tokens.
    await db.query('''
      UPDATE tokens t SET revoked = TRUE
      FROM users u
      WHERE t.user_id = u.id
        AND t.revoked = FALSE
        AND t.can_publish = TRUE
        AND u.role <> 'developer'
    ''');
    // Each client keeps only its newest live token.
    await db.query('''
      UPDATE tokens t SET revoked = TRUE
      WHERE t.revoked = FALSE
        AND t.user_id IN (SELECT id FROM users WHERE role = 'client')
        AND t.id <> (
          SELECT MAX(t2.id) FROM tokens t2
          WHERE t2.user_id = t.user_id AND t2.revoked = FALSE
        )
    ''');
```

2. Replace `validateToken` with:

```dart
  @override
  Future<TokenValidationRecord?> validateToken(String token) async {
    await _ready;
    final normalized = token.trim();
    final prefix = _extractPrefix(normalized);
    if (prefix == null) return null;

    final rows = await _db.query(
      '''
      SELECT t.id, t.user_id, u.username, t.token_hash, t.can_download,
             t.can_publish, u.role::text, t.revoked,
             (t.expires_at IS NOT NULL AND t.expires_at <= NOW()),
             u.is_disabled
      FROM tokens t
      INNER JOIN users u ON u.id = t.user_id
      WHERE t.token_prefix = @token_prefix
      LIMIT 1
      ''',
      substitutionValues: {'token_prefix': prefix},
    );
    if (rows.isEmpty) return null;

    final row = rows.first;
    if (!_constantTimeEquals(row[3] as String, _sha256Hex(normalized))) {
      return null;
    }

    // Disabling a user also revokes its tokens, so check disabled first:
    // "Account disabled" is the message the customer needs.
    final status = row[9] as bool
        ? TokenStatus.disabled
        : row[7] as bool
        ? TokenStatus.revoked
        : row[8] as bool
        ? TokenStatus.expired
        : TokenStatus.ok;

    return TokenValidationRecord(
      tokenId: (row[0] as num).toInt(),
      userId: (row[1] as num).toInt(),
      ownerName: row[2] as String,
      role: row[6] as String,
      canDownload: row[4] as bool,
      canPublish: row[5] as bool,
      status: status,
    );
  }
```

3. Replace `createToken` and `_storeTokenRecord` with:

```dart
  @override
  Future<ApiKeyRecord> createToken({
    required int userId,
    required String name,
    DateTime? expiresAt,
    bool canDownload = true,
    bool canPublish = false,
  }) async {
    await _ready;
    return _db.runTx((tx) async {
      final users = await tx.query(
        'SELECT username, role::text FROM users WHERE id = @id AND is_disabled = FALSE',
        substitutionValues: {'id': userId},
      );
      if (users.isEmpty) {
        throw ArgumentError('unknown or disabled user: $userId');
      }
      final owner = users.first[0] as String;
      final role = users.first[1] as String;

      // Only developers publish. A client gets one download token that never
      // expires; issuing a new one revokes the old one (rotation).
      final isDeveloper = role == 'developer';
      final isClient = role == 'client';
      final publish = isDeveloper && canPublish;
      final download = isDeveloper ? canDownload : true;
      if (!download && !publish) {
        throw ArgumentError('token must have at least one permission');
      }
      if (isClient) {
        await tx.query(
          'UPDATE tokens SET revoked = TRUE WHERE user_id = @id AND revoked = FALSE',
          substitutionValues: {'id': userId},
        );
      }

      final rawToken = _generateToken();
      final row = await _storeTokenRecord(
        tx,
        token: rawToken,
        userId: userId,
        canDownload: download,
        canPublish: publish,
        expiresAt: isClient ? null : expiresAt?.toUtc(),
        name: name.trim().isEmpty
            ? 'token-${DateTime.now().toUtc().millisecondsSinceEpoch}'
            : name.trim(),
      );
      return ApiKeyRecord(
        id: (row[0] as num).toInt(),
        name: row[2] as String,
        token: rawToken,
        userId: (row[1] as num).toInt(),
        ownerName: owner,
        status: (row[6] as bool) ? 'revoked' : 'active',
        canDownload: row[4] as bool,
        canPublish: row[5] as bool,
        revoked: row[6] as bool,
        createdAt: _toRequiredIsoString(row[7]),
        expiresAt: _toIsoString(row[8]),
        lastUsedAt: _toIsoString(row[9]),
      );
    });
  }

  Future<ResultRow> _storeTokenRecord(
    Session session, {
    required String token,
    required int userId,
    required bool canDownload,
    required bool canPublish,
    required DateTime? expiresAt,
    required String name,
  }) async {
    final prefix = _extractPrefix(token);
    if (prefix == null) {
      throw ArgumentError('invalid token format');
    }

    final rows = await session.query(
      '''
      INSERT INTO tokens (
        user_id, name, token_prefix, token_hash,
        can_download, can_publish, expires_at, revoked
      )
      VALUES (
        @user_id, @name, @token_prefix, @token_hash,
        @can_download, @can_publish, @expires_at, FALSE
      )
      RETURNING id, user_id, name, token_prefix, can_download, can_publish, revoked, created_at, expires_at, last_used_at
      ''',
      substitutionValues: {
        'user_id': userId,
        'name': name,
        'token_prefix': prefix,
        'token_hash': _sha256Hex(token),
        'can_download': canDownload,
        'can_publish': canPublish,
        'expires_at': expiresAt,
      },
    );
    return rows.first;
  }
```

4. Delete the now-unused `_parseTimestamp` helper.

- [ ] **Step 7: App auth (`aviary_server/lib/src/app.dart`)**

1. Add helpers next to `_forbidden`:

```dart
  /// A 401/403 that `dart pub` explains to the user: it prints the
  /// `message` of a `WWW-Authenticate: Bearer` header.
  static shelf.Response _pubAuthError(int status, String message) =>
      shelf.Response(
        status,
        headers: {
          HttpHeaders.contentTypeHeader: ContentType.json.mimeType,
          HttpHeaders.wwwAuthenticateHeader:
              'Bearer realm="pub", message="$message"',
        },
        body: json.encode({
          'error': {'message': message},
        }),
      );

  /// Null when [token] may be used; otherwise the response explaining why not.
  shelf.Response? _rejectToken(
    shelf.Request req,
    TokenValidationRecord? token,
  ) {
    final dashboard = _resolveUrl(req, '/dashboard');
    if (token == null) {
      return _pubAuthError(
        HttpStatus.unauthorized,
        'Missing or invalid token. Generate one at $dashboard',
      );
    }
    return switch (token.status) {
      TokenStatus.ok => null,
      TokenStatus.expired => _pubAuthError(
        HttpStatus.unauthorized,
        'Token expired. Generate a new one at $dashboard',
      ),
      TokenStatus.revoked => _pubAuthError(
        HttpStatus.unauthorized,
        'Token revoked. Generate a new one at $dashboard',
      ),
      TokenStatus.disabled => _pubAuthError(
        HttpStatus.unauthorized,
        'Account disabled. Contact your account manager.',
      ),
    };
  }

  static Future<Map<String, dynamic>> _jsonBody(shelf.Request req) async {
    final raw = await req.readAsString();
    return raw.trim().isEmpty
        ? <String, dynamic>{}
        : json.decode(raw) as Map<String, dynamic>;
  }
```

2. In `_getUploaderEmail`, change the guard to `if (validated == null || !validated.isOk || !validated.canPublish) {`.

3. Replace `_downloadAuthMiddleware` with:

```dart
  shelf.Middleware _downloadAuthMiddleware() {
    return (innerHandler) {
      return (req) async {
        final resource = _parseProtectedResource(req.requestedUri.path);
        if (resource == null || tokenStore == null) {
          return innerHandler(req);
        }

        void log(bool allowed, int statusCode, String reason) =>
            _logDownloadAccess(
              allowed: allowed,
              req: req,
              packageName: resource.packageName,
              version: resource.version,
              statusCode: statusCode,
              reason: reason,
            );

        final token = _extractDownloadToken(req);
        final validated = token == null
            ? null
            : await tokenStore!.validateToken(token);
        final rejected = _rejectToken(req, validated);
        if (rejected != null) {
          log(
            false,
            rejected.statusCode,
            'token ${validated?.status.name ?? 'missing or unknown'}',
          );
          return rejected;
        }
        if (!validated!.canDownload) {
          log(false, HttpStatus.forbidden, 'token missing download permission');
          return _pubAuthError(
            HttpStatus.forbidden,
            'This token cannot download packages.',
          );
        }

        final res = await innerHandler(req);
        await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
        if (resource.kind == _ProtectedResourceKind.download) {
          await tokenStore!.logDownload(
            tokenId: validated.tokenId,
            userId: validated.userId,
            packageName: resource.packageName,
            version: resource.version,
            ipAddress: _extractClientIp(req),
          );
        }
        log(true, res.statusCode, 'authorized via token db');
        return res;
      };
    };
  }
```

4. Replace `_tokenPermissionMiddleware` with:

```dart
  shelf.Middleware _tokenPermissionMiddleware() {
    return (innerHandler) {
      return (req) async {
        if (tokenStore == null || !_isPublishRoute(req)) {
          return innerHandler(req);
        }
        final token = _extractDownloadToken(req);
        final validated = token == null
            ? null
            : await tokenStore!.validateToken(token);
        final rejected = _rejectToken(req, validated);
        if (rejected != null) return rejected;
        if (validated!.role != 'developer' || !validated.canPublish) {
          return _pubAuthError(
            HttpStatus.forbidden,
            'Only developers can publish',
          );
        }
        return innerHandler(req);
      };
    };
  }
```

5. Replace `_operatorFromBearerToken` and `_authenticateOperator` with one method, and delete `_isOperatorAdmin`:

```dart
  /// The logged-in user (session cookie) or the bearer-token owner.
  Future<_OperatorIdentity?> _authenticateOperator(shelf.Request req) async {
    final session = _activeSession(req);
    if (session != null) {
      return _OperatorIdentity(
        ownerName: session.ownerName,
        userId: session.userId,
        role: session.role,
      );
    }
    final token = _extractDownloadToken(req);
    if (token == null || tokenStore == null) return null;
    final validated = await tokenStore!.validateToken(token);
    if (validated == null || !validated.isOk) return null;
    return _OperatorIdentity(
      ownerName: validated.ownerName,
      userId: validated.userId,
      role: validated.role,
    );
  }
```

6. Replace the token branch of `login` (everything after the password branch's closing `}`) with:

```dart
    final token = body['token']?.toString().trim();
    if (token == null || token.isEmpty) {
      return _unauthorized('invalid credentials');
    }
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }
    final validated = await tokenStore!.validateToken(token);
    if (validated == null || !validated.isOk) {
      return _unauthorized('invalid credentials');
    }
    await tokenStore!.markTokenUsed(tokenId: validated.tokenId);

    final sessionId = _newSessionId();
    _sessions[sessionId] = _SessionRecord(
      sessionId: sessionId,
      ownerName: validated.ownerName,
      userId: validated.userId,
      role: validated.role,
      expiresAt: DateTime.now().toUtc().add(sessionTtl),
    );
    return _withSessionCookie(
      _okWithJson({
        'data': {
          'user': {
            'id': validated.userId,
            'email': validated.ownerName,
            'role': validated.role,
          },
          'owner_name': validated.ownerName,
        },
      }),
      sessionId: sessionId,
    );
  }
```

   In the password branch of `login`, change the `_SessionRecord(...)` call to:

```dart
      _sessions[sessionId] = _SessionRecord(
        sessionId: sessionId,
        ownerName: user.email,
        userId: user.id,
        role: user.role,
        expiresAt: DateTime.now().toUtc().add(sessionTtl),
      );
```

7. Replace `me`:

```dart
  @Route.get('/auth/me')
  Future<shelf.Response> me(shelf.Request req) async {
    final session = _activeSession(req);
    if (session == null) return _unauthorized('not logged in');
    return _okWithJson({
      'data': {
        'owner_name': session.ownerName,
        'user': {
          'id': session.userId,
          'email': session.ownerName,
          'role': session.role,
        },
      },
    });
  }
```

8. Replace `createToken` (route `POST /admin/tokens`):

```dart
  @Route.post('/admin/tokens')
  Future<shelf.Response> createToken(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final body = await _jsonBody(req);

    var userId = operator.userId;
    final requestedOwner = body['owner_name']?.toString().trim();
    if (requestedOwner != null &&
        requestedOwner.isNotEmpty &&
        requestedOwner != operator.ownerName) {
      if (!operator.isAdmin) return _forbidden('no permission');
      final target = await tokenStore!.findUserByEmail(requestedOwner);
      if (target == null) {
        return _badRequest('user not found', status: HttpStatus.notFound);
      }
      userId = target.id;
    }

    final tokenName = body['name']?.toString().trim();
    if (tokenName == null || tokenName.isEmpty) {
      return _badRequest('name is required');
    }

    DateTime? expiresAt;
    final expiryDaysRaw = body['expiry_days']?.toString().trim();
    final expiresAtRaw = body['expires_at']?.toString().trim();
    if (expiryDaysRaw != null && expiryDaysRaw.isNotEmpty) {
      final days = int.tryParse(expiryDaysRaw);
      if (days == null || days < 1 || days > 3650) {
        return _badRequest('invalid expiry_days');
      }
      expiresAt = DateTime.now().toUtc().add(Duration(days: days));
    } else if (expiresAtRaw != null && expiresAtRaw.isNotEmpty) {
      expiresAt = DateTime.tryParse(expiresAtRaw)?.toUtc();
      if (expiresAt == null) {
        return _badRequest('invalid expires_at (ISO-8601 expected)');
      }
    }

    try {
      final created = await tokenStore!.createToken(
        userId: userId,
        name: tokenName,
        expiresAt: expiresAt,
        canDownload: body['can_download'] != false,
        canPublish: body['can_publish'] == true,
      );
      return _okWithJson({'data': created.toJson()});
    } on ArgumentError catch (error) {
      return _badRequest('${error.message}');
    }
  }
```

9. In `listMyTokens`, `revokeToken`, `listDownloads`, `listUsers`, `disableUser`, replace every `await _isOperatorAdmin(…)` with `operator.isAdmin`:
   - `listMyTokens`: `ownerName: includeAll && operator.isAdmin ? null : operator.ownerName`
   - `revokeToken`: `ownerName: operator.isAdmin ? null : operator.ownerName`
   - `listDownloads`: `ownerName: includeAll && operator.isAdmin ? null : operator.ownerName`
   - `listUsers` / `disableUser`: `if (!operator.isAdmin) return _forbidden('no permission');`

10. Replace the private classes at the bottom of the file:

```dart
class _SessionRecord {
  final String sessionId;
  final String ownerName;
  final int userId;
  final String role;
  final DateTime expiresAt;

  _SessionRecord({
    required this.sessionId,
    required this.ownerName,
    required this.userId,
    required this.role,
    required this.expiresAt,
  });
}

class _OperatorIdentity {
  final String ownerName;
  final int userId;
  final String role;

  _OperatorIdentity({
    required this.ownerName,
    required this.userId,
    required this.role,
  });

  bool get isAdmin => role == 'admin';
}
```

- [ ] **Step 8: Run the tests**

Run: `cd aviary_server && fvm dart test`
Expected: all pass, including the 7 new token tests.

- [ ] **Step 9: Analyze, format, commit**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart run melos analyze
fvm dart format .
git add aviary_server
git commit -m "feat: explain token failures to dart pub and restrict publishing to developers"
```

---

### Task 5: Package visibility and subscription-gated downloads

**Files:**
- Modify: `aviary_server/lib/src/models.dart` (+ regenerate `models.g.dart`)
- Modify: `aviary_server/lib/src/meta_store.dart`
- Modify: `aviary_server/lib/src/postgresql_meta_store.dart`
- Modify: `aviary_server/lib/src/token_store.dart`, `aviary_server/lib/src/postgresql_token_store.dart`
- Modify: `aviary_server/lib/src/app.dart`
- Modify: `aviary_server/test/support.dart` (MemoryMetaStore gains visibility)
- Create: `aviary_server/test/visibility_store_test.dart`, `aviary_server/test/subscription_http_test.dart`

**Interfaces:**
- Consumes: Task 4's `_pubAuthError`, `_rejectToken`, `TokenValidationRecord.role/userId`.
- Produces:
  - `const packageVisibilities = {'internal', 'dependency', 'catalog'};` (exported from `models.dart`)
  - `AviaryPackage.visibility` (String, default `'internal'`; named ctor param `visibility:`)
  - `MetaStore.queryPackages({…, List<String>? visibilities})`, `MetaStore.setVisibility(String name, String visibility) → Future<bool>`
  - `TokenStore.hasActiveSubscription({required int userId, required String packageName}) → Future<bool>`
  - `TokenStore.grantSubscription({required int userId, required String packageName, DateTime? expiresAt}) → Future<bool>` (false when the user is not an existing `client`)
  - `MemoryMetaStore([Map<String, String> visibilities = const {'test_pkg': 'internal'}])`

- [ ] **Step 1: Write the failing store test**

Create `aviary_server/test/visibility_store_test.dart`:

```dart
import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

aviary.AviaryVersion _version(String name) => aviary.AviaryVersion(
  '1.0.0',
  {'name': name, 'version': '1.0.0'},
  null,
  'dev@example.com',
  null,
  null,
  DateTime.now().toUtc(),
);

void main() {
  late Connection db;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_visibility');
    await resetMetaTables(db);
  });

  tearDownAll(() async {
    await resetMetaTables(db);
    await db.close();
  });

  test('new packages are internal and visibility can change', () async {
    final store = aviary.PostgreSqlMetaStore(db);
    await store.addVersion('sdk_pay', _version('sdk_pay'));
    expect((await store.queryPackage('sdk_pay'))!.visibility, 'internal');

    expect(await store.setVisibility('sdk_pay', 'catalog'), isTrue);
    expect((await store.queryPackage('sdk_pay'))!.visibility, 'catalog');
    expect(await store.setVisibility('missing', 'catalog'), isFalse);
  });

  test('queryPackages filters by visibility', () async {
    final store = aviary.PostgreSqlMetaStore(db);
    await store.addVersion('sdk_core', _version('sdk_core'));

    final catalog = await store.queryPackages(
      size: 10,
      page: 0,
      sort: 'name',
      visibilities: ['catalog'],
    );
    expect(catalog.count, 1);
    expect(catalog.packages.map((p) => p.name), ['sdk_pay']);

    final all = await store.queryPackages(size: 10, page: 0, sort: 'name');
    expect(all.count, 2);
  });
}
```

- [ ] **Step 2: Write the failing HTTP test**

Create `aviary_server/test/subscription_http_test.dart`:

```dart
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;
  late int clientId;
  late String clientToken;
  late String devToken;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_subscriptions');
    await dropAuthTables(db);
    tokenStore = aviary.PostgreSqlTokenStore(db);
    final app = aviary.App(
      metaStore: MemoryMetaStore({
        'sdk_pay': 'catalog',
        'sdk_core': 'dependency',
        'tool_x': 'internal',
      }),
      packageStore: MemoryPackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');

    clientId = (await tokenStore.createUser(
      email: 'acme@example.com',
      password: 'password-123',
      role: 'client',
    )).id;
    clientToken = (await tokenStore.createToken(
      userId: clientId,
      name: 'default',
    )).token;
    final devId = (await tokenStore.createUser(
      email: 'dev@example.com',
      password: 'password-123',
      role: 'developer',
    )).id;
    devToken = (await tokenStore.createToken(userId: devId, name: 'laptop'))
        .token;
  });

  tearDownAll(() async {
    await server.close(force: true);
    await dropAuthTables(db);
    await db.close();
  });

  Map<String, String> bearer(String token) => {
    'authorization': 'Bearer $token',
  };

  Future<http.Response> meta(String token, String name) =>
      http.get(baseUri.resolve('/api/packages/$name'), headers: bearer(token));

  Future<http.Response> tarball(
    String token,
    String name, [
    String version = '1.0.0',
  ]) => http.get(
    baseUri.resolve(
      '/packages/$name/versions/${Uri.encodeComponent(version)}.tar.gz',
    ),
    headers: bearer(token),
  );

  test('client without a subscription gets 403 with a request link', () async {
    final res = await meta(clientToken, 'sdk_pay');
    expect(res.statusCode, HttpStatus.forbidden);
    expect(
      pubMessage(res),
      startsWith('No active subscription for sdk_pay. Request access at '),
    );
    expect(pubMessage(res), endsWith('/packages/sdk_pay'));
  });

  test('active subscription allows metadata and tarballs; expiry cuts it off', () async {
    expect(
      await tokenStore.grantSubscription(
        userId: clientId,
        packageName: 'sdk_pay',
      ),
      isTrue,
    );
    expect((await meta(clientToken, 'sdk_pay')).statusCode, HttpStatus.ok);
    expect(
      (await tarball(clientToken, 'sdk_pay', '1.0.0+1')).statusCode,
      HttpStatus.ok,
    );

    await tokenStore.grantSubscription(
      userId: clientId,
      packageName: 'sdk_pay',
      expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    );
    expect(
      (await tarball(clientToken, 'sdk_pay')).statusCode,
      HttpStatus.forbidden,
    );
  });

  test('dependency packages are open to clients, internal ones are not', () async {
    expect((await meta(clientToken, 'sdk_core')).statusCode, HttpStatus.ok);

    final internal = await meta(clientToken, 'tool_x');
    expect(internal.statusCode, HttpStatus.forbidden);
    expect(pubMessage(internal), 'No access to tool_x.');

    expect((await meta(devToken, 'tool_x')).statusCode, HttpStatus.ok);
  });

  test('grantSubscription only accepts existing clients', () async {
    final dev = await tokenStore.findUserByEmail('dev@example.com');
    expect(
      await tokenStore.grantSubscription(
        userId: dev!.id,
        packageName: 'sdk_pay',
      ),
      isFalse,
    );
    expect(
      await tokenStore.grantSubscription(userId: 999999, packageName: 'sdk_pay'),
      isFalse,
    );
  });
}
```

- [ ] **Step 3: Run them to see them fail**

Run: `cd aviary_server && fvm dart test test/visibility_store_test.dart test/subscription_http_test.dart`
Expected: compile errors (`visibility`, `setVisibility`, `grantSubscription` undefined).

- [ ] **Step 4: Model (`aviary_server/lib/src/models.dart`)**

Add above `class AviaryVersion`:

```dart
/// `internal`: staff only. `dependency`: any customer may download it, it is
/// never listed. `catalog`: listed to customers; downloads need a subscription.
const packageVisibilities = {'internal', 'dependency', 'catalog'};
```

In `class AviaryPackage`, add the field after `download` and the named constructor parameter:

```dart
  final int? download;

  @JsonKey(defaultValue: 'internal')
  final String visibility;

  AviaryPackage(
    this.name,
    this.versions,
    this.private,
    this.uploaders,
    this.createdAt,
    this.updatedAt,
    this.download, {
    this.visibility = 'internal',
  });
```

Regenerate: `cd aviary_server && fvm dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 5: Meta store interface (`aviary_server/lib/src/meta_store.dart`)**

Add `List<String>? visibilities,` as the last named parameter of `queryPackages`, and add:

```dart
  /// Returns false when the package does not exist.
  Future<bool> setVisibility(String name, String visibility);
```

- [ ] **Step 6: Postgres meta store (`aviary_server/lib/src/postgresql_meta_store.dart`)**

1. At the end of `_ensureSchema` add:

```dart
    // New and existing packages stay hidden from customers until an admin
    // publishes them to the catalog or marks them as a dependency.
    await db.query('''
      ALTER TABLE $packageTable ADD COLUMN IF NOT EXISTS visibility TEXT NOT NULL DEFAULT 'internal'
        CHECK (visibility IN ('internal', 'dependency', 'catalog'))
    ''');
```

2. In both `SELECT name, versions, private, uploaders, created_at, updated_at, download` statements (in `queryPackage` and `queryPackages`), append `, visibility`.

3. In `_rowToPackage`, change the last constructor argument line to:

```dart
      (row[6] as num).toInt(),
      visibility: row[7] as String,
    );
```

4. In `queryPackages`, add `List<String>? visibilities,` to the parameters and, after the `dependency` clause:

```dart
    if (visibilities != null) {
      clauses.add('visibility = ANY(CAST(@visibilities AS text[]))');
      vars['visibilities'] = visibilities;
    }
```

5. Add:

```dart
  @override
  Future<bool> setVisibility(String name, String visibility) async {
    await _ready;
    final rows = await _db.query(
      'UPDATE $packageTable SET visibility = @visibility WHERE name = @name RETURNING name',
      substitutionValues: {'name': name, 'visibility': visibility},
    );
    return rows.isNotEmpty;
  }
```

- [ ] **Step 7: Subscriptions in the token store**

In `aviary_server/lib/src/token_store.dart` add to `abstract class TokenStore`:

```dart
  Future<bool> hasActiveSubscription({
    required int userId,
    required String packageName,
  });

  /// Upserts an active subscription. Returns false when [userId] is not an
  /// existing client. A null [expiresAt] never expires.
  Future<bool> grantSubscription({
    required int userId,
    required String packageName,
    DateTime? expiresAt,
  });
```

In `aviary_server/lib/src/postgresql_token_store.dart`, inside `_ensureSchema` right after the `download_logs` table:

```dart
    // package_name has no FK: packages live in the meta store's schema.
    await db.query('''
      CREATE TABLE IF NOT EXISTS subscriptions (
        user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        package_name TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'requested' CHECK (status IN ('requested', 'active')),
        expires_at TIMESTAMPTZ,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        PRIMARY KEY (user_id, package_name)
      )
    ''');
    await db.query(
      "CREATE INDEX IF NOT EXISTS idx_subscriptions_requested ON subscriptions(status) WHERE status = 'requested'",
    );
```

and the methods:

```dart
  @override
  Future<bool> hasActiveSubscription({
    required int userId,
    required String packageName,
  }) async {
    await _ready;
    final rows = await _db.query(
      '''
      SELECT 1 FROM subscriptions
      WHERE user_id = @user_id AND package_name = @package_name
        AND status = 'active'
        AND (expires_at IS NULL OR expires_at > NOW())
      LIMIT 1
      ''',
      substitutionValues: {'user_id': userId, 'package_name': packageName},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<bool> grantSubscription({
    required int userId,
    required String packageName,
    DateTime? expiresAt,
  }) async {
    await _ready;
    final rows = await _db.query(
      '''
      INSERT INTO subscriptions (user_id, package_name, status, expires_at)
      SELECT id, CAST(@package_name AS text), 'active', CAST(@expires_at AS timestamptz)
      FROM users
      WHERE id = @user_id AND role = 'client'
      ON CONFLICT (user_id, package_name) DO UPDATE SET
        status = 'active',
        expires_at = EXCLUDED.expires_at,
        updated_at = NOW()
      RETURNING user_id
      ''',
      substitutionValues: {
        'user_id': userId,
        'package_name': packageName,
        'expires_at': expiresAt?.toUtc(),
      },
    );
    return rows.isNotEmpty;
  }
```

- [ ] **Step 8: Gate client downloads (`aviary_server/lib/src/app.dart`)**

Add the method:

```dart
  /// Null when the client may read [name]; otherwise a 403 for `dart pub`.
  /// Unknown packages pass through so the normal upstream/404 handling runs.
  Future<shelf.Response?> _clientPackageDenial(
    shelf.Request req,
    int userId,
    String name,
  ) async {
    final package = await metaStore.queryPackage(name);
    if (package == null || package.visibility == 'dependency') return null;
    if (package.visibility != 'catalog') {
      return _pubAuthError(HttpStatus.forbidden, 'No access to $name.');
    }
    final subscribed = await tokenStore!.hasActiveSubscription(
      userId: userId,
      packageName: name,
    );
    if (subscribed) return null;
    return _pubAuthError(
      HttpStatus.forbidden,
      'No active subscription for $name. '
      'Request access at ${_resolveUrl(req, '/packages/$name')}',
    );
  }
```

In `_downloadAuthMiddleware`, directly before `final res = await innerHandler(req);` insert:

```dart
        if (validated.role == 'client') {
          final denied = await _clientPackageDenial(
            req,
            validated.userId,
            resource.packageName,
          );
          if (denied != null) {
            log(false, denied.statusCode, 'no access for client');
            return denied;
          }
        }
```

- [ ] **Step 9: Memory meta store with visibility (`aviary_server/test/support.dart`)**

Replace the `MemoryMetaStore` class with:

```dart
/// In-memory packages (name → visibility), each with one 1.0.0 version.
class MemoryMetaStore implements aviary.MetaStore {
  MemoryMetaStore([Map<String, String> visibilities = const {'test_pkg': 'internal'}])
    : _visibilities = Map.of(visibilities);

  final Map<String, String> _visibilities;

  aviary.AviaryPackage _package(String name) => aviary.AviaryPackage(
    name,
    [
      aviary.AviaryVersion(
        '1.0.0',
        {'name': name, 'version': '1.0.0', 'description': '$name package'},
        null,
        'owner@example.com',
        '# $name',
        null,
        DateTime.utc(2026, 1, 1),
      ),
    ],
    true,
    ['owner@example.com'],
    DateTime.utc(2026, 1, 1),
    DateTime.utc(2026, 1, 1),
    0,
    visibility: _visibilities[name]!,
  );

  @override
  Future<aviary.AviaryPackage?> queryPackage(String name) async =>
      _visibilities.containsKey(name) ? _package(name) : null;

  @override
  Future<aviary.AviaryQueryResult> queryPackages({
    required int size,
    required int page,
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
    List<String>? visibilities,
  }) async {
    final names = _visibilities.keys
        .where(
          (name) =>
              visibilities == null ||
              visibilities.contains(_visibilities[name]),
        )
        .toList()
      ..sort();
    return aviary.AviaryQueryResult(names.length, names.map(_package).toList());
  }

  @override
  Future<bool> setVisibility(String name, String visibility) async {
    if (!_visibilities.containsKey(name)) return false;
    _visibilities[name] = visibility;
    return true;
  }

  @override
  Future<void> addUploader(String name, String email) async {}

  @override
  Future<void> addVersion(String name, aviary.AviaryVersion version) async {}

  @override
  void increaseDownloads(String name, String version) {}

  @override
  Future<void> removeUploader(String name, String email) async {}
}
```

- [ ] **Step 10: Run all server tests**

Run: `cd aviary_server && fvm dart test`
Expected: all pass (Task 4's tests use developer tokens or fail before the subscription check, so they are unaffected).

- [ ] **Step 11: Analyze, format, commit**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart run melos analyze
fvm dart format .
git add aviary_server
git commit -m "feat: gate customer downloads by package visibility and subscriptions"
```

---

### Task 6: Catalog, request flow, admin APIs and first-admin bootstrap

**Files:**
- Modify: `aviary_server/lib/aviary_api/lib/models.dart` (+ regenerated `models.g.dart`)
- Modify: `aviary_server/lib/src/token_store.dart`, `aviary_server/lib/src/postgresql_token_store.dart`
- Modify: `aviary_server/lib/src/app.dart` (+ regenerated `app.g.dart`)
- Modify: `aviary_server/bin/aviary.dart`
- Create: `aviary_server/test/admin_api_http_test.dart`

**Interfaces:**
- Consumes: Task 4 (`_authenticateOperator`, `_jsonBody`, `_OperatorIdentity.isAdmin`), Task 5 (`packageVisibilities`, `setVisibility`, `grantSubscription`, `queryPackages(visibilities:)`).
- Produces (HTTP, all JSON, session cookie or bearer):
  - `GET /webapi/packages` → `data.packages[]` items gain `visibility`, `subscription` (`active|requested|expired|none` for clients, `null` for staff). 401 when not logged in.
  - `GET /webapi/package/<name>/<version>` → `data` gains `visibility`, `subscription`; clients get `{"error":"package not exists"}` for non-catalog packages and an empty `uploaders` list.
  - `POST /webapi/subscriptions/<name>` (client) → `{"success":…}`; 404 for non-catalog/unknown.
  - `GET /webapi/subscriptions` → `data: [SubscriptionRecord]` for the logged-in user.
  - `POST /admin/users` `{email, password, role}`; `POST /admin/users/<id>/password` `{password}`; `GET /admin/subscriptions?status=requested|active`; `PUT /admin/subscriptions/<userId>/<name>` `{expires_at: ISO|null}`; `DELETE /admin/subscriptions/<userId>/<name>`; `PUT /admin/packages/<name>/visibility` `{visibility}`.
  - `SubscriptionRecord.toJson()` keys: `user_id, email, package, status, expires_at, created_at, updated_at`.
  - Store: `subscriptionStatuses(int userId) → Future<Map<String, String>>`, `requestSubscription({userId, packageName})`, `listSubscriptions({int? userId, String? status})`, `deleteSubscription({userId, packageName}) → Future<bool>`, `setPassword({userId, password}) → Future<bool>`, `bootstrapAdmin({email, password}) → Future<bool>`.
  - API models: `ListApiPackage(name, description, tags, latest, updatedAt, [visibility, subscription])`, `WebapiDetailView(…12 existing…, [visibility, subscription])`.

- [ ] **Step 1: Write the failing test**

Create `aviary_server/test/admin_api_http_test.dart`:

```dart
import 'dart:convert';
import 'dart:io';

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support.dart';
import 'utils.dart';

void main() {
  late HttpServer server;
  late Uri baseUri;
  late Connection db;
  late aviary.PostgreSqlTokenStore tokenStore;
  late String adminCookie;
  late String clientCookie;
  late String devCookie;
  late int clientId;
  late String clientToken;

  setUpAll(() async {
    db = await openTestDb(databaseName: 'dart_pub_test_admin_api');
    await dropAuthTables(db);
    tokenStore = aviary.PostgreSqlTokenStore(db);
    final app = aviary.App(
      metaStore: MemoryMetaStore({
        'sdk_pay': 'catalog',
        'sdk_maps': 'catalog',
        'sdk_core': 'dependency',
        'tool_x': 'internal',
      }),
      packageStore: MemoryPackageStore(),
      tokenStore: tokenStore,
    );
    server = await app.serve('127.0.0.1', 0);
    baseUri = Uri.parse('http://127.0.0.1:${server.port}');

    expect(
      await tokenStore.bootstrapAdmin(
        email: 'root@example.com',
        password: 'root-password',
      ),
      isTrue,
    );
    adminCookie = await login(baseUri, 'root@example.com', 'root-password');

    clientId = (await tokenStore.createUser(
      email: 'acme@example.com',
      password: 'acme-password',
      role: 'client',
    )).id;
    clientCookie = await login(baseUri, 'acme@example.com', 'acme-password');
    clientToken = (await tokenStore.createToken(
      userId: clientId,
      name: 'default',
    )).token;

    await tokenStore.createUser(
      email: 'dev@example.com',
      password: 'dev-password',
      role: 'developer',
    );
    devCookie = await login(baseUri, 'dev@example.com', 'dev-password');
  });

  tearDownAll(() async {
    await server.close(force: true);
    await dropAuthTables(db);
    await db.close();
  });

  Map<String, String> jsonHeaders(String cookie) => {
    'cookie': cookie,
    'content-type': 'application/json',
  };

  Future<Map<String, dynamic>> getJson(String path, String cookie) async {
    final res = await http.get(
      baseUri.resolve(path),
      headers: {'cookie': cookie},
    );
    expect(res.statusCode, HttpStatus.ok, reason: res.body);
    return json.decode(res.body) as Map<String, dynamic>;
  }

  Future<http.Response> requestAccess(String name) => http.post(
    baseUri.resolve('/webapi/subscriptions/$name'),
    headers: jsonHeaders(clientCookie),
    body: '{}',
  );

  Future<http.Response> clientTarball() => http.get(
    baseUri.resolve('/packages/sdk_pay/versions/1.0.0.tar.gz'),
    headers: {'authorization': 'Bearer $clientToken'},
  );

  test('bootstrapAdmin never overwrites an existing admin', () async {
    expect(
      await tokenStore.bootstrapAdmin(
        email: 'other@example.com',
        password: 'other-password',
      ),
      isFalse,
    );
    expect(await tokenStore.findUserByEmail('other@example.com'), isNull);
    await login(baseUri, 'root@example.com', 'root-password');
  });

  test('the catalog requires login', () async {
    final res = await http.get(baseUri.resolve('/webapi/packages'));
    expect(res.statusCode, HttpStatus.unauthorized);
  });

  test('clients see only catalog packages, each with a status', () async {
    final body = await getJson('/webapi/packages?size=50', clientCookie);
    final packages = (body['data']['packages'] as List)
        .cast<Map<String, dynamic>>();
    expect(
      packages.map((p) => p['name']),
      unorderedEquals(['sdk_pay', 'sdk_maps']),
    );
    expect(packages.every((p) => p['subscription'] == 'none'), isTrue);

    final staff = await getJson('/webapi/packages?size=50', devCookie);
    expect(staff['data']['packages'] as List, hasLength(4));
  });

  test('clients cannot open non-catalog package pages', () async {
    final hidden = await getJson('/webapi/package/sdk_core/latest', clientCookie);
    expect(hidden['error'], 'package not exists');

    final detail = await getJson('/webapi/package/sdk_pay/latest', clientCookie);
    expect(detail['data']['subscription'], 'none');
    expect(detail['data']['uploaders'], isEmpty);
  });

  test('request → approve → download → revoke', () async {
    expect((await requestAccess('sdk_pay')).statusCode, HttpStatus.ok);
    expect((await requestAccess('sdk_pay')).statusCode, HttpStatus.ok);

    final pending = await getJson(
      '/admin/subscriptions?status=requested',
      adminCookie,
    );
    expect(
      (pending['data'] as List).single,
      allOf(containsPair('package', 'sdk_pay'), containsPair('status', 'requested')),
    );

    final approve = await http.put(
      baseUri.resolve('/admin/subscriptions/$clientId/sdk_pay'),
      headers: jsonHeaders(adminCookie),
      body: json.encode({'expires_at': null}),
    );
    expect(approve.statusCode, HttpStatus.ok, reason: approve.body);

    final mine = await getJson('/webapi/subscriptions', clientCookie);
    expect((mine['data'] as List).single, containsPair('status', 'active'));
    expect((mine['data'] as List).single, containsPair('expires_at', null));

    // Requesting while active must not reopen the request.
    await requestAccess('sdk_pay');
    final stillActive = await getJson('/webapi/subscriptions', clientCookie);
    expect((stillActive['data'] as List).single, containsPair('status', 'active'));

    expect((await clientTarball()).statusCode, HttpStatus.ok);

    final revoke = await http.delete(
      baseUri.resolve('/admin/subscriptions/$clientId/sdk_pay'),
      headers: {'cookie': adminCookie},
    );
    expect(revoke.statusCode, HttpStatus.ok);
    expect((await clientTarball()).statusCode, HttpStatus.forbidden);
  });

  test('requests for non-catalog packages are refused', () async {
    expect((await requestAccess('sdk_core')).statusCode, HttpStatus.notFound);
    expect((await requestAccess('tool_x')).statusCode, HttpStatus.notFound);
  });

  test('admins can only grant subscriptions to customers', () async {
    final dev = await tokenStore.findUserByEmail('dev@example.com');
    final res = await http.put(
      baseUri.resolve('/admin/subscriptions/${dev!.id}/sdk_pay'),
      headers: jsonHeaders(adminCookie),
      body: json.encode({'expires_at': null}),
    );
    expect(res.statusCode, HttpStatus.notFound);
  });

  test('admin creates users; duplicates and non-admins are refused', () async {
    Future<http.Response> create(String cookie, String email) => http.post(
      baseUri.resolve('/admin/users'),
      headers: jsonHeaders(cookie),
      body: json.encode({
        'email': email,
        'password': 'new-password',
        'role': 'client',
      }),
    );
    expect((await create(adminCookie, 'globex@example.com')).statusCode, 200);
    expect((await create(adminCookie, 'globex@example.com')).statusCode, 409);
    expect((await create(devCookie, 'initech@example.com')).statusCode, 403);
    await login(baseUri, 'globex@example.com', 'new-password');
  });

  test('only admins change package visibility', () async {
    Future<http.Response> setVisibility(String cookie, String value) =>
        http.put(
          baseUri.resolve('/admin/packages/tool_x/visibility'),
          headers: jsonHeaders(cookie),
          body: json.encode({'visibility': value}),
        );
    expect((await setVisibility(devCookie, 'catalog')).statusCode, 403);
    expect((await setVisibility(adminCookie, 'everyone')).statusCode, 400);
    expect((await setVisibility(adminCookie, 'catalog')).statusCode, 200);

    final body = await getJson('/webapi/packages?size=50', clientCookie);
    expect(
      (body['data']['packages'] as List).map((p) => p['name']),
      contains('tool_x'),
    );
  });

  test('admin resets a password', () async {
    final res = await http.post(
      baseUri.resolve('/admin/users/$clientId/password'),
      headers: jsonHeaders(adminCookie),
      body: json.encode({'password': 'rotated-password'}),
    );
    expect(res.statusCode, HttpStatus.ok);
    await login(baseUri, 'acme@example.com', 'rotated-password');
  });
}
```

- [ ] **Step 2: Run it to see it fail**

Run: `cd aviary_server && fvm dart test test/admin_api_http_test.dart`
Expected: compile error (`bootstrapAdmin` undefined).

- [ ] **Step 3: API models (`aviary_server/lib/aviary_api/lib/models.dart`)**

In `ListApiPackage` add fields and optional positional parameters:

```dart
  String latest;
  DateTime updatedAt;

  /// internal | dependency | catalog
  String? visibility;

  /// For customers: active | requested | expired | none. Null for staff.
  String? subscription;

  ListApiPackage(
    this.name,
    this.description,
    this.tags,
    this.latest,
    this.updatedAt, [
    this.visibility,
    this.subscription,
  ]);
```

In `WebapiDetailView` add the same two fields (`String? visibility; String? subscription;`) after `tags`, and append `[this.visibility, this.subscription]` to its constructor after `this.tags`.

Regenerate: `cd aviary_server && fvm dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 4: Token store additions**

In `aviary_server/lib/src/token_store.dart` add to `abstract class TokenStore`:

```dart
  /// package name → active | requested | expired, for one user.
  Future<Map<String, String>> subscriptionStatuses(int userId);

  /// Opens a request, or re-opens an expired subscription as a request.
  /// Active and already-requested rows are left alone.
  Future<void> requestSubscription({
    required int userId,
    required String packageName,
  });

  Future<List<SubscriptionRecord>> listSubscriptions({
    int? userId,
    String? status,
  });

  Future<bool> deleteSubscription({
    required int userId,
    required String packageName,
  });

  Future<bool> setPassword({required int userId, required String password});

  /// Creates the first admin. Returns false (and changes nothing) when any
  /// admin already exists.
  Future<bool> bootstrapAdmin({
    required String email,
    required String password,
  });
```

and at the end of the file:

```dart
class SubscriptionRecord {
  final int userId;
  final String email;
  final String packageName;

  /// requested | active | expired
  final String status;
  final String? expiresAt;
  final String createdAt;
  final String updatedAt;

  const SubscriptionRecord({
    required this.userId,
    required this.email,
    required this.packageName,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'email': email,
    'package': packageName,
    'status': status,
    'expires_at': expiresAt,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };
}
```

In `aviary_server/lib/src/postgresql_token_store.dart` add:

```dart
  /// The state a user sees: requested | expired | active.
  static const _subscriptionStateSql = '''
    CASE WHEN s.status = 'requested' THEN 'requested'
         WHEN s.expires_at IS NOT NULL AND s.expires_at <= NOW() THEN 'expired'
         ELSE 'active' END''';

  @override
  Future<Map<String, String>> subscriptionStatuses(int userId) async {
    await _ready;
    final rows = await _db.query(
      'SELECT s.package_name, $_subscriptionStateSql FROM subscriptions s WHERE s.user_id = @user_id',
      substitutionValues: {'user_id': userId},
    );
    return {for (final row in rows) row[0] as String: row[1] as String};
  }

  @override
  Future<void> requestSubscription({
    required int userId,
    required String packageName,
  }) async {
    await _ready;
    await _db.query(
      '''
      INSERT INTO subscriptions (user_id, package_name, status)
      VALUES (@user_id, @package_name, 'requested')
      ON CONFLICT (user_id, package_name) DO UPDATE SET
        status = 'requested',
        updated_at = NOW()
      WHERE subscriptions.expires_at IS NOT NULL
        AND subscriptions.expires_at <= NOW()
      ''',
      substitutionValues: {'user_id': userId, 'package_name': packageName},
    );
  }

  @override
  Future<List<SubscriptionRecord>> listSubscriptions({
    int? userId,
    String? status,
  }) async {
    await _ready;
    final clauses = <String>[];
    final vars = <String, Object?>{};
    if (userId != null) {
      clauses.add('s.user_id = @user_id');
      vars['user_id'] = userId;
    }
    if (status != null) {
      clauses.add('s.status = @status');
      vars['status'] = status;
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = await _db.query('''
      SELECT s.user_id, u.email, s.package_name, $_subscriptionStateSql,
             s.expires_at, s.created_at, s.updated_at
      FROM subscriptions s
      INNER JOIN users u ON u.id = s.user_id
      $where
      ORDER BY s.updated_at DESC
      ''', substitutionValues: vars);
    return rows
        .map(
          (row) => SubscriptionRecord(
            userId: (row[0] as num).toInt(),
            email: row[1] as String,
            packageName: row[2] as String,
            status: row[3] as String,
            expiresAt: _toIsoString(row[4]),
            createdAt: _toRequiredIsoString(row[5]),
            updatedAt: _toRequiredIsoString(row[6]),
          ),
        )
        .toList();
  }

  @override
  Future<bool> deleteSubscription({
    required int userId,
    required String packageName,
  }) async {
    await _ready;
    final rows = await _db.query(
      'DELETE FROM subscriptions WHERE user_id = @user_id AND package_name = @package_name RETURNING user_id',
      substitutionValues: {'user_id': userId, 'package_name': packageName},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<bool> setPassword({
    required int userId,
    required String password,
  }) async {
    await _ready;
    final rows = await _db.query(
      'UPDATE users SET password_hash = @hash, updated_at = NOW() WHERE id = @id RETURNING id',
      substitutionValues: {'hash': _hashPasswordBcrypt(password), 'id': userId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<bool> bootstrapAdmin({
    required String email,
    required String password,
  }) async {
    await _ready;
    final admins = await _db.query(
      "SELECT 1 FROM users WHERE role = 'admin' LIMIT 1",
    );
    if (admins.isNotEmpty) return false;
    await createUser(email: email, password: password, role: 'admin');
    return true;
  }
```

- [ ] **Step 5: App routes (`aviary_server/lib/src/app.dart`)**

1. Add the admin guard helper:

```dart
  /// Null when the caller is an admin; otherwise the error response.
  Future<shelf.Response?> _adminGuard(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    if (!operator.isAdmin) return _forbidden('no permission');
    return null;
  }
```

2. Replace `getPackages` (`GET /webapi/packages`):

```dart
  @Route.get('/webapi/packages')
  Future<shelf.Response> getPackages(shelf.Request req) async {
    final viewer = await _authenticateOperator(req);
    if (tokenStore != null && viewer == null) {
      return _unauthorized('not logged in');
    }
    final isClient = viewer?.role == 'client';

    var params = req.requestedUri.queryParameters;
    var size = int.tryParse(params['size'] ?? '') ?? 10;
    var page = int.tryParse(params['page'] ?? '') ?? 0;
    var sort = params['sort'] ?? 'download';
    var q = params['q'];

    String? keyword;
    String? uploader;
    String? dependency;

    if (q == null) {
    } else if (q.startsWith('email:')) {
      uploader = q.substring(6).trim();
    } else if (q.startsWith('dependency:')) {
      dependency = q.substring(11).trim();
    } else {
      keyword = q;
    }

    final result = await metaStore.queryPackages(
      size: size,
      page: page,
      sort: sort,
      keyword: keyword,
      uploader: uploader,
      dependency: dependency,
      visibilities: isClient ? const ['catalog'] : null,
    );
    final statuses = isClient
        ? await tokenStore!.subscriptionStatuses(viewer!.userId)
        : const <String, String>{};

    var data = ListApi(result.count, [
      for (var package in result.packages)
        ListApiPackage(
          package.name,
          package.versions.last.pubspec['description'] as String?,
          getPackageTags(package.versions.last.pubspec),
          package.versions.last.version,
          package.updatedAt,
          package.visibility,
          isClient ? (statuses[package.name] ?? 'none') : null,
        ),
    ]);

    return _okWithJson({'data': data.toJson()});
  }
```

3. In `getPackageDetail` (`GET /webapi/package/<name>/<version>`), replace the first four lines of the body (`var package = …` through the `package == null` return) with:

```dart
    final viewer = await _authenticateOperator(req);
    if (tokenStore != null && viewer == null) {
      return _unauthorized('not logged in');
    }
    final isClient = viewer?.role == 'client';

    var package = await metaStore.queryPackage(name);
    if (package == null || (isClient && package.visibility != 'catalog')) {
      return _okWithJson({'error': 'package not exists'});
    }
```

   and replace the `var data = WebapiDetailView(...)` construction with:

```dart
    final subscription = isClient
        ? (await tokenStore!.subscriptionStatuses(viewer!.userId))[name] ??
              'none'
        : null;

    var data = WebapiDetailView(
      package.name,
      packageVersion.version,
      packageVersion.pubspec['description'] ?? '',
      packageVersion.pubspec['homepage'] ?? '',
      isClient ? <String>[] : package.uploaders ?? [],
      packageVersion.createdAt,
      packageVersion.readme,
      packageVersion.changelog,
      versions,
      authors,
      depMap.keys.toList(),
      getPackageTags(packageVersion.pubspec),
      package.visibility,
      subscription,
    );
```

4. Add the customer routes:

```dart
  @Route.post('/webapi/subscriptions/<name>')
  Future<shelf.Response> requestSubscription(
    shelf.Request req,
    String name,
  ) async {
    final viewer = await _authenticateOperator(req);
    if (viewer == null || tokenStore == null) {
      return _unauthorized('not logged in');
    }
    if (viewer.role != 'client') {
      return _forbidden('only customers request access');
    }
    final package = await metaStore.queryPackage(name);
    if (package == null || package.visibility != 'catalog') {
      return _badRequest('package not exists', status: HttpStatus.notFound);
    }
    await tokenStore!.requestSubscription(
      userId: viewer.userId,
      packageName: name,
    );
    return _successMessage('access requested');
  }

  @Route.get('/webapi/subscriptions')
  Future<shelf.Response> mySubscriptions(shelf.Request req) async {
    final viewer = await _authenticateOperator(req);
    if (viewer == null || tokenStore == null) {
      return _unauthorized('not logged in');
    }
    final rows = await tokenStore!.listSubscriptions(userId: viewer.userId);
    return _okWithJson({
      'data': [for (final row in rows) row.toJson()],
    });
  }
```

5. Add the admin routes:

```dart
  @Route.post('/admin/users')
  Future<shelf.Response> createUser(shelf.Request req) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final body = await _jsonBody(req);
    final email = body['email']?.toString().trim().toLowerCase() ?? '';
    final password = body['password']?.toString() ?? '';
    final role = body['role']?.toString() ?? 'client';
    if (email.isEmpty || password.length < 8) {
      return _badRequest(
        'email and a password of at least 8 characters are required',
      );
    }
    if (await tokenStore!.findUserByEmail(email) != null) {
      return _badRequest('user already exists', status: HttpStatus.conflict);
    }
    try {
      final user = await tokenStore!.createUser(
        email: email,
        password: password,
        role: role,
      );
      return _okWithJson({'data': user.toJson()});
    } on ArgumentError catch (error) {
      return _badRequest('${error.message}');
    }
  }

  @Route.post('/admin/users/<id>/password')
  Future<shelf.Response> resetPassword(shelf.Request req, String id) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final userId = int.tryParse(id);
    if (userId == null) return _badRequest('invalid user id');
    final password = (await _jsonBody(req))['password']?.toString() ?? '';
    if (password.length < 8) {
      return _badRequest('password must be at least 8 characters');
    }
    final updated = await tokenStore!.setPassword(
      userId: userId,
      password: password,
    );
    if (!updated) {
      return _badRequest('user not found', status: HttpStatus.notFound);
    }
    return _successMessage('password reset');
  }

  @Route.get('/admin/subscriptions')
  Future<shelf.Response> listSubscriptions(shelf.Request req) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final status = req.requestedUri.queryParameters['status'];
    if (status != null && status != 'requested' && status != 'active') {
      return _badRequest('status must be requested or active');
    }
    final rows = await tokenStore!.listSubscriptions(status: status);
    return _okWithJson({
      'data': [for (final row in rows) row.toJson()],
    });
  }

  @Route.put('/admin/subscriptions/<userId>/<name>')
  Future<shelf.Response> grantSubscription(
    shelf.Request req,
    String userId,
    String name,
  ) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final id = int.tryParse(userId);
    if (id == null) return _badRequest('invalid user id');
    final package = await metaStore.queryPackage(name);
    if (package == null || package.visibility != 'catalog') {
      return _badRequest('package is not in the catalog');
    }

    final expiresRaw = (await _jsonBody(req))['expires_at']?.toString();
    DateTime? expiresAt;
    if (expiresRaw != null && expiresRaw.isNotEmpty) {
      expiresAt = DateTime.tryParse(expiresRaw)?.toUtc();
      if (expiresAt == null) {
        return _badRequest('invalid expires_at (ISO-8601 expected)');
      }
    }

    final granted = await tokenStore!.grantSubscription(
      userId: id,
      packageName: name,
      expiresAt: expiresAt,
    );
    if (!granted) {
      return _badRequest('customer not found', status: HttpStatus.notFound);
    }
    return _successMessage('subscription active');
  }

  @Route.delete('/admin/subscriptions/<userId>/<name>')
  Future<shelf.Response> deleteSubscription(
    shelf.Request req,
    String userId,
    String name,
  ) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final id = int.tryParse(userId);
    if (id == null) return _badRequest('invalid user id');
    final deleted = await tokenStore!.deleteSubscription(
      userId: id,
      packageName: name,
    );
    if (!deleted) {
      return _badRequest('subscription not found', status: HttpStatus.notFound);
    }
    return _successMessage('subscription removed');
  }

  @Route.put('/admin/packages/<name>/visibility')
  Future<shelf.Response> setVisibility(shelf.Request req, String name) async {
    final denied = await _adminGuard(req);
    if (denied != null) return denied;
    final visibility = (await _jsonBody(req))['visibility']?.toString();
    if (!packageVisibilities.contains(visibility)) {
      return _badRequest('visibility must be internal, dependency or catalog');
    }
    final updated = await metaStore.setVisibility(name, visibility!);
    if (!updated) {
      return _badRequest('package not exists', status: HttpStatus.notFound);
    }
    return _successMessage('visibility updated');
  }
```

6. Regenerate the router: `cd aviary_server && fvm dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 6: First-admin bootstrap (`aviary_server/bin/aviary.dart`)**

Replace the `final app = aviary.App(` block's preceding lines so the token store is created once and bootstrapped:

```dart
  final tokenStore = aviary.PostgreSqlTokenStore(db);
  final adminEmail = Platform.environment['ADMIN_EMAIL']?.trim() ?? '';
  final adminPassword = Platform.environment['ADMIN_PASSWORD'] ?? '';
  if (adminEmail.isNotEmpty && adminPassword.isNotEmpty) {
    final created = await tokenStore.bootstrapAdmin(
      email: adminEmail,
      password: adminPassword,
    );
    if (created) print('Created first admin $adminEmail');
  }
```

and pass `tokenStore: tokenStore,` to `aviary.App(...)` instead of constructing a second store.

- [ ] **Step 7: Run all server tests**

Run: `cd aviary_server && fvm dart test`
Expected: all pass.

- [ ] **Step 8: Analyze, format, commit**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart run melos analyze
fvm dart format .
git add aviary_server
git commit -m "feat: add SDK catalog, access requests, admin user and subscription APIs"
```

---

### Task 7: Web — login required, catalog badges, package page (direction A)

**Files:**
- Modify: `aviary_web/pubspec.yaml` (add `flutter_markdown_plus`)
- Modify: `aviary_web/lib/src/core/network/api_client.dart`
- Modify: `aviary_web/lib/src/core/auth/auth_session.dart`
- Modify: `aviary_web/lib/src/app/app_router.dart`
- Modify: `aviary_web/lib/src/features/admin/presentation/pages/login_page.dart`
- Modify: `aviary_web/lib/src/features/packages/data/packages_repository.dart`
- Modify (rewrite): `aviary_web/lib/src/features/packages/presentation/bloc/package_detail_cubit.dart`
- Modify (rewrite): `aviary_web/lib/src/features/packages/presentation/pages/package_detail_page.dart`
- Modify: `aviary_web/lib/src/features/packages/presentation/pages/package_list_page.dart`
- Create: `aviary_web/lib/src/shared/widgets/status_badges.dart`, `aviary_web/lib/src/shared/widgets/code_block.dart`, `aviary_web/lib/src/features/packages/presentation/widgets/install_panel.dart`
- Test: `aviary_web/test/src/features/packages/presentation/bloc/package_detail_cubit_test.dart`

**Interfaces:**
- Consumes: Task 6 HTTP API and `aviary_api` models (`ListApiPackage.visibility/subscription`, `WebapiDetailView.visibility/subscription`).
- Produces: `ApiClient.put(path, body:)`, `ApiClient.delete(path)`; `AuthSession.isClient`; `PackagesRepository.requestAccess(name)`, `.setVisibility(name, visibility)`; `PackageDetailCubit.requestAccess()`, `.setVisibility(v)`; `PackageDetailLoaded(data, {busy, actionError})`; widgets `SubscriptionBadge(status)`, `VisibilityChip(visibility)`, `Pill`, `CodeBlock(code)` (used by Task 8).

- [ ] **Step 1: Add the markdown dependency**

Run: `cd aviary_web && fvm flutter pub add flutter_markdown_plus`

- [ ] **Step 2: Write the failing cubit test**

Create `aviary_web/test/src/features/packages/presentation/bloc/package_detail_cubit_test.dart`:

```dart
import 'package:aviary_api/models.dart';
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/features/packages/data/packages_repository.dart';
import 'package:aviary_web/src/features/packages/presentation/bloc/package_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

WebapiDetailView _detail(String subscription) => WebapiDetailView(
  'sdk_pay',
  '1.0.0',
  'Payments',
  '',
  const [],
  DateTime.utc(2026),
  '# sdk_pay',
  null,
  [DetailViewVersion('1.0.0', DateTime.utc(2026))],
  const [],
  const [],
  const ['flutter'],
  'catalog',
  subscription,
);

class _FakeRepository extends PackagesRepository {
  _FakeRepository({this.failRequest = false}) : super(ApiClient());

  final bool failRequest;
  String subscription = 'none';
  final requested = <String>[];

  @override
  Future<WebapiDetailView> fetchPackage(String name, String version) async =>
      _detail(subscription);

  @override
  Future<void> requestAccess(String name) async {
    if (failRequest) throw 'server said no';
    requested.add(name);
    subscription = 'requested';
  }
}

void main() {
  test('requestAccess asks the server and shows the request as pending', () async {
    final repository = _FakeRepository();
    final cubit = PackageDetailCubit(repository);
    addTearDown(cubit.close);

    await cubit.load(name: 'sdk_pay', version: 'latest');
    expect((cubit.state as PackageDetailLoaded).data.subscription, 'none');

    await cubit.requestAccess();

    expect(repository.requested, ['sdk_pay']);
    final state = cubit.state as PackageDetailLoaded;
    expect(state.data.subscription, 'requested');
    expect(state.busy, isFalse);
    expect(state.actionError, isNull);
  });

  test('requestAccess keeps the page and reports a failure', () async {
    final cubit = PackageDetailCubit(_FakeRepository(failRequest: true));
    addTearDown(cubit.close);

    await cubit.load(name: 'sdk_pay', version: 'latest');
    await cubit.requestAccess();

    final state = cubit.state as PackageDetailLoaded;
    expect(state.data.subscription, 'none');
    expect(state.actionError, 'server said no');
  });
}
```

Run: `cd aviary_web && fvm flutter test test/src/features/packages/presentation/bloc/package_detail_cubit_test.dart`
Expected: FAIL (compile errors: `requestAccess`, `busy`, `actionError` undefined).

- [ ] **Step 3: Data layer**

`aviary_web/lib/src/core/network/api_client.dart` — add after `post`:

```dart
  Future<Map<String, dynamic>> put(
    String path, {
    required Map<String, dynamic> body,
  }) async {
    final response = await _client.put(
      _resolveUri(path),
      headers: {'content-type': 'application/json'},
      body: json.encode(body),
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final response = await _client.delete(_resolveUri(path));
    return _decodeResponse(response);
  }
```

`aviary_web/lib/src/core/auth/auth_session.dart` — add next to `isAdmin`:

```dart
  bool get isClient => _userRole == 'client';
```

`aviary_web/lib/src/features/packages/data/packages_repository.dart` — add:

```dart
  Future<void> requestAccess(String name) async {
    await _apiClient.post(
      '/webapi/subscriptions/${Uri.encodeComponent(name)}',
      body: const {},
    );
  }

  Future<void> setVisibility(String name, String visibility) async {
    await _apiClient.put(
      '/admin/packages/${Uri.encodeComponent(name)}/visibility',
      body: {'visibility': visibility},
    );
  }
```

- [ ] **Step 4: Cubit (`package_detail_cubit.dart`, full rewrite)**

```dart
import 'package:aviary_api/models.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/packages_repository.dart';

sealed class PackageDetailState {
  const PackageDetailState();
}

class PackageDetailLoading extends PackageDetailState {
  const PackageDetailLoading();
}

class PackageDetailLoaded extends PackageDetailState {
  const PackageDetailLoaded(this.data, {this.busy = false, this.actionError});

  final WebapiDetailView data;
  final bool busy;
  final String? actionError;
}

class PackageDetailError extends PackageDetailState {
  const PackageDetailError(this.message);

  final String message;
}

class PackageDetailCubit extends Cubit<PackageDetailState> {
  PackageDetailCubit(this._packagesRepository)
    : super(const PackageDetailLoading());

  final PackagesRepository _packagesRepository;

  Future<void> load({required String name, required String version}) async {
    emit(const PackageDetailLoading());
    try {
      emit(
        PackageDetailLoaded(
          await _packagesRepository.fetchPackage(name, version),
        ),
      );
    } catch (error) {
      emit(PackageDetailError(error.toString()));
    }
  }

  Future<void> requestAccess() =>
      _act((data) => _packagesRepository.requestAccess(data.name));

  Future<void> setVisibility(String visibility) =>
      _act((data) => _packagesRepository.setVisibility(data.name, visibility));

  /// Runs [action] on the loaded package, then refreshes it in place.
  Future<void> _act(Future<void> Function(WebapiDetailView data) action) async {
    final current = state;
    if (current is! PackageDetailLoaded || current.busy) return;
    emit(PackageDetailLoaded(current.data, busy: true));
    try {
      await action(current.data);
      emit(
        PackageDetailLoaded(
          await _packagesRepository.fetchPackage(
            current.data.name,
            current.data.version,
          ),
        ),
      );
    } catch (error) {
      emit(PackageDetailLoaded(current.data, actionError: error.toString()));
    }
  }
}
```

Run the cubit test again. Expected: PASS.

- [ ] **Step 5: Shared widgets**

Create `aviary_web/lib/src/shared/widgets/status_badges.dart`:

```dart
import 'package:flutter/material.dart';

/// What a customer sees: active | requested | expired | none.
class SubscriptionBadge extends StatelessWidget {
  const SubscriptionBadge(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground) = switch (status) {
      'active' => ('Subscribed', const Color(0xFFDCFCE7), const Color(0xFF166534)),
      'requested' => ('Requested', const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      'expired' => ('Expired', const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
      _ => ('Not subscribed', const Color(0xFFF3F4F6), const Color(0xFF4B5563)),
    };
    return Pill(label: label, background: background, foreground: foreground);
  }
}

/// What staff see: internal | dependency | catalog.
class VisibilityChip extends StatelessWidget {
  const VisibilityChip(this.visibility, {super.key});

  final String visibility;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground) = switch (visibility) {
      'catalog' => ('Catalog', const Color(0xFFDCFCE7), const Color(0xFF166534)),
      'dependency' => ('Dependency', const Color(0xFFE0F2FE), const Color(0xFF075985)),
      _ => ('Internal', const Color(0xFFF3F4F6), const Color(0xFF4B5563)),
    };
    return Pill(label: label, background: background, foreground: foreground);
  }
}

class Pill extends StatelessWidget {
  const Pill({
    required this.label,
    required this.background,
    required this.foreground,
    super.key,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
```

Create `aviary_web/lib/src/shared/widgets/code_block.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Dark, selectable code with a copy button.
class CodeBlock extends StatelessWidget {
  const CodeBlock(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                color: Color(0xFFE2E8F0),
                height: 1.5,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(
              Icons.copy_rounded,
              size: 18,
              color: Color(0xFF94A3B8),
            ),
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
          ),
        ],
      ),
    );
  }
}
```

Create `aviary_web/lib/src/features/packages/presentation/widgets/install_panel.dart`:

```dart
import 'package:flutter/material.dart';

import '../../../../shared/widgets/code_block.dart';

/// Install instructions, or a locked panel until the customer is subscribed.
class InstallPanel extends StatelessWidget {
  const InstallPanel({
    required this.name,
    required this.version,
    required this.unlocked,
    super.key,
  });

  final String name;
  final String version;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    if (!unlocked) {
      final scheme = Theme.of(context).colorScheme;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: const Column(
          children: [
            Icon(Icons.lock_outline_rounded),
            SizedBox(height: 8),
            Text(
              'Install instructions unlock after approval',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 4),
            Text(
              'Request access and your account manager will review it. '
              'You can still read the docs.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final host = Uri.base.origin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Add to pubspec.yaml',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        CodeBlock(
          'dependencies:\n  $name:\n    hosted: $host\n    version: ^$version',
        ),
        const SizedBox(height: 16),
        const Text(
          'First time on this machine?',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        CodeBlock('dart pub token add $host'),
        const SizedBox(height: 4),
        const Text('Paste your token from the Dashboard when asked.'),
      ],
    );
  }
}
```

- [ ] **Step 6: Package page (`package_detail_page.dart`, full rewrite)**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/fade_slide_in.dart';
import '../../../../shared/widgets/status_badges.dart';
import '../../data/packages_repository.dart';
import '../bloc/package_detail_cubit.dart';
import '../widgets/install_panel.dart';

class PackageDetailPage extends StatelessWidget {
  const PackageDetailPage({
    required this.authSession,
    required this.packagesRepository,
    required this.name,
    required this.version,
    super.key,
  });

  final AuthSession authSession;
  final PackagesRepository packagesRepository;
  final String name;
  final String version;

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      key: ValueKey('detail-$name-$version'),
      create: (_) =>
          PackageDetailCubit(packagesRepository)
            ..load(name: name, version: version),
      child: AppScaffold(
        authSession: authSession,
        searchQuery: null,
        onSearch: (value) => _search(context, value),
        body: BlocBuilder<PackageDetailCubit, PackageDetailState>(
          builder: (context, state) {
            final content = switch (state) {
              PackageDetailError(:final message) => Center(
                child: Text(message),
              ),
              PackageDetailLoaded loaded => _LoadedDetail(
                state: loaded,
                authSession: authSession,
              ),
              PackageDetailLoading() => const Center(
                child: CircularProgressIndicator(),
              ),
            };
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(
                key: ValueKey(state.runtimeType),
                child: content,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LoadedDetail extends StatefulWidget {
  const _LoadedDetail({required this.state, required this.authSession});

  final PackageDetailLoaded state;
  final AuthSession authSession;

  @override
  State<_LoadedDetail> createState() => _LoadedDetailState();
}

class _LoadedDetailState extends State<_LoadedDetail> {
  static const _tabs = ['Readme', 'Install', 'Changelog', 'Versions'];
  var _tab = 0;

  @override
  Widget build(BuildContext context) {
    final package = widget.state.data;
    final cubit = context.read<PackageDetailCubit>();
    final theme = Theme.of(context);
    final isClient = widget.authSession.isClient;
    final isAdmin = widget.authSession.isAdmin;
    final subscription = package.subscription ?? 'none';
    final canRequest =
        isClient && (subscription == 'none' || subscription == 'expired');
    final unlocked = !isClient || subscription == 'active';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            FadeSlideIn(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${package.name} ${package.version}',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                          if (isClient)
                            SubscriptionBadge(subscription)
                          else
                            VisibilityChip(package.visibility ?? 'internal'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(package.description),
                      const SizedBox(height: 4),
                      Text(
                        'Published ${package.createdAt.toLocal().toIso8601String().split('T').first}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (canRequest) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: widget.state.busy
                              ? null
                              : cubit.requestAccess,
                          icon: const Icon(Icons.shopping_bag_outlined),
                          label: const Text('Request access'),
                        ),
                      ],
                      if (isAdmin) ...[
                        const SizedBox(height: 12),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'internal',
                              label: Text('Internal'),
                            ),
                            ButtonSegment(
                              value: 'dependency',
                              label: Text('Dependency'),
                            ),
                            ButtonSegment(
                              value: 'catalog',
                              label: Text('Catalog'),
                            ),
                          ],
                          selected: {package.visibility ?? 'internal'},
                          onSelectionChanged: widget.state.busy
                              ? null
                              : (selection) =>
                                    cubit.setVisibility(selection.single),
                        ),
                      ],
                      if (widget.state.actionError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          widget.state.actionError!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DefaultTabController(
                    length: _tabs.length,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      onTap: (index) => setState(() => _tab = index),
                      tabs: [for (final tab in _tabs) Tab(text: tab)],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: switch (_tab) {
                      0 => MarkdownBody(
                        data: package.readme ?? '_No README._',
                        selectable: true,
                      ),
                      1 => InstallPanel(
                        name: package.name,
                        version: package.version,
                        unlocked: unlocked,
                      ),
                      2 => MarkdownBody(
                        data: package.changelog ?? '_No changelog._',
                        selectable: true,
                      ),
                      _ => Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in package.versions)
                            ActionChip(
                              label: Text(item.version),
                              onPressed: () => context.go(
                                '/packages/${Uri.encodeComponent(package.name)}/versions/${Uri.encodeComponent(item.version)}',
                              ),
                            ),
                        ],
                      ),
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 7: Catalog list badges (`package_list_page.dart`)**

1. Add the import `import '../../../../shared/widgets/status_badges.dart';`.
2. Change the heading text expression to:

```dart
                          searchQuery == null || searchQuery!.isEmpty
                              ? (authSession.isClient
                                    ? 'SDK catalog'
                                    : l10n.privatePackages)
                              : l10n.searchResultsFor(searchQuery!),
```

3. In each package card's `Row`, directly after the `const SizedBox(width: 10),` that follows the `Expanded` column, insert:

```dart
                                          if (authSession.isClient)
                                            SubscriptionBadge(
                                              package.subscription ?? 'none',
                                            )
                                          else
                                            VisibilityChip(
                                              package.visibility ?? 'internal',
                                            ),
                                          const SizedBox(width: 8),
```

- [ ] **Step 8: Every page needs a login; land on the catalog**

In `aviary_web/lib/src/app/app_router.dart`, replace the `redirect:` callback with:

```dart
    redirect: (context, state) {
      final isLoginPath = state.uri.path == '/login';
      final loggedIn = dependencies.authSession.isLoggedIn;
      if (!loggedIn && !isLoginPath) {
        return LoginRoute(from: state.uri.toString()).location;
      }
      if (loggedIn && isLoginPath) return const PackagesRoute().location;
      return null;
    },
```

In `login_page.dart` change `context.go(from ?? '/dashboard');` to `context.go(from ?? '/packages');`.

- [ ] **Step 9: Verify, format, commit**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master/aviary_web
fvm flutter analyze
fvm flutter test
cd .. && fvm dart format .
git add aviary_web
git commit -m "feat: show subscription status, request access and install steps in the web catalog"
```
Expected: analyze clean, all web tests pass.

---

### Task 8: Web — dashboard per role and Aviary header

**Files:**
- Modify: `aviary_web/lib/src/features/admin/data/admin_models.dart`
- Modify: `aviary_web/lib/src/features/admin/data/admin_repository.dart`
- Modify (rewrite): `aviary_web/lib/src/features/admin/presentation/bloc/admin_tokens_cubit.dart`
- Modify (rewrite): `aviary_web/lib/src/features/admin/presentation/pages/admin_tokens_page.dart`
- Create: `aviary_web/lib/src/features/admin/presentation/widgets/tokens_panel.dart`, `client_token_section.dart`, `users_tab.dart`, `subscriptions_tab.dart`
- Modify: `aviary_web/lib/src/shared/widgets/top_header.dart`, `aviary_web/lib/src/app/aviary_app.dart`
- Test: `aviary_web/test/src/features/admin/presentation/bloc/admin_tokens_cubit_test.dart`

**Interfaces:**
- Consumes: Task 6 routes; Task 7 `ApiClient.put/delete`, `AuthSession.isClient`, `SubscriptionBadge`, `CodeBlock`.
- Produces: `SubscriptionEntry`; `AdminRepository.createUser/resetPassword/listSubscriptions/mySubscriptions/grantSubscription/deleteSubscription`; `AdminTokensCubit({adminRepository, role})` with `rotateClientToken()`, `createUser()`, `resetPassword()`, `grantSubscription()`, `removeSubscription()`.

- [ ] **Step 1: Write the failing cubit test**

Create `aviary_web/test/src/features/admin/presentation/bloc/admin_tokens_cubit_test.dart`:

```dart
import 'package:aviary_web/src/core/network/api_client.dart';
import 'package:aviary_web/src/features/admin/data/admin_models.dart';
import 'package:aviary_web/src/features/admin/data/admin_repository.dart';
import 'package:aviary_web/src/features/admin/presentation/bloc/admin_tokens_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository() : super(ApiClient());

  final calls = <String>[];

  @override
  Future<List<AdminToken>> listTokens({bool includeAll = false}) async {
    calls.add('tokens');
    return const [];
  }

  @override
  Future<List<AdminUser>> listUsers() async {
    calls.add('users');
    return const [];
  }

  @override
  Future<List<DownloadLog>> listDownloads({
    bool includeAll = false,
    int limit = 100,
  }) async {
    calls.add('downloads');
    return const [];
  }

  @override
  Future<List<SubscriptionEntry>> listSubscriptions({String? status}) async {
    calls.add('all-subscriptions');
    return const [];
  }

  @override
  Future<List<SubscriptionEntry>> mySubscriptions() async {
    calls.add('my-subscriptions');
    return const [];
  }

  @override
  Future<String> createToken({
    required String name,
    int? expiryDays,
    bool canDownload = true,
    bool canPublish = false,
  }) async {
    calls.add('create:$name:$canPublish');
    return 'tok_new';
  }
}

void main() {
  test('a client loads only its own tokens and subscriptions', () async {
    final repository = _FakeAdminRepository();
    final cubit = AdminTokensCubit(adminRepository: repository, role: 'client');
    addTearDown(cubit.close);

    await cubit.load();

    expect(repository.calls, ['tokens', 'my-subscriptions']);
  });

  test('an admin loads users, downloads and every subscription', () async {
    final repository = _FakeAdminRepository();
    final cubit = AdminTokensCubit(adminRepository: repository, role: 'admin');
    addTearDown(cubit.close);

    await cubit.load();

    expect(
      repository.calls,
      containsAll(['tokens', 'users', 'downloads', 'all-subscriptions']),
    );
  });

  test('rotating a client token shows the new token once', () async {
    final repository = _FakeAdminRepository();
    final cubit = AdminTokensCubit(adminRepository: repository, role: 'client');
    addTearDown(cubit.close);

    await cubit.rotateClientToken();

    expect(repository.calls, contains('create:default:false'));
    expect(cubit.state.createdToken, 'tok_new');
  });

  test('admins never request publish rights', () async {
    final repository = _FakeAdminRepository();
    final cubit = AdminTokensCubit(adminRepository: repository, role: 'admin');
    addTearDown(cubit.close);

    cubit
      ..setTokenName('ops')
      ..setCanPublish(true);
    await cubit.createToken();

    expect(repository.calls, contains('create:ops:false'));
  });
}
```

Run: `cd aviary_web && fvm flutter test test/src/features/admin/presentation/bloc/admin_tokens_cubit_test.dart`
Expected: FAIL (compile errors).

- [ ] **Step 2: Model and repository**

Append to `admin_models.dart`:

```dart
class SubscriptionEntry {
  SubscriptionEntry({
    required this.userId,
    required this.email,
    required this.packageName,
    required this.status,
    required this.expiresAt,
  });

  final int userId;
  final String email;
  final String packageName;

  /// requested | active | expired
  final String status;
  final String? expiresAt;

  factory SubscriptionEntry.fromJson(Map<String, dynamic> json) {
    return SubscriptionEntry(
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      email: '${json['email'] ?? ''}',
      packageName: '${json['package'] ?? ''}',
      status: '${json['status'] ?? ''}',
      expiresAt: json['expires_at']?.toString(),
    );
  }
}
```

Add to `AdminRepository`:

```dart
  Future<void> createUser({
    required String email,
    required String password,
    required String role,
  }) async {
    await _apiClient.post(
      '/admin/users',
      body: {'email': email, 'password': password, 'role': role},
    );
  }

  Future<void> resetPassword({
    required int userId,
    required String password,
  }) async {
    await _apiClient.post(
      '/admin/users/$userId/password',
      body: {'password': password},
    );
  }

  Future<List<SubscriptionEntry>> listSubscriptions({String? status}) async {
    final response = await _apiClient.get(
      '/admin/subscriptions',
      queryParameters: {'status': ?status},
    );
    return _subscriptions(response);
  }

  Future<List<SubscriptionEntry>> mySubscriptions() async =>
      _subscriptions(await _apiClient.get('/webapi/subscriptions'));

  Future<void> grantSubscription({
    required int userId,
    required String packageName,
    DateTime? expiresAt,
  }) async {
    await _apiClient.put(
      '/admin/subscriptions/$userId/${Uri.encodeComponent(packageName)}',
      body: {'expires_at': expiresAt?.toUtc().toIso8601String()},
    );
  }

  Future<void> deleteSubscription({
    required int userId,
    required String packageName,
  }) async {
    await _apiClient.delete(
      '/admin/subscriptions/$userId/${Uri.encodeComponent(packageName)}',
    );
  }

  List<SubscriptionEntry> _subscriptions(Map<String, dynamic> response) =>
      (response['data'] as List)
          .cast<Map<String, dynamic>>()
          .map(SubscriptionEntry.fromJson)
          .toList(growable: false);
```

(`{'status': ?status}` is a Dart 3.8+ null-aware map entry: the key is omitted when `status` is null.)

- [ ] **Step 3: Cubit (`admin_tokens_cubit.dart`, full rewrite)**

```dart
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/admin_models.dart';
import '../../data/admin_repository.dart';

class AdminTokensState {
  const AdminTokensState({
    this.loading = false,
    this.includeAll = false,
    this.errorMessage,
    this.notice,
    this.tokenName = '',
    this.expiryDays = '',
    this.canDownload = true,
    this.canPublish = false,
    this.createdToken,
    this.tokens = const [],
    this.users = const [],
    this.downloads = const [],
    this.subscriptions = const [],
  });

  final bool loading;
  final bool includeAll;
  final String? errorMessage;
  final String? notice;
  final String tokenName;
  final String expiryDays;
  final bool canDownload;
  final bool canPublish;
  final String? createdToken;
  final List<AdminToken> tokens;
  final List<AdminUser> users;
  final List<DownloadLog> downloads;
  final List<SubscriptionEntry> subscriptions;

  AdminTokensState copyWith({
    bool? loading,
    bool? includeAll,
    String? errorMessage,
    String? notice,
    bool clearFeedback = false,
    String? tokenName,
    String? expiryDays,
    bool? canDownload,
    bool? canPublish,
    String? createdToken,
    bool clearCreatedToken = false,
    List<AdminToken>? tokens,
    List<AdminUser>? users,
    List<DownloadLog>? downloads,
    List<SubscriptionEntry>? subscriptions,
  }) {
    return AdminTokensState(
      loading: loading ?? this.loading,
      includeAll: includeAll ?? this.includeAll,
      errorMessage: clearFeedback ? null : (errorMessage ?? this.errorMessage),
      notice: clearFeedback ? null : (notice ?? this.notice),
      tokenName: tokenName ?? this.tokenName,
      expiryDays: expiryDays ?? this.expiryDays,
      canDownload: canDownload ?? this.canDownload,
      canPublish: canPublish ?? this.canPublish,
      createdToken: clearCreatedToken
          ? null
          : (createdToken ?? this.createdToken),
      tokens: tokens ?? this.tokens,
      users: users ?? this.users,
      downloads: downloads ?? this.downloads,
      subscriptions: subscriptions ?? this.subscriptions,
    );
  }
}

class AdminTokensCubit extends Cubit<AdminTokensState> {
  AdminTokensCubit({
    required AdminRepository adminRepository,
    required this.role,
  }) : _adminRepository = adminRepository,
       super(const AdminTokensState());

  final AdminRepository _adminRepository;
  final String role;

  bool get isAdmin => role == 'admin';
  bool get isClient => role == 'client';

  void setIncludeAll(bool value) => emit(state.copyWith(includeAll: value));

  void setTokenName(String value) =>
      emit(state.copyWith(tokenName: value, clearFeedback: true));

  void setExpiryDays(String value) =>
      emit(state.copyWith(expiryDays: value, clearFeedback: true));

  void setCanDownload(bool value) =>
      emit(state.copyWith(canDownload: value, clearFeedback: true));

  void setCanPublish(bool value) =>
      emit(state.copyWith(canPublish: value, clearFeedback: true));

  void clearCreatedToken() => emit(state.copyWith(clearCreatedToken: true));

  Future<void> load() async {
    emit(state.copyWith(loading: true, clearFeedback: true));
    try {
      final tokens = await _adminRepository.listTokens(
        includeAll: isAdmin && state.includeAll,
      );
      final users = isAdmin
          ? await _adminRepository.listUsers()
          : const <AdminUser>[];
      final downloads = isAdmin
          ? await _adminRepository.listDownloads(includeAll: state.includeAll)
          : const <DownloadLog>[];
      final subscriptions = isAdmin
          ? await _adminRepository.listSubscriptions()
          : isClient
          ? await _adminRepository.mySubscriptions()
          : const <SubscriptionEntry>[];
      emit(
        state.copyWith(
          loading: false,
          tokens: tokens,
          users: users,
          downloads: downloads,
          subscriptions: subscriptions,
        ),
      );
    } catch (error) {
      emit(state.copyWith(loading: false, errorMessage: error.toString()));
    }
  }

  Future<void> createToken() async {
    final name = state.tokenName.trim();
    if (name.isEmpty) {
      emit(state.copyWith(errorMessage: 'Token name is required'));
      return;
    }
    final canPublish = role == 'developer' && state.canPublish;
    if (!state.canDownload && !canPublish) {
      emit(state.copyWith(errorMessage: 'Select at least one permission'));
      return;
    }
    final daysRaw = state.expiryDays.trim();
    int? expiryDays;
    if (daysRaw.isNotEmpty) {
      expiryDays = int.tryParse(daysRaw);
      if (expiryDays == null || expiryDays < 1 || expiryDays > 3650) {
        emit(state.copyWith(errorMessage: 'Expiry days must be 1-3650'));
        return;
      }
    }
    await _run(() async {
      final token = await _adminRepository.createToken(
        name: name,
        expiryDays: expiryDays,
        canDownload: state.canDownload,
        canPublish: canPublish,
      );
      emit(
        state.copyWith(
          createdToken: token,
          tokenName: '',
          expiryDays: '',
          canDownload: true,
          canPublish: false,
        ),
      );
    }, notice: 'Token created');
  }

  /// Customers hold one token; the server revokes the old one.
  Future<void> rotateClientToken() => _run(() async {
    final token = await _adminRepository.createToken(name: 'default');
    emit(state.copyWith(createdToken: token));
  }, notice: 'New token generated. The old one no longer works.');

  Future<void> revokeTokenById(int tokenId) => _run(
    () => _adminRepository.revokeToken(tokenId: '$tokenId'),
    notice: 'Token revoked',
  );

  Future<void> disableUserById(int userId) => _run(
    () => _adminRepository.disableUser(userId: '$userId'),
    notice: 'User disabled',
  );

  Future<void> createUser({
    required String email,
    required String password,
    required String role,
  }) => _run(
    () => _adminRepository.createUser(
      email: email,
      password: password,
      role: role,
    ),
    notice: 'User created: $email',
  );

  Future<void> resetPassword({required int userId, required String password}) =>
      _run(
        () => _adminRepository.resetPassword(
          userId: userId,
          password: password,
        ),
        notice: 'Password reset',
      );

  Future<void> grantSubscription({
    required int userId,
    required String packageName,
    DateTime? expiresAt,
  }) => _run(
    () => _adminRepository.grantSubscription(
      userId: userId,
      packageName: packageName,
      expiresAt: expiresAt,
    ),
    notice: 'Access granted: $packageName',
  );

  Future<void> removeSubscription({
    required int userId,
    required String packageName,
  }) => _run(
    () => _adminRepository.deleteSubscription(
      userId: userId,
      packageName: packageName,
    ),
    notice: 'Subscription removed: $packageName',
  );

  /// Shows progress, runs [action], reloads, then shows [notice].
  Future<void> _run(
    Future<void> Function() action, {
    required String notice,
  }) async {
    emit(state.copyWith(loading: true, clearFeedback: true));
    try {
      await action();
      await load();
      emit(state.copyWith(notice: notice));
    } catch (error) {
      emit(state.copyWith(loading: false, errorMessage: error.toString()));
    }
  }
}
```

Run the cubit test. Expected: PASS.

- [ ] **Step 4: Widgets**

Create `aviary_web/lib/src/features/admin/presentation/widgets/tokens_panel.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/admin_tokens_cubit.dart';

/// Create and list tokens (developers and admins).
class TokensPanel extends StatelessWidget {
  const TokensPanel({required this.state, required this.canPublish, super.key});

  final AdminTokensState state;
  final bool canPublish;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AdminTokensCubit>();
    final titleStyle = Theme.of(context).textTheme.titleLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Create token',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: cubit.setTokenName,
                  decoration: const InputDecoration(labelText: 'Token name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  keyboardType: TextInputType.number,
                  onChanged: cubit.setExpiryDays,
                  decoration: const InputDecoration(
                    labelText: 'Expiry (days, optional)',
                  ),
                ),
                if (canPublish)
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          value: state.canDownload,
                          onChanged: (value) =>
                              cubit.setCanDownload(value ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Download'),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          value: state.canPublish,
                          onChanged: (value) =>
                              cubit.setCanPublish(value ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Publish'),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: state.loading ? null : cubit.createToken,
                  child: const Text('Create token'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Tokens (${state.tokens.length})', style: titleStyle),
        const SizedBox(height: 8),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Name')),
                DataColumn(label: Text('Owner')),
                DataColumn(label: Text('Expires')),
                DataColumn(label: Text('Permissions')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final token in state.tokens)
                  DataRow(
                    cells: [
                      DataCell(Text(token.name)),
                      DataCell(Text(token.ownerName)),
                      DataCell(Text(token.expiresAt?.split('T').first ?? 'Never')),
                      DataCell(
                        Text(
                          [
                            if (token.canDownload) 'download',
                            if (token.canPublish) 'publish',
                          ].join(', '),
                        ),
                      ),
                      DataCell(Text(token.revoked ? 'revoked' : 'active')),
                      DataCell(
                        TextButton(
                          onPressed: state.loading || token.revoked
                              ? null
                              : () => cubit.revokeTokenById(token.id),
                          child: const Text('Revoke'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (state.downloads.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Downloads (${state.downloads.length})', style: titleStyle),
          const SizedBox(height: 8),
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Token')),
                  DataColumn(label: Text('Package')),
                  DataColumn(label: Text('Version')),
                  DataColumn(label: Text('Time')),
                  DataColumn(label: Text('IP')),
                ],
                rows: [
                  for (final download in state.downloads)
                    DataRow(
                      cells: [
                        DataCell(Text(download.token)),
                        DataCell(Text(download.packageName)),
                        DataCell(Text(download.version)),
                        DataCell(Text(download.timestamp)),
                        DataCell(Text(download.ipAddress ?? '')),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
```

Create `aviary_web/lib/src/features/admin/presentation/widgets/client_token_section.dart`:

```dart
import 'package:flutter/material.dart';

import '../../../../shared/widgets/code_block.dart';
import '../../data/admin_models.dart';

/// A customer's single access token: generate, rotate, set up machines.
class ClientTokenSection extends StatelessWidget {
  const ClientTokenSection({
    required this.tokens,
    required this.loading,
    required this.onRotate,
    super.key,
  });

  final List<AdminToken> tokens;
  final bool loading;
  final VoidCallback onRotate;

  Future<void> _confirmRotate(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rotate token?'),
        content: const Text(
          'Every machine and CI job using the current token stops working '
          'until it is updated with the new one.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Rotate'),
          ),
        ],
      ),
    );
    if (confirmed == true) onRotate();
  }

  @override
  Widget build(BuildContext context) {
    final live = tokens.where((token) => !token.revoked).firstOrNull;
    final host = Uri.base.origin;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Access token', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'One token for your whole team. Rotating it disconnects every '
              'machine using the old one.',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: live == null
                      ? const Text('No token yet.')
                      : Text(
                          '${live.token}   ·   last used ${live.lastUsedAt?.split('T').first ?? 'never'}',
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                ),
                FilledButton(
                  onPressed: loading
                      ? null
                      : live == null
                      ? onRotate
                      : () => _confirmRotate(context),
                  child: Text(live == null ? 'Generate token' : 'Rotate token'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              'Set up a machine',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            CodeBlock('dart pub token add $host'),
            const SizedBox(height: 12),
            const Text('CI: store the token as a secret named PUB_TOKEN, then'),
            const SizedBox(height: 8),
            CodeBlock('dart pub token add $host --env-var PUB_TOKEN'),
          ],
        ),
      ),
    );
  }
}
```

Create `aviary_web/lib/src/features/admin/presentation/widgets/users_tab.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/admin_models.dart';
import '../bloc/admin_tokens_cubit.dart';

class UsersTab extends StatefulWidget {
  const UsersTab({required this.state, super.key});

  final AdminTokensState state;

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _role = 'client';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    await context.read<AdminTokensCubit>().createUser(
      email: _email.text.trim(),
      password: _password.text,
      role: _role,
    );
    _email.clear();
    _password.clear();
  }

  Future<void> _resetPassword(AdminUser user) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _PasswordDialog(email: user.email),
    );
    if (password == null || password.isEmpty || !mounted) return;
    await context.read<AdminTokensCubit>().resetPassword(
      userId: user.id,
      password: password,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cubit = context.read<AdminTokensCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add a user',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _email,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: TextField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Temporary password (8+ chars)',
                        ),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _role,
                      items: const [
                        DropdownMenuItem(
                          value: 'client',
                          child: Text('Customer'),
                        ),
                        DropdownMenuItem(
                          value: 'developer',
                          child: Text('Developer'),
                        ),
                        DropdownMenuItem(value: 'admin', child: Text('Admin')),
                      ],
                      onChanged: (value) =>
                          setState(() => _role = value ?? 'client'),
                    ),
                    FilledButton(
                      onPressed: state.loading ? null : _create,
                      child: const Text('Create user'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Users (${state.users.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Email')),
                DataColumn(label: Text('Role')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final user in state.users)
                  DataRow(
                    cells: [
                      DataCell(Text(user.email)),
                      DataCell(Text(user.role == 'client' ? 'customer' : user.role)),
                      DataCell(Text(user.status)),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: state.loading
                                  ? null
                                  : () => _resetPassword(user),
                              child: const Text('Reset password'),
                            ),
                            TextButton(
                              onPressed: state.loading || user.isDisabled
                                  ? null
                                  : () => cubit.disableUserById(user.id),
                              child: const Text('Disable'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.email});

  final String email;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('New password for ${widget.email}'),
      content: TextField(
        controller: _controller,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'At least 8 characters'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Reset'),
        ),
      ],
    );
  }
}
```

Create `aviary_web/lib/src/features/admin/presentation/widgets/subscriptions_tab.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/widgets/status_badges.dart';
import '../../data/admin_models.dart';
import '../bloc/admin_tokens_cubit.dart';

class SubscriptionsTab extends StatelessWidget {
  const SubscriptionsTab({required this.state, super.key});

  final AdminTokensState state;

  static Future<void> _approve(
    BuildContext context, {
    required int userId,
    required String packageName,
  }) async {
    final choice = await showDialog<_ExpiryChoice>(
      context: context,
      builder: (_) => _ApproveDialog(packageName: packageName),
    );
    if (choice == null || !context.mounted) return;
    await context.read<AdminTokensCubit>().grantSubscription(
      userId: userId,
      packageName: packageName,
      expiresAt: choice.expiresAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AdminTokensCubit>();
    final titleStyle = Theme.of(context).textTheme.titleLarge;
    final pending = state.subscriptions
        .where((s) => s.status == 'requested')
        .toList();
    final others = state.subscriptions
        .where((s) => s.status != 'requested')
        .toList();
    final customers = state.users
        .where((u) => u.role == 'client' && !u.isDisabled)
        .toList();

    DataTable table(List<SubscriptionEntry> rows, {required bool pending}) {
      return DataTable(
        columns: [
          const DataColumn(label: Text('Customer')),
          const DataColumn(label: Text('SDK')),
          if (!pending) const DataColumn(label: Text('Status')),
          if (!pending) const DataColumn(label: Text('Expires')),
          const DataColumn(label: Text('')),
        ],
        rows: [
          for (final row in rows)
            DataRow(
              cells: [
                DataCell(Text(row.email)),
                DataCell(
                  Text(
                    row.packageName,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                if (!pending) DataCell(SubscriptionBadge(row.status)),
                if (!pending)
                  DataCell(Text(row.expiresAt?.split('T').first ?? 'Never')),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.tonal(
                        onPressed: state.loading
                            ? null
                            : () => _approve(
                                context,
                                userId: row.userId,
                                packageName: row.packageName,
                              ),
                        child: Text(pending ? 'Approve…' : 'Change expiry…'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: state.loading
                            ? null
                            : () => cubit.removeSubscription(
                                userId: row.userId,
                                packageName: row.packageName,
                              ),
                        child: Text(pending ? 'Reject' : 'Revoke'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pending requests (${pending.length})', style: titleStyle),
        const SizedBox(height: 8),
        Card(
          child: pending.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No pending requests.'),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: table(pending, pending: true),
                ),
        ),
        const SizedBox(height: 16),
        Text('Subscriptions (${others.length})', style: titleStyle),
        const SizedBox(height: 8),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: table(others, pending: false),
          ),
        ),
        const SizedBox(height: 16),
        _GrantForm(
          customers: customers,
          busy: state.loading,
          onGrant: (userId, packageName) =>
              _approve(context, userId: userId, packageName: packageName),
        ),
      ],
    );
  }
}

class _GrantForm extends StatefulWidget {
  const _GrantForm({
    required this.customers,
    required this.busy,
    required this.onGrant,
  });

  final List<AdminUser> customers;
  final bool busy;
  final void Function(int userId, String packageName) onGrant;

  @override
  State<_GrantForm> createState() => _GrantFormState();
}

class _GrantFormState extends State<_GrantForm> {
  final _package = TextEditingController();
  int? _userId;

  @override
  void dispose() {
    _package.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Grant access',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            DropdownButton<int>(
              hint: const Text('Customer'),
              value: _userId,
              items: [
                for (final customer in widget.customers)
                  DropdownMenuItem(
                    value: customer.id,
                    child: Text(customer.email),
                  ),
              ],
              onChanged: (value) => setState(() => _userId = value),
            ),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _package,
                decoration: const InputDecoration(labelText: 'SDK package'),
              ),
            ),
            FilledButton(
              onPressed:
                  widget.busy ||
                      _userId == null ||
                      _package.text.trim().isEmpty
                  ? null
                  : () => widget.onGrant(_userId!, _package.text.trim()),
              child: const Text('Grant…'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiryChoice {
  const _ExpiryChoice(this.expiresAt);

  /// Null means never expires.
  final DateTime? expiresAt;
}

class _ApproveDialog extends StatefulWidget {
  const _ApproveDialog({required this.packageName});

  final String packageName;

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  var _expiresOn = DateTime.now().add(const Duration(days: 365));
  var _never = false;

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresOn,
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null) setState(() => _expiresOn = picked);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Approve ${widget.packageName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text('Expires'),
              const Spacer(),
              TextButton.icon(
                onPressed: _never ? null : _pick,
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(
                  _never ? '—' : _expiresOn.toIso8601String().split('T').first,
                ),
              ),
            ],
          ),
          CheckboxListTile(
            value: _never,
            onChanged: (value) => setState(() => _never = value ?? false),
            contentPadding: EdgeInsets.zero,
            title: const Text('Never expires'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _ExpiryChoice(
              _never
                  ? null
                  : DateTime(
                      _expiresOn.year,
                      _expiresOn.month,
                      _expiresOn.day,
                      23,
                      59,
                      59,
                    ),
            ),
          ),
          child: const Text('Approve'),
        ),
      ],
    );
  }
}
```

- [ ] **Step 5: Dashboard page (`admin_tokens_page.dart`, full rewrite)**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/auth_session.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/code_block.dart';
import '../../../../shared/widgets/status_badges.dart';
import '../../data/admin_models.dart';
import '../../data/admin_repository.dart';
import '../bloc/admin_tokens_cubit.dart';
import '../widgets/client_token_section.dart';
import '../widgets/subscriptions_tab.dart';
import '../widgets/tokens_panel.dart';
import '../widgets/users_tab.dart';

class AdminTokensPage extends StatelessWidget {
  const AdminTokensPage({
    required this.authSession,
    required this.adminRepository,
    super.key,
  });

  final AuthSession authSession;
  final AdminRepository adminRepository;

  void _search(BuildContext context, String value) {
    final query = value.trim();
    if (query.isEmpty) {
      context.go('/packages');
      return;
    }
    context.go('/packages?q=${Uri.encodeQueryComponent(query)}');
  }

  Future<void> _showCreatedToken(
    BuildContext context,
    AdminTokensState state,
  ) async {
    final token = state.createdToken;
    if (token == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Copy your token now'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('It is shown only once.'),
              const SizedBox(height: 12),
              CodeBlock(token),
              const SizedBox(height: 12),
              const Text('Register it on each machine:'),
              const SizedBox(height: 8),
              CodeBlock('dart pub token add ${Uri.base.origin}'),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (context.mounted) context.read<AdminTokensCubit>().clearCreatedToken();
  }

  @override
  Widget build(BuildContext context) {
    final role = authSession.userRole ?? 'client';
    return BlocProvider(
      create: (_) =>
          AdminTokensCubit(adminRepository: adminRepository, role: role)
            ..load(),
      child: BlocListener<AdminTokensCubit, AdminTokensState>(
        listenWhen: (previous, current) =>
            previous.createdToken != current.createdToken &&
            current.createdToken != null,
        listener: _showCreatedToken,
        child: AppScaffold(
          authSession: authSession,
          searchQuery: null,
          onSearch: (value) => _search(context, value),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: BlocBuilder<AdminTokensCubit, AdminTokensState>(
                builder: (context, state) {
                  final header = _Header(
                    authSession: authSession,
                    role: role,
                    state: state,
                  );
                  return switch (role) {
                    'client' => ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        header,
                        ClientTokenSection(
                          tokens: state.tokens,
                          loading: state.loading,
                          onRotate: context
                              .read<AdminTokensCubit>()
                              .rotateClientToken,
                        ),
                        const SizedBox(height: 16),
                        _ClientSubscriptions(state.subscriptions),
                      ],
                    ),
                    'admin' => _AdminTabs(header: header, state: state),
                    _ => ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        header,
                        TokensPanel(state: state, canPublish: true),
                      ],
                    ),
                  };
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.authSession,
    required this.role,
    required this.state,
  });

  final AuthSession authSession;
  final String role;
  final AdminTokensState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AdminTokensCubit>();
    final feedback = state.errorMessage ?? state.notice;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dashboard',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (role == 'admin') ...[
                Checkbox(
                  value: state.includeAll,
                  onChanged: (value) => cubit.setIncludeAll(value ?? false),
                ),
                const Text("Everyone's tokens"),
                const SizedBox(width: 8),
              ],
              IconButton(
                tooltip: 'Refresh',
                onPressed: state.loading ? null : cubit.load,
                icon: const Icon(Icons.refresh_rounded),
              ),
              OutlinedButton(
                onPressed: () async {
                  await authSession.logout();
                  if (context.mounted) context.go('/login');
                },
                child: const Text('Log out'),
              ),
            ],
          ),
          Text(
            '${authSession.ownerName ?? ''} · ${role == 'client' ? 'customer' : role}',
          ),
          if (feedback != null) ...[
            const SizedBox(height: 8),
            Text(
              feedback,
              style: TextStyle(
                color: state.errorMessage != null
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClientSubscriptions extends StatelessWidget {
  const _ClientSubscriptions(this.subscriptions);

  final List<SubscriptionEntry> subscriptions;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your subscriptions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (subscriptions.isEmpty)
              const Text('None yet. Browse the catalog and request access.')
            else
              DataTable(
                columns: const [
                  DataColumn(label: Text('SDK')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Expires')),
                ],
                rows: [
                  for (final row in subscriptions)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            row.packageName,
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        ),
                        DataCell(SubscriptionBadge(row.status)),
                        DataCell(
                          Text(row.expiresAt?.split('T').first ?? 'Never'),
                        ),
                      ],
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _AdminTabs extends StatelessWidget {
  const _AdminTabs({required this.header, required this.state});

  final Widget header;
  final AdminTokensState state;

  @override
  Widget build(BuildContext context) {
    final pending = state.subscriptions
        .where((s) => s.status == 'requested')
        .length;
    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                const Tab(text: 'Tokens'),
                const Tab(text: 'Users'),
                Tab(
                  text: pending == 0
                      ? 'Subscriptions'
                      : 'Subscriptions ($pending)',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                children: [
                  ListView(
                    children: [TokensPanel(state: state, canPublish: false)],
                  ),
                  ListView(children: [UsersTab(state: state)]),
                  ListView(children: [SubscriptionsTab(state: state)]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 6: Aviary header (direction A)**

In `aviary_web/lib/src/shared/widgets/top_header.dart`:

1. Replace the outer `Container`'s `decoration: BoxDecoration(gradient: …)` with:

```dart
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF071A33) : const Color(0xFF0B2545),
      ),
```

2. Change both `_Brand(onTap: () => context.go('/'))` calls to `_Brand(onTap: () => context.go('/'), isAdmin: widget.authSession.isAdmin)`.

3. Replace `class _Brand` with:

```dart
class _Brand extends StatelessWidget {
  const _Brand({required this.onTap, required this.isAdmin});

  final VoidCallback onTap;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: Color(0xFF38BDF8),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Aviary',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 22,
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF38BDF8),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'ADMIN',
                style: TextStyle(
                  color: Color(0xFF0B2545),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
```

4. In `_AdminNav`, change the label `authSession.isLoggedIn ? l10n.admin : l10n.login` to `authSession.isLoggedIn ? 'Dashboard' : l10n.login`.

In `aviary_web/lib/src/app/aviary_app.dart` change `const brandColor = Color(0xFF0059A8);` to `const brandColor = Color(0xFF0369A1);`.

- [ ] **Step 7: Verify, format, commit**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master/aviary_web
fvm flutter analyze
fvm flutter test
cd .. && fvm dart format .
git add aviary_web
git commit -m "feat: add customer token card and admin users and subscriptions tabs"
```
Expected: analyze clean (remove any l10n keys/imports the analyzer reports as unused only if they are now dead), all tests pass.

- [ ] **Step 8: Manual smoke test in a browser**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
(cd aviary_web && fvm flutter build web)
ADMIN_EMAIL=admin@example.com ADMIN_PASSWORD=admin-password \
  fvm dart run aviary_server/bin/aviary.dart \
  --database 'postgresql://postgres:postgres@localhost:5432/dart_pub?sslmode=disable' \
  --web-root aviary_web/build/web
```
Open `http://localhost:4000`, log in as the admin, create a customer, set a package to Catalog, log in as the customer in a private window, request access, approve as admin, generate the customer token. Expected: each step shows the state the spec describes.

---

### Task 9: Docs, final verification, folder rename

**Files:**
- Modify (rewrite auth/usage sections): `README.md`
- Modify: `aviary_server/README.md` (point to root README)
- Modify: `CHANGELOG.md`
- Modify: `docs/superpowers/specs/2026-10-03-sdk-subscriptions-design.md` (status line)

- [ ] **Step 1: Root README**

Replace everything in `README.md` from the first `## Usage` heading down to (not including) the `## Package validator` heading (or to the end, if that heading no longer exists) with:

````markdown
## Usage

```sh
fvm flutter build web --project-dir aviary_web
ADMIN_EMAIL=you@company.com ADMIN_PASSWORD='change-me-now' \
  fvm dart run aviary_server/bin/aviary.dart \
  --database 'postgresql://user:pass@host:5432/aviary?sslmode=require' \
  --web-root aviary_web/build/web \
  --proxy-origin https://pub.yourco.com
```

`ADMIN_EMAIL` / `ADMIN_PASSWORD` create the first admin only when no admin exists; they never overwrite one.

## Roles

| Role | Can |
|---|---|
| `admin` | Manage users, subscriptions and package visibility. Download everything. Cannot publish. |
| `developer` | Publish (`can_publish` tokens) and download everything. |
| `client` (customer) | Browse the catalog, request access, download subscribed SDKs and dependency packages. One token, never expires, rotate any time. |

## Package visibility

| `visibility` | Customers see it | Customers download it |
|---|---|---|
| `internal` (default for every new or existing package) | No | No |
| `dependency` | No | Yes |
| `catalog` | Yes | With an active subscription |

## Using a package

```yaml
dependencies:
  sdk_payments:
    hosted: https://pub.yourco.com
    version: ^1.2.0
```

```sh
dart pub token add https://pub.yourco.com                      # paste the token from the dashboard
dart pub token add https://pub.yourco.com --env-var PUB_TOKEN  # CI
```

Publishing (developers): set `publish_to: https://pub.yourco.com` in the package's pubspec and run `dart pub publish` with a developer token that has publish rights.

When access is refused, `dart pub` prints the reason (expired / revoked token, disabled account, missing subscription with a link to request access).

## Development

```sh
docker compose up -d postgres
export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable'
fvm dart run melos analyze
fvm dart run melos test
(cd aviary_web && fvm flutter test)
```
````

Also delete any remaining README lines that mention `--token-database`, `--admin-emails`, `--download-token`, `googleapisProxy`, `create_token.dart` or `revoke_token.dart`.

- [ ] **Step 2: Package README**

Replace the contents of `aviary_server/README.md` with:

```markdown
# aviary_server

The Aviary pub server. See the [repository README](../README.md) for usage.
```

- [ ] **Step 3: Changelog**

Extend the `## 4.0.0 (unreleased)` entry in root `CHANGELOG.md` with:

```markdown
- Customers (`client` role) browse a catalog, request access, and download only subscribed SDKs; admins approve with an optional expiry.
- Package `visibility`: `internal` (default), `dependency`, `catalog`. Existing packages become `internal` on upgrade; set them in the admin UI.
- `dart pub` now explains refused requests via `WWW-Authenticate` messages.
- Only developers can publish. Customers hold one never-expiring token (rotate to replace).
- Removed `--token-database`, `--admin-emails`, `--download-token`, Google OAuth uploads, `unpub_auth`, and the CLI token tools. First admin comes from `ADMIN_EMAIL`/`ADMIN_PASSWORD`.
- Upgraded to postgres 3, go_router 18, melos 8, Flutter 3.47.5.
```

- [ ] **Step 4: Spec status**

In the spec, change `Status: Approved in brainstorming, pending written-spec review` to `Status: Implemented (see docs/superpowers/plans/2026-10-03-aviary-subscriptions.md)`.

- [ ] **Step 5: Full verification**

```bash
cd /Users/pranavmurali/Documents/Personal/unpub/unpub-master
fvm dart run melos analyze
fvm dart run melos test
(cd aviary_web && fvm flutter test)
fvm dart format --output=none --set-exit-if-changed .
git grep -n -i unpub -- . ':!LICENSE' ':!**/LICENSE' ':!CHANGELOG.md' ':!**/CHANGELOG.md' ':!docs' ':!aviary_server/lib/src/static'
```
Expected: analyze clean, all tests pass, format reports no changes, grep prints nothing.

- [ ] **Step 6: Commit**

```bash
git add README.md aviary_server/README.md CHANGELOG.md docs
git commit -m "docs: document Aviary roles, visibility and customer setup"
```

- [ ] **Step 7: Rename the working folder (last; changes every path above)**

Close editors and terminals using the folder, then:

```bash
cd /Users/pranavmurali/Documents/Personal/unpub
mv unpub-master aviary
```

Reopen the project from `/Users/pranavmurali/Documents/Personal/unpub/aviary`. (Optionally rename the now-single-repo parent folder `Personal/unpub` too.)
