# Aviary web: visual identity brief (v1, draft)

Supersedes the Stitch contract in `SPEC-portal-web.md` §2 once approved.

## Subject
Aviary is a private Dart/Flutter package registry. Customers browse a catalog, request access, and pull packages with `dart pub`. Admins triage access requests, set package visibility tiers, and issue tokens.

- Primary job (customer): find a package and get it into `pubspec.yaml`.
- Primary job (admin): clear the access-request queue.

## Concept: field register
Every package is logged in a register, the way a field guide logs species. That idea appears in the structure and colour only. No bird illustrations, no feathers on cards.

## Colour

| Token | Light | Dark | Role |
|---|---|---|---|
| paper | `#EEF2EF` lichen | `#10181F` night roost | canvas |
| leaf | `#FFFFFF` | `#18232C` | raised surface (panels, rows on hover) |
| ink | `#14212B` | `#E4EAE6` | text, register rules |
| moss-ink | `#5B6B66` | `#8FA19B` | secondary text |
| goldfinch | `#E8B520` | `#E8B520` | the single accent: primary button, active nav. Text on it is always ink. Hover `#D6A514` / `#F0C43E`. |
| focus | `#14212B` | `#E4EAE6` | 2px keyboard focus ring. Goldfinch is too light against paper (under 3:1) to work as a ring. |
| kingfisher | `#0F6F80` | `#5BB8C6` | links, package names |
| rust | `#A8402B` | `#E07A62` | errors and the decline action only |
| moss | `#3E7D4F` | `#6FBF84` | success, approved |

Contrast rule: goldfinch is a fill colour, never a text colour on paper.

## Type
- UI and headings: **Schibsted Grotesk** (400, 500, 600, 700). Scale 13 / 15 / 18 / 24 / 36, line height 1.45 for body text. Page titles are 36 on desktop and 24 on phones.
- Code only: **IBM Plex Mono** for package names in the install command, version strings, and tokens. Package names in lists use Schibsted 500 in kingfisher.
- Sentence case everywhere. No all-caps labels or eyebrows.

## Shape
Radius follows hierarchy: 0 for register rows, 4px for inputs and buttons, 10px for panels. One shadow, only on floating layers (menus, dialogs). Panels use a 1px ink rule at 12% opacity.

## Layout
Left-aligned, max content width 1120px.

```
Header   [mark Aviary]   [ search packages............ ]   Packages  Admin(3)  Tokens  ◐
List     register table: name + description | latest | tier | updated     (no card grid)
Detail   ┌ name, version, description ──────────┐ ┌ Install (sticky) ──────┐
         │ tabs: Readme · Versions · Changelog  │ │ dart pub add <name>    │
         │                                      │ │   --hosted-url …  [Copy]│
         └──────────────────────────────────────┘ │ access: active / request│
                                                   └────────────────────────┘
Admin    one-line stat strip (pending · subscriptions · storage)
         queue list, each request with Approve / Decline inline
         visibility table with inline tier menu
Tokens   table plus an "Issue token" panel; a new token is shown once in a mono block
Login    narrow form on paper, mark above it
```

## The one bold element
The install panel: an ink block (paper-coloured text, goldfinch caret and Copy button) holding the exact `dart pub add` command. It is the product's core job, so it gets the visual weight. Everything else stays quiet.

## Responsive
Phone mocks (390px) are in the figcraft file. Below about 720px:
- Header: mark, a search button and a menu button. The menu button shows a dot when requests are waiting.
- Register and tables: each row stacks into name, description and one wrapping meta line.
- Package detail: the install panel moves above the tabs. The command breaks onto three lines so it never clips.
- Admin requests: the selects sit side by side, with Approve full width below them.
- Size text containers with min and max widths, not fixed widths, so longer labels wrap.

## One primary action per view
Goldfinch marks one action per view. On Tokens, after a token is issued, Copy token is primary and the issue button becomes an outlined "Issue another".

## Motion and states (emil-design-eng)
See the "States & motion" board in the figcraft file.
- Press: scale to 0.97 in 120ms, ease-out `cubic-bezier(0.23, 1, 0.32, 1)`.
- Copy: the label crossfades to a check and "Copied" in 150ms with a 2px blur, holds 2s, then reverts. No flash on the block.
- Menus and selects: 180ms ease-out from the trigger, scale from 0.97 plus fade.
- Approve or decline: the row fades and collapses in 200ms.
- No animation for the `/` shortcut, tab switches, theme toggle or navigation.
- Hover styles only on devices with a mouse. Reduced motion keeps the fades and drops scale and collapse.

## Account menu
Added after the first build: there was no way to sign out on desktop. Mocks: "Account menu" boards in the figcraft file, `docs/design/mocks/account-menu-*.png`.
- Trigger: the account's initial in a 32px ink disc, beside the theme button at every desktop width. Tooltip: the email.
- Menu: 264px, leaf, 1px rule, radius 10, the one floating shadow. The email (15 semibold), the role ("Admin account"), a rule, then Sign out with its icon.
- Sign out is ink. Rust stays for errors and Decline only.
- Opens on click, Enter or Space: 180ms ease-out from the trigger, scale 0.97 plus fade. Escape or an outside click closes it and focus returns to the trigger. Reduced motion: fade only.
- Phone: the same identity block heads the existing menu, and Sign out is its last item.

## Mark
The birdcage (T13, decided 2026-12-16): a hanging ring, a domed cage with two bars, and a keyhole. Drawn on the "Logo variations" board; sources in `assets/branding/`.
- App-icon tile: ink cage and keyhole on a goldfinch tile (radius 22%), the mark at 80% of the tile. Used in the header (30px), on sign-in (44px) and as the favicon.
- Plain marks: ink cage with a goldfinch keyhole on light; the dark-mode ink cage with a goldfinch keyhole on dark; one colour (`currentColor`) for everything else.
- Below 24px, use the simplified cut: no bars, heavier strokes (`web/favicon.svg`).
- No copper. The received files used a copper keyhole; the brief keeps goldfinch as the only accent.

## Self-review against generic defaults
- The current slate + indigo, identical rounded cards, and Geist + JetBrains Mono setup is the generic SaaS kit. All of it is replaced.
- Rejected: cream background with a terracotta accent, and near-black with an acid accent. Lichen paper with a goldfinch accent was chosen instead.
- Rejected: three big-number stat cards on the admin page. Replaced with a one-line stat strip, because the queue is the admin's job.
- Rejected: mono for small labels. Mono is used for code only.
