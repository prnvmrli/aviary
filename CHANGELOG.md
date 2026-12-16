# Changelog

All notable changes to this repository are documented in this file.

## 4.0.0 (unreleased)

- Renamed the project to Aviary (fork of bytedance/unpub). Packages: `aviary_server` (CLI `aviary`), `aviary_web`, `aviary_api`, `aviary_aws`.
- Session cookie is now `aviary_session` (users log in again once). Default tarball folder is `aviary-packages` (move `unpub-packages` on existing installs).
- Upgraded to Flutter 3.47.8 and Dart 3.13.7.
- Migrated database driver to `package:postgres` v3 with `NamedQuery` parameterized execution.
- Removed legacy Google OAuth upload client, static download token, and `unpub_auth` package.
- Redesigned `aviary_web` ("field register" identity, see `docs/design/identity-brief.md`): lichen paper, ink and one goldfinch accent; Schibsted Grotesk and IBM Plex Mono bundled as assets (no runtime font fetch); register tables in place of cards; light and dark; phone layouts below 720px; the birdcage mark and favicon.
- Package list: customers see "Your access" (Active, Requested, Request access) with All / My access / Can request tabs; tab, sort and page changes reload in place.
- Package detail: the install command uses the registry's own address (it was hard-coded to `pub.aviary.dev`) and never wraps mid-URL.
- Header: desktop account menu with Sign out; the Admin badge shows the real pending count; `/` focuses search from anywhere.
- Tokens: revoking asks for confirmation. Sign-in: show/hide password.
- `GET /webapi/packages` returns each package's `access` and the tab `counts` for signed-in customers, with an optional `access=active|requestable` filter. It never widens what a customer can see, rejects an unknown `access` value with 400, and caps `size` at 100.
- READMEs rewritten with a working local quick start.

## 2026-04-09

### Added
- Added PostgreSQL-backed metadata and token store implementations in `unpub`.
- Added workspace-level Docker Compose at repo root for local PostgreSQL test infrastructure.
- Added parallel-safe test database isolation per test file.
- Added secure auth and token-management capabilities across backend and frontend:
  - bcrypt-backed user auth with session cookies
  - permissioned API tokens with hashed storage
  - admin user management and download log views
  - typed dashboard/login routing via `go_router_builder` in `unpub_web`

### Changed
- Migrated `unpub` database layer from MongoDB/SQLite to PostgreSQL.
- Updated CLI defaults and token admin tools to use PostgreSQL URIs.
- Updated package docs/examples (`unpub`, `unpub_aws`) to PostgreSQL usage.
- Refocused `unpub_aws/docker-compose.yml` to AWS-specific local infra (`mock_s3`) only.
- Modernized integration tests to use direct HTTP upload/uploader flows instead of deprecated `dart pub` command behaviors.
- Fixed PostgreSQL token-store trigger bootstrap query sequencing during startup.
- Removed bearer-token login in `unpub_web` and aligned dashboard auth to session-cookie flow only.

## 2026-04-03

### Added
- Added an end-to-end HTTP integration test for package upload and version fetch (`unpub/test/upload_get_http_test.dart`).
- Added workspace root configuration with Melos in root `pubspec.yaml`.
- Added local FVM pin via `.fvmrc` (Flutter `3.41.6`, Dart `3.11.4`).

### Changed
- Migrated the web frontend from AngularDart to Flutter web (`unpub_web` package).
- Updated backend/web integration to serve the Flutter web build path.
- Standardized all package SDK constraints to `^3.11.4`.
- Adopted Dart workspace resolution (`resolution: workspace`) across packages.
- Upgraded direct dependencies to latest resolvable versions within compatibility constraints (including `http 1.x`, `archive 4.x`, and related tooling/lints updates).
- Updated Melos scripts for reliable `dart run melos ...` execution in FVM-based environments.
