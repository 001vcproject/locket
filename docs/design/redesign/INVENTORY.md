# Screen, sheet, dialog, form and state inventory

Source: `app/lib/` and Android Kotlin at commit `45246b8`. Checkpoint B adds two columns
(prototype, spec) to this table. States are those found in code; states produced only by the
operating system (permission prompts, file picker, fingerprint prompt) are marked "system".

## Entry, lock, onboarding
| ID | Item | Type | States |
|---|---|---|---|
| E01 | PIN setup (choose 4/6, enter, repeat) | screen | length choice, entering, mismatch, saving |
| E02 | PIN / fingerprint unlock | screen | idle, checking, wrong PIN, wait countdown, biometric cancelled / not recognised / unavailable, secure storage unavailable, preparing |
| E03 | Onboarding welcome | screen step | Android, Windows variant |
| E04 | Required permissions (SMS, notifications, exact alarm, battery, autostart) | screen step | required, recommended, granted, denied, autostart page failed, continue disabled |
| E05 | Account creation step | screen step | see S01-S07 |
| E06 | SMS identification scan | screen step | intro, progress (count, total, percent), error + retry, finished with senders, finished empty, skip |

## Account and sync
| ID | Item | Type | States |
|---|---|---|---|
| S01 | Sign in | form | idle, busy, invalid email/password, unverified, rate limited, offline, server down |
| S02 | Sign up (first admin / invite code) | form | idle, weak password, invite required/wrong, email exists, verification sent |
| S03 | Password reset + resend verification | form | idle, sent, error |
| S04 | Signed-in account page | screen | admin, non-admin, device removed, not configured, loading |
| S05 | Sync status | section | syncing, offline, waiting for Wi-Fi, unreadable record, failed, queued changes, last success, never synced |
| S06 | Sync encryption setup / unlock with password / unlock with recovery key / change password | forms | locked, ready, status unknown + retry, wrong key, newer version |
| S07 | Recovery key (shown once) | sheet/section | shown, copied, copy failed, saved |
| S08 | Leave without saving recovery key | dialog | confirm |
| S09 | Data belongs to another account: move to new / erase | dialogs (2) | confirm, success, failure |
| S10 | Admin: create invite | section | idle, code shown, error |
| S11 | Devices and sessions | screen | signed out, loading, error + retry, empty, list, this device, removed |
| S12 | Device menu: rename / remove / sign out everywhere | menu + dialogs (3) | confirm, success, failure, offline |

## Shell and Home
| ID | Item | Type | States |
|---|---|---|---|
| H01 | Shell with tab bar; Windows side navigation | navigation | five tabs, badge, double-back toast |
| H02 | Home | screen | amounts shown/hidden, no account, no transactions, balance trend, month summary |
| H03 | Priority deck / attention items | component | new sender, discrepancy, due reminder, link suggestion, due debt/check |
| H04 | Quick actions (note, reminder, password, month report) | component | |
| H05 | Global search | screen | empty query, results by group, nothing found |
| H06 | Notifications centre | screen | loading, empty, attention items, link suggestions, recent transactions |

## Accounts
| ID | Item | Type | States |
|---|---|---|---|
| C01 | Accounts (card stack) | screen | no accounts, pending sender banner, discrepancy banner, hidden accounts list, pull-to-refresh, unknown balance, unknown bank |
| C02 | Card settings (rename, bank, notifications, count in total, hide, sender) | sheet | |
| C03 | Bank picker | sheet | |
| C04 | Transactions | screen | filters all/in/out/uncategorised/internal, category filter, account filter, search, show more, empty |
| C05 | Category filter picker | sheet | |
| C06 | Transaction detail (category, reason, notebook link) | sheet | suggested category, internal transfer, linked, amounts hidden |
| C07 | New category | dialog | |
| C08 | Rename or hide category | dialog | |
| C09 | SMS senders | screen | locked, loading, pending (swipe + buttons), approved, rejected, empty groups |
| C10 | SMS import (3 months) | screen | Android only notice, permission missing, running, cancelled, finished with counts |
| C11 | SMS tracking permission | screen | off, requesting, on, denied, Windows notice |
| C12 | Discrepancy review | screen | locked, loading, empty, pending, reviewed, rejected, adjusted, completed by new SMS, undo |
| C13 | Confirm balance adjustment | dialog | |
| C14 | Monthly report | screen | locked, loading, empty month, income/expense, daily chart, categories, accounts, merchants, internal transfers, fees, hidden |

## Notebook
| ID | Item | Type | States |
|---|---|---|---|
| N01 | Notebook home | screen | filters all/pinned/checklists/archive/trash, search, each empty state |
| N02 | New item kind picker | sheet | note, checklist |
| N03 | Note / checklist editor | screen | pinned, archived, trashed, reorder rows, last edited |
| N04 | Note menu (pin, archive, trash, restore, delete) | menu | |
| N05 | Delete note forever | dialog | |
| N06 | Reminders | screen | overdue, today, upcoming, done, empty, notification permission, exact alarm permission, Windows notice |
| N07 | Reminder menu (done, snooze 1h/3h, cash paid, edit, delete) | menu | |
| N08 | Reminder editor | form | every kind, recurrence, advance notice, age, amount, validation |
| N09 | Jalali date picker | sheet | month and year navigation |
| N10 | Debts and checks list, per-person net | screen | empty |
| N11 | Obligation detail | screen | installments table, payments, overdue, bounced, settled, not found |
| N12 | Obligation editor (debt, credit, installments, check issued/received) | form | validation |
| N13 | Cash settlement | sheet | invalid amount, success |
| N14 | Delete obligation | dialog | |
| N15 | Link suggestion card | component | exact, near amount |
| N16 | Manual link pickers (transaction to item, item to transaction) | sheets (2) | empty |
| N17 | Confirm link | dialog | partial, full |

## Vault
| ID | Item | Type | States |
|---|---|---|---|
| V01 | Vault home | screen | filters all/favourites/passwords/tokens/codes/trash, search, TOTP strip, each empty state |
| V02 | New item kind picker | sheet | password, token, one-time code |
| V03 | Item detail | screen | masked, revealed, TOTP countdown, invalid key, clock note, trashed, gone |
| V04 | Item editor | form | otpauth paste, invalid secret, strength, digits, period, validation |
| V05 | Password generator | sheet | length, character sets |
| V06 | Item menu | menu | favourite, trash, restore, delete |
| V07 | Delete forever / move to trash / similar item exists | dialogs (3) | |

## More, settings, backup
| ID | Item | Type | States |
|---|---|---|---|
| M01 | More | screen | badges, account card |
| M02 | Settings (profile, security, accounting, notifications, sync/backup, appearance, about) | screen | biometric states, sync toggles, text size, reduce motion, reduce transparency |
| M03 | Choice rows (auto-lock, clipboard clear) | picker | immediate, 1, 5, 15 minutes; clipboard times |
| M04 | PIN confirm for fingerprint | sheet | wrong, wait |
| M05 | Backup and export | screen | idle, loading, saved, cancelled, failed |
| M06 | Backup passphrase (create / restore) | sheet | strength, mismatch, too short, wrong passphrase |
| M07 | Restore confirmation | dialog | |
| M08 | Component gallery (developer) | screen | |
| M09 | Placeholder and sample pages left in code (`more.dart`, `sample_pages.dart`) | leftover | profile sample page is not a real profile |

## Shared and system
| ID | Item | Type | States |
|---|---|---|---|
| G01 | Loading skeleton, error state with retry, empty state | components | |
| G02 | Toasts / snack bars | component | |
| G03 | Silent new-SMS notification «پیامک بانکی تازه» | Android system | |
| G04 | Reminder notification «یادآوری لاکت» | Android system | |
| G05 | Persistent low-priority background notification (R-079) | Android system | |
| G06 | Permission prompts, file picker, fingerprint prompt | system | |
