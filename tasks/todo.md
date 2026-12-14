# Implementation Plan: pre-ship follow-ups

Source: follow-up list from PR #1 review (6 items).

## Architecture Decisions
- No new deps, no new tables. Access-request idempotency via a partial unique index + `WHERE status='pending'`.
- Security headers via one shelf middleware. CSP skipped (Flutter web CSP needs tuning; add when deploying behind a known origin). CORS `*` kept: no credentials sent.
- Rate limit: opt-in `--trust-proxy` flag; X-Forwarded-For is only read when set. Postgres-backed counter skipped until multi-instance deploys.

## Task List (worker → files)
- [x] T1 beagle: hide `uploaders` in package detail from non-dev/admin (`app.dart`)
- [x] T2 beagle: security-header middleware (`app.dart`)
- [x] T6 beagle: `trustProxy` for client IP + login rate limit (`app.dart`, `bin/aviary.dart` after T3)
- [x] T3 corgi: no default DB creds in server; seed refuses non-localhost (`bin/*.dart`, docs)
- [x] T4 collie: access requests atomic + idempotent (`postgresql_token_store.dart`)
- [x] T5 collie: real `total_packages`, drop fake storage/uptime (`postgresql_token_store.dart`, `aviary_web` admin)

## Checkpoint: Complete
- [x] `fvm dart run melos analyze` clean; server + web tests pass
- [x] ponytail-review on every diff; audit (touches auth + concurrency)

## Risks
| Risk | Mitigation |
|---|---|
| Existing duplicate pending rows block the unique index | Migration dedupes (keep newest) before `CREATE UNIQUE INDEX` |
| Workers share one Postgres test DB | Each runs only its own test files; rerun on cross-talk |
