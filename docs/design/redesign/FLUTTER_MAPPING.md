# Flutter mapping (Android first, Windows second). No new package is required.

| Effect | Build with | Cost and rule |
|---|---|---|
| Ambient background | one `CustomPainter` with 4 radial gradients behind a `RepaintBoundary` | paint once |
| Glass | `ClipRRect` > `BackdropFilter(ImageFilter.compose(blur, saturation ColorFilter))` > tinted `DecoratedBox` + rim/sheen painter. CSS blur px ≈ sigma×2 (24px → sigma 12) | expensive: at most tab bar + 3 others on screen; group with `BackdropGroup` if the SDK has it; never inside scrolling lists |
| Content surface | `DecoratedBox`, no blur | cheap |
| Springs | `AnimationController.unbounded` + `SpringSimulation` | cheap |
| Lens | `CustomPainter` or `Positioned` with two controllers | cheap; repaint boundary on the bar |
| Card stack/open | `Stack` + `Transform.translate`; open with `Hero` (custom `flightShuttleBuilder`, spring curve) or an overlay entry | cache each card with `RepaintBoundary` |
| Digit roll | per-digit `ClipRect` + `Transform.translate` | repaint boundary around the figure |
| Frost wipe / reveal | `ClipRect` with custom clipper over a small `BackdropFilter` | one small blur |
| Row/add morph | `OverlayEntry` with `Rect.lerp` driven by the spring, or `OpenContainer`-style custom route | cheap |
| Unlock | two clipped halves with `Matrix4.rotationY` + perspective; hole with `ClipPath` (even-odd) | one screen snapshot via `RepaintBoundary.toImage` if Home is heavy |
| Sheet | custom route with `GestureDetector` (not the default curve) | blur only the sheet |
| Swipe, reorder | `GestureDetector`; `ReorderableListView` with custom proxy | cheap |
| Success strokes | `PathMetric.extractPath` in a `CustomPainter` | cheap |
| Haptics | `HapticFeedback` (no-op on Windows) | — |
| Text scale, reduce motion | `MediaQuery.textScalerOf`, `MediaQuery.disableAnimationsOf` OR the in-app setting | — |
| Windows | side rail 96 wide on the right, content column max 420 for hero/cards; no SMS, no haptics | — |

Not verified in Flutter: none of the above has been built yet; frame rate on a mid-range Xiaomi is unmeasured. The prototype's mask-image unlock hole maps to `ClipPath`, not to a shader.

## Data the design needs (read-only, from existing data; no schema, crypto, sync or parser change)
Balance trend (30 days of balances), month income/expense, attention items (pending senders, discrepancies, due reminders, link suggestions, due debts), per-account transactions. If any needs a new query, add a read query; do not drop the element.
