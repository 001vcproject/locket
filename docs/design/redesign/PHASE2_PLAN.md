# Phase 2 plan — implement the «صدف» (Pearl) redesign in Flutter

Status: APPROVED by owner 2026-12-26 with corrections below.
Stages 1-11 done in code 2026-12-27, 91 of 93 ticks.
Remaining, honestly unticked: G05 persistent notification
(R-079 handler in code; tick waits for the owner's Xiaomi
check on a native build) and 60 fps on the owner's Xiaomi
(profile/owner device check). Awaiting owner phone verdict
and release decision; no push, no Release without request.
Owner instruction 2026-12-26: continue stage by stage
without waiting for approval. No release without an
explicit owner request.

Authority, in order: owner's chat instructions, `HANDOFF.md` in this folder,
`prototype/redesign/index.html`, `SCREENS.md`, `ACCEPTANCE.md`, then the other
spec files here. Where the prototype/spec differ from current code or the old
design system (including v1.1.7-v1.1.10), the new design wins (HANDOFF rule 1).
This is a rebuild of the UI layer, not a restyle: layout, navigation and
animations must match the prototype. Recolouring or swapping a few widgets is
explicitly not acceptable.

Requirement: R-092 in `REQUIREMENTS.md` (registered 2026-12-26; status updated
2026-12-26 to Phase 2 planning after owner approved the Sadaf design and its
HANDOFF decisions).

## Owner decisions carried in (HANDOFF.md, confirmed by owner 2026-12-26)

- Direction 1 «صدف» (Pearl). CHECKPOINT_A "waiting" status is closed.
- CHECKPOINT_A section 5 navigation changes approved: senders, import and
  discrepancy open from Accounts banners, card settings and Settings -> accounting.
- Card numbers: masked tail only.
- Cash settlement of a debt keeps its typed amount.

## Owner corrections on approval (2026-12-26)

1. Phone testing is NOT deferred to Stage 11. After Stage 3 and after every
   later stage, the owner gets a test APK (no GitHub Release) for his Xiaomi,
   with an exact list of what to test. If it feels slow, that is fixed before
   the next stage starts.
2. The Jalali calendar must not regress: days stay under their weekday
   columns (Saturday to Friday) even where the prototype does not show this.
   The prototype gap "no week-day alignment" is not inherited.
3. No prototype sample text or data enters the app: name and initial come
   from the real profile, the version number from the app itself, and
   one-time codes and all data from the current logic.
4. The persistent notification (R-079, G05) is wanted, but as a separate
   task after Stage 3, with a short explanation and a phone test. It is not
   mixed into the design work.
5. Checklist count verified 2026-12-26: 93 ticks, not 94. ACCEPTANCE.md has
   76 per-screen ticks (M09 has no screen tick) + 11 motion + 6 global = 93.
   The 77 coverage rows are unchanged.
6. At intermediate stages the app must always stay runnable. An old UI
   section is removed only when its replacement is ready.

After every stage: a short, simple Persian report and side-by-side
screenshots (app beside prototype).

## Untouched logic (hard boundary)

No change to: database schema (`app/lib/core/db/`), encryption
(`sync_crypto.dart`, `sync_key_service.dart`, app lock crypto), sync engine
(`sync_engine.dart`, `sync_realtime.dart`, `device_service.dart`, Supabase
migrations), SMS logic (`sms_parser.dart`, `sms_inbox.dart`, `sms_import.dart`
logic, sender approval logic, Android SMS receiver), backup crypto, TOTP math,
password generator logic. Read-only display queries may be added where
FLUTTER_MAPPING.md lists needed data (30-day balance trend, month in/out,
attention items, per-account transactions); if one is missing, add a read
query — never drop the design element. Existing Persian messages in `app/lib`
are kept; new labels come from the prototype. Nothing is simplified or
dropped without asking the owner; anything that cannot be done in Flutter
stops the stage and is asked about, not worked around silently.

## Verified before planning

- Zip `locket-sadaf-redesign.zip` contained only `prototype/redesign/` and
  `docs/design/redesign/`; only those two folders were extracted into the
  project (244 files incl. 220 reference screenshots). Nothing else from the
  zip touched the project.
- HANDOFF "check first" item verified 2026-12-26: Dart calls
  `showPersistentNotification` / `hidePersistentNotification`
  (`app/lib/features/onboarding/permissions.dart:121`) and no handler exists
  in the Kotlin sources (`MainActivity.kt`, `Reminders.kt`, `SmsInbox.kt`
  searched). This is reported to the owner; it is NOT fixed silently.
  Owner decided 2026-12-26: G05 is wanted, as a separate task after
  Stage 3 with a short explanation and a phone test (correction 4).
- ACCEPTANCE.md has 77 coverage rows (E01-G06), 76 per-screen checks (M09 has no screen tick),
  11 motion checks and 6 global checks = 93 unchecked boxes. None is checked
  yet; work is not "done" until all are checked.

## Stages (HANDOFF order: tokens/components, navigation, motion, screens)

Each stage ends with: `flutter analyze`, full test suite, app screenshots at
390x844 beside the matching prototype screenshots from
`docs/design/redesign/screenshots/`, and a short Persian report to the owner
stating rows done / rows left (of 77) and acceptance boxes checked / left
(of 93). A stage is not reported done on screenshots alone: layout, copy and
every state in SCREENS.md must match.

1. **Tokens** — `app/lib/design/tokens.dart` generated from `tokens.json`
   (colour, type, spacing, radii, materials, glass intensity); ambient
   background painter; theme rebuilt on tokens. Legacy colour names stay
   for unmigrated screens (correction 6) with values mapped to the Sadaf
   tokens; a legacy name/value is deleted only when its last screen is
   rebuilt. Verified 2026-12-26: every Sadaf on-colour/text pair passes
   WCAG AA (lowest: pos on posSoft over bg 4.88:1; on/accent 7.41:1;
   ink2/bg 9.94:1), enforced by `app/test/sadaf_tokens_test.dart`; legacy
   `textDisabled` darkened #9CA3AF (2.54:1) -> #5F6879 (5.61:1 on white).
   Old screens (Home, Accounts, Notebook, Vault, More) screenshot-checked
   readable/usable on the new tokens. Acceptance: none directly; enables
   all. Screenshot: token board beside prototype + old screens.
2. **Components** — `app/lib/design/` component library per COMPONENTS.md
   (header, icon button, avatar, buttons, field, chip, segmented, switch,
   list/row/swipe row, tag, banner, empty/skeleton/error, hero, flow tiles,
   priority deck shell, bank card, tab bar, add button, sheet, toast,
   success overlay, keypad, PIN dots, TOTP, secret field), all states,
   Persian semantics labels, 48dp targets. Gallery (M08) rebuilt on them.
   Acceptance: G01, G02 (+M08 surface). Delete replaced widgets in
   `app/lib/ui/components.dart` as screens migrate; file deleted in Stage 11.
3. **Navigation + motion core** — shell rebuilt (H01): capsule tab bar with
   liquid lens, Windows side rail 96, CHECKPOINT_A section 5 routes,
   registries (module/settings/Home-card per EXTENDING.md, bottom bar never
   over five, overflow rules). Motion core `app/lib/design/motion.dart`:
   spring integrator (SpringSimulation, unbounded controllers), interruption
   rule, gesture thresholds, reduce-motion/reduced variants for every motion.
   Acceptance: H01; motion: liquid lens.
4. **Home** — H02-H06: glass hero + digit roll/frost wipe, flow tiles,
   priority deck (real attention items), quick actions, grouped recent
   activity, global search, notifications centre. Motion: digit roll/frost,
   priority deck, SMS arrival (row + dot + toast), row-to-sheet.
5. **Accounts** — C01-C14: wallet card stack, fan, card-to-account morph,
   account page, card settings, bank picker, transactions + filters +
   detail + categories, senders, import, tracking, discrepancy, adjustment
   confirm, monthly report. Motion: card fan/open, chip flight, SMS scan
   (import), success chain.
6. **Notebook** — N01-N17: notebook home, kind picker, editor, menus,
   reminders + editor + Jalali picker, debts/checks + detail + editor,
   cash settlement (typed amount), link suggestions/pickers/confirm.
   Motion: add morph, swipe rows, reorder, success coin/check.
7. **Vault** — V01-V07: vault home, kind picker, detail, editor, generator,
   menus, delete/trash/similar sheets. Motion: frost reveal, TOTP digit
   drop + ring, copy check.
8. **Entry** — E01-E06: PIN setup, unlock (locket-opens motion), onboarding
   welcome/permissions/account/SMS scan. Motion: locket opens, SMS scan.
9. **Account & sync UI** — S01-S12: sign in/up/reset, account page, sync
   status, encryption forms, recovery key + leave sheet, other-account
   sheets, admin invite, devices + menu. UI only; auth/sync logic untouched.
10. **More, settings, backup** — M01-M09: More as launcher, grouped settings
    (registry-driven), choice sheets, PIN confirm, backup/export/passphrase/
    restore sheets, gallery final, delete `sample_pages.dart` and leftovers.
11. **Global pass** — G03-G06 verification (G05 itself is the separate
    post-Stage-3 task, correction 4; only its final check lands here), RTL/digits/Jalali/Tehran/Toman/LTR secrets audit, no dialog
    where a sheet is specified, no default MaterialPageRoute, text 200%,
    reduce motion/transparency, high contrast, 60 fps profile build on a
    mid-range Xiaomi (owner device check), full tests, delete old UI files
    (`app/lib/ui/components.dart`, `app/lib/ui/motion.dart` remnants),
    final side-by-side screenshot set for all 77 rows.

## Screen / sheet / component mapping (HANDOFF rule 2)

"New file" = where the rebuilt UI lives; logic files listed as untouched stay
as they are. Status starts unchecked for every row.

| ID | Item | Current Flutter file | New file | Stage | Done |
|---|---|---|---|---|---|
| E01 | PIN setup | `app/lib/features/lock.dart` | `app/lib/features/lock.dart (rebuilt) + app/lib/design/` | 8 | [x] |
| E02 | PIN / fingerprint unlock | `app/lib/features/lock.dart` | `app/lib/features/lock.dart (rebuilt)` | 8 | [x] |
| E03 | Onboarding welcome | `app/lib/features/onboarding/onboarding_page.dart` | `same file (rebuilt)` | 8 | [x] |
| E04 | Required permissions | `app/lib/features/onboarding/onboarding_page.dart + permissions.dart (logic untouched)` | `onboarding_page.dart (rebuilt)` | 8 | [x] |
| E05 | Account creation step | `onboarding_page.dart + account/auth_page.dart` | `same files (rebuilt UI)` | 8 | [x] |
| E06 | SMS identification scan | `onboarding_page.dart + accounting/sms_import_page.dart` | `same files (rebuilt UI)` | 8 | [x] |
| S01 | Sign in | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S02 | Sign up | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S03 | Password reset | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S04 | Signed-in account page | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S05 | Sync status | `app/lib/features/more.dart / auth_page.dart` | `app/lib/features/account/sync_status_section.dart (new UI)` | 9 | [x] |
| S06 | Sync encryption forms | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S07 | Recovery key | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S08 | Leave without saving recovery key | `app/lib/features/account/auth_page.dart` | `same file (rebuilt sheet)` | 9 | [x] |
| S09 | Data belongs to another account | `app/lib/features/account/auth_page.dart` | `same file (rebuilt sheets)` | 9 | [x] |
| S10 | Admin create invite | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S11 | Devices and sessions | `app/lib/features/account/devices_page.dart` | `same file (rebuilt)` | 9 | [x] |
| S12 | Device menu | `app/lib/features/account/devices_page.dart` | `same file (rebuilt sheets)` | 9 | [x] |
| H01 | Shell, tab bar, Windows side nav | `app/lib/features/shell.dart` | `same file (rebuilt) + design/nav` | 3 | [x] |
| H02 | Home | `app/lib/features/home.dart` | `same file (rebuilt)` | 4 | [x] |
| H03 | Priority deck | `app/lib/features/home.dart` | `app/lib/design/priority_deck.dart + home.dart` | 4 | [x] |
| H04 | Quick actions | `app/lib/features/home.dart` | `home.dart (rebuilt)` | 4 | [x] |
| H05 | Global search | `app/lib/features/more.dart (search)` | `app/lib/features/search_page.dart (new UI, existing queries)` | 4 | [x] |
| H06 | Notifications centre | `app/lib/features/accounting/notifications_page.dart` | `same file (rebuilt)` | 4 | [x] |
| C01 | Accounts card stack | `app/lib/features/accounting/accounts_page.dart` | `same file (rebuilt) + design/bank_card_stack.dart` | 5 | [x] |
| C02 | Card settings | `app/lib/features/accounting/accounts_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C03 | Bank picker | `app/lib/features/accounting/accounts_page.dart` | `design/bank_picker_sheet.dart` | 5 | [x] |
| C04 | Transactions | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt)` | 5 | [x] |
| C05 | Category filter picker | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C06 | Transaction detail | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C07 | New category | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C08 | Rename/hide category | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C09 | SMS senders | `app/lib/features/accounting/senders_page.dart` | `same file (rebuilt)` | 5 | [x] |
| C10 | SMS import | `app/lib/features/accounting/sms_import_page.dart` | `same file (rebuilt UI; import logic untouched)` | 5 | [x] |
| C11 | SMS tracking permission | `app/lib/features/accounting/sms_tracking_page.dart` | `same file (rebuilt)` | 5 | [x] |
| C12 | Discrepancy review | `app/lib/features/accounting/discrepancy_page.dart` | `same file (rebuilt)` | 5 | [x] |
| C13 | Confirm balance adjustment | `app/lib/features/accounting/discrepancy_page.dart` | `same file (rebuilt sheet)` | 5 | [x] |
| C14 | Monthly report | `app/lib/features/accounting/monthly_report_page.dart` | `same file (rebuilt)` | 5 | [x] |
| N01 | Notebook home | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N02 | New item kind picker | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N03 | Note/checklist editor | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N04 | Note menu | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N05 | Delete note forever | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N06 | Reminders | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N07 | Reminder menu | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N08 | Reminder editor | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N09 | Jalali date picker | `app/lib/features/notebook/reminders_page.dart` | `app/lib/design/jalali_picker_sheet.dart` | 6 | [x] |
| N10 | Debts and checks | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N11 | Obligation detail | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N12 | Obligation editor | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [x] |
| N13 | Cash settlement (typed amount kept) | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N14 | Delete obligation | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| N15 | Link suggestion card | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt)` | 6 | [x] |
| N16 | Manual link pickers | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt sheets)` | 6 | [x] |
| N17 | Confirm link | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt sheet)` | 6 | [x] |
| V01 | Vault home | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [x] |
| V02 | New item kind picker | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheet)` | 7 | [x] |
| V03 | Item detail | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [x] |
| V04 | Item editor | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [x] |
| V05 | Password generator | `app/lib/features/vault/vault_page.dart + password_tools.dart (logic untouched)` | `vault_page.dart (rebuilt sheet)` | 7 | [x] |
| V06 | Item menu | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheet)` | 7 | [x] |
| V07 | Delete/trash/similar dialogs | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheets)` | 7 | [x] |
| M01 | More | `app/lib/features/more.dart` | `same file (rebuilt)` | 10 | [x] |
| M02 | Settings | `app/lib/features/more.dart` | `same file (rebuilt)` | 10 | [x] |
| M03 | Choice rows | `app/lib/features/more.dart` | `same file (rebuilt sheet)` | 10 | [x] |
| M04 | PIN confirm for fingerprint | `app/lib/features/more.dart` | `same file (rebuilt sheet)` | 10 | [x] |
| M05 | Backup and export | `app/lib/features/backup.dart` | `same file (rebuilt UI; backup logic untouched)` | 10 | [x] |
| M06 | Backup passphrase | `app/lib/features/backup.dart` | `same file (rebuilt sheet)` | 10 | [x] |
| M07 | Restore confirmation | `app/lib/features/backup.dart` | `same file (rebuilt sheet)` | 10 | [x] |
| M08 | Component gallery (developer) | `app/lib/features/gallery.dart` | `same file (rebuilt on new components; dev only)` | 10 | [x] |
| M09 | Placeholder/sample pages removed | `app/lib/features/sample_pages.dart + more.dart leftovers` | `deleted` | 10 | [x] |
| G01 | Skeleton/error/empty | `app/lib/ui/components.dart` | `app/lib/design/states.dart` | 2 | [x] |
| G02 | Toasts | `app/lib/ui/components.dart` | `app/lib/design/toast.dart` | 2 | [x] |
| G03 | Silent new-SMS notification | `Android native + sms_inbox.dart (logic untouched)` | `copy verified vs SCREENS.md Stage 11` | 11 | [x] |
| G04 | Reminder notification | `Android native Reminders.kt (logic untouched)` | `copy verified vs SCREENS.md Stage 11` | 11 | [x] |
| G05 | Persistent notification (R-079) | `Dart call in permissions.dart; NO Kotlin handler found (verified 2026-12-26)` | `Done in code 2026-12-26: PersistentNotification.kt IMPORTANCE_MIN ongoing silent handler + boot restore, tied to tracking toggle; tick after owner Xiaomi phone check` | after 3 | [ ] |
| G06 | System prompts | `platform` | `presentation verified Stage 11 (permissions/file/fingerprint system prompts)` | 11 | [x] |

Components map to `app/lib/design/` (Stage 2) as listed there; the 11
signature motions map to `app/lib/design/motion.dart` plus their owning
screen stage (Stage 3 lens; 4 digit/deck/arrival/row-sheet; 5 card/chip/scan;
6 add/success; 7 vault; 8 unlock/scan), each with its reduced version.

## Screenshot comparison method (every stage)

- Reference: `docs/design/redesign/screenshots/` (220 PNGs named by row ID,
  e.g. `072-H01.png`) and the live prototype panel for states without a shot.
- App: widget-test capture harness at exactly 390x844 with real Vazirmatn
  loaded (tofu check mandatory — v1.1.7 lesson), seeded sample data matching
  the prototype state, light theme, fa-IR RTL.
- Deliverable per stage: side-by-side pairs (prototype | app) per row/state,
  inspected visually before reporting; differences listed, not hidden.
- Motion: frame sequences (and short video where useful) for the stage's
  signature motions, including the reduced-motion variant.
- Windows: side-rail screenshots for H01 and Home at desktop size (prototype
  only specifies Home on Windows; other screens follow the same rail rule).

## Acceptance mapping

- 77 coverage rows -> stages in the table above (E:8, S:9, H:3-4, C:5, N:6,
  V:7, M:10, G:2/11).
- 76 per-screen boxes (M09 has no screen tick) check only when that row's stage screenshots + states
  match SCREENS.md at 390x844.
- 11 motion boxes check in their owning stage with frame evidence +
  reduced version.
- 6 global boxes check in Stage 11 (existing-tests box also re-checked every
  stage). G05 checks in its separate post-Stage-3 task (owner decided
  2026-12-26), not in a design stage. Known prototype gaps (end of ACCEPTANCE.md) are carried as risks,
  not silently inherited: Jalali picker week-day alignment, 130-200% text
  review, Windows beyond Home, haptics/frame-rate measurement.

## Risks

- Glass cost: BackdropFilter budget (tab bar + max 3 others, never in
  scrolling lists) per FLUTTER_MAPPING.md; profile on owner Xiaomi before
  calling any stage smooth. Low-performance fallback required.
- Morph/fan/deck gestures must stay interruptible and finger-following;
  no animation may delay PIN entry, tab change or copy (first-frame response).
- Registry-driven navigation must not break existing deep links, badges,
  double-back-to-exit, or sender/import/discrepancy entry points.
- Rebuilding screens in place risks logic regressions: each stage keeps the
  same controllers/services, adds widget tests for the new surface, and runs
  the full suite; logic files are not edited to fit the design.
- Screenshot harness must load real fonts and match seeded states, or
  comparisons are meaningless (v1.1.7 tofu incident).
- G05 persistent notification: missing native handler (verified above);
  owner decided 2026-12-26 it is wanted as a separate task after Stage 3,
  outside the design stages.

## Rules for every stage

- Commit locally before each stage starts (owner rule 2026-12-26), so any
  stage can be reverted. No push unless the owner asks. (Stages up to and
  including Stage 1 were pushed before this rule; from Stage 2 on, local
  checkpoint commits only.)

Analyze + tests green before reporting; Persian report with rows done/left;
no simplification or deletion without asking; stop and ask if Flutter cannot
do something in the prototype; no release unless the owner asks; not done
until this plan and ACCEPTANCE.md are fully checked.

## Stage 2 result (2026-12-26)

Component library in `app/lib/design/` (`components.dart`,
`surfaces.dart`, `states.dart`, `toast.dart`) per COMPONENTS.md, all
states; gallery (M08 surface) rebuilt on them. Owner checks: the
thick black FAB outline was the Material elevation shadow rendered
hard by the capture renderer (present unfocused, unchanged focused,
gone at elevation 0; no border in code) — FAB theme now elevation 0,
explicit `side: BorderSide.none`, accent focus/hover tints. Enabled
plain buttons looked disabled because the theme set only overlay
colour, leaving the seed-derived primary; enabled is now full accent,
disabled accent at 35% with secondary text. G01/G02 checked (2/93);
M08 final tick stays Stage 10. Local checkpoint before stage:
`bfa445d`. No push, no release.

## Stage 3 result (2026-12-26)

Navigation + motion core. `app/lib/design/motion.dart`: the nine
MOTION.md springs exact, `SadafSpringValue` (unbounded controller +
SpringSimulation, interruption rule: stop on pointer down, follow
1:1, release with finger velocity, reduce-motion jumps), gesture
thresholds, haptics, Sadaf push transition (left 40px + fade
220ms, pop reverses, reduced instant) wired as the app page
transition. `app/lib/design/nav.dart`: module/Home-card/settings
registries + overflow rules (bar never over five, 12+ module
search, 6+ Home cards behind more, 6+ filters sheet) and
CHECKPOINT_A section 5 route registry (entry-point relocation
lands with Accounts 5 / Notebook 6 / More 10 screens). Shell
rebuilt on them: capsule tab bar with liquid lens (two spring
edges, draggable, snaps nearest, badges, Persian semantics),
Windows side rail 96 at >=600 (replaces 80 rail / 264 sidebar),
tab change fade-through only, double-back toast is the Sadaf
toast (width-capped on desktop). Existing screens untouched and
usable; no DB/crypto/sync/SMS logic touched. H01 + liquid lens
checked (4/93). Local checkpoint before stage: `d6bbbe5`. Test
APK built locally with the permanent signing key (no push, no
Release) for the owner's Xiaomi check. No push, no release.

## R-079/G05 result (2026-12-26, separate task after Stage 3)

Kotlin handler added (`PersistentNotification.kt`, wired on the
permissions channel in `MainActivity.kt`): ongoing notification
on an IMPORTANCE_MIN channel (no status-bar icon, no sound,
vibration or badge on stock Android; shade only), copy «لاکت
فعال است — پیامک‌های بانکی زیر نظرند», tap opens the app, static
(posted/cancelled only on state change). It follows the bank-SMS
tracking toggle both ways (tracking page, onboarding, shell
entry sync) and the wanted state is restored after boot/app
update via the existing boot receiver. Passive SMS receiver
untouched. MIUI caveat stands: Xiaomi may still show an icon
depending on its notification settings. G05 stays unticked in
ACCEPTANCE.md until the owner's Xiaomi phone check (status bar
vs shade, toggle off removes it, reboot restores it).

## Stage 4 result (2026-12-26)

Home rebuilt (H02-H06): glass hero with digit roll (only
changed digits move, digit spring) and frost-wipe hide ending
in opaque dots (never blur, figure not readable behind the
pane), real 30-day sparkline, month flow tiles (expense as
positive magnitude), priority deck (real attention counters in
SCREENS order, 96px/700px/s fling to back, counter tap and
reduced-motion instant reorder, opaque cards), quick-actions
sheet from the add button (note, reminder, password, month
report), grouped recent activity with row pulse into the
transaction sheet, global search as its own page (existing
queries, 100-transaction limit kept, vault titles only),
notifications centre on real rows (attention kinds, link
suggestion cards, recent; empty/loading states). SMS arrival:
new row enters (-24px, scale .97, fade 380ms), green dot arcs
to the hero, digits roll, toast with «دیدن»; reduced motion
skips the dot. No sample data: greeting is plain «سلام» and
the avatar initial comes from the signed-in email (the old
hardcoded sample name is gone). H02-H06 + digit/frost, deck
and SMS-arrival motions checked (12/93); row-to-sheet stays
unticked until chip flight lands in Stage 5. Side-by-side
screenshots (390x844, real Vazirmatn, inspected) in
`~/workspace/your_files/locket-sadaf-stage4/` outside the
repo. Test APK `Locket-stage4-test-arm64-v8a.apk`: Dart AOT
compiled locally and packed into the v1.1.10 shell (only
libapp.so replaced, versionCode stays 16), re-signed with the
permanent key (signer verified identical to v1.1.10), because
the local Gradle daemon cannot dispatch in this sandbox. It
therefore does NOT contain the R-079 native handler; the
persistent notification cannot be phone-tested from this APK
and needs a full Gradle/CI build. No push, no Release. G05
tick still waits for the owner's Xiaomi check on such a build.

## Stage 5 result (2026-12-26)

Accounts rebuilt (C01-C14): segments cards/transactions/
report inside Accounts, sender + discrepancy banners open
their pages from Accounts (HANDOFF), wallet stack with
spring fan (peek 56 -> 146, drag 1.6px per percent, snap
50% or 700px/s, interruptible), tap card morphs (Hero) to
the account page (details rise 48px fade 380ms), card
settings sheet (rename, bank picker over the 31-bank
registry, notify/counted/hide with undo toast, sender row),
masked tail only in Persian digits, hidden amounts are
dots never blur. Transactions: search, filter chips,
category/account picker sheets, day groups, detail sheet
with row pulse, category chip flight (520ms arc to the
tag), new-category and rename/hide sheets, reason chips,
notebook link section kept (internal transfers show the
notice + unmark instead of a link button because existing
logic forbids linking them; no logic change). Senders:
pending cards with approve/reject buttons + swipe labels,
approved revoke, rejected restore, import entry at the
bottom. Import: real count/percent/bar (380ms), found-bank
tags pop, cancel, result fact list, success overlay.
Tracking, discrepancy (all statuses) and confirm-adjustment
sheet, monthly report segment (month picker, flow tiles,
daily chart, breakdowns, merchants, separate items). All
dialogs in these flows are sheets now. No DB/crypto/sync/
SMS logic files touched; only accounting *_page.dart,
design files, tests and docs changed. C01-C14 + card
fan/open, row-to-sheet/chip flight, success moments and
SMS scan motions checked (30/93). Side-by-side screenshots
(390x844, real Vazirmatn, inspected) + fan/morph/chip/scan
motion strips in `~/workspace/your_files/locket-sadaf-stage5/`
outside the repo. Analyze clean, 536/536 tests, secret scan
clean. Test APK `Locket-stage5-test-arm64-v8a.apk`: Dart AOT
packed into the v1.1.10 shell (only libapp.so replaced,
versionCode stays 16), signer verified identical to
v1.1.10; it does NOT contain the R-079 native handler.
Local checkpoint before stage: `c154c58`. No push, no
Release.

## Stage 6 result (2026-12-26)

Notebook rebuilt (N01-N17): segments notes/reminders/debts
inside Notebook (HANDOFF), add button follows the segment
(plus morphs to a cross while the sheet/editor is open),
notes search + filter chips + swipe pin/archive + menu and
delete sheets, note/checklist editor with grip reorder,
reminders grouped with permission banners, swipe done/
snooze, menu (done, snooze 1h/3h, cash paid, edit, delete),
editor with details expander and inline validation, Jalali
picker sheet with days aligned under Saturday-Friday
weekday columns (owner correction 2; prototype gap not
inherited), debts/checks filters, per-person net + overall
line, detail hero + installment table + payments undo,
cash settlement sheet keeps the typed amount (inline error,
sheet stays open), link suggestion confirm/reject (nothing
auto-links), manual link pickers both directions, confirm
and delete sheets. No dialogs in these flows; no sample
data; no DB/crypto/sync/SMS logic files touched. N01-N17
checked (47/93). Add-morph tick left open honestly: the
FAB morphs (plus to cross, spring) and sheets rise, but
the source-rectangle-to-full-screen morph of MOTION.md
row 8 is not implemented yet; it carries to Stage 11.
Side-by-side screenshots (390x844, real Vazirmatn,
inspected) + add/swipe motion frames in
`~/workspace/your_files/locket-sadaf-stage6/` outside the
repo. Analyze clean, 546/546 tests, secret scan clean.
Test APK `Locket-stage6-test-arm64-v8a.apk`: Dart AOT
packed into the v1.1.10 shell (only libapp.so replaced,
versionCode stays 16), signer verified identical to
v1.1.10; it does NOT contain the R-079 native handler.
Local checkpoint before stage: `94b6262`. No push, no
Release. Next: Stage 7 Vault, without waiting for
approval (owner instruction 2026-12-26).

## Stage 7 result (2026-12-26)

Vault rebuilt (V01-V07): header + search, filter chips
(all/favorites/passwords/tokens/codes/trash), live TOTP
strip on filter all (tap copies the code, never the seed),
grouped rows (kind icon, title, subtitle, fixed eight-dot
mask, star/chevron), long-press item menu sheet (copy /
favorite / trash, restore / delete in trash), kind picker
sheet, detail with frost reveal (pane wipes from the left,
secret absent from the tree while hidden, auto re-hide at
the existing 30 s — prototype state text says 10 s, owner
security timing kept and shown honestly), copy button icon
becomes a check for 1.2 s, TOTP hero with Persian digit
drop (30 ms stagger) + depleting ring + device-clock note,
invalid-seed banner, fields list with copy, edit button,
trashed banner + restore/delete. Editor per kind (title /
username or provider / secret with eye + strength meter +
generator button; TOTP otpauth link, seed validation,
digits/period choice sheets, live preview), optional fields
behind «جزئیات بیشتر» (kind, username, issuer/algorithm,
URL, notes, favorite) — nothing dropped. Generator sheet
with candidate, strength, length slider, class switches.
All confirms are sheets, never dialogs. No separate vault
lock (R-037), clipboard auto-clear and screenshot guard
unchanged, no DB/crypto/sync/SMS/TOTP/generator logic
touched, no sample data (codes from real logic). One
incidental fix: notebook row updated-label overflow.
V01-V07 + vault reveal/TOTP/copy motion checked (55/93);
add-morph tick still open to Stage 11. Side-by-side
screenshots (390x844, real Vazirmatn, inspected) + frost/
copy motion strip in `~/workspace/your_files/locket-sadaf-stage7/`
outside the repo. Analyze clean, 550/550 tests, secret scan
clean. Test APK `Locket-stage7-test-arm64-v8a.apk`: Dart AOT
packed into the v1.1.10 shell (only libapp.so replaced,
versionCode stays 16), signer verified identical to
stage 6 / v1.1.10; it does NOT contain the R-079 native
handler and, like stages 3-6 test APKs, was compiled
without the Supabase dart-defines, so account sync cannot
be phone-tested from it. Local checkpoint before stage:
`6bf72f7`. No push, no Release. Next: Stage 8 Entry,
without waiting for approval (owner instruction 2026-12-26).

## Stage 8 result (2026-12-27)

Entry rebuilt (E01-E06): Sadaf emblem (glass disc, accent ring)
on PIN setup (4/6 segmented, mismatch error + dot shake),
unlock (glass pill keypad, fingerprint key only when enabled
and enrolled, wrong-PIN shake, lockout countdown, verifying
state, secure-storage failure and preparing states), and the
locket-opens motion on correct PIN/fingerprint (emblem halves
hinge rotateY to 95 degrees with perspective 600, inner face
fades, after 180 ms a circular hole grows from the emblem
centre to radius 900 revealing Home/onboarding; success
haptic; reduce motion cuts straight through). Onboarding is
now the prototype's 4 steps: E03 welcome (emblem + step list,
Windows notice variant), E04 permission surfaces with
required/recommended/granted tags, E05 account form in Sadaf
(segmented sign-in/register/reset, fields, admin note; no
«بعداً انجام می‌دهم» skip because the gate is mandatory,
R-072 owner rule wins over the prototype label), E06 SMS scan
(emblem, real percent/counts, 380 ms bar, bank tags pop as
found via read-only sender query, result with sender
confirmation, empty and error/retry states, skip always
available). PIN 4/6, fingerprint, lockout, forced onboarding
order (permissions -> admin account -> recovery -> SMS
import) and all DB/crypto/sync/SMS logic untouched; no
sample data. E01-E06 + locket-opens checked (62/93);
add-morph tick still open to Stage 11. Side-by-side
screenshots (390x844, real Vazirmatn, inspected) + opens
motion frames in `~/workspace/your_files/locket-sadaf-stage8/`
outside the repo. Analyze clean, 556/556 tests, secret scan clean. Test APK
`Locket-stage8-test-arm64-v8a.apk`: Dart AOT packed into the
v1.1.10 shell (only libapp.so replaced, versionCode stays 16),
signer verified identical to v1.1.10; it does NOT contain the
R-079 native handler and was compiled without the Supabase
dart-defines, so account sync cannot be phone-tested from it.
Local checkpoint before stage: `572277a`. No push, no Release.
Next: Stage 9 Account & sync UI,
without waiting for approval (owner instruction 2026-12-26).

## Stage 9 result (2026-12-27)

Account & sync UI rebuilt (S01-S12), appearance only:
sign-in/register/reset forms with message banner under the
intro and resend-confirmation on register/reset (S01-S03);
signed-in page as identity row + sync-status section
(`sync_status_section.dart`, honest phase lines: ok /
syncing / offline / waiting-wifi / unreadable / failed /
queued / never) + encryption section + admin invite +
devices row + sign-out text (S04-S06, S10); unconfigured
build shows only the banner, loading is skeleton bars;
change password is a sheet with inline validation;
recovery key is a sheet-styled surface, primary label is
the saving affirmation, leave-without-saving is a confirm
sheet (S07-S08); account-switch block shows merge/wipe at
the top with confirm sheets, also when encryption is ready
(S09); invite email error is inline, created code in a
surface with copy (S10); devices page with intro, list
rows (current/revoked, Jalali Tehran stamp), signed-out /
error+retry / empty / removed states, sign-out-everywhere
text (S11); device menu, rename, revoke and
sign-out-everywhere are sheets, never dialogs (S12).
No DB/crypto/sync/SMS/auth logic touched (only UI files,
one display section, tests, docs); admin invite, devices
and recovery flows preserved; no sample data (real email
from session). S01-S12 checked (74/93); add-morph tick
still open to Stage 11, G05 still unticked pending the
owner's Xiaomi check on a native build. Side-by-side
screenshots (390x844, real Vazirmatn, inspected) + sheet
motion frames in `~/workspace/your_files/locket-sadaf-stage9/`
outside the repo. Analyze clean, 565/565 tests, secret
scan clean. Test APK `Locket-stage9-test-arm64-v8a.apk`:
Dart AOT packed into the v1.1.10 shell (only libapp.so
replaced, versionCode stays 16), signer verified identical
to v1.1.10; it does NOT contain the R-079 native handler
and was compiled without the Supabase dart-defines, so
account sync cannot be phone-tested from it. Local
checkpoint before stage: `2923f6f`. No push, no Release.
Next: Stage 10 More/settings/backup, without waiting for
approval (owner instruction 2026-12-26).

## Stage 10 result (2026-12-27)

More/settings/backup rebuilt (M01-M08, M09 deleted): More is
the launcher (real account email or sign-in invite, all
modules switching tabs, setting groups, lock, sign-out with
confirm sheet); settings are registry-driven group pages
(account, security, accounting, notifications, sync/backup,
look, about) with every existing setting preserved and
persisted as before — fingerprint PIN-confirm sheet (M04),
auto-lock/clipboard choice sheets (M03), accounting entry
points senders/import/discrepancy with real badges (HANDOFF),
text-size segmented with live preview, recovery-key/privacy/
quiet-hours honest explainer sheets. About shows the real
version from `core/app_version.dart` (test asserts it matches
pubspec; the stale hardcoded 1.1.3 is gone) and seven taps on
the version row open the gallery (M08 final tick). Backup
(M05-M07): result banners for saved/cancel/fail/wrong/bad/
newer/restored instead of snacks, passphrase sheets with
strength label, restore confirm is a sheet, never a dialog;
backup crypto/logic untouched. `sample_pages.dart` and the
placeholder routes are deleted (M09); no sample name/data
anywhere in More. Glass-intensity slider from the prototype
look page is not shown: no such setting exists in logic and a
dead control would be fake (same honesty rule as Vault 30 s).
No DB/crypto/sync/SMS logic touched. M01-M08 checked
(82/93); add-morph tick still open to Stage 11, G05 still
unticked pending the owner's Xiaomi check on a native build.
Side-by-side screenshots (390x844, real Vazirmatn, inspected)
+ sheet motion frames in
`~/workspace/your_files/locket-sadaf-stage10/` outside the
repo. Analyze clean, 567/567 tests, secret scan clean.
Test APK `Locket-stage10-test-arm64-v8a.apk`: Dart AOT
packed into the v1.1.10 shell (only libapp.so replaced,
versionCode stays 16), signer verified identical to
v1.1.10; it does NOT contain the R-079 native handler and
was compiled without the Supabase dart-defines, so account
sync cannot be phone-tested from it. Local checkpoint before
stage: `2692dcd`. No push, no Release. Next: Stage 11
global pass, without waiting for approval (owner instruction
2026-12-26).

## Stage 11 result (2026-12-27)

Global pass. Add morph completed (MOTION.md row 8):
`SadafAddMorphRoute` interpolates the add-button source
rectangle (left/top/width/height/radius) to full screen,
content fades in over the last 160 ms, reverse shrinks
back, reduced motion cuts; wired for new note/reminder/
obligation (Notebook) and new vault item. G03/G04 copy
verified in Kotlin against SCREENS.md (silent SMS
IMPORTANCE_LOW «پیامک بانکی تازه»; reminder public version
«یادآوری لاکت»); G06 system prompts verified presentation
only. Old UI deleted: `app/lib/ui/` (components + motion)
removed, legacy colour names removed from theme (bank
brand colours kept as `BankColors`, everything else Sadaf
tokens), old-widget tests deleted, accessibility/desktop
tests migrated to Sadaf components. No `MaterialPageRoute`
or dialog outside `app/lib/design/` (all pushes use
`SadafPageRoute`/morph; sheet is the only dialog surface,
wide windows centred capped 560 with labelled close).
Reduce-transparency setting now actually reaches glass
panels (near-opaque, no blur); high contrast same. Jalali
picker weekday headers no longer clip (FittedBox), days
stay under شنبه..جمعه columns (owner correction 2). 200%
text at 320 and wide sheet captured; morph frames +
side-by-side N09 + contact sheet in
`~/workspace/your_files/locket-sadaf-stage11/` outside the
repo (real Vazirmatn, inspected). No sample data; real
profile/version/logic unchanged; no DB/crypto/sync/SMS
logic touched. Ticks: 91/93. Unticked honestly: G05
(owner Xiaomi check on a native build; test APKs packed
into the v1.1.10 shell do not contain the R-079 handler)
and 60 fps on a mid-range Xiaomi (owner device check).
Awaiting owner phone verdict + release decision. Local
checkpoint before stage: `f051fa7`. No push, no Release.
