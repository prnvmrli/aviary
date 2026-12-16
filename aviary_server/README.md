# aviary_server

The Aviary registry server (Dart, shelf). It serves:

- the `dart pub` hosted-repository API (`/api/packages/...`, archive downloads, publishing),
- the web API the web app uses (`/webapi/...`, `/auth/...`),
- the built web app, with `--web-root`.

It stores packages, users, sessions, tokens, subscriptions and access requests in PostgreSQL, and package archives in `./aviary-packages` (or S3 with [`aviary_aws`](../aviary_aws/README.md)).

## Run

```sh
dart run bin/aviary.dart --database "<postgres uri>" --web-root ../aviary_web/build/web
```

Flags, local setup and demo data: see the [root README](../README.md#run-it-in-production).

## Demo data

```sh
dart run bin/seed.dart -d "postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable"
```

The seed refuses any non-local database host.

## Test

```sh
AVIARY_TEST_DB_URI="postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable" dart test -j 1
```

Route code is generated: after changing `@Route` handlers in `lib/src/app.dart`, run `dart run build_runner build`.

The behaviour is specified in the `SPEC-*.md` files at the repo root.
