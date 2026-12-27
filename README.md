# Locket

This is the front page of the project. It explains what the project is, why it exists, how it is organized, and how to run it. It is written in English only and kept short and accurate.

---

## What is this project?

Locket is a mobile-first, multi-purpose personal application built with Flutter. It has three initial modules: Accounting (real-time bank transaction tracking from SMS, after owner approval of each bank sender), Notebook (a Google Keep-like smart notebook with to-dos, reminders, debts, installments, and checks), and Vault (a professional password manager for passwords, TOTP, and service tokens). More modules may be added later.

## Goal

One personal app for money tracking, notes/tasks, and secrets. The app must work fully offline and synchronize its data through Supabase when a connection is available, so the Android and Windows versions stay up to date with each other. Because the data is highly sensitive, all modules use low-friction device-side encryption before sync (R-040), decided during planning, before building.

## Who is it for?

Invite-only registered users, each with their own email/password account and private data (R-039). It is built primarily for the owner and may be shared with other people later; that decision is not final yet.

## Current status

The live status is in `STATUS.md`. In one line: "v1.2.x shipped: complete Sadaf UI/UX and motion redesign, bank-SMS accounting, notebook, vault, encrypted Supabase sync, Android arm64 + single-file Windows releases (see GitHub Releases)."

## Tech stack

- Language / runtime: Dart
- Framework / tools: Flutter (Android primary, Windows desktop secondary)
- Database / storage: Offline-first encrypted local storage (Drift/SQLite + SQLCipher, D-012) with Supabase synchronization
- User interface: Standard Persian (fa-IR), right-to-left, light/default theme only
- Testing: `flutter test` (in `app/`)

## Prerequisites

- Flutter SDK 3.50.4 stable (Dart 3.14.4)
- Supabase project Locket (eu-central-1), needed from the sync phase

## How to run it

App code is in `app/`. Run `cd app && flutter pub get && flutter test`; `flutter run` needs an Android device/emulator with Android SDK, or a Windows machine for the Windows build. The approved Sadaf design prototype is at `prototype/redesign/index.html`.

Without Supabase defines the app runs fully offline. To enable encrypted sync, pass the project URL and publishable key (never a service-role key):

```bash
flutter run --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
            --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key>
```

Backend setup, migrations and the RLS test are documented in [`supabase/README.md`](supabase/README.md).

## Project structure

```text
locket/
|-- AGENTS.md                        Project conventions for AI assistants
|-- CLAUDE.md                        Short pointer to AGENTS.md for Claude Code
|-- GEMINI.md                        Short pointer to AGENTS.md for Gemini CLI
|-- README.md                        This file (overview & map)
|-- REQUIREMENTS.md                  What the owner has asked for (+ status)
|-- STATUS.md                        Live state, evidence, failed tries & next step
|-- DECISIONS.md                     Important choices and reasons (ADRs)
|-- ROADMAP.md                       Planned phases, exit criteria & ideas parking lot
|-- VERIFICATION.md                  Quality gate & honest verification report template
|-- SECURITY.md                      Project security checklist & leak protocol
|-- CONTEXT.md                       Optional domain glossary (fill only if needed)
|-- .env.example                     Blank placeholder environment variable names
|-- .gitignore                       Files excluded from version control
|-- .github/pull_request_template.md Pull request checklist
|-- docs/specs/                      Module PRDs (Accounting, Notebook, Vault)
|-- docs/design/                     Design system spec and Dart design tokens
|-- docs/templates/                  Optional PRD, Plan, Code Review, Persian/RTL & harness templates
|-- prototype/                       Design prototypes (redesign/ is the approved Sadaf prototype)
|-- supabase/                        Sync schema migrations and RLS
`-- app/                             Flutter app code (Android + Windows)
```

## Where to find things

| If you want to know... | Read |
|---|---|
| Project conventions and workflow | `AGENTS.md` |
| What was requested and how we know it is done | `REQUIREMENTS.md` |
| What works now, what failed, and what is next | `STATUS.md` |
| Why something was built a certain way | `DECISIONS.md` |
| What is planned next and phase exit criteria | `ROADMAP.md` |
| How to verify changes before calling work done | `VERIFICATION.md` |
| Security checks and how to handle leaked secrets | `SECURITY.md` |
| Definitions of confusing business terms | `CONTEXT.md` *(if populated)* |
| Larger feature specs, plans, review, or editor pointers | `docs/templates/` |
| Persian / RTL UI, copy, locale, or document rules *(when requested)* | `docs/templates/PERSIAN_RTL.md` |

## License

Private / All rights reserved [to be confirmed by the owner]
