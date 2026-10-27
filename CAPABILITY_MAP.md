# Capability Map: Aviary

| Module ID | Responsibility | Depends on | Spec File |
|---|---|---|---|
| `aviary-foundation` | Rebrand to Aviary (`aviary_server`, `aviary_web`), upgrade to latest Flutter/Dart (3.47.8/3.13.7) and dependencies, migrate to Postgres v3, and achieve clean build/analyzer. | — | `SPEC-aviary-foundation.md` |
| `auth-tokens` | 3 roles (`customer`, `developer`, `admin`), session auth, team & developer tokens, instant revocation on account disable, and clear `WWW-Authenticate` errors. | `aviary-foundation` | `SPEC-auth-tokens.md` |
| `package-visibility` | Package classification (`internal`, `dependency`, `catalog`) and developer-only publishing enforcement (`dart pub publish`). | `auth-tokens` | `SPEC-package-visibility.md` |
| `subscription-gating` | Subscription model with expiration, real-time `dart pub` download authorization, and customer download audit logging. | `package-visibility` | `SPEC-subscription-gating.md` |
| `portal-web` | Aviary Flutter Web UI: customer SDK catalog & request flow, team token rotation, admin approval queue, and subscription management. | `subscription-gating` | `SPEC-portal-web.md` |

**Build order:**
`aviary-foundation` ──→ `auth-tokens` ──→ `package-visibility` ──→ `subscription-gating` ──→ `portal-web`
