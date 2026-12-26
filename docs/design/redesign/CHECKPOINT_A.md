# Checkpoint A: two directions, navigation proposal, conflicts

Status: **waiting for the owner's choice**. Nothing under `app/` or `supabase/` was changed.
Sample: `prototype/redesign/index.html` (self-contained, Vazirmatn embedded, works offline).
This file is a proposal, not the handoff spec; the full spec is written at Checkpoint B.

## 1. Research: iOS 27 Liquid Glass

Sources are secondary reports, not Apple's own pages:
[MacRumors](https://www.macrumors.com/2026/06/10/how-liquid-glass-is-changing-in-ios-27/),
[liquidglassdesign.com](https://liquidglassdesign.com/blog/ios-27-liquid-glass-changes).

Borrowed ideas: stronger diffusion of busy content, a darker outer edge, brighter specular rim,
a clear-to-tinted slider, glass for the floating control layer with calmer content surfaces, a
stable edge treatment where content scrolls under bars. No Apple asset or icon is used.

Deliberate difference: the owner asks for a visible glass hero card, so ambient-only surfaces
(balance card, header buttons) also use glass, even though Apple keeps glass mainly for controls.

## 2. The two directions

| | 1. «صدف» (Pearl) | 2. «مینا» (Enamel) |
|---|---|---|
| Mood | airy, cool, bright | warm, Persian enamel colours |
| Accent | cobalt `#2148C9` | deep teal `#0B5F58` |
| Home hero | glass card with balance, month in/out | a round "locket" with a ring: month expense against income |
| Attention | swipeable stacked deck | horizontal row of tiles |
| Recent activity | grouped card | timeline by day on a rising surface |
| Accounts | vertical wallet stack; pull down to fan | rotary fan; swipe sideways, list follows the front card |
| Tab bar | full capsule, icon + label | compact capsule, label only on the selected tab, separate add button |
| Primary action on Home | the button on the top priority card | the add button |

The parts can be mixed (for example Pearl colours with the Enamel tab bar).

## 3. What the sample shows

Working: both directions, Home, Accounts, account page, More (module registry), glass intensity,
slow motion 0.25×, reduce motion, hide amounts, sample incoming SMS, demo module/setting/card.

Signature motion (main): **bank cards** fan, follow the finger, morph into the account page and
back, interruptible, velocity kept. Extra previews: liquid tab lens, digit roll with frosted
wipe, priority deck swipe (Pearl).

Sample-only limits: Notebook, Vault and settings rows are short stand-ins; sheets are generic;
the search box filters only the sample transactions; values are not yet all named tokens (the
"no hard-coded value" rule is enforced at Checkpoint B); reduce-transparency, increased-contrast
and low-performance fallbacks are not in the sample yet.

## 4. Motion references

Observed frame by frame from [21ar/open-ui](https://github.com/21ar/open-ui) (no licence file:
interaction ideas only, no code or assets copied). Reference codes are the collection's own.

| Locket motion | Reference | What was taken |
|---|---|---|
| Card morph to account page | 1379546130, Family wallet card to screen | tapped card travels to the header while others leave |
| Transaction sheet (Checkpoint B) | 1316930259, Plasma transaction detail | row content continues into the sheet |
| Unlock (Checkpoint B) | 1511792884, CRED unlock background scale | the lock surface opens and the view moves through it |

Card fan, tab lens, digit roll, frost wipe and deck are Locket's own designs built from springs.
More references are added at Checkpoint B.

## 5. Navigation proposal (needs approval)

The five tabs stay: خانه، حساب‌ها، دفترچه، گاوصندوق، بیشتر.

| Change | Reason |
|---|---|
| Monthly report moves into Accounts (segments: کارت‌ها، تراکنش‌ها، گزارش) | it is an accounting view, today hidden in More |
| SMS senders, SMS import and discrepancy review are managed inside Accounts, and surface on Home only when they need action | same module, two fewer rows in More |
| Reminders and debts/checks become Notebook segments | one clear path instead of two |
| Home avatar opens the profile (account, sync, devices) | expected behaviour |
| More = all modules + grouped settings + lock + sign-out | stops it being a drawer for everything |
| Component gallery and offline simulation are hidden from normal users | developer tools |

This changes what R-055 says More contains. The sample does not yet show the Accounts and
Notebook segments.

## 6. Growth and overflow rules

- Tab bar: Home + at most 3 pinned modules + More. Never more than five.
- A 4th, 6th, 8th module goes to the list in More; the owner can choose which three are pinned
  (a new setting, so it needs approval). At 12 or more modules the list gets a search field.
- Home cards come from an ordered registry; after 3 cards the rest sit under «کارت‌های بیشتر».
- Settings are groups; each group is its own page. Search appears above 20 rows.
- Filters: one scrolling chip row; above 6 filters, a «همهٔ فیلترها» sheet.
- Bank accounts: up to 4 cards in the stack; beyond that the stack scrolls with 48 dp peeks.
- Long Persian labels: tab labels one line (short names required); list titles one line with
  ellipsis; sheet and card titles wrap to two lines.

## 7. Contrast (computed, not measured on a device)

Lowest ratio per case across both directions; saturation boost is not modelled.

| Case | Lowest |
|---|---|
| Text directly on the ambient background | 5.03 |
| Ambient glass at its clearest | 6.73 |
| Floating glass at its clearest with black underneath | 4.54 |
| Tab bar over the scroll fade and black content | 6.71 |
| Content surface | 6.33 |
| White text on bank card under its highlight | 4.54 |

## 8. Verification

Done in headless Chromium at 390×844 and 1280×800, offline: no script errors, Vazirmatn loaded,
taps and mouse drags for deck, fan, rotary fan, card open and drag-close, tab lens drag, sheet
dismiss, hide amounts, toast, add button, reduce motion. Screenshots:
`screenshots/checkpoint-a/`.

**Not verified:** a real phone, real finger touch, Safari or Firefox, haptics, frame rate,
Flutter behaviour, screen readers, 200% text size.

## 9. Decisions needed

1. Direction 1, 2, or a mix.
2. The navigation changes in section 5.
3. Card numbers: R-051 asks for the full grouped card number with an eye toggle, but R-047 and
   the code keep only a masked tail. The redesign shows the masked tail. Please confirm.
4. Cash settlement of a debt (R-046) asks for a typed amount. It is Notebook-only and does not
   touch bank balances, so it is kept. Please confirm it is not meant by "no typed amounts".
