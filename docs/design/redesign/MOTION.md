# Motion

Integrator: semi-implicit Euler, 4 substeps per frame; rest when |x−target|<.05 and |v|<.05. Flutter: `SpringSimulation(SpringDescription(mass,stiffness,damping), x, target, velocity)` driven by an `AnimationController.unbounded`. Interruption rule for every gesture: on pointer down stop the simulation, keep the current value, follow the finger 1:1, on release start a new simulation from that value with the finger velocity.

| Spring | m | k | d | damping ratio | settles (1%) | overshoot |
|---|---|---|---|---|---|---|
| press | 1 | 600 | 38 | .78 | 261 ms | 2% |
| lens | 1 | 380 | 30 | .77 | 331 ms | 2% |
| sheet | 1 | 320 | 32 | .89 | 285 ms | 0% |
| card | 1 | 260 | 26 | .81 | 381 ms | 1% |
| morph | 1 | 300 | 31 | .89 | 294 ms | 0% |
| digit | 1 | 210 | 24 | .83 | 292 ms | 1% |
| deck | 1 | 280 | 24 | .72 | 391 ms | 4% |
| frost | 1 | 180 | 26 | .97 | 463 ms | 0% |
| hinge | 1.1 | 170 | 19 | .69 | 525 ms | 5% |

Gesture thresholds: slop 8; sheet dismiss 120 px or 700 px/s; deck 96 px or 700 px/s; row swipe 96 px; pull-to-refresh 72 px (after ÷2.2 resistance); card fan snaps at 50% or 700 px/s, drag ratio 1.6 px per percent.

## Signature motions
| # | Name | Trigger | Start → end | Properties and timing | Haptic | Reduced |
|---|---|---|---|---|---|---|
|1| Locket opens | correct PIN / fingerprint | lock screen over Home → Home | two halves of the emblem rotateY 0→∓95° (perspective 600) hinged at the outer edges, inner face fades (`hinge`); after 180 ms a circular hole grows from the emblem centre to radius 900 (`morph`) | success | cut to Home |
|2| Liquid lens | tab change or drag on bar | lens under old tab → new | leading edge `lens`, trailing edge `card`; width = distance between edges + one tab; draggable, snaps to nearest | tick | jumps |
|3| Card fan and open | drag cards down / tap card | peek 56 → 146; card → account page | every card translateY = index×peek (`card`); tap: the card travels from its place to the header (`morph`), details rise 48px and fade in 380 ms | tick / tap | cross-cut |
|4| Digit roll and frost wipe | total changes / eye button | old → new digits; clear → frosted | each digit column translates 1.3em per step (`digit`), only changed digits move; hide: frost pane clip inset left 100%→0 (`frost`) | tick | instant |
|5| SMS arrival | new transaction | row absent → first in list; balance old → new | row −24px, scale .97, fade, 380 ms cubic(.3,1.5,.5,1); a 12px green dot flies on an arc from row to balance 520 ms, then digits roll; toast with «دیدن» | success | no dot |
|6| Row to sheet, chip flight | tap transaction / choose category | row → sheet; chip → header tag | row pulses 1→1.03→1 in 180 ms while sheet rises (`sheet`); chosen chip flies on an arc to the tag, 520 ms | tick | sheet appears, tag updates |
|7| Priority deck | swipe top card | card centre → off 440px, moves to back | translateX, rotate x/28 deg (`deck`); others move up 220 ms | tap | instant reorder |
|8| Add morph | add button, list row, editor entry | source rectangle → full screen | left, top, width, height, radius interpolate (`morph`), then 160 ms fade | tap | cut |
|9| Vault reveal, TOTP, copy | eye / period rollover / copy | frosted → clear; old code → new | frost clip 0→100% from the left edge (`frost`), auto-hide 10 s; each digit drops −60%→0 with 30 ms stagger, 320 ms; ring depletes continuously; copy icon becomes a check for 1.2 s | success | instant |
|10| Success moments | discrepancy adjusted; installment/cash paid; reminder done, save | overlay in → out 1.1 s | chain: two links draw (discrepancy, link); coin: circle then check draw (payment); check: single stroke (done, save); stroke draw 380 ms | success | 400 ms static |
|11| SMS scan | onboarding scan | 0 → total | real count, percent, bar width 380 ms; bank tags pop (scale .6→1) as found | success at end | no pop |

## Everyday motion
Press (all controls); push page: opaque full-width sheet slides in from left 300 ms carrying its own backdrop (no fade, no ghosting, R-094); pop: sheet slides back out; tab: sequential fade-through (outgoing fades fully before incoming, no ghosting); sheet rise/drag/fall (`sheet`, upward drag resistance ÷4); swipe row (`card`); pull-to-refresh: content follows finger, holds 56px, spinner, 900 ms sample, returns (`card`); checklist reorder: row follows the grip, drops to the nearest index (`card`); segmented thumb 380 ms; add button hide/show 220 ms; skeleton shimmer 1200 ms; empty states are static.
No motion blocks input; PIN entry, tab changes and copy respond on the first frame.

## References
The three observations below were recorded at Checkpoint A by the previous author from github.com/21ar/open-ui (no licence: ideas only, no code or assets). They were **not re-checked** for this version.
| Motion | Reference code | Idea taken |
|---|---|---|
| 3 card → page | 1379546130 (Family wallet) | tapped card travels to the header |
| 6 row → sheet | 1316930259 (Plasma) | row content continues into the sheet |
| 1 unlock | 1511792884 (CRED) | the lock surface opens and the view passes through |
All other motions are Locket's own, built from the springs above.
