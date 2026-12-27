# Locket design system — «صدف» (Pearl), version 1

Source of truth for values: `tokens.json` (exported from `prototype/redesign/src/tokens.css` and `core.js`). Source of truth for look and behaviour: `prototype/redesign/index.html`. Light theme only. This file supersedes `docs/design/DESIGN_SYSTEM.md` where they differ (R-091).

## Conflicts with the old design system
| Old (v1.1.x) | New | 
|---|---|
| Accent #2251E4, ink #111827 | accent #2148C9, ink #10152A |
| Pure white content cards, glass only for navigation/sheets | Content is 86% white without blur; hero, deck, header buttons, tab bar, sheets, toasts are glass |
| Three fixed curves 180/320/460 ms | Nine named springs; curves only for fades and page slides |
| Centre dialogs | Bottom sheets (audit A12) |
| Accordion cards with buttons on the card | Wallet stack that fans and opens an account page |
| Add buttons per screen | One contextual add button that morphs into the editor |

## Colour
`c-bg` #EEF1F8. Ambient: four radial fields, fixed, never animated: 420px at (top -150, right -140) `c-amb1`; 460px at (top 90, left -230) `c-amb2`; 430px at (top 420, right -190) `c-amb3`; 400px at (bottom -190, left -110) `c-amb4`; each fades from the colour to transparent at its radius.
Text: `c-ink` primary, `c-ink2` secondary, `c-ink3` tertiary (lighter, AA on surface; R-095 split it from ink2). `c-accent` for the one primary action; `c-accent-text` for links and selected labels. `c-pos` income/success, `c-neg` expense errors and destructive, `c-warn` needs attention. Never use colour alone: income has «+», expense «−».
Bank cards: `bank-1`…`bank-6`, 140° gradients, white text.

## Type
Vazirmatn 400/500/600/700 (embedded). Sizes: cap 12, sm 13, body 15, title 17, h 22, num 24, hero 36, tab 11, badge 10 (logical px). Line height 1.6, 1.3 for figures. Persian digits everywhere; passwords, codes, card tails, e-mails are LTR.
Text scale 130/160/200%: see `fallbacks.text*` in tokens.json.

## Spacing, shape, size
Spacing 2,4,8,12,16,20,24,32,40,48. Screen side padding 16. Radii: 9, 14, 22, 30, 40 (sheet), pill. Concentric rule: child radius = parent radius − padding. Minimum touch target 48; chips are 40 high with 48 row height.

## Materials
| Level | Tint (default) | Blur | Used for |
|---|---|---|---|
| nav | .74 | 24 | tab bar |
| control | .70 | 20 | header buttons, deck, segmented, toast, keypad |
| sheet | .86 | 34 | sheets, success box |
| hero | .52 | 30 | balance, debt remaining, TOTP |
| surface | .86, no blur | 0 | lists, cards, banners' neighbours |
All glass: saturation 170%, 1.5px inner top rim `c-rim`, 1px outer edge `c-edge`, 160° sheen (`c-sheen` 0%, clear 34–72%, `c-sheen2` 100%), shadow `sh-float`. Do not place glass on glass.
Glass intensity (Settings → ظاهر): 0..100, linear between the pairs in `glassIntensity`; default is the CSS value.

## Contrast (computed, worst backdrop; not measured on a device)
| Case | c-ink | c-ink2 (c-ink3 tertiary) |
|---|---|---|
| Bare ambient | 8.09 | 5.03 |
| Hero glass at clearest (.40) | ≥10.8 | ≥6.7 |
| Nav glass at clearest (.66) over black | 7.60 | 4.73 |
| Control glass at clearest (.66) over black | ≥7.6 | ≥4.7 |
| Content surface | 16.33 | 10.16 |
| White on bank cards under the highlight | — | 4.90 lowest (teal) |
The saturation boost is not modelled.

## Icons
24px grid, 1.8 stroke, round caps, drawn for Locket; paths in `core.js` object `P`. No Apple assets, no emoji as icons.

## Haptics
| Token | Flutter | When |
|---|---|---|
| tick | HapticFeedback.selectionClick | tab change, PIN key, toggle, check item, fan snap |
| tap | lightImpact | open card, deck fling, swipe commit |
| success | mediumImpact | save, unlock, verify, copy, new SMS |
| warn | heavyImpact | wrong PIN, validation error, bounced check |

## Fallbacks
- Reduce motion (setting or OS): springs jump to the target, page slides become none, shimmer and spin stay.
- Reduce transparency: all glass tint 1, blur 0.
- Increased contrast (OS high contrast): darker secondary ink and edges, tints ≥.95.
- Low performance: blur 0, tints ≥.9. Phase 2 trigger proposal: Android SDK < 31 or average frame > 20 ms over 120 frames.
