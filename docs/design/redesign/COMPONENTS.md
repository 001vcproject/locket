# Components (logical px on a 390×844 canvas)

Common states. Default. Pressed: scale .96 (`press`), 120 ms in, spring-like out 220 ms. Focused: 2px `c-accent` outline, offset 2. Selected: per component. Disabled: opacity .45, no input. Loading/Error/Success: per component. All have a Persian accessibility label.

| Component | Anatomy and size | States beyond common |
|---|---|---|
| Header | min 56; root: title 22/800; sub page: 48 glass back button (right), title 17, optional caption 12, up to 2 glass icon buttons (left) | — |
| Icon button | 48×48 circle, icon 23, badge 18 at top-left in `c-neg` | badge count |
| Avatar | 48 circle, accent, one initial 17/700 | — |
| Primary button | full width, min 52, pill, padding 8/20, 17 bold; optional 23 icon | secondary (surface + accent text), danger (`c-neg`), text, disabled, loading (18px spinner), done (`c-pos` + check) |
| Field | label 13 above; box min 52, radius 14, fill white .72, 1px line | focus 2px accent; error 2px red + message 12 + shake 380ms (±10px); success 2px green; hint 12 |
| Chip | min 40, pill, padding 16, 13 | selected: `c-ink` fill, white bold. More than 6 chips: 5 + «همه‌ی فیلترها» sheet |
| Segmented | glass pill, padding 4, items min 40; white thumb slides 380ms `e-pop` | selected label accent 800 |
| Switch | 48×28, knob 22, inset 3; knob moves right→left when on | on: accent |
| List | surface, radius 22, rows separated by 1px `c-line` | — |
| Row | min 64, padding 8/16, gap 12; icon box 40 radius 14 (right), title 600 one line with ellipsis, caption 12, trailing value or chevron (left) | icon tones: default, pos, neg, warn |
| Swipe row | row on opaque `c-row`; green «انجام شد» revealed by dragging right, red «تعویق یک ساعت» by dragging left; commit 96px; resistance ×0.2 where no action | — |
| Tag | pill, 12, soft fill | pos, neg, warn |
| Banner | radius 22, padding 12/16, icon + 13 text; tappable if it navigates | info, warn, neg, pos |
| Empty state | 72 icon box radius 30, text ink2, optional primary button, padding 40/24 | — |
| Skeleton | 64 high radius 14 bars, 8 apart, shimmer 1200ms right→left | — |
| Error state | empty state + «دوباره تلاش کنید» | — |
| Hero | glass hero, radius 30, padding 16/20/20; figure 36/800; sparkline 44 | hidden (frost), no account |
| Flow tiles | 3 equal tiles radius 14, caption 12 + value 15 | hidden «••••••» |
| Priority deck | height 148; up to 3 visible cards, each deeper one +9px down, scale −.05 | dragging, flung, settled |
| Bank card | 358×204, radius 30, padding 16/20; 30 bank mark, name, «حساب بانکی», «موجودی», figure 24, masked tail LTR bottom-left | collapsed (56 peek), fanned (146 peek), static (account page), hidden amount |
| Tab bar | 68 high, inset 14 sides and 18 bottom, pill, nav glass; max 5 equal tabs; 56 lens | selected label accent 800 |
| Add button | 60 circle accent, left 20, bottom 100 | hides (scale .6, fade) scrolling down, returns scrolling up |
| Sheet | inset 8, radius 40, max height screen−64, grab area 32 with 40×5 handle, scrolling body | dragging, closing |
| Toast | above tab bar (bottom 104), min 52, radius 22, one optional action; 3.2 s | — |
| Success overlay | glass box min 180, radius 30, 72 drawn mark + label; 1.1 s | check, chain, coin |
| Keypad | 3 columns, max 300 wide, keys 64 high, gap 12, LTR order | disabled while checking or waiting |
| PIN dots | 14, gap 16 | filled, shake on error |
| TOTP | code 24/800 LTR grouped 3+3; ring 28 stroke 4, red under 6 s | invalid key |
| Secret field | LTR, min 64, frost cover | hidden, clearing, shown (10 s) |

Note: colours, type, spacing, radii, materials and motion are tokens. Several component dimensions above are still literal numbers in `styles.css`; in Flutter define them once as constants in the component library.
