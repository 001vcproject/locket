// Sadaf shared components, Phase 2 Stage 2 (R-092).
// Spec: docs/design/redesign/COMPONENTS.md. Common states: pressed
// scale .96, focused 2px accent outline offset 2, disabled opacity
// .45 with no input, Persian semantics labels, 48dp targets.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import 'dart:async';

import '../core/money.dart' show toPersianDigits;
import 'motion.dart';
import 'tokens.dart';

class _LongPressIntent extends Intent {
  const _LongPressIntent();
}

/// Press dip + focus ring + disabled dimming shared by controls.
class SadafPressable extends StatefulWidget {
  const SadafPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.radius = SadafRadius.pill,
    this.selected,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final double radius;
  final bool? selected;
  @override
  State<SadafPressable> createState() => _SadafPressableState();
}

class _SadafPressableState extends State<SadafPressable> {
  bool _down = false, _focused = false;
  DateTime? _downAt;
  Timer? _releaseTimer;

  @override
  void dispose() {
    _releaseTimer?.cancel();
    super.dispose();
  }

  void _pressDown() {
    _releaseTimer?.cancel();
    _downAt = DateTime.now();
    setState(() => _down = true);
  }

  void _pressUp() {
    // Minimum 80 ms pressed state (audit M11): a very fast tap
    // still shows the dip instead of flashing past it.
    final held = _downAt == null
        ? const Duration(milliseconds: 80)
        : DateTime.now().difference(_downAt!);
    final wait = const Duration(milliseconds: 80) - held;
    if (wait <= Duration.zero) {
      if (mounted) setState(() => _down = false);
    } else {
      _releaseTimer?.cancel();
      _releaseTimer = Timer(wait, () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Keyboard activation (audit C4): Enter/Space on the focused
    // control must fire onTap, not just show the focus ring.
    // FocusableActionDetector sits OUTSIDE Semantics so its focus
    // node does not duplicate the button label.
    return FocusableActionDetector(
      enabled: enabled,
      // Audit R-096 L-13: F2 / context-menu key = long press, so
      // long-press-only actions (category rename) work by keyboard.
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.f2): _LongPressIntent(),
        SingleActivator(LogicalKeyboardKey.contextMenu): _LongPressIntent(),
      },
      actions: {
        _LongPressIntent: CallbackAction<_LongPressIntent>(
          onInvoke: (_) {
            widget.onLongPress?.call();
            return null;
          },
        ),
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        label: widget.semanticLabel,
        // Audit R-096 L-14: with an explicit label the child text
        // is excluded below, so the tap action lives here; without
        // one the GestureDetector contributes it and the child
        // text becomes the label. Either way: one node, one label.
        onTap: widget.semanticLabel == null ? null : widget.onTap,
        child: GestureDetector(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onTapDown: enabled ? (_) => _pressDown() : null,
          onTapUp: enabled ? (_) => _pressUp() : null,
          onTapCancel: enabled ? _pressUp : null,
          child: AnimatedScale(
            scale: _down && !reduce ? SadafMotionToken.pressScale : 1,
            duration: reduce
                ? Duration.zero
                : _down
                ? SadafMotionToken.fast
                : SadafMotionToken.mid,
            curve: SadafMotionToken.easeOut,
            child: Container(
              // Focus outline sits 2px outside the control.
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius + 2),
                border: Border.all(
                  color: _focused ? SadafColor.accent : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Opacity(
                opacity: enabled ? 1 : 0.45,
                child: widget.semanticLabel == null
                    ? widget.child
                    : ExcludeSemantics(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Focusable tap target with no layout footprint (audit R-096
/// L-13): keyboard Enter/Space and screen-reader tap activate
/// [onTap], focus shows a 2px accent ring painted over the child
/// (foreground decoration, so size never changes). Use where
/// [SadafPressable]'s padding/scale would break the layout.
class SadafTapTarget extends StatefulWidget {
  const SadafTapTarget({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.selected,
    this.checked,
    this.expanded,
    this.radius = SadafRadius.md,
    this.excludeChildSemantics = true,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;
  final bool? selected;
  final bool? checked;
  final bool? expanded;
  final double radius;

  /// False when the child holds its own controls (e.g. a deck
  /// card's counter button) that must stay reachable.
  final bool excludeChildSemantics;
  @override
  State<SadafTapTarget> createState() => _SadafTapTargetState();
}

class _SadafTapTargetState extends State<SadafTapTarget> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return FocusableActionDetector(
      enabled: enabled,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.selected,
        checked: widget.checked,
        expanded: widget.expanded,
        label: widget.semanticLabel,
        onTap: widget.excludeChildSemantics ? widget.onTap : null,
        onLongPress: widget.excludeChildSemantics ? widget.onLongPress : null,
        child: GestureDetector(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: _focused ? SadafColor.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: widget.excludeChildSemantics && widget.semanticLabel != null
                ? ExcludeSemantics(child: widget.child)
                : widget.child,
          ),
        ),
      ),
    );
  }
}

/// Error shake that never leaves the tree (audit R-096 L-07):
/// wrapping/unwrapping the field rebuilt its EditableText and
/// dropped focus + keyboard when an error cleared. The wrapper
/// is always present; it only animates on false -> true, and
/// reduced motion zeroes the offset instead of removing it.
class SadafShake extends StatefulWidget {
  const SadafShake({super.key, required this.trigger, required this.child});
  final bool trigger;
  final Widget child;
  @override
  State<SadafShake> createState() => _SadafShakeState();
}

class _SadafShakeState extends State<SadafShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didUpdateWidget(SadafShake old) {
    super.didUpdateWidget(old);
    if (!old.trigger && widget.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        // Same ±10px profile as the old TweenAnimationBuilder.
        final dx = reduce || t == 0 || t == 1
            ? 0.0
            : t < 0.25
            ? -10 * (t / 0.25)
            : t < 0.75
            ? -10 + 20 * ((t - 0.25) / 0.5)
            : 10 - 10 * ((t - 0.75) / 0.25);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}

TextStyle _t(double s, FontWeight w, Color c) =>
    SadafType.style(s, w, color: c);

class SadafHeader extends StatelessWidget {
  const SadafHeader({
    super.key,
    required this.title,
    this.caption,
    this.onBack,
    this.actions = const [],
    this.root = false,
  });
  final String title;
  final String? caption;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final bool root;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: SadafSize.head),
    child: Row(
      children: [
        if (onBack != null) ...[
          SadafIconButton(
            icon: Icons.chevron_left, // mirrored in RTL: points right (back)
            label: 'بازگشت',
            onTap: onBack,
            glass: true,
          ),
          const SizedBox(width: SadafSpace.s2),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: _t(
                  root ? SadafType.h : SadafType.title,
                  FontWeight.w800,
                  SadafColor.ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (caption != null)
                Text(
                  caption!,
                  style: _t(SadafType.cap, FontWeight.w500, SadafColor.ink2),
                ),
            ],
          ),
        ),
        ...actions.take(2),
      ],
    ),
  );
}

class SadafIconButton extends StatelessWidget {
  const SadafIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.glass = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final int? badge;
  final bool glass;
  @override
  Widget build(BuildContext context) => SadafPressable(
    onTap: onTap,
    semanticLabel: badge == null
        ? label
        : '$label، ${toPersianDigits('$badge')} مورد',
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: SadafSize.tap,
          height: SadafSize.tap,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: glass
                ? SadafColor.surface
                : SadafColor.surface.withValues(alpha: 0.6),
            border: Border.all(color: SadafColor.edge),
          ),
          child: Icon(icon, size: SadafSize.icon, color: SadafColor.ink),
        ),
        if (badge != null && badge! > 0)
          PositionedDirectional(
            end: -2,
            top: -2,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: const BoxDecoration(
                color: SadafColor.neg,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                toPersianDigits('$badge'),
                style: _t(SadafType.badge, FontWeight.w700, SadafColor.on),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Avatar initial comes from the real profile (owner correction 3);
/// this widget only renders what it is given.
class SadafAvatar extends StatelessWidget {
  const SadafAvatar({super.key, required this.initial, this.onTap});
  final String initial;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: SadafSize.avatar,
      height: SadafSize.avatar,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: SadafColor.accent,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: _t(SadafType.title, FontWeight.w700, SadafColor.on),
      ),
    );
    if (onTap == null) return Semantics(label: 'پروفایل', child: circle);
    return SadafPressable(
      onTap: onTap,
      semanticLabel: 'پروفایل',
      child: circle,
    );
  }
}

enum SadafButtonKind { primary, secondary, danger, text, done }

class SadafButton extends StatelessWidget {
  const SadafButton({
    super.key,
    required this.label,
    required this.onTap,
    this.kind = SadafButtonKind.primary,
    this.icon,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onTap;
  final SadafButtonKind kind;
  final IconData? icon;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final (bg, fg, border) = switch (kind) {
      SadafButtonKind.primary => (SadafColor.accent, SadafColor.on, null),
      SadafButtonKind.secondary => (
        SadafColor.surface,
        SadafColor.accentText,
        SadafColor.edge,
      ),
      SadafButtonKind.danger => (SadafColor.neg, SadafColor.on, null),
      SadafButtonKind.text => (Colors.transparent, SadafColor.accentText, null),
      SadafButtonKind.done => (SadafColor.pos, SadafColor.on, null),
    };
    return SadafPressable(
      // Loading keeps full opacity (spec: spinner on the filled
      // button); only truly disabled dims to .45 via onTap null.
      onTap: enabled ? onTap : (loading ? () {} : null),
      semanticLabel: loading ? '$label، در حال انجام' : label,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: SadafSize.btn),
        padding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s5,
          vertical: SadafSpace.s2,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(SadafRadius.pill),
          border: border == null ? null : Border.all(color: border),
          boxShadow:
              kind == SadafButtonKind.text || kind == SadafButtonKind.secondary
              ? null
              : const [SadafShadow.surface],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg),
              )
            else if (kind == SadafButtonKind.done)
              Icon(Icons.check, size: SadafSize.icon, color: fg)
            else if (icon != null)
              Icon(icon, size: SadafSize.icon, color: fg),
            if (loading || icon != null || kind == SadafButtonKind.done)
              const SizedBox(width: SadafSpace.s2),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: _t(SadafType.title, FontWeight.w700, fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SadafField extends StatelessWidget {
  const SadafField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.error,
    this.success = false,
    this.obscure = false,
    this.ltr = false,
    this.keyboardType,
    this.onChanged,
    this.enabled = true,
    this.suffix,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.autofocus = false,
  });
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? error;
  final bool success;
  final bool obscure;
  final bool ltr;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final Widget? suffix;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  @override
  Widget build(BuildContext context) {
    final border = error != null
        ? SadafColor.neg
        : success
        ? SadafColor.pos
        : SadafColor.fieldLine;
    Widget field = TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboardType,
      onChanged: onChanged,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      autofocus: autofocus,
      autocorrect: false,
      enableSuggestions: false,
      textDirection: ltr ? TextDirection.ltr : null,
      style: _t(SadafType.body, FontWeight.w500, SadafColor.ink),
      decoration: InputDecoration(
        hintText: hint,
        suffixIcon: suffix,
        hintStyle: _t(SadafType.body, FontWeight.w400, SadafColor.ink2),
        filled: true,
        fillColor: SadafColor.field,
        constraints: const BoxConstraints(minHeight: SadafSize.btn),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s4,
          vertical: SadafSpace.s3,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SadafRadius.md),
          borderSide: BorderSide(
            color: border,
            width: error != null || success ? 2 : 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SadafRadius.md),
          borderSide: BorderSide(
            color: error != null ? SadafColor.neg : SadafColor.accent,
            width: 2,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SadafRadius.md),
          borderSide: const BorderSide(color: SadafColor.fieldLine),
        ),
      ),
    );
    field = SadafShake(trigger: error != null, child: field);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty) ...[
            Text(
              label,
              style: _t(SadafType.sm, FontWeight.w600, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s1),
          ],
          Semantics(label: label, textField: true, child: field),
          if (error != null) ...[
            const SizedBox(height: SadafSpace.s1),
            Text(
              error!,
              style: _t(SadafType.cap, FontWeight.w500, SadafColor.neg),
            ),
          ],
        ],
      ),
    );
  }
}

class SadafChip extends StatelessWidget {
  const SadafChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) => SadafPressable(
    onTap: onTap,
    onLongPress: onLongPress,
    semanticLabel: label,
    selected: selected,
    child: Container(
      constraints: const BoxConstraints(minHeight: SadafSize.chip),
      padding: const EdgeInsets.symmetric(horizontal: SadafSpace.s4),
      decoration: BoxDecoration(
        color: selected ? SadafColor.ink : SadafColor.surface,
        borderRadius: BorderRadius.circular(SadafRadius.pill),
        border: Border.all(color: SadafColor.edge),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          style: _t(
            SadafType.sm,
            selected ? FontWeight.w800 : FontWeight.w500,
            selected ? SadafColor.on : SadafColor.ink,
          ),
        ),
      ),
    ),
  );
}

class SadafSegmented extends StatelessWidget {
  const SadafSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final n = labels.length;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SadafColor.track,
        borderRadius: BorderRadius.circular(SadafRadius.pill),
        border: Border.all(color: SadafColor.edge),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / n;
          final rtl = Directionality.of(context) == TextDirection.rtl;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : SadafMotionToken.slow,
                curve: SadafMotionToken.easePop,
                // RTL: index 0 sits at the right.
                right: rtl ? selectedIndex * w : null,
                left: rtl ? null : selectedIndex * w,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    color: SadafColor.on,
                    borderRadius: BorderRadius.circular(SadafRadius.pill),
                    boxShadow: const [SadafShadow.surface],
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: SadafPressable(
                        onTap: () => onSelected(i),
                        semanticLabel: labels[i],
                        selected: i == selectedIndex,
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: SadafSize.tap,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            labels[i],
                            style: _t(
                              SadafType.body,
                              i == selectedIndex
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              i == selectedIndex
                                  ? SadafColor.accentText
                                  : SadafColor.ink2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class SadafSwitch extends StatelessWidget {
  const SadafSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      // Audit R-096 L-14: one node only -- the outer Semantics
      // carries label + toggled state; the pressable adds focus
      // and keyboard activation without a second labelled node.
      child: SadafPressable(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: SizedBox(
            width: SadafSize.tap,
            height: SadafSize.tap,
            child: Center(
              child: Container(
                width: SadafSize.switchW,
                height: SadafSize.switchH,
                decoration: BoxDecoration(
                  color: value ? SadafColor.accent : SadafColor.track,
                  borderRadius: BorderRadius.circular(SadafRadius.pill),
                  border: Border.all(color: SadafColor.edge),
                ),
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : SadafMotionToken.mid,
                      curve: SadafMotionToken.easeOut,
                      // Physical: on = left, off = right (spec:
                      // knob moves right to left when turned on).
                      left: value ? 3 : 23,
                      top: 3,
                      child: Container(
                        width: SadafSize.knob,
                        height: SadafSize.knob,
                        decoration: const BoxDecoration(
                          color: SadafColor.on,
                          shape: BoxShape.circle,
                          boxShadow: [SadafShadow.surface],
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
    );
  }
}

enum SadafTone { normal, pos, neg, warn }

(Color, Color) _toneColors(SadafTone t) => switch (t) {
  SadafTone.normal => (SadafColor.accentSoft, SadafColor.accentText),
  SadafTone.pos => (SadafColor.posSoft, SadafColor.pos),
  SadafTone.neg => (SadafColor.negSoft, SadafColor.neg),
  SadafTone.warn => (SadafColor.warnSoft, SadafColor.warn),
};

class SadafTag extends StatelessWidget {
  const SadafTag({
    super.key,
    required this.label,
    this.tone = SadafTone.normal,
  });
  final String label;
  final SadafTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s2,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SadafRadius.pill),
      ),
      child: Text(label, style: _t(SadafType.cap, FontWeight.w600, fg)),
    );
  }
}

class SadafList extends StatelessWidget {
  const SadafList({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: SadafColor.surface,
      borderRadius: BorderRadius.circular(SadafRadius.lg),
      border: Border.all(color: SadafColor.edge),
      boxShadow: const [SadafShadow.surface],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(SadafRadius.lg),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: SadafColor.line),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Lazy grouped list (audit M10): same surface as [SadafList]
/// but rows build only when scrolled into view.
class SadafSliverList extends StatelessWidget {
  const SadafSliverList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  @override
  Widget build(BuildContext context) => DecoratedSliver(
    decoration: BoxDecoration(
      color: SadafColor.surface,
      borderRadius: BorderRadius.circular(SadafRadius.lg),
      border: Border.all(color: SadafColor.edge),
      boxShadow: const [SadafShadow.surface],
    ),
    sliver: SliverList.builder(
      itemCount: itemCount,
      itemBuilder: (context, i) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (i > 0) const Divider(height: 1, color: SadafColor.line),
          itemBuilder(context, i),
        ],
      ),
    ),
  );
}

class SadafRow extends StatelessWidget {
  const SadafRow({
    super.key,
    required this.title,
    this.caption,
    this.icon,
    this.tone = SadafTone.normal,
    this.trailing,
    this.showChevron = false,
    this.onTap,
    this.captionMaxLines = 2,
  });
  final String title;
  final String? caption;

  /// Caption line cap; multi-line detail captions (approved SMS
  /// sender: balance/date/count, R-082) opt into more.
  final int captionMaxLines;
  final IconData? icon;
  final SadafTone tone;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(tone);
    final row = Container(
      constraints: const BoxConstraints(minHeight: SadafSize.row),
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s2,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: SadafSize.icoBox,
              height: SadafSize.icoBox,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(SadafRadius.md),
              ),
              child: Icon(icon, size: SadafSize.icon, color: fg),
            ),
            const SizedBox(width: SadafSpace.s3),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(SadafType.body, FontWeight.w600, SadafColor.ink),
                ),
                if (caption != null)
                  Text(
                    caption!,
                    // Two lines by default: long honest captions
                    // (Windows Hello, SMS phone-only) truncated
                    // mid-word at one line in Settings (Stage 10).
                    maxLines: captionMaxLines,
                    overflow: TextOverflow.ellipsis,
                    style: _t(SadafType.cap, FontWeight.w400, SadafColor.ink2),
                  ),
              ],
            ),
          ),
          if (trailing != null)
            // Intrinsic width only: a Flexible here split the row
            // half/half with the title and truncated both lines
            // (Stage 9 device rows).
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: trailing,
              ),
            ),
          if (showChevron)
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: SadafColor.ink2,
            ), // mirrored: forward in RTL,
        ],
      ),
    );
    if (onTap == null) return row;
    // Audit R-096 L-14: MergeSemantics folds title/caption/
    // trailing into the one button node (no duplicate label).
    return MergeSemantics(
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

/// Swipe row: drag right reveals green «انجام شد» on the left,
/// drag left reveals red «تعویق یک ساعت» on the right; commit at
/// 96px, resistance x0.2 with no action. The revealed label always
/// matches the action that will run (audit C1: the old two-half
/// RTL background showed the opposite label). Return is the card
/// spring with the finger's release velocity (audit M11).
/// Buttons/menus remain the accessible path in owning screens.
class SadafSwipeRow extends StatefulWidget {
  const SadafSwipeRow({
    super.key,
    required this.child,
    this.onDone,
    this.onSnooze,
    this.doneLabel = 'انجام شد',
    this.snoozeLabel = 'تعویق یک ساعت',
  });
  final Widget child;
  final VoidCallback? onDone;
  final VoidCallback? onSnooze;
  final String doneLabel;
  final String snoozeLabel;
  @override
  State<SadafSwipeRow> createState() => _SadafSwipeRowState();
}

class _SadafSwipeRowState extends State<SadafSwipeRow>
    with SingleTickerProviderStateMixin {
  late final SadafSpringValue _dx = SadafSpringValue(
    vsync: this,
    initial: 0,
    spring: SadafSpring.card,
  );
  bool _crossed = false;

  @override
  void dispose() {
    _dx.dispose();
    super.dispose();
  }

  void _end(double velocity) {
    final dx = _dx.value;
    if (dx >= 96) widget.onDone?.call();
    if (dx <= -96) widget.onSnooze?.call();
    _crossed = false;
    _dx.animateTo(0, velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    _dx.reduceMotion = sadafReduceMotion(context);
    return ClipRect(
      child: AnimatedBuilder(
        animation: _dx,
        builder: (context, _) {
          final dx = _dx.value;
          final revealingDone = dx > 0;
          return Stack(
            children: [
              if (dx != 0)
                Positioned.fill(
                  child: Container(
                    color: revealingDone ? SadafColor.pos : SadafColor.neg,
                    alignment: revealingDone
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      revealingDone ? widget.doneLabel : widget.snoozeLabel,
                      style: _t(SadafType.body, FontWeight.w700, SadafColor.on),
                    ),
                  ),
                ),
              GestureDetector(
                onHorizontalDragStart: (_) => _dx.stop(),
                onHorizontalDragUpdate: (d) {
                  var next = _dx.value + d.delta.dx;
                  if ((next > 0 && widget.onDone == null) ||
                      (next < 0 && widget.onSnooze == null)) {
                    next = _dx.value + d.delta.dx * 0.2;
                  }
                  next = next.clamp(-160, 160);
                  final crossed = next.abs() >= 96;
                  if (crossed && !_crossed) SadafHaptic.tick();
                  _crossed = crossed;
                  _dx.jumpTo(next);
                },
                onHorizontalDragEnd: (d) => _end(d.velocity.pixelsPerSecond.dx),
                onHorizontalDragCancel: () => _end(0),
                child: Transform.translate(
                  offset: Offset(dx, 0),
                  child: ColoredBox(color: SadafColor.row, child: widget.child),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class SadafBanner extends StatelessWidget {
  const SadafBanner({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.tone = SadafTone.normal,
    this.onTap,
  });
  final String text;
  final IconData icon;
  final SadafTone tone;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(tone);
    final banner = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SadafRadius.lg),
        border: Border.all(color: SadafColor.edge),
      ),
      child: Row(
        children: [
          Icon(icon, size: SadafSize.icon, color: fg),
          const SizedBox(width: SadafSpace.s3),
          Expanded(
            child: Text(
              text,
              style: _t(SadafType.sm, FontWeight.w500, SadafColor.ink),
            ),
          ),
          if (onTap != null)
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: SadafColor.ink2,
            ), // mirrored: forward in RTL,
        ],
      ),
    );
    if (onTap == null) return banner;
    // Audit R-096 L-14: one merged button node, text read once.
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SadafRadius.lg),
        child: banner,
      ),
    );
  }
}
