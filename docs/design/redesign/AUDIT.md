# Locket UX audit (Phase 1, Step 0)

Basis: reading the repository code at commit `45246b8` (v1.1.9). The Flutter app was **not run**
in this session, so findings about look and feel come from layout and theme code, not from a device.
UI screens were reviewed through their class, dialog, sheet and Persian-string structure; Home,
shell, motion and theme code were read more closely. Data, sync, crypto and parser files were not
reviewed line by line, because they are out of scope for the redesign.

Severity: **H** hurts daily use or breaks a rule, **M** noticeable, **L** polish.

| # | Sev | Screen | What is wrong | Why it matters | Fix in the redesign |
|---|---|---|---|---|---|
| A01 | H | Home, More | The greeting «سلام، میلاد», the avatar «م» and the More profile name are typed into the code (`home.dart`, `more.dart`). | Any other user sees the owner's name. Breaks R-053 (user profile). | Header reads the real profile; initials from the display name; neutral fallback. |
| A02 | H | Whole app | 43 uses of the default `MaterialPageRoute`; no shared-element movement. | Screens do not explain where they came from. Opening a card, a row or an editor all look the same. | Container-morph transitions for cards, rows and the add button; one page transition for the rest. |
| A03 | H | Whole app | Motion is three fixed curves (180/320/460 ms). No spring simulation, no velocity carried over from a finger. | Animations feel stiff and restart when interrupted. This is the root of "poor animation". | Spring tokens (mass, stiffness, damping), gesture-driven controllers, interruptible everywhere. |
| A04 | H | Whole app | Blur is used only by `GlassSurface` (tab bar, sheets, dialogs); content is opaque white cards on a faint mesh. | Glass is barely visible; the app reads as generic Material. | Five material levels with visible rim, darker outer edge, specular highlight and a richer ambient background. |
| A05 | H | Home | One long list: header, total, trend line, four equal shortcut tiles, attention tiles, attention deck, month summary, recent transactions. | No hierarchy and no primary action; important warnings compete with shortcuts. | Three blocks: balance, one priority deck, recent activity. Shortcuts move to one add button. Home cards come from a registry. |
| A06 | H | More | About a dozen unrelated destinations in one list: profile, settings, notifications, search, report, senders, discrepancies, reminders, debts, backup, devices, gallery, lock, sign-out. | It is a drawer for everything that had no home. It gets worse with every new feature. | Each item moves to the module it belongs to; More becomes "all modules + grouped settings". |
| A07 | H | Search | Searches only the latest 100 transactions (`limit: 100`), and the page lives in `sample_pages.dart` next to leftover sample screens. | Older transactions silently "do not exist". | Search design has result groups and "load more". Changing the query limit is a data change: needs owner approval. |
| A08 | M | More, Settings | Developer items are visible to the user: «گالری کامپوننت‌ها» and «شبیه‌سازی آفلاین». | Confusing, unfinished feeling. | Move to a hidden developer group. Needs owner approval. |
| A09 | M | Settings | Version shows «۱٫۱٫۳» while `pubspec.yaml` says 1.1.9. | Owner cannot tell which build is installed. | Read the real package version. |
| A10 | M | Notebook, More | Reminders and debts/checks are reachable from small tiles in Notebook and again from More. | Two paths, neither obvious. | Notebook has three segments: یادداشت‌ها، یادآوری‌ها، بدهی و چک. |
| A11 | M | Transaction detail | Renaming or hiding a category is behind long-press or right-click; the screen needs a sentence to explain it. | Hidden actions are not found. | Visible «ویرایش دسته‌ها» entry opening its own sheet. |
| A12 | M | Many | Confirmations are centre dialogs (notes, vault, devices, backup, linking, discrepancy). | Far from the thumb; identical look for safe and destructive choices. | Bottom sheets with a clear verb; undo instead of confirm where the data allows it. |
| A13 | M | Accounts | Accordion cards with several always-visible buttons on the card (eye, refresh, settings). | Card is crowded; nothing morphs into an account page. | Wallet stack that fans and morphs into an account page; actions live on that page. |
| A14 | M | Reminder, debt, vault editors | Long single forms with all fields shown. | Quick capture becomes form filling. | Editor template: required fields first, optional fields behind «جزئیات بیشتر». |
| A15 | M | Home header | Tapping the avatar opens the sign-in/account page. | A profile picture should open the profile. | Profile sheet with account and sync inside it. |
| A16 | M | Whole app | Haptics only in the lock screen, tab bar and swipe actions. | Success and failure feel the same. | Named haptic tokens per event. |
| A17 | L | Code | Literal colours and sizes inside `home.dart`; very large page files (vault 69 KB, auth 52 KB, accounts 48 KB). | Every restyle touches every screen; new features get copy-pasted. | Phase 2: shared templates and token-only styling. |

## What works and must be kept

Jalali dates and Persian digits, hide-amounts across screens, lock and auto-lock behaviour,
clipboard auto-clear, confirmation-only linking, discrepancy review without silent guessing,
reduce-motion and reduce-transparency settings, text size up to 200%, Windows wide layout,
double-back to exit.
