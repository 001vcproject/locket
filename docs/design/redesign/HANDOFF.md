# Handoff: implement the «صدف» redesign (Phase 2)

## Read first, in this order
1. `AGENTS.md` (project rules), then this file.
2. `prototype/redesign/index.html` — open it in a browser; the panel jumps to every state. Demo PIN 1234.
3. In this folder: `DESIGN_SYSTEM.md`, `tokens.json`, `COMPONENTS.md`, `SCREENS.md`, `MOTION.md`, `FLUTTER_MAPPING.md`, `EXTENDING.md`, `ACCEPTANCE.md`, `screenshots/`.

## Owner decisions
- Direction 1 «صدف». `CHECKPOINT_A.md` is history; its «waiting» status is closed.
- Navigation changes of CHECKPOINT_A section 5: approved. Senders, import and discrepancy open from Accounts banners, card settings and Settings → حسابداری.
- Card numbers: masked tail only.
- Cash settlement of a debt keeps its typed amount.
These apply only if the owner's own message approves them; if it says otherwise, the message wins.

## Rules
1. This is a rebuild of the UI layer, not a restyle. Where prototype/spec differ from current code or the old design system (including v1.1.7), the new design wins.
2. Before coding, write `PHASE2_PLAN.md`: every screen, sheet, component and animation → current Flutter file → new file → status.
3. Order: tokens and components, navigation, motion, then screens one by one. Delete replaced widgets.
4. No change to database schema, encryption, sync or SMS logic. Read-only queries for display are allowed.
5. Keep existing Persian messages from `app/lib`; take new labels from the prototype.
6. Do not simplify or drop anything without asking. If something cannot be done in Flutter, stop and ask.
7. After each step: analyze, tests, app screenshot beside the prototype screenshot, short Persian report with rows done and left.
8. Not done until PHASE2_PLAN and ACCEPTANCE are fully checked. No release unless the owner asks.

## Check first
Dart calls `showPersistentNotification` / `hidePersistentNotification` (R-079), but no handler for them was found in the Kotlin files of the copy this design was made from. Verify in the current repository and report; do not change it silently.

## Known gaps
Listed at the end of `ACCEPTANCE.md`.
