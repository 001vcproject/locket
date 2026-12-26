# Phase 2 plan — implement the «صدف» (Pearl) redesign in Flutter

Status: APPROVED by owner 2026-12-26 with corrections below. Stage 1 in
progress. No release without an explicit owner request.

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
  G05 stays blocked on the owner's decision.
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
   background painter; theme rebuilt on tokens. Old theme values deleted.
   Acceptance: none directly; enables all. Screenshot: token/gallery board
   beside prototype.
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
11. **Global pass** — G03-G06 verification (G05 blocked on owner decision,
    see above), RTL/digits/Jalali/Tehran/Toman/LTR secrets audit, no dialog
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
| E01 | PIN setup | `app/lib/features/lock.dart` | `app/lib/features/lock.dart (rebuilt) + app/lib/design/` | 8 | [ ] |
| E02 | PIN / fingerprint unlock | `app/lib/features/lock.dart` | `app/lib/features/lock.dart (rebuilt)` | 8 | [ ] |
| E03 | Onboarding welcome | `app/lib/features/onboarding/onboarding_page.dart` | `same file (rebuilt)` | 8 | [ ] |
| E04 | Required permissions | `app/lib/features/onboarding/onboarding_page.dart + permissions.dart (logic untouched)` | `onboarding_page.dart (rebuilt)` | 8 | [ ] |
| E05 | Account creation step | `onboarding_page.dart + account/auth_page.dart` | `same files (rebuilt UI)` | 8 | [ ] |
| E06 | SMS identification scan | `onboarding_page.dart + accounting/sms_import_page.dart` | `same files (rebuilt UI)` | 8 | [ ] |
| S01 | Sign in | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S02 | Sign up | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S03 | Password reset | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S04 | Signed-in account page | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S05 | Sync status | `app/lib/features/more.dart / auth_page.dart` | `app/lib/features/account/sync_status_section.dart (new UI)` | 9 | [ ] |
| S06 | Sync encryption forms | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S07 | Recovery key | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S08 | Leave without saving recovery key | `app/lib/features/account/auth_page.dart` | `same file (rebuilt sheet)` | 9 | [ ] |
| S09 | Data belongs to another account | `app/lib/features/account/auth_page.dart` | `same file (rebuilt sheets)` | 9 | [ ] |
| S10 | Admin create invite | `app/lib/features/account/auth_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S11 | Devices and sessions | `app/lib/features/account/devices_page.dart` | `same file (rebuilt)` | 9 | [ ] |
| S12 | Device menu | `app/lib/features/account/devices_page.dart` | `same file (rebuilt sheets)` | 9 | [ ] |
| H01 | Shell, tab bar, Windows side nav | `app/lib/features/shell.dart` | `same file (rebuilt) + design/nav` | 3 | [ ] |
| H02 | Home | `app/lib/features/home.dart` | `same file (rebuilt)` | 4 | [ ] |
| H03 | Priority deck | `app/lib/features/home.dart` | `app/lib/design/priority_deck.dart + home.dart` | 4 | [ ] |
| H04 | Quick actions | `app/lib/features/home.dart` | `home.dart (rebuilt)` | 4 | [ ] |
| H05 | Global search | `app/lib/features/more.dart (search)` | `app/lib/features/search_page.dart (new UI, existing queries)` | 4 | [ ] |
| H06 | Notifications centre | `app/lib/features/accounting/notifications_page.dart` | `same file (rebuilt)` | 4 | [ ] |
| C01 | Accounts card stack | `app/lib/features/accounting/accounts_page.dart` | `same file (rebuilt) + design/bank_card_stack.dart` | 5 | [ ] |
| C02 | Card settings | `app/lib/features/accounting/accounts_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C03 | Bank picker | `app/lib/features/accounting/accounts_page.dart` | `design/bank_picker_sheet.dart` | 5 | [ ] |
| C04 | Transactions | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt)` | 5 | [ ] |
| C05 | Category filter picker | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C06 | Transaction detail | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C07 | New category | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C08 | Rename/hide category | `app/lib/features/accounting/transactions_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C09 | SMS senders | `app/lib/features/accounting/senders_page.dart` | `same file (rebuilt)` | 5 | [ ] |
| C10 | SMS import | `app/lib/features/accounting/sms_import_page.dart` | `same file (rebuilt UI; import logic untouched)` | 5 | [ ] |
| C11 | SMS tracking permission | `app/lib/features/accounting/sms_tracking_page.dart` | `same file (rebuilt)` | 5 | [ ] |
| C12 | Discrepancy review | `app/lib/features/accounting/discrepancy_page.dart` | `same file (rebuilt)` | 5 | [ ] |
| C13 | Confirm balance adjustment | `app/lib/features/accounting/discrepancy_page.dart` | `same file (rebuilt sheet)` | 5 | [ ] |
| C14 | Monthly report | `app/lib/features/accounting/monthly_report_page.dart` | `same file (rebuilt)` | 5 | [ ] |
| N01 | Notebook home | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N02 | New item kind picker | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N03 | Note/checklist editor | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N04 | Note menu | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N05 | Delete note forever | `app/lib/features/notebook/notebook_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N06 | Reminders | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N07 | Reminder menu | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N08 | Reminder editor | `app/lib/features/notebook/reminders_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N09 | Jalali date picker | `app/lib/features/notebook/reminders_page.dart` | `app/lib/design/jalali_picker_sheet.dart` | 6 | [ ] |
| N10 | Debts and checks | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N11 | Obligation detail | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N12 | Obligation editor | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt)` | 6 | [ ] |
| N13 | Cash settlement (typed amount kept) | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N14 | Delete obligation | `app/lib/features/notebook/obligations_page.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| N15 | Link suggestion card | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt)` | 6 | [ ] |
| N16 | Manual link pickers | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt sheets)` | 6 | [ ] |
| N17 | Confirm link | `app/lib/features/notebook/link_suggestions_ui.dart` | `same file (rebuilt sheet)` | 6 | [ ] |
| V01 | Vault home | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [ ] |
| V02 | New item kind picker | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheet)` | 7 | [ ] |
| V03 | Item detail | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [ ] |
| V04 | Item editor | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt)` | 7 | [ ] |
| V05 | Password generator | `app/lib/features/vault/vault_page.dart + password_tools.dart (logic untouched)` | `vault_page.dart (rebuilt sheet)` | 7 | [ ] |
| V06 | Item menu | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheet)` | 7 | [ ] |
| V07 | Delete/trash/similar dialogs | `app/lib/features/vault/vault_page.dart` | `same file (rebuilt sheets)` | 7 | [ ] |
| M01 | More | `app/lib/features/more.dart` | `same file (rebuilt)` | 10 | [ ] |
| M02 | Settings | `app/lib/features/more.dart` | `same file (rebuilt)` | 10 | [ ] |
| M03 | Choice rows | `app/lib/features/more.dart` | `same file (rebuilt sheet)` | 10 | [ ] |
| M04 | PIN confirm for fingerprint | `app/lib/features/more.dart` | `same file (rebuilt sheet)` | 10 | [ ] |
| M05 | Backup and export | `app/lib/features/backup.dart` | `same file (rebuilt UI; backup logic untouched)` | 10 | [ ] |
| M06 | Backup passphrase | `app/lib/features/backup.dart` | `same file (rebuilt sheet)` | 10 | [ ] |
| M07 | Restore confirmation | `app/lib/features/backup.dart` | `same file (rebuilt sheet)` | 10 | [ ] |
| M08 | Component gallery (developer) | `app/lib/features/gallery.dart` | `same file (rebuilt on new components; dev only)` | 10 | [ ] |
| M09 | Placeholder/sample pages removed | `app/lib/features/sample_pages.dart + more.dart leftovers` | `deleted` | 10 | [ ] |
| G01 | Skeleton/error/empty | `app/lib/ui/components.dart` | `app/lib/design/states.dart` | 2 | [ ] |
| G02 | Toasts | `app/lib/ui/components.dart` | `app/lib/design/toast.dart` | 2 | [ ] |
| G03 | Silent new-SMS notification | `Android native + sms_inbox.dart (logic untouched)` | `copy/style only if HANDOFF spec requires; verify` | 11 | [ ] |
| G04 | Reminder notification | `Android native Reminders.kt (logic untouched)` | `copy/style only if spec requires; verify` | 11 | [ ] |
| G05 | Persistent notification (R-079) | `Dart call in permissions.dart; NO Kotlin handler found (verified 2026-12-26)` | `STOP: report to owner before any change` | 11 | [ ] |
| G06 | System prompts | `platform` | `verify presentation only` | 11 | [ ] |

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
  stage). G05 cannot check until the owner decides on the missing Kotlin
  handler. Known prototype gaps (end of ACCEPTANCE.md) are carried as risks,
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
  blocked on owner decision, not part of UI rebuild scope until decided.

## Rules for every stage

Analyze + tests green before reporting; Persian report with rows done/left;
no simplification or deletion without asking; stop and ask if Flutter cannot
do something in the prototype; no release unless the owner asks; not done
until this plan and ACCEPTANCE.md are fully checked.
