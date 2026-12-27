// Sadaf surfaces: hero, flow tiles, deck shell, bank card, tab bar,
// add button, sheet, success overlay, keypad, PIN dots, TOTP,
// secret field. Phase 2 Stage 2 (R-092), COMPONENTS.md.
// Data is always passed in from real logic; no sample data here.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/settings.dart' show reduceTransparencySetting;
import 'components.dart';
import 'motion.dart';
import 'tokens.dart';

TextStyle _t(double s, FontWeight w, Color c) =>
    SadafType.style(s, w, color: c);

/// Glass panel. Blur only where COMPONENTS/FLUTTER_MAPPING allow
/// (nav, hero, sheet, controls) — never inside scrolling lists.
class SadafGlassPanel extends StatelessWidget {
  const SadafGlassPanel({
    super.key,
    required this.child,
    this.alpha = 0.7,
    this.blur = 20,
    this.radius = SadafRadius.lg,
    this.padding,
  });
  final Widget child;
  final double alpha;
  final double blur;
  final double radius;
  final EdgeInsetsGeometry? padding;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: reduceTransparencySetting,
    builder: (context, reduceTransparency, _) =>
        _build(context, reduceTransparency),
  );

  Widget _build(BuildContext context, bool reduceTransparency) {
    // Audit M3: reduce-motion must not silently kill the glass;
    // only the separate reduce-transparency setting (or high
    // contrast) makes panels opaque.
    final reduce =
        reduceTransparency ||
        (MediaQuery.maybeOf(context)?.highContrast ?? false);
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: reduce ? 0.97 : alpha),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: SadafColor.rim),
        boxShadow: const [SadafShadow.surface],
      ),
      child: child,
    );
    if (reduce || blur <= 0) return body;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: body,
      ),
    );
  }
}

class SadafHero extends StatelessWidget {
  const SadafHero({
    super.key,
    required this.caption,
    required this.figure,
    this.hidden = false,
    this.sparkline,
    this.footer,
  });
  final String caption;

  /// Formatted by real logic (integer Toman); never sample data.
  final String figure;
  final bool hidden;
  final Widget? sparkline;
  final Widget? footer;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SadafGlassPanel(
      alpha: const SadafGlass().heroAlpha + 0.25,
      blur: 30,
      radius: SadafRadius.xl,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: _t(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s1),
          // Hidden amounts are dots, never blur (owner privacy rule).
          Text(
            hidden ? '••••••' : figure,
            style: SadafType.style(
              SadafType.hero,
              FontWeight.w800,
              color: SadafColor.ink,
              height: SadafType.lhTight,
            ),
          ),
          if (sparkline != null) ...[
            const SizedBox(height: SadafSpace.s2),
            SizedBox(height: 44, child: sparkline),
          ],
          ?footer,
        ],
      ),
    ),
  );
}

class SadafFlowTiles extends StatelessWidget {
  const SadafFlowTiles({super.key, required this.tiles, this.hidden = false});

  /// Exactly 3 (caption, formatted value) pairs from real logic.
  final List<(String, String)> tiles;
  final bool hidden;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < tiles.length; i++) ...[
        if (i > 0) const SizedBox(width: SadafSpace.s2),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(SadafSpace.s3),
            decoration: BoxDecoration(
              color: SadafColor.surface,
              borderRadius: BorderRadius.circular(SadafRadius.md),
              border: Border.all(color: SadafColor.edge),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tiles[i].$1,
                  style: _t(SadafType.cap, FontWeight.w500, SadafColor.ink2),
                ),
                Text(
                  hidden ? '••••••' : tiles[i].$2,
                  style: _t(SadafType.body, FontWeight.w700, SadafColor.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

/// Priority deck shell: up to 3 visible cards, deeper ones +9px
/// down and scale -.05. Gesture/fling lives in Stage 4 (Home).
class SadafDeckShell extends StatelessWidget {
  const SadafDeckShell({super.key, required this.cards});
  final List<Widget> cards;
  @override
  Widget build(BuildContext context) {
    final visible = cards.take(3).toList();
    return SizedBox(
      height: SadafSize.deck + 18,
      child: Stack(
        children: [
          for (var i = visible.length - 1; i >= 0; i--)
            Positioned(
              top: i * 9.0,
              left: i * 10.0,
              right: i * 10.0,
              child: Transform.scale(
                scale: 1 - i * 0.05,
                alignment: Alignment.topCenter,
                child: SizedBox(height: SadafSize.deck, child: visible[i]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bank card 358x204. Masked tail only (owner decision); figure and
/// tail come from real account data.
class SadafBankCard extends StatelessWidget {
  const SadafBankCard({
    super.key,
    required this.bankName,
    required this.figure,
    required this.maskedTail,
    required this.gradient,
    this.mark,
    this.hidden = false,
    this.unit = false,
    this.onTap,
  });
  final String bankName;
  final String figure;
  final String maskedTail;
  final List<Color> gradient;
  final Widget? mark;
  final bool hidden;

  /// Show a smaller «تومان» beside the figure (C01).
  final bool unit;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final card = Container(
      // 358 at phone width (390 - 2x16); stretches with the
      // column on wider screens, height stays 204.
      width: double.infinity,
      height: SadafSize.cardH,
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s5,
        vertical: SadafSpace.s4,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SadafRadius.xl),
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        boxShadow: const [SadafShadow.card],
      ),
      // Card is a fixed 204-high surface; clamp text scaling
      // inside it so 200% system text cannot overflow the card
      // (figure/tail stay one line, Stage 11 global pass).
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(width: 30, height: 30, child: mark),
                const SizedBox(width: SadafSpace.s2),
                Expanded(
                  child: Text(
                    bankName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _t(SadafType.title, FontWeight.w700, SadafColor.on),
                  ),
                ),
                Text(
                  'حساب بانکی',
                  style: _t(SadafType.cap, FontWeight.w500, SadafColor.on),
                ),
              ],
            ),
            const Spacer(),
            Text(
              'موجودی',
              style: _t(SadafType.cap, FontWeight.w500, SadafColor.on),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      hidden ? '••••••' : figure,
                      maxLines: 1,
                      style: _t(SadafType.num, FontWeight.w800, SadafColor.on),
                    ),
                  ),
                ),
                if (unit && !hidden) ...[
                  const SizedBox(width: 6),
                  Text(
                    'تومان',
                    style: _t(SadafType.sm, FontWeight.w500, SadafColor.on),
                  ),
                ],
              ],
            ),
            const SizedBox(height: SadafSpace.s2),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  maskedTail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(SadafType.body, FontWeight.w600, SadafColor.on),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    // Audit R-096 L-13: keyboard-focusable, Enter activates.
    return SadafTapTarget(
      onTap: onTap,
      semanticLabel: bankName,
      radius: SadafRadius.xl,
      child: card,
    );
  }
}

class SadafTabItem {
  const SadafTabItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Capsule tab bar with the liquid lens (MOTION.md motion 2,
/// Stage 3): 68 high, inset 14/18, max 5 tabs, 56 lens. The
/// lens has two edges — the leading edge springs with `lens`,
/// the trailing edge with `card` — so it stretches while it
/// travels and settles round. Dragging on the bar moves the
/// lens with the finger 1:1 (interruption rule); releasing
/// snaps to the nearest tab with the finger velocity. Reduced
/// motion: the lens jumps. Transform/paint only; the glass
/// blur is static behind it.
class SadafTabBar extends StatefulWidget {
  const SadafTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.badges = const [],
  });
  final List<SadafTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<int> badges;

  @override
  State<SadafTabBar> createState() => _SadafTabBarState();
}

class _SadafTabBarState extends State<SadafTabBar>
    with TickerProviderStateMixin {
  late final SadafSpringValue _edgeA;
  late final SadafSpringValue _edgeB;
  double _width = 0;
  bool _placed = false;
  bool _dragging = false;
  int? _dragIndex;

  @override
  void initState() {
    super.initState();
    _edgeA = SadafSpringValue(
      vsync: this,
      initial: 0,
      spring: SadafSpring.lens,
    );
    _edgeB = SadafSpringValue(
      vsync: this,
      initial: 0,
      spring: SadafSpring.card,
    );
    _edgeA.addListener(_rebuild);
    _edgeB.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _edgeA.removeListener(_rebuild);
    _edgeB.removeListener(_rebuild);
    _edgeA.dispose();
    _edgeB.dispose();
    super.dispose();
  }

  double get _slot => _width / widget.items.length;

  /// Centre x of tab [i]. RTL: tab 0 sits at the right edge.
  double _centre(int i) => _width - _slot * (i + 0.5);

  int _indexAt(double x) => ((widget.items.length - 0.5) - x / _slot)
      .round()
      .clamp(0, widget.items.length - 1);

  void _syncReduce() {
    final reduce = sadafReduceMotion(context);
    _edgeA.reduceMotion = reduce;
    _edgeB.reduceMotion = reduce;
  }

  void _moveLensTo(int index, {double? velocity}) {
    if (_width == 0) return;
    _syncReduce();
    final target = _centre(index);
    // Leading edge (the side toward travel) gets the faster
    // `lens` spring, trailing edge the slower `card` spring.
    final movingLeft = target < (_edgeA.value + _edgeB.value) / 2;
    final lead = movingLeft
        ? (_edgeA.value <= _edgeB.value ? _edgeA : _edgeB)
        : (_edgeA.value >= _edgeB.value ? _edgeA : _edgeB);
    final trail = identical(lead, _edgeA) ? _edgeB : _edgeA;
    lead.animateTo(target, spring: SadafSpring.lens, velocity: velocity);
    trail.animateTo(target, spring: SadafSpring.card, velocity: velocity);
  }

  @override
  void didUpdateWidget(SadafTabBar old) {
    super.didUpdateWidget(old);
    if (!_dragging && old.selectedIndex != widget.selectedIndex) {
      _moveLensTo(widget.selectedIndex);
    }
  }

  void _onDragStart(DragStartDetails d) {
    _dragging = true;
    // Interruption rule: stop, keep the value, follow 1:1.
    _edgeA.stop();
    _edgeB.stop();
    _dragTo(d.localPosition.dx);
  }

  void _dragTo(double x) {
    final clamped = x.clamp(_slot / 2, _width - _slot / 2);
    _edgeA.jumpTo(clamped);
    _edgeB.jumpTo(clamped);
    final i = _indexAt(clamped);
    if (i != _dragIndex) {
      _dragIndex = i;
      SadafHaptic.tick();
    }
  }

  void _onDragEnd(DragEndDetails d) {
    _dragging = false;
    final index = _indexAt((_edgeA.value + _edgeB.value) / 2);
    _dragIndex = null;
    _moveLensTo(index, velocity: d.velocity.pixelsPerSecond.dx);
    if (index != widget.selectedIndex) widget.onSelected(index);
  }

  static String _fa(int n) => '$n'.replaceAllMapped(
    RegExp(r'\d'),
    (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
  );

  @override
  Widget build(BuildContext context) {
    assert(widget.items.length <= 5, 'bottom bar never over five');
    final shownIndex = _dragIndex ?? widget.selectedIndex;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
        child: RepaintBoundary(
          child: SadafGlassPanel(
            alpha: const SadafGlass().navAlpha,
            blur: 24,
            radius: SadafRadius.pill,
            child: SizedBox(
              height: SadafSize.tab,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (_width != constraints.maxWidth) {
                    _width = constraints.maxWidth;
                    if (!_dragging && !_edgeA.isAnimating) {
                      // Place after the frame: mutating the
                      // springs during build would setState
                      // mid-build. Until placed, the lens is
                      // drawn at the selected tab directly.
                      _placed = false;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || _dragging) return;
                        _edgeA.jumpTo(_centre(widget.selectedIndex));
                        _edgeB.jumpTo(_centre(widget.selectedIndex));
                        _placed = true;
                      });
                    }
                  }
                  final edgeA = _placed
                      ? _edgeA.value
                      : _centre(widget.selectedIndex);
                  final edgeB = _placed
                      ? _edgeB.value
                      : _centre(widget.selectedIndex);
                  final left = math.min(edgeA, edgeB);
                  final lensWidth = (edgeA - edgeB).abs() + SadafSize.lens;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: _onDragStart,
                    onHorizontalDragUpdate: (d) => _dragTo(d.localPosition.dx),
                    onHorizontalDragEnd: _onDragEnd,
                    onHorizontalDragCancel: () {
                      _dragging = false;
                      _dragIndex = null;
                      _moveLensTo(widget.selectedIndex);
                    },
                    child: Stack(
                      children: [
                        Positioned(
                          left: left - SadafSize.lens / 2,
                          top: (SadafSize.tab - SadafSize.lens) / 2,
                          width: lensWidth,
                          height: SadafSize.lens,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: SadafColor.accentSoft,
                              borderRadius: BorderRadius.circular(
                                SadafRadius.pill,
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < widget.items.length; i++)
                              Expanded(
                                child: MergeSemantics(
                                  child: Semantics(
                                    button: true,
                                    selected: i == widget.selectedIndex,
                                    label:
                                        i < widget.badges.length &&
                                            widget.badges[i] > 0
                                        ? '${widget.items[i].label}، '
                                              '${_fa(widget.badges[i])} مورد نیازمند توجه'
                                        : null,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        SadafRadius.pill,
                                      ),
                                      focusColor: SadafColor.accent.withValues(
                                        alpha: 0.18,
                                      ),
                                      hoverColor: SadafColor.accent.withValues(
                                        alpha: 0.08,
                                      ),
                                      onTap: () {
                                        if (i != widget.selectedIndex) {
                                          SadafHaptic.tick();
                                        }
                                        widget.onSelected(i);
                                      },
                                      child: SizedBox(
                                        height: SadafSize.tab,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                Icon(
                                                  i == shownIndex
                                                      ? widget
                                                            .items[i]
                                                            .selectedIcon
                                                      : widget.items[i].icon,
                                                  size: SadafSize.icon,
                                                  color: i == shownIndex
                                                      ? SadafColor.accentText
                                                      : SadafColor.ink2,
                                                ),
                                                if (i < widget.badges.length &&
                                                    widget.badges[i] > 0)
                                                  PositionedDirectional(
                                                    end: -10,
                                                    top: -4,
                                                    child: ExcludeSemantics(
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 5,
                                                              vertical: 1,
                                                            ),
                                                        decoration: const BoxDecoration(
                                                          color: SadafColor.neg,
                                                          borderRadius:
                                                              BorderRadius.all(
                                                                Radius.circular(
                                                                  SadafRadius
                                                                      .pill,
                                                                ),
                                                              ),
                                                        ),
                                                        child: Text(
                                                          _fa(widget.badges[i]),
                                                          style:
                                                              SadafType.style(
                                                                SadafType.badge,
                                                                FontWeight.w700,
                                                                color:
                                                                    SadafColor
                                                                        .on,
                                                                height: 1.4,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            // Long labels: first word, one
                                            // line (EXTENDING overflow).
                                            MediaQuery.withClampedTextScaling(
                                              maxScaleFactor: 1.3,
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  widget.items[i].label
                                                      .split(' ')
                                                      .first,
                                                  maxLines: 1,
                                                  style: SadafType.style(
                                                    SadafType.tab,
                                                    i == shownIndex
                                                        ? FontWeight.w800
                                                        : FontWeight.w500,
                                                    color: i == shownIndex
                                                        ? SadafColor.accentText
                                                        : SadafColor.ink2,
                                                    height: 1.1,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Windows side rail (H01): 96 wide at the start edge (right in
/// RTL), same items/badges as the capsule bar, lens pill behind
/// the selected item. No blur: nothing scrolls behind it.
class SadafSideRail extends StatelessWidget {
  const SadafSideRail({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.badges = const [],
  });
  final List<SadafTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<int> badges;

  static const width = 96.0;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    decoration: const BoxDecoration(
      color: SadafColor.surface,
      border: BorderDirectional(end: BorderSide(color: SadafColor.line)),
    ),
    child: SafeArea(
      child: Column(
        children: [
          const SizedBox(height: SadafSpace.s5),
          Text(
            'Locket',
            style: SadafType.style(
              SadafType.title,
              FontWeight.w800,
              color: SadafColor.ink,
            ),
          ),
          const SizedBox(height: SadafSpace.s6),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SadafSpace.s3,
                vertical: SadafSpace.s1,
              ),
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: i == selectedIndex,
                  label: items[i].label,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(SadafRadius.lg),
                    focusColor: SadafColor.accent.withValues(alpha: 0.18),
                    hoverColor: SadafColor.accent.withValues(alpha: 0.08),
                    onTap: () => onSelected(i),
                    child: AnimatedContainer(
                      duration: sadafDuration(context, SadafEveryday.tabFade),
                      padding: const EdgeInsets.symmetric(
                        vertical: SadafSpace.s3,
                      ),
                      decoration: BoxDecoration(
                        color: i == selectedIndex
                            ? SadafColor.accentSoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(SadafRadius.lg),
                      ),
                      child: Column(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(
                                i == selectedIndex
                                    ? items[i].selectedIcon
                                    : items[i].icon,
                                size: SadafSize.icon,
                                color: i == selectedIndex
                                    ? SadafColor.accentText
                                    : SadafColor.ink2,
                              ),
                              if (i < badges.length && badges[i] > 0)
                                PositionedDirectional(
                                  end: -10,
                                  top: -4,
                                  child: ExcludeSemantics(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: const BoxDecoration(
                                        color: SadafColor.neg,
                                        borderRadius: BorderRadius.all(
                                          Radius.circular(SadafRadius.pill),
                                        ),
                                      ),
                                      child: Text(
                                        _SadafTabBarState._fa(badges[i]),
                                        style: SadafType.style(
                                          SadafType.badge,
                                          FontWeight.w700,
                                          color: SadafColor.on,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            items[i].label.split(' ').first,
                            maxLines: 1,
                            style: SadafType.style(
                              SadafType.tab,
                              i == selectedIndex
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: i == selectedIndex
                                  ? SadafColor.accentText
                                  : SadafColor.ink2,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Add button: 60 circle accent. Hides (scale .6, fade) scrolling
/// down via [visible]; owning screen feeds scroll direction.
class SadafAddButton extends StatelessWidget {
  const SadafAddButton({
    super.key,
    required this.label,
    required this.onTap,
    this.visible = true,
  });
  final String label;
  final VoidCallback? onTap;
  final bool visible;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: visible ? 1 : 0.6,
      duration: reduce ? Duration.zero : SadafMotionToken.mid,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: reduce ? Duration.zero : SadafMotionToken.mid,
        child: SadafPressable(
          onTap: visible ? onTap : null,
          semanticLabel: label,
          child: Container(
            width: SadafSize.fab,
            height: SadafSize.fab,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: SadafColor.accent,
              boxShadow: [SadafShadow.float],
            ),
            child: const Icon(Icons.add, size: 28, color: SadafColor.on),
          ),
        ),
      ),
    );
  }
}

/// Sheet: inset 8, radius 40, max height screen-64, grab area 32
/// with 40x5 handle, scrolling body.
Future<T?> showSadafSheet<T>(
  BuildContext context, {
  required Widget child,
  String? semanticLabel,
}) {
  Widget panel(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height - 64,
      maxWidth: 560,
      // R-097 visual audit: on wide windows the dialog panel
      // shrink-wrapped to its content (a tiny pill); give it
      // the designed 560 width.
      minWidth: MediaQuery.sizeOf(context).width >= 1024 ? 560 : 0,
    ),
    child: SadafGlassPanel(
      alpha: const SadafGlass().sheetAlpha,
      blur: 34,
      radius: SadafRadius.sheet,
      child: Semantics(
        label: semanticLabel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: SadafSize.tap,
              child: Stack(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: SadafColor.ink2.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(SadafRadius.pill),
                      ),
                    ),
                  ),
                  // Labelled close for screen readers / desktop;
                  // swipe-down and scrim tap still dismiss.
                  PositionedDirectional(
                    end: 4,
                    top: 0,
                    child: IconButton(
                      tooltip: 'بستن',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: SadafSize.tap,
                        minHeight: SadafSize.tap,
                      ),
                      icon: const Icon(Icons.close, size: 18),
                      color: SadafColor.ink2,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(child: SingleChildScrollView(child: child)),
          ],
        ),
      ),
    ),
  );
  // Wide windows: centred dialog capped at 560 (desktop rule).
  if (MediaQuery.sizeOf(context).width >= 1024) {
    return showDialog<T>(
      context: context,
      barrierColor: SadafColor.scrim,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: panel(context),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: SadafColor.scrim,
    // Audit H8: keyboard inset applied once here so field sheets
    // are never covered by the keyboard.
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        8,
        0,
        8,
        8 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: panel(context),
    ),
  );
}

/// Unsaved-changes guard for editors (audit R-096 L-15): when
/// [dirty], back/Esc/maybePop asks before discarding instead of
/// silently dropping the edit (a freshly generated vault secret
/// included). Nothing is persisted by the guard itself -- the
/// draft stays in memory only. [allowPop] is set by the editor
/// after a successful save so its own pop is not blocked.
class SadafDirtyGuard extends StatefulWidget {
  const SadafDirtyGuard({
    super.key,
    required this.dirty,
    required this.child,
    this.allowPop = false,
  });
  final bool dirty;
  final bool allowPop;
  final Widget child;
  @override
  State<SadafDirtyGuard> createState() => _SadafDirtyGuardState();
}

class _SadafDirtyGuardState extends State<SadafDirtyGuard> {
  bool _confirmed = false;
  bool _asking = false;

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    final discard = await showSadafSheet<bool>(
      context,
      semanticLabel: 'دور ریختن تغییرات؟',
      child: Builder(
        builder: (sheetContext) => Padding(
          padding: const EdgeInsets.fromLTRB(
            SadafSpace.s4,
            0,
            SadafSpace.s4,
            SadafSpace.s5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'دور ریختن تغییرات؟',
                style: _t(SadafType.title, FontWeight.w800, SadafColor.ink),
              ),
              const SizedBox(height: SadafSpace.s2),
              Text(
                'تغییرات ذخیره نشده‌اند و با خروج از دست می‌روند.',
                style: _t(SadafType.body, FontWeight.w500, SadafColor.ink2),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'دور ریختن تغییرات',
                kind: SadafButtonKind.danger,
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'ماندن و ادامه ویرایش',
                kind: SadafButtonKind.secondary,
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    _asking = false;
    if (discard == true && mounted) {
      setState(() => _confirmed = true);
      // Let PopScope rebuild with canPop=true before popping.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.dirty || widget.allowPop || _confirmed,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _ask();
    },
    child: widget.child,
  );
}

enum SadafSuccessKind { check, chain, coin }

/// Success moment (MOTION.md #10): the stroke draws in 380ms —
/// chain links (discrepancy/link), coin circle then check
/// (payment), single check (done/save). Reduced motion shows
/// the finished stroke statically.
class SadafSuccessOverlay extends StatefulWidget {
  const SadafSuccessOverlay({
    super.key,
    required this.label,
    this.kind = SadafSuccessKind.check,
  });
  final String label;
  final SadafSuccessKind kind;
  @override
  State<SadafSuccessOverlay> createState() => _SadafSuccessOverlayState();
}

class _SadafSuccessOverlayState extends State<SadafSuccessOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: SadafGlassPanel(
      alpha: 0.86,
      blur: 30,
      radius: SadafRadius.xl,
      padding: const EdgeInsets.all(SadafSpace.s6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 180, minHeight: 180),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: SadafColor.posSoft,
              ),
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) => CustomPaint(
                  size: const Size(72, 72),
                  painter: _SuccessPainter(widget.kind, _c.value),
                ),
              ),
            ),
            const SizedBox(height: SadafSpace.s3),
            Text(
              widget.label,
              style: _t(SadafType.body, FontWeight.w700, SadafColor.ink),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SuccessPainter extends CustomPainter {
  const _SuccessPainter(this.kind, this.t);
  final SadafSuccessKind kind;
  final double t;

  void _draw(Canvas canvas, Path path, double from, double to) {
    final local = ((t - from) / (to - from)).clamp(0.0, 1.0);
    if (local <= 0) return;
    final paint = Paint()
      ..color = SadafColor.pos
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * local), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    Path check(double s) => Path()
      ..moveTo(c.dx - 14 * s, c.dy + 1 * s)
      ..lineTo(c.dx - 4 * s, c.dy + 11 * s)
      ..lineTo(c.dx + 15 * s, c.dy - 12 * s);
    switch (kind) {
      case SadafSuccessKind.check:
        _draw(canvas, check(1.15), 0, 1);
      case SadafSuccessKind.coin:
        _draw(
          canvas,
          Path()..addOval(Rect.fromCircle(center: c, radius: 20)),
          0,
          0.6,
        );
        _draw(canvas, check(0.75), 0.55, 1);
      case SadafSuccessKind.chain:
        // Two interlocking rounded links on a diagonal.
        Path link(Offset center) => Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: center, width: 30, height: 18),
              const Radius.circular(9),
            ),
          );
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(-0.7);
        canvas.translate(-c.dx, -c.dy);
        _draw(canvas, link(c + const Offset(-9, 0)), 0, 0.55);
        _draw(canvas, link(c + const Offset(9, 0)), 0.45, 1);
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t || old.kind != kind;
}

/// Shows the success overlay centred for 1.1s (400ms static
/// under reduced motion), then removes it. Never blocks input.
void showSadafSuccess(
  BuildContext context, {
  required String label,
  SadafSuccessKind kind = SadafSuccessKind.check,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final reduce = MediaQuery.disableAnimationsOf(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _SuccessEntry(
      label: label,
      kind: kind,
      duration: Duration(milliseconds: reduce ? 400 : 1100),
      onDone: entry.remove,
    ),
  );
  overlay.insert(entry);
}

class _SuccessEntry extends StatefulWidget {
  const _SuccessEntry({
    required this.label,
    required this.kind,
    required this.duration,
    required this.onDone,
  });
  final String label;
  final SadafSuccessKind kind;
  final Duration duration;
  final VoidCallback onDone;
  @override
  State<_SuccessEntry> createState() => _SuccessEntryState();
}

class _SuccessEntryState extends State<_SuccessEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Center(child: child),
      child: SadafSuccessOverlay(label: widget.label, kind: widget.kind),
    ),
  );
}

/// Keypad: 3 columns, max 300 wide, keys 64, gap 12, LTR order.
/// Digits shown Persian; values reported as ints.
class SadafKeypad extends StatelessWidget {
  const SadafKeypad({
    super.key,
    required this.onDigit,
    this.onBackspace,
    this.onBiometric,
    this.enabled = true,
  });
  final ValueChanged<int> onDigit;
  final VoidCallback? onBackspace;

  /// Null hides the fingerprint key entirely (empty slot), matching
  /// the prototype when fingerprint is off/unavailable.
  final VoidCallback? onBiometric;
  final bool enabled;
  static const _fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  @override
  Widget build(BuildContext context) {
    // Glass pill keys (prototype E01/E02); fingerprint and
    // backspace sit bare in their slots.
    Widget key(
      Widget child,
      VoidCallback? tap,
      String label, {
      bool pill = true,
    }) => Expanded(
      child: SadafPressable(
        onTap: enabled ? tap : null,
        semanticLabel: label,
        child: Opacity(
          opacity: enabled && tap != null ? 1 : 0.45,
          child: Container(
            height: SadafSize.key,
            decoration: pill
                ? BoxDecoration(
                    color: SadafColor.surface,
                    borderRadius: BorderRadius.circular(SadafRadius.pill),
                    border: Border.all(color: SadafColor.edge),
                    boxShadow: const [SadafShadow.surface],
                  )
                : null,
            child: Center(child: child),
          ),
        ),
      ),
    );
    Widget digit(int d) => key(
      Text(_fa[d], style: _t(SadafType.num, FontWeight.w600, SadafColor.ink)),
      () => onDigit(d),
      _fa[d],
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Column(
          children: [
            for (final row in [
              [1, 2, 3],
              [4, 5, 6],
              [7, 8, 9],
            ]) ...[
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    digit(row[i]),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                if (onBiometric != null)
                  key(
                    const Icon(
                      Icons.fingerprint,
                      size: 28,
                      color: SadafColor.accentText,
                    ),
                    onBiometric,
                    'ورود با اثر انگشت',
                    pill: false,
                  )
                else
                  const Expanded(child: SizedBox(height: SadafSize.key)),
                const SizedBox(width: 12),
                digit(0),
                const SizedBox(width: 12),
                key(
                  const Icon(
                    Icons.backspace_outlined,
                    size: 26,
                    color: SadafColor.ink,
                  ),
                  onBackspace,
                  'پاک کردن',
                  pill: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SadafPinDots extends StatelessWidget {
  const SadafPinDots({
    super.key,
    required this.length,
    required this.filled,
    this.error = false,
  });
  final int length;
  final int filled;
  final bool error;
  static const _fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶'];
  @override
  Widget build(BuildContext context) {
    Widget dots = Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            AnimatedScale(
              scale: i < filled ? 1.2 : 1,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : SadafMotionToken.mid,
              curve: SadafMotionToken.easePop,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < filled
                      ? (error ? SadafColor.neg : SadafColor.accent)
                      : Colors.transparent,
                  border: Border.all(
                    color: error
                        ? SadafColor.neg
                        : i < filled
                        ? SadafColor.accent
                        : SadafColor.accentText,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    dots = SadafShake(trigger: error, child: dots);
    // Screen readers hear how many digits are in, never which ones.
    return Semantics(
      liveRegion: true,
      label:
          '${_fa[filled.clamp(0, 6)]} رقم از ${_fa[length.clamp(0, 6)]} '
          'رقم وارد شده',
      child: dots,
    );
  }
}

/// TOTP display only: code and seconds come from real TOTP logic
/// (owner correction 3). Ring red under 6 s; invalid key state.
class SadafTotp extends StatelessWidget {
  const SadafTotp({
    super.key,
    required this.code,
    required this.secondsLeft,
    this.period = 30,
    this.invalid = false,
    this.onCopy,
  });
  final String code;
  final int secondsLeft;
  final int period;
  final bool invalid;
  final VoidCallback? onCopy;
  @override
  Widget build(BuildContext context) {
    if (invalid) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 20, color: SadafColor.neg),
          const SizedBox(width: SadafSpace.s2),
          Text(
            'کلید نامعتبر است',
            style: _t(SadafType.body, FontWeight.w600, SadafColor.neg),
          ),
        ],
      );
    }
    final grouped = code.length == 6
        ? '${code.substring(0, 3)} ${code.substring(3)}'
        : code;
    final urgent = secondsLeft < 6;
    // Audit R-096 L-13/L-14: focusable copy target; the code
    // itself stays in the single semantics label, digit by digit
    // in Persian so a screen reader reads it as a code.
    const fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    final spoken = code
        .split('')
        .map((c) => int.tryParse(c) == null ? c : fa[int.parse(c)])
        .join(' ');
    return SadafTapTarget(
      onTap: onCopy,
      semanticLabel:
          'کد یک‌بارمصرف $spoken، $secondsLeft ثانیه مانده، کپی کردن',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: SadafSize.ring,
            height: SadafSize.ring,
            child: CircularProgressIndicator(
              value: period == 0 ? 0 : secondsLeft / period,
              strokeWidth: 4,
              color: urgent ? SadafColor.neg : SadafColor.accent,
              backgroundColor: SadafColor.track,
            ),
          ),
          const SizedBox(width: SadafSpace.s3),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              grouped,
              style: _t(SadafType.num, FontWeight.w800, SadafColor.accentText),
            ),
          ),
        ],
      ),
    );
  }
}

/// Secret field: LTR, min 64, frost cover when hidden. Reveal
/// timing/auto-hide stays in owning logic; this renders state.
class SadafSecretField extends StatelessWidget {
  const SadafSecretField({
    super.key,
    required this.secret,
    required this.shown,
    this.onToggle,
    this.onCopy,
  });
  final String secret;
  final bool shown;
  final VoidCallback? onToggle;
  final VoidCallback? onCopy;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 64),
    padding: const EdgeInsets.symmetric(horizontal: SadafSpace.s4),
    decoration: BoxDecoration(
      color: shown ? SadafColor.field : SadafColor.track,
      borderRadius: BorderRadius.circular(SadafRadius.md),
      border: Border.all(color: SadafColor.fieldLine),
    ),
    child: Row(
      children: [
        Expanded(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              shown ? secret : '••••••••••',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _t(SadafType.body, FontWeight.w600, SadafColor.ink),
            ),
          ),
        ),
        SadafIconButton(
          icon: shown
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          label: shown ? 'پنهان کردن' : 'نمایش',
          onTap: onToggle,
        ),
        SadafIconButton(
          icon: Icons.copy_outlined,
          label: 'کپی کردن',
          onTap: onCopy,
        ),
      ],
    ),
  );
}
