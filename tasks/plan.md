# Implementation Plan: aviary_web redesign ("field register")

Source spec: `SPEC-portal-web.md` §2 → `docs/design/identity-brief.md` (the rules) and `docs/design/aviary-redesign.figcraft` (approved mocks; PNGs in `docs/design/mocks/`, colour tokens in `docs/design/aviary_tokens.dart.txt`).

## Overview
Replace the slate/indigo Stitch look in `aviary_web` with the approved identity: paper/ink/goldfinch palette, Schibsted Grotesk + IBM Plex Mono, register rows instead of cards, an ink install panel as the one bold element, phone layouts below ~720px, and the press/copy/menu motion from the "States & motion" board. Behaviour, routes, cubits and API calls do not change, except the header's admin badge, which becomes a real pending count.

## Architecture decisions
- Colours live in one `ThemeExtension<AviaryPalette>` (light + dark) read via `context.palette`. `AviaryColors` stays until T9 so every step compiles; pages migrate one at a time.
- Fonts are bundled TTF assets (OFL, with `OFL.txt`) under `aviary_web/assets/fonts/`. No `google_fonts` package, no runtime fetch (private registry, offline-safe). No new pub dependencies in this plan.
- Shared primitives (T2) own all motion: `AviaryButton` (primary / outlined / text, press 0.97 120ms `Cubic(0.23,1,0.32,1)`, busy state, hover only for mouse pointers), `CommandBlock` (ink panel, mono, Copy → "Copied" crossfade 150ms, holds 2s). Pages compose them; pages add no animation of their own except the approve/decline row collapse (200ms).
- Reduced motion: read `MediaQuery.disableAnimationsOf(context)`; when true, drop scale/collapse, keep fades.
- Breakpoint: one constant `kCompactWidth = 720` in the theme file, used with `LayoutBuilder`/`MediaQuery.sizeOf`.
- Strings: every new or changed string the mocks need is added to `lib/l10n/app_en.arb` in T2. Phase 2 workers do not edit the arb; a missing key is reported to the lead.

## Working rules (every task)
- Test first for behaviour (badge count, copy state, compact layout switch, busy state). Pure restyling needs no new test, but existing tests must be updated, not deleted.
- Done means: `fvm flutter test` in `aviary_web` passes, `fvm flutter analyze` clean, `fvm dart format .` run, and a manual look in Chrome (`fvm flutter run -d chrome`) at 1440px and 390px in light and dark, compared with the matching PNG in `docs/design/mocks/`.
- Buttons: pages use only `AviaryButton` (and `CommandBlock` for copy). No `ElevatedButton/OutlinedButton/TextButton.styleFrom` left in a page you touch; padding and height come from the shared widget.
- Commit with explicit paths, Conventional Commits, no Claude trailer. One commit per task.

## Task list

### Phase 1: foundation (collie, in order)
- [ ] **T1 Tokens, fonts, theme.** Add `AviaryPalette` extension (14 tokens from `aviary_tokens.dart.txt`), bundle Schibsted Grotesk 400/500/600/700 and IBM Plex Mono 400/500, rebuild `AviaryTheme.light()/dark()`: text theme 13/15/18/24/36 (line height 1.45 body), input radius 4 with 2px ink focus border, panel radius 10, rule colour, scaffold paper. Prefer static TTFs per weight; if only a variable TTF exists, apply `FontVariation('wght', …)` in the text styles and confirm weights render distinctly.
  Files: `lib/src/core/theme/aviary_theme.dart`, `pubspec.yaml`, `assets/fonts/*`, `test/src/core/theme/aviary_theme_test.dart` (new).
  Done when: test asserts both palettes resolve from the theme and the font family is Schibsted Grotesk; the app renders in the new fonts.
- [ ] **T2 Shared primitives and strings.** `AviaryButton`, `CommandBlock`, `RegisterRow` (radius 0, hover leaf fill on mouse only), `Panel` (radius 10, 1px rule). Add all strings the mocks need to the arb (e.g. "Can request", "Issue another", "Copy", "Copied", phone menu labels).
  Files: `lib/src/shared/widgets/{aviary_button,command_block,register_row,panel}.dart`, `lib/l10n/app_en.arb`, tests for button press/busy and copy→copied→revert (fake async, 2s).
  Done when: those widget tests pass; widgets match `states-motion.png`.
- [ ] **T3 Shell.** Restyle `TopHeader` to the mock (mark, search with `/` hint, Packages/Admin/Tokens, theme button, goldfinch active nav). Below 720px: mark, search button, menu button with a goldfinch dot when requests are pending. Replace the hard-coded `'3'` badge with the pending count from the existing admin stats call, hidden for non-admins and when zero. Recolour the mark to ink on goldfinch, no gradient or shadow. Drop the footer from the scaffold if the mocks have none.
  Files: `lib/src/shared/widgets/{top_header,app_scaffold,aviary_logo,master_footer}.dart`, `test/src/shared/widgets/top_header_test.dart`.
  Done when: tests cover badge shown/hidden and the compact header at 390px.

### Checkpoint A (lead + person)
- [ ] ponytail-review of T1–T3; person looks at the shell in Chrome before pages start.

### Phase 2: pages (parallel; each worker owns its files)
- [ ] **T4 Package list** (collie). Register table (name + description | latest | tier | updated), filter row, stacked rows below 720px. Remove `FadeSlideIn` use. Files: `package_list_page.dart` + its test.
- [ ] **T5 Package detail** (collie, after T4). Header block, tabs (no animation), sticky install `Panel` with `CommandBlock` and access state on the right; on phones the panel moves above the tabs and the command wraps onto three lines. Files: `package_detail_page.dart` + its test.
- [ ] **T6 Admin operations** (corgi). One-line stat strip, request queue with inline Approve / Decline (row collapses 200ms), visibility table with inline tier menu (180ms from trigger). Phone: selects side by side, Approve full width. Files: `admin_operations_page.dart` + its test.
- [ ] **T7 Tokens** (corgi, after T6). Table plus issue panel; a new token is shown once in a `CommandBlock`; Copy token is primary, the issue button becomes outlined "Issue another". Files: `admin_tokens_page.dart` + its test.
- [ ] **T8 Login** (corgi, after T7). Narrow form on paper, mark above, ink focus. Remove `FadeSlideIn`. Files: `login_page.dart` + its test.

### Phase 2b: per-user access on the package list (person chose "add access now")
Security-sensitive (entitlements). Audit with heeler after T11.
- [ ] **T11 Server: access status on GET /webapi/packages** (collie, after T5).
  - `ListApiPackage` gains `String? access`: `active` | `requested` | `none`. Set only for a logged-in customer; null for anonymous callers and for admin/developer (they have implicit access).
  - One batch query per page, not one per row: new token-store method `accessStatusFor(userId, packageNames) -> Map<String,String>`. `active` uses exactly the `hasActiveEntitlement` rules (status active, not expired, and the `'*'` wildcard row counts). `requested` means a pending access request. Everything else is `none`.
  - Optional `access` query param for customers: `active` or `requestable`. Any other value gets 400. Ignored for anonymous and privileged callers. It narrows the visibility filter and never widens it: customers still see catalog packages only.
  - Response gains `counts: {all, active, requestable}` for customers only, each computed under the same visibility filter, so no internal or dependency package is ever counted.
  - Cap `size` at 100 (today it is unbounded).
  - The caller identity comes only from the session or token. No user id parameter.
  - Tests first, in aviary_server: the wildcard subscription is active; an expired subscription is none; a pending request is requested; a declined request is none; a customer's counts exclude non-catalog packages; anonymous callers get no `access` or `counts`; a bad `access` value gets 400; size 1000 is clamped. Files: `lib/src/app.dart`, `lib/src/token_store.dart`, `lib/src/postgresql_token_store.dart`, `lib/aviary_api/lib/models.dart` (+ `.g.dart`), server tests.
- [ ] **T12 Web: "Your access" on the package list** (collie, after T11). For customers: tabs All / My access / Can request with the counts, a "Your access" column (Active dot, Requested ring, "Request access" link that calls the existing request-access endpoint and flips the row to Requested), as in `packages-light.png`. Privileged users keep the Tier tabs and column; anonymous users see Tier. Files: `packages_repository.dart`, `package_list_cubit.dart`, `package_list_page.dart` + tests.

### Checkpoint B
- [ ] ponytail-review of each page diff; all tests pass.

### Phase 3: cleanup (collie)
- [ ] **T9** Restore a quiet footer with just "Aviary private registry" (no status dot; the person chose name only). Polish against the mocks: give the account disc the 2px ink focus ring (it shows Flutter's default highlight); make the logo's A glyph fill the tile as in the mock (header and login); set the login subtitle and help text to 15 and the form width to 380; move the remaining hard-coded strings (login errors, relative time) to l10n. Merge the three copies of relative-time formatting (list, admin and tokens pages) into one shared helper backed by l10n plural keys. Delete `AviaryColors`, `FadeSlideIn` and `MasterFooter` if unused; remove every `'Geist'` / `'JetBrains Mono'` reference; final run in Chrome of every screen at 1440 and 390, light and dark, plus 320px and 200% zoom.
  Done when: `grep -rn "AviaryColors\|Geist\|JetBrains" aviary_web/lib` is empty and all checks pass.

### Phase 4: README (collie, after T9)
- [ ] **T10 README.** Replace the root `README.md` symlink (it points to the deleted `unpub/README.md`) with a real file:
  what Aviary is (private Dart/Flutter registry: catalog, access requests, visibility tiers, tokens); the packages (`aviary_server`, `aviary_web`, `aviary_aws`); a local quick start that works as written
  (`docker compose up -d postgres`, `dart run bin/seed.dart -d …`, `fvm flutter build web`, `dart run bin/aviary.dart -d … --web-root ../aviary_web/build/web`, open `:4000`, seeded logins);
  how `dart pub` clients use it (hosted URL + `dart pub token add`); dev commands (melos analyze/test); and a pointer to `docs/design/` for the visual identity.
  Add 2-3 real screenshots of the redesigned app (light + dark + phone) under `docs/screenshots/`. Also bring `aviary_web/README.md` up to date and replace stale "unpub" wording in the package READMEs.
  Files: `README.md`, `aviary_web/README.md`, `aviary_server/README.md`, `aviary_aws/README.md`, `docs/screenshots/*`.
  Done when: a fresh clone can follow the quick start to a running app; `grep -ri unpub README.md aviary_*/README.md` only hits intentional history notes.

### Phase 5: new mark (after T9; decisions needed first)
- [ ] **T13 Adopt the birdcage mark.** Source: the person's four variants, saved as `docs/design/logo/{mark-on-light,mark-on-dark,app-icon,mark-mono}.svg`. Compared on the "Logo variations" board in the figcraft file (`docs/design/mocks/logo-variations.png`).
  Decided 2026-12-16 by the person: Aviary tokens, used everywhere. Original options: (1) colours: as received (copper keyhole) or Aviary tokens (ink and goldfinch; the brief rejected a terracotta accent); (2) placement: proposed app-icon tile in the header (28-32px) and on sign-in (44px), on-light/on-dark marks for docs.
  Work: replace `AviaryLogoMark`'s painter with the cage (circle, cage outline, two bars, keyhole; strokes scale with size, so no SVG package is needed); draw a simplified 16px cut (cage outline and keyhole, heavier strokes) for the favicon; regenerate `aviary_web/web/favicon.png` and `web/icons/*` from the app icon; replace `assets/branding/aviary-mark.svg`; update the brief's Mark section and the Header component in the figcraft file.
  Files: `aviary_web/lib/src/shared/widgets/aviary_logo.dart`, `aviary_web/web/favicon.png`, `aviary_web/web/icons/*`, `aviary_web/web/manifest.json` (theme colours), `assets/branding/*`, `docs/design/identity-brief.md`.
  Done when: header, sign-in and favicon show the new mark at 1x and 2x in light and dark; the 16px favicon reads as a cage; tests and analyze pass.

## Risks
| Risk | Impact | Mitigation |
|---|---|---|
| Schibsted Grotesk only ships as a variable font | Med: weights may all render as 400 on web | T1 checks weights visibly; use `FontVariation` if needed |
| Big page files (1–2k lines) make diffs hard to review | Med | One page per task; restyle in place, no refactors beyond what the mock needs |
| Parallel workers in one working tree | Med: edits collide | Phase 2 tasks share no files; arb is frozen after T2 |
| Existing tests assert old colours or copy | Low | Update the assertions in the same task |

## Open questions
- None blocking. Footer: removed unless the person wants it back at Checkpoint A.
- kelpie is held by another repo's lead, so this plan uses collie and corgi only.
