import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Bank brand colours (step 5.6, R-052): real material on the
/// bank cards; the registry in features/accounting/banks.dart
/// pairs each colour with a code-drawn logo mark. All other
/// colours are Sadaf tokens (R-092 Stage 11 removed the legacy
/// colour names now every screen is rebuilt).
abstract final class BankColors {
  static const cardShade = Color(0xFF0B1030);
  static const bankBlu = Color(0xFF2456E6);
  static const bankMellat = Color(0xFFC1272D);
  static const bankMelli = Color(0xFF0E7C86);
  static const bankTejarat = Color(0xFF0057A8);
  static const bankSepah = Color(0xFF0B6E4F);
  static const bankRefah = Color(0xFF7A1E5A);
  static const bankSaderat = Color(0xFF1D4E9E);
  static const bankParsian = Color(0xFFB8860B);
  static const bankPasargad = Color(0xFF8A6D1F);
  static const bankSaman = Color(0xFF00A0B0);
  static const bankEghtesadNovin = Color(0xFF5B2D8E);
  static const bankKarafarin = Color(0xFF007A5E);
  static const bankSina = Color(0xFF2E7D32);
  static const bankShahr = Color(0xFFD84315);
  static const bankAyandeh = Color(0xFF6A1B9A);
  static const bankDey = Color(0xFF00838F);
  static const bankGardeshgari = Color(0xFFAD1457);
  static const bankIranZamin = Color(0xFF283593);
  static const bankSarmayeh = Color(0xFF4E342E);
  static const bankMaskan = Color(0xFFE65100);
  static const bankKeshavarzi = Color(0xFF33691E);
  static const bankSanatMadan = Color(0xFF37474F);
  static const bankToseeSaderat = Color(0xFF1565C0);
  static const bankPost = Color(0xFFF9A825);
  static const bankMehrIran = Color(0xFF00897B);
  static const bankResalat = Color(0xFF4527A0);
  static const bankToseeTaavon = Color(0xFF0277BD);
  static const bankKhavarMianeh = Color(0xFF795548);
  static const bankDima = Color(0xFF8E24AA);
  static const bankBankino = Color(0xFF3949AB);
  static const bankWepod = Color(0xFF00ACC1);
  static const bankUnknown = Color(0xFF5A6272);
}

abstract final class LocketSpace {
  static const x1 = 4.0, x2 = 8.0, x3 = 12.0, x4 = 16.0, x5 = 20.0, x6 = 24.0;
}

abstract final class LocketRadius {
  static const md = 14.0, lg = 22.0, full = 999.0;
}

/// Shared visible focus/hover/pressed overlay (step 10.2).
final WidgetStateProperty<Color?> _focusOverlay =
    WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? SadafColor.accent.withValues(alpha: 0.18)
          : states.contains(WidgetState.pressed)
          ? SadafColor.accent.withValues(alpha: 0.14)
          : states.contains(WidgetState.hovered)
          ? SadafColor.accent.withValues(alpha: 0.08)
          : null,
    );

ThemeData locketTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: SadafColor.accent,
    brightness: Brightness.light,
  ).copyWith(surface: SadafColor.white);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    // Transparent: the ambient gradient mesh (prototype) paints
    // behind every route; a flat canvas hid it (R-064).
    scaffoldBackgroundColor: Colors.transparent,
    // Keyboard focus and mouse hover must be visible (design
    // system 7/10/12): the Material defaults measured ~4% alpha
    // and Tab/hover screenshots were pixel-identical to rest
    // (audit). Accent tints at clearly visible strength.
    focusColor: SadafColor.accent.withValues(alpha: 0.16),
    hoverColor: SadafColor.accent.withValues(alpha: 0.08),
    splashColor: SadafColor.accent.withValues(alpha: 0.12),
    highlightColor: SadafColor.accent.withValues(alpha: 0.08),
    // Vazirmatn bundled locally (OFL, assets/fonts/OFL.txt).
    // Never fetch fonts at runtime.
    fontFamily: 'Vazirmatn',
    // App bar sits on the canvas, not a white/lavender band, with the
    // title at the start edge (design system section 7; audit). The
    // default Material bar showed a distinct strip above the canvas
    // and a hard edge once content scrolled under it.
    appBarTheme: const AppBarThemeData(
      backgroundColor: Colors.transparent,
      foregroundColor: SadafColor.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 1.55,
        color: SadafColor.ink,
      ),
    ),
    // Icon-only buttons are 48x48 touch targets (design system
    // sections 5 and 12); the Material default measured 40x40 in the
    // audit (search, notifications, eye, copy, back).
    iconButtonTheme: IconButtonThemeData(
      // Same visible focus/hover as the theme tints above;
      // IconButton does not read focusColor (audit).
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)).copyWith(
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? SadafColor.accent.withValues(alpha: 0.18)
              : states.contains(WidgetState.pressed)
              ? SadafColor.accent.withValues(alpha: 0.14)
              : states.contains(WidgetState.hovered)
              ? SadafColor.accent.withValues(alpha: 0.08)
              : null,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      // Translucent white over the ambient mesh = the prototype
      // glass card; opaque white read as flat Material (R-064).
      color: SadafColor.white,
      elevation: 0,
      // No default 4dp margin: account/notebook/vault cards sat 4dp
      // inside the screen padding and misaligned with their titles
      // and with LocketCard (audit).
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.lg),
        side: const BorderSide(color: SadafColor.line),
      ),
    ),
    // Switches use the accent token, not the seed-derived slate the
    // screenshot audit found (prototype toggles are accent blue). The
    // off track is a clearly visible grey like the prototype; sunken
    // on white with a separator outline was almost invisible (audit).
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(SadafColor.on),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SadafColor.accent
            : const Color(0xFFB9C0CF),
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SadafColor.accent
            : const Color(0xFF8A93A5),
      ),
    ),
    // Segmented control: sunken track with a white selected thumb,
    // as in the prototype and design system section 7. It was a white
    // track with an accent-soft segment and a check icon eating label
    // width at large text scales (audit).
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? SadafColor.white
              : SadafColor.row,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? SadafColor.ink
              : SadafColor.ink2,
        ),
        textStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Vazirmatn',
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
        side: WidgetStateProperty.all(const BorderSide(color: SadafColor.row)),
        overlayColor: _focusOverlay,
      ),
    ),
    // Step 10.2: visible keyboard focus for every plain
    // Material control, not only IconButton -- dialog buttons,
    // chips and segmented controls relied on the ~4% default
    // overlay the audit measured as invisible. Chips also get
    // taller padding so rows reach a 48dp target.
    // Stage 2 (R-092) owner catch: plain FilledButtons used the
    // seed-derived primary, a washed-out slate that read as
    // disabled. Enabled = full accent; disabled = accent at 45%
    // over canvas with secondary text, so states differ clearly.
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        overlayColor: _focusOverlay,
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.disabled
              : SadafColor.accent,
        ),
        textStyle: WidgetStateProperty.all(
          const TextStyle(
            fontFamily: 'Vazirmatn',
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        overlayColor: _focusOverlay,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.accent.withValues(alpha: 0.35)
              : SadafColor.accent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.ink2
              : SadafColor.on,
        ),
        minimumSize: WidgetStateProperty.all(const Size(0, 52)),
        shape: WidgetStateProperty.all(const StadiumBorder()),
        textStyle: WidgetStateProperty.all(
          const TextStyle(
            fontFamily: 'Vazirmatn',
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        overlayColor: _focusOverlay,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.accent.withValues(alpha: 0.35)
              : SadafColor.accent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.ink2
              : SadafColor.on,
        ),
        minimumSize: WidgetStateProperty.all(const Size(0, 52)),
        shape: WidgetStateProperty.all(const StadiumBorder()),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        overlayColor: _focusOverlay,
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? SadafColor.disabled
              : SadafColor.accent,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.disabled)
                ? SadafColor.line
                : SadafColor.accent.withValues(alpha: 0.55),
          ),
        ),
        minimumSize: WidgetStateProperty.all(const Size(0, 52)),
        shape: WidgetStateProperty.all(const StadiumBorder()),
        textStyle: WidgetStateProperty.all(
          const TextStyle(
            fontFamily: 'Vazirmatn',
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      // R-088 prototype filter chips: white idle, ink-black active.
      backgroundColor: SadafColor.white.withValues(alpha: 0.85),
      selectedColor: SadafColor.ink,
      checkmarkColor: SadafColor.on,
      side: const BorderSide(color: SadafColor.line),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.full),
      ),
      labelStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: SadafColor.ink2,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: SadafColor.on,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      overlayColor: _focusOverlay,
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? SadafColor.accent : null,
      ),
    ),
    sliderTheme: SliderThemeData(
      overlayColor: SadafColor.accent.withValues(alpha: 0.18),
      activeTrackColor: SadafColor.accent,
      thumbColor: SadafColor.accent,
    ),
    // Unified chic glass inputs app-wide (R-080): soft translucent
    // fill, generous radius, hairline border, accent focus ring.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: SadafColor.white.withValues(alpha: 0.72),
      hintStyle: const TextStyle(color: SadafColor.ink2),
      labelStyle: const TextStyle(color: SadafColor.ink2),
      floatingLabelStyle: const TextStyle(
        color: SadafColor.accent,
        fontWeight: FontWeight.w700,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: SadafColor.white.withValues(alpha: 0.9)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: SadafColor.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: SadafColor.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: SadafColor.neg),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: SadafColor.neg, width: 1.6),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // Dialogs cap at 560 centred on wide windows (design system
    // section 10, step 9.2); phone dialogs keep Material insets.
    dialogTheme: DialogThemeData(
      constraints: const BoxConstraints(maxWidth: 560),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    // Visible desktop scrollbar (step 9.2): thicker thumb with a
    // clear colour; visibility itself is decided by the scroll
    // behavior in main.dart (wide windows only).
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: WidgetStateProperty.all(false),
      thickness: WidgetStateProperty.all(8),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? SadafColor.accent.withValues(alpha: 0.55)
            : SadafColor.disabled.withValues(alpha: 0.7),
      ),
      trackVisibility: WidgetStateProperty.all(false),
    ),
    // No outline in any state (owner catch 2026-12-26: thick black
    // ring in captures). Explicit side:none + accent focus/hover
    // tints so keyboard focus never paints a dark default ring.
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: SadafColor.accent,
      foregroundColor: SadafColor.on,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      focusColor: SadafColor.accent.withValues(alpha: 0.16),
      hoverColor: SadafColor.on.withValues(alpha: 0.10),
      splashColor: SadafColor.on.withValues(alpha: 0.16),
      shape: const StadiumBorder(side: BorderSide.none),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: SadafColor.white,
      indicatorColor: SadafColor.accentSoft,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
