# Spec: Module 3 — package-visibility

## 1. Objective

Implement fine-grained package classification and developer-only publishing enforcement for Aviary:
1. **Three-Tier Package Classification (`visibility`):**
   - `catalog`: Flagship commercial/client-facing SDK packages displayed prominently in the Customer Portal Catalog for discovery, documentation, and subscription gating.
   - `dependency`: Private supporting libraries, engines, or shared dependencies required transitively during `dart pub get`, but suppressed from the customer catalog display to keep the portal clean and focused on top-level SDKs.
   - `internal`: Confidential internal tooling, experimental packages, or company-only SDKs accessible solely by internal developers and admins; strictly hidden and blocked from external client tokens.
2. **Developer-Only Publishing Enforcement (`dart pub publish`):**
   - Package publishing (`GET /api/packages/versions/new`, `POST /api/packages/versions/newUpload`, and uploader mutations) requires explicit developer or admin credentials (`can_publish == true` or role `developer` / `admin`).
   - Customer tokens attempting to publish packages are rejected with HTTP 403 Forbidden and standard `WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Publishing packages requires developer permissions."`.
3. **Visibility-Aware Web Catalog Filtering:**
   - Default public/customer catalog (`/webapi/packages`) displays only `catalog` packages.
   - Developers and admins can view and filter all packages (`?visibility=all|catalog|dependency|internal`).
   - Admin API to inspect and update package visibility: `PATCH /admin/packages/<name>/visibility`.
4. **Download & Resolution Authorization:**
   - `internal` packages reject download and metadata requests from customer tokens (HTTP 403 Forbidden with `insufficient_scope`).
   - `dependency` and `catalog` packages are downloadable by authorized tokens.

---

## 2. Tech Stack & Dependencies

- **Dart SDK:** `^3.13.7` (Flutter `3.47.8`)
- **Database Driver:** `postgres: ^3.5.18` (v3 with `NamedQuery on Session`)
- **Server Framework:** `shelf: ^1.4.2`, `shelf_router: ^1.1.4`
- **Serialization:** `json_serializable: ^6.14.1`, `json_annotation: ^4.9.0`
- **Monorepo Management:** `melos: ^8.9.0`

---

## 3. Commands

- **Melos Bootstrap:** `fvm dart run melos bootstrap`
- **Code Generation:** `cd aviary_server && fvm dart run build_runner build --delete-conflicting-outputs`
- **Analyze:** `fvm dart run melos analyze`
- **Format:** `fvm dart format .`
- **Run Unit/Integration Tests:** `cd aviary_server && export AVIARY_TEST_DB_URI='postgresql://postgres:postgres@localhost:5432/dart_pub_test?sslmode=disable' && fvm dart test`
- **Run Web Tests:** `cd aviary_web && fvm flutter test`

---

## 4. Database Schema & Data Models

### 4.1 Schema Migration (`postgresql_meta_store.dart`)

```sql
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'package_visibility') THEN
    CREATE TYPE package_visibility AS ENUM ('catalog', 'dependency', 'internal');
  END IF;
END $$;

-- Alter packages table to add visibility column with default 'catalog'
ALTER TABLE packages ADD COLUMN IF NOT EXISTS visibility package_visibility NOT NULL DEFAULT 'catalog';

CREATE INDEX IF NOT EXISTS idx_packages_visibility ON packages(visibility);
```

### 4.2 Data Models

- **`AviaryPackage` (`aviary_server/lib/src/models.dart`):**
  - Add `final String visibility;` (defaults to `'catalog'`).
  - Serialization: includes `visibility` in JSON.
- **`ListApiPackage` (`aviary_server/lib/aviary_api/lib/models.dart`):**
  - Add `String visibility;` (default `'catalog'`).
- **`WebapiDetailView` (`aviary_server/lib/aviary_api/lib/models.dart`):**
  - Add `String visibility;` (default `'catalog'`).

---

## 5. API Contracts & Endpoints

### 5.1 Package Administration & Visibility Management

| Endpoint | Method | Auth | Body / Params | Description |
|---|---|---|---|---|
| `/admin/packages/<name>/visibility` | PATCH | Admin | `{"visibility": "catalog" \| "dependency" \| "internal"}` | Updates package visibility classification |
| `/webapi/packages` | GET | Optional | `?visibility=catalog\|dependency\|internal\|all` | Lists packages with role-based visibility filtering |
| `/webapi/package/<name>/<version>` | GET | Optional | None | Returns package detail view including visibility |

### 5.2 Access Control & Resolution Matrix

| Token / User Role | `catalog` Packages | `dependency` Packages | `internal` Packages | `dart pub publish` |
|---|---|---|---|---|
| **Admin** | View in catalog, Download, Update | View in catalog (`?visibility=all`), Download, Update | View in catalog, Download, Update | Allowed |
| **Developer** | View in catalog, Download, Publish | View in catalog (`?visibility=all`), Download, Publish | View in catalog, Download, Publish | Allowed |
| **Customer** | View in catalog, Download (if subscribed) | Download transitively via `dart pub get` only with at least one active subscription (403 if none), hidden from catalog | Blocked (403 Forbidden) | Blocked (403 Forbidden) |
| **Unauthenticated** | View in catalog (catalog only) | Hidden from catalog | Hidden & Blocked | Blocked (401 Unauthorized) |

---

## 6. HTTP Error Handling & Pub Protocol

1. **Publishing with Customer Token (HTTP 403 Forbidden):**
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

2. **Customer Token Accessing `internal` Package (HTTP 403 Forbidden):**
   ```http
   HTTP/1.1 403 Forbidden
   WWW-Authenticate: Bearer realm="pub", error="insufficient_scope", message="Package is restricted to internal developers."
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "Package is restricted to internal developers."
     }
   }
   ```

3. **Invalid Visibility Value on Update (HTTP 400 Bad Request):**
   ```http
   HTTP/1.1 400 Bad Request
   Content-Type: application/json; charset=utf-8

   {
     "error": {
       "message": "Invalid visibility: must be 'catalog', 'dependency', or 'internal'."
     }
   }
   ```

---

## 7. Testing Strategy

1. **MetaStore Database Tests (`aviary_server/test/package_visibility_store_test.dart`):**
   - Verify `packages` table initializes with `visibility` column.
   - Verify adding package defaults to `catalog` visibility.
   - Verify updating visibility (`updatePackageVisibility`) to `dependency` and `internal`.
   - Verify filtering in `queryPackages` by visibility (`catalog`, `dependency`, `internal`).
2. **HTTP Integration Tests (`aviary_server/test/package_visibility_http_test.dart`):**
   - Verify `/webapi/packages` filters out `dependency` and `internal` packages for unauthenticated or customer requests.
   - Verify admin can update visibility via `PATCH /admin/packages/<name>/visibility`.
   - Verify customer token cannot download `internal` package tarball or metadata (returns 403 with `WWW-Authenticate` header).
   - Verify developer token can publish, download, and view all package visibilities.
3. **Web Client Tests (`aviary_web/test/...`):**
   - Verify `packages_repository` deserializes `visibility` on `ListApiPackage` and `WebapiDetailView`.

---

## 8. Boundaries

- **Always:** Use `fvm` for all command executions.
- **Always:** Default newly published packages to `catalog` visibility unless specified otherwise.
- **Never:** Expose `internal` packages to `customer` tokens or unauthenticated catalog listings.
- **Never:** Allow customer tokens to publish packages or modify uploaders.

---

## 9. Success Criteria

1. Database schema migrated with `package_visibility` enum and `visibility` column on `packages`.
2. Package query API filters packages by visibility depending on caller permissions.
3. Admin endpoint `PATCH /admin/packages/<name>/visibility` allows reclassifying packages.
4. `internal` packages reject external customer resolution attempts with 403 Forbidden.
5. `dart pub publish` enforcement verified with developer tokens permitted and customer tokens rejected.
6. 100% of integration and unit tests pass against PostgreSQL 16.
7. `fvm dart run melos analyze` reports 0 errors and 0 warnings.
