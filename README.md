<img src="assets/branding/aviary-app-icon.svg" width="64" height="64" alt="">

# Aviary

A private Dart and Flutter package registry. Your team publishes with `dart pub publish`; your customers browse a catalog, request access, and pull approved packages with `dart pub get`.

![Package list, signed in as a customer](docs/screenshots/packages-customer-light.png)

| Package detail (dark) | Admin | Phone |
|---|---|---|
| ![Package detail in dark mode](docs/screenshots/package-detail-dark.png) | ![Admin: access requests and visibility](docs/screenshots/admin-light.png) | ![Package list on a phone](docs/screenshots/packages-phone.png) |

## What it does

- **A `dart pub` hosted repository.** Any project can depend on a package with `--hosted-url` pointing at Aviary. Names Aviary doesn't host redirect to pub.dev.
- **Three roles.** Admins run the registry. Developers publish and download. Customers download only, and only what they have access to.
- **Access requests.** A customer requests a package from the web app. An admin approves it with a plan and a duration, or declines it. Approval creates a subscription; the customer's download access follows it, including expiry.
- **Visibility per package.** *Catalog* packages are listed for customers. *Dependency* packages resolve for `dart pub` but stay unlisted. *Internal* packages are for your team's tokens only.
- **Tokens.** Tokens are issued on the Tokens page; admins can issue them for anyone. A token has the access of the person it belongs to and is shown once. Customer tokens are download-only and need an active subscription.

## Repository layout

| Path | What it is |
|---|---|
| `aviary_server/` | The registry server (Dart, shelf): pub API, web API, auth, PostgreSQL stores. Also serves the web app. |
| `aviary_web/` | The web app (Flutter web): catalog, package pages, access requests, admin, tokens. |
| `aviary_aws/` | Optional S3 package storage for the server. |
| `docs/design/` | The visual identity: brief, figcraft mocks, logo sources. |
| `SPEC-*.md` | Specs for each module (foundation, auth and tokens, visibility, subscriptions, web portal). |

## Run it locally

You need Docker, the Dart SDK and Flutter. The repo pins Flutter with [fvm](https://fvm.app) (`.fvmrc`); drop the `fvm` prefix if you use a global Flutter.

1. Start PostgreSQL:

   ```sh
   docker compose up -d postgres
   ```

2. Add demo data. The seed only runs against a local database:

   ```sh
   cd aviary_server
   dart run bin/seed.dart -d "postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable"
   ```

3. Build the web app:

   ```sh
   cd ../aviary_web
   fvm flutter build web
   ```

4. Start the server. It serves the API and the web app on port 4000:

   ```sh
   cd ../aviary_server
   dart run bin/aviary.dart \
     -d "postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable" \
     --web-root ../aviary_web/build/web
   ```

5. Open <http://localhost:4000>. The demo accounts all use the password `password123`:

   | Email | Role |
   |---|---|
   | `admin@aviary.dev` | admin |
   | `dev@aviary.dev` | developer |
   | `sarah.chen@acme.com` | customer (one active subscription, one pending request) |
   | `alex.rivera@fintech.io` | customer (one pending request) |

`flutter run -d chrome` on its own shows "Failed to load packages": the web app calls the API on the page's own origin, so use the server on port 4000.

## Use it from `dart pub`

The examples use `http://localhost:4000`; use your registry's address. Every package page shows the exact command, with Copy.

**Customers**

1. Sign in, find the package, and choose **Request access**. An admin approves it.
2. On **Tokens**, issue a token and copy it. It is shown once.
3. Add the token to `dart pub` once per machine, then add the package:

   ```sh
   dart pub token add http://localhost:4000
   dart pub add analytics_engine --hosted-url http://localhost:4000
   ```

**Developers**

1. Issue a token on **Tokens** and add it with `dart pub token add`, as above.
2. In the package's `pubspec.yaml`, set `publish_to: http://localhost:4000`.
3. Run `dart pub publish`.

When a request is refused, `dart pub` prints Aviary's reason (for example an expired token or no active subscription).

## Run it in production

```sh
dart run bin/aviary.dart --database "<postgres uri>" --web-root <path to aviary_web/build/web>
```

| Flag | Default | Meaning |
|---|---|---|
| `-d`, `--database` | `AVIARY_DATABASE_URL` | PostgreSQL URI. Required. One database holds packages, users, tokens and subscriptions. |
| `-h`, `--host` | `0.0.0.0` | Address to listen on. |
| `-p`, `--port` | `4000` | Port to listen on. |
| `--web-root` | none | Serve the built web app from this folder. |
| `-o`, `--proxy-origin` | none | The public origin to put in archive URLs when Aviary runs behind a reverse proxy. |
| `--trust-proxy` | off | Read the client IP from `X-Forwarded-For` (for login rate limiting). Only set it behind a proxy you control. |

Package archives are stored in `./aviary-packages` by default. To use S3 or an S3-compatible store, see [`aviary_aws`](aviary_aws/README.md).

## Develop

```sh
dart run melos analyze                     # dart analyze + flutter analyze
dart run melos test                        # server and aws tests (needs PostgreSQL)
cd aviary_web && fvm flutter test          # web app tests
```

Server tests read the database from `AVIARY_TEST_DB_URI` (default `postgresql://localhost:5432/dart_pub_test`). With the Docker database above, use `postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable` and run with `-j 1`.

## Design

The web app follows the "field register" identity: lichen paper, ink text, one goldfinch accent, Schibsted Grotesk with IBM Plex Mono for code, and the birdcage mark.

- [`docs/design/identity-brief.md`](docs/design/identity-brief.md): colours, type, shape, layout, motion and the mark.
- `docs/design/aviary-redesign.figcraft`: the mocks (desktop, phone, light and dark), with PNG exports in [`docs/design/mocks/`](docs/design/mocks/).
- `assets/branding/`: the mark, the app icon and the lockups as SVG.

## Licence

MIT. Aviary began as a fork of [unpub](https://github.com/bytedance/unpub); see [LICENSE](LICENSE).
