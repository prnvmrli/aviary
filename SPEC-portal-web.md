# Spec: Module 5 — portal-web (Admin Operations & Approvals UI)

## 1. Objective

Deliver the Aviary Administrative Portal and customer governance experience, implementing **Stitch Screens 4A (Light)** and **4B (Dark)** for **Admin Operations & Approvals**:
1. **Administrative Operations & Governance Dashboard:**
   - Real-time administrative metrics:
     - `PENDING APPROVALS`: Count of pending access requests requiring administrator review.
     - `ACTIVE CLIENT SUBSCRIPTIONS`: Count of active commercial customer entitlements across tenant organizations.
     - `REGISTRY STORAGE`: Registry storage utilization and operational uptime telemetry (PostgreSQL metadata + AWS S3 artifact vault).
2. **Access Requests Queue & Approval Workflow:**
   - Interactive triage queue for customer access requests (`access_requests` table).
   - Display package name, target version, requested tier/duration, requesting organization, requester name and role, relative timestamp, and justification reason note.
   - Action controls:
     - `Approve Access`: Approve the request and automatically provision an active entitlement (`customer_subscriptions`) with configurable tier (`enterprise`, `growth`, `starter`) and duration (e.g. 12 months, 30 days, or customized).
     - `Decline`: Reject the request, marking status as `declined` with real-time UI removal.
3. **Package Distribution Tiers Management (Triage Table):**
   - High-density administrative table to audit and configure package distribution tiers across the registry:
     - `catalog`: Visible in customer portal, resolvable via `pub get` (subject to subscription gating).
     - `dependency`: Hidden from browse/search, resolvable as transitive dependency.
     - `internal`: Restricted exclusively to internal developer tokens; blocked for customers.
   - Live tier reassignment via dropdown / modal (`PATCH /admin/packages/<name>/visibility`).
4. **Header Navigation & Routing Integration:**
   - TopHeader `Admin [N]` link with dynamic unread badge indicating pending access request count.
   - Declarative routing:
     - `/admin`: `AdminOperationsPage` (governance, access requests, distribution tiers).
     - `/tokens`: `AdminTokensPage` (API token issuance, rotation, user management).
     - `/admin/tokens`: redirect to `/tokens`.

---

## 2. Stitch Design System Contract Adherence

Per `AVIARY_UI_SYSTEM_CONTRACT.md` and Stitch Screens 4A (`3b41c2c140644058b848c392381d6f3f`) and 4B (`525baee611874230b51496a41b9b84b0`):
- **Light Mode Surface Standard:**
  - Canvas: `#F8FAFC` (`bg-slate-50`).
  - Cards & Containers: Solid pure white `#FFFFFF` (`bg-white`) with `1px` border `#E2E8F0` (`border-slate-200`) and subtle elevation shadow.
- **Dark Mode Surface Standard (Inviolable Solid Card Rule):**
  - Canvas: `#0F172A` (`bg-slate-900`).
  - Cards & Containers: Solid opaque dark slate `#1E293B` (`bg-slate-800`) with `1px` border `#334155` (`border-slate-700`).
  - Inner Request/Row Cards: `#0B1329` / `#0F172A` with border `#1E293B` / `#334155`.
  - **Zero Wireframes:** Never use transparent or translucent hollow cards against the dark background.
- **Typography:**
  - Monospace font `JetBrains Mono` for package names, code tokens, and metrics.
  - Sans-serif `Geist` / default system sans-serif for UI labels, headers, and descriptions.
- **Button Standards:**
  - Primary button: Solid Indigo `#4F46E5`, hover `#4338CA`, text white, rounded-lg (`8px`), font-weight 600.
  - Secondary button: Slate surface `#F1F5F9` (light) / `#1E293B` (dark), border `#E2E8F0` / `#334155`, text `#334155` / `#E2E8F0`.

---

## 3. Backend Endpoints & Data Model

### 3.1 Backend Endpoints (`aviary_server`)

1. **`GET /admin/stats`**
   - Requires admin session or admin token.
   - Response:
     ```json
     {
       "data": {
         "pending_approvals": 3,
         "active_subscriptions": 18,
         "total_packages": 24,
         "storage_used_bytes": 2576980377,
         "storage_formatted": "2.4 GB",
         "storage_limit_formatted": "50 GB",
         "uptime_percentage": "99.98%"
       }
     }
     ```

2. **`POST /admin/access-requests/<id>/approve`**
   - Requires admin session or admin token.
   - Body (optional JSON):
     ```json
     {
       "tier": "enterprise",
       "duration_days": 365
     }
     ```
   - Logic:
     - Updates `access_requests.status = 'approved'`.
     - Automatically provisions or updates `customer_subscriptions` for the request's `user_id` and `package_name`.
   - Response: `{"data": {"status": "approved", "request_id": 1, "package_name": "payments_secure_sdk"}}`

3. **`POST /admin/access-requests/<id>/decline`**
   - Requires admin session or admin token.
   - Logic: Updates `access_requests.status = 'declined'`.
   - Response: `{"data": {"status": "declined", "request_id": 1}}`

4. **Existing Endpoints Reused:**
   - `GET /admin/access-requests?status=pending` (lists access requests).
   - `GET /webapi/packages?visibility=all` (lists all packages across all tiers for admin triage).
   - `PATCH /admin/packages/<name>/visibility` (updates package distribution tier: `catalog`, `dependency`, `internal`).
   - `GET /admin/subscriptions` (lists active subscriptions).

---

## 4. Frontend Architecture (`aviary_web`)

### 4.1 State Management (`AdminOperationsCubit`)
- **State (`AdminOperationsState`):**
  - `status`: `initial`, `loading`, `success`, `failure`.
  - `stats`: `AdminStats?` (pending approvals, active subscriptions, storage, uptime).
  - `pendingRequests`: `List<AdminAccessRequest>`
  - `packages`: `List<WebapiPackage>` (distribution tiers table)
  - `filterOrg`: `String?`
  - `sortOldestFirst`: `bool`
  - `actionInProgressId`: `int?`
  - `errorMessage`: `String?`
  - `successNotice`: `String?`
- **Actions:**
  - `load()`: Fetches stats, pending requests, and package distribution list concurrently.
  - `approveRequest(int id, {String tier = 'enterprise', int durationDays = 365})`: Calls `/admin/access-requests/<id>/approve` and updates local state optimistically.
  - `declineRequest(int id)`: Calls `/admin/access-requests/<id>/decline` and removes request from queue.
  - `updateVisibility(String packageName, String visibility)`: Calls `/admin/packages/<name>/visibility` and updates local package item.

### 4.2 Presentation (`AdminOperationsPage`)
- Structure:
  - `AppScaffold` with `TopHeader` (Admin tab highlighted with unread counter).
  - Top Breadcrumbs: `Home / Admin / Operations & Approvals`.
  - Page Header: Title `Admin Operations & Approvals`, subtitle, and action buttons (`Audit Logs`, `Policy Rules`).
  - Section 1: 3 Summary Metric Cards in responsive 3-column grid.
  - Section 2: `Pending Access Requests` Card with queue count pill, organization filter, sort toggle, and detailed request rows.
  - Section 3: `Package Distribution Tiers` Card with table header, interactive tier dropdown/selector, status indicators, and configuration actions.

---

## 5. Verification Plan

1. **Server Tests:**
   - Test `GET /admin/stats` returns accurate counts and storage formatting.
   - Test `POST /admin/access-requests/<id>/approve` provisions subscription and sets status to approved.
   - Test `POST /admin/access-requests/<id>/decline` sets status to declined.
   - Test customer/unauthenticated access is rejected with HTTP 403/401.
2. **Web Widget Tests:**
   - Test `AdminOperationsPage` renders summary metrics, access request rows, and package tiers table in light and dark modes.
   - Test clicking `Approve Access` triggers cubit approval and updates list.
   - Test clicking `Decline` triggers cubit rejection.
   - Test changing package visibility updates the tier badge.
3. **Workspace Static Analysis & Formatting:**
   - `fvm dart format .`
   - `fvm dart run melos analyze` across all 4 packages (0 errors, 0 warnings).
   - Full test suites pass across `aviary_server` and `aviary_web`.
