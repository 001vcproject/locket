import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;

import 'core/app_lock.dart';
import 'core/settings.dart';
import 'core/settings_store.dart';
import 'core/theme.dart';
import 'core/windows_store_guard.dart';
import 'features/lock.dart';
import 'design/motion.dart';
import 'design/tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await guardWindowsSecureStore();
  // Appearance/hide-amounts mirror (step 4.5): applied before the
  // first frame so the lock page honors them; database values win
  // after unlock. An unreadable mirror leaves defaults and the
  // lock page fails closed on its own.
  try {
    await SettingsPersistence.loadAppearance(PlatformSecureStore());
  } catch (_) {
    // Defaults stay; see SettingsPersistence.loadAppearance.
  }
  runApp(const LocketApp());
}

class _EscapeIntent extends Intent {
  const _EscapeIntent();
}

/// Desktop scrolling (step 9.2, design system section 10):
/// mouse/trackpad drag and wheel work everywhere, and wide
/// windows (>=600) show a persistent scrollbar on vertical
/// lists. Phone widths keep the clean no-scrollbar look.
class _LocketScrollBehavior extends MaterialScrollBehavior {
  const _LocketScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (details.direction != AxisDirection.down &&
        details.direction != AxisDirection.up) {
      return child;
    }
    // R-083: never on Android (the owner's phone showed a stray
    // bar), whatever the logical width; desktop windows only.
    final desktop =
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!desktop || MediaQuery.sizeOf(context).width < 600) return child;
    return Scrollbar(
      controller: details.controller,
      thumbVisibility: true,
      interactive: true,
      child: child,
    );
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // No stray edge bar/glow on Android or phone widths
    // (R-080/R-083 owner shots).
    if (defaultTargetPlatform == TargetPlatform.android ||
        MediaQuery.sizeOf(context).width < 600) {
      return child;
    }
    return super.buildOverscrollIndicator(context, child, details);
  }
}

class LocketApp extends StatefulWidget {
  const LocketApp({
    super.key,
    this.lockService,
    this.openDatabase,
    this.onboardingGate = true,
  });

  /// Injectable for tests; production uses platform secure storage.
  final AppLockService? lockService;
  final DatabaseOpener? openDatabase;

  /// Mandatory onboarding gate (R-072). Tests that enter the
  /// shell directly turn it off; production always gates.
  final bool onboardingGate;

  @override
  State<LocketApp> createState() => _LocketAppState();
}

class _LocketAppState extends State<LocketApp> {
  // Instance key, not static: a static key kept the old Navigator
  // stack alive when the app widget was replaced (audit harness).
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Locket',
      scrollBehavior: const _LocketScrollBehavior(),
      debugShowCheckedModeBanner: false,
      // Sadaf push (Stage 3, MOTION.md everyday motion; R-094
      // part 3): an opaque sheet slides in from the left over
      // 300ms; pop slides it back out. No fade, so the previous
      // page and tab bar never ghost through. Reduced: instant.
      theme: locketTheme().copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: SadafPageTransitions(),
            TargetPlatform.windows: SadafPageTransitions(),
            TargetPlatform.iOS: SadafPageTransitions(),
            TargetPlatform.macOS: SadafPageTransitions(),
            TargetPlatform.linux: SadafPageTransitions(),
            TargetPlatform.fuchsia: SadafPageTransitions(),
          },
        ),
      ),
      themeMode: ThemeMode.light, // Light only, no switcher (R-004).
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Reduce motion (Settings, design system 6.2): the toggle
      // used to change nothing (audit). System accessible
      // navigation counts as reduced motion too (6.2); it was
      // ignored, so animations ran for screen-reader users (audit).
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: reduceMotionSetting,
        builder: (context, reduce, _) => ValueListenableBuilder<int?>(
          valueListenable: textScalePercentSetting,
          builder: (context, textScalePercent, _) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                disableAnimations:
                    media.disableAnimations ||
                    media.accessibleNavigation ||
                    reduce,
                // Chosen text size applies app-wide (step 4.5);
                // null follows the system scale.
                textScaler: textScalePercent == null
                    ? media.textScaler
                    : TextScaler.linear(textScalePercent / 100),
              ),
              // Esc goes back on Windows (design system 10); pushed
              // pages ignored it, only sheets closed (audit). A sheet
              // still handles Esc itself first (its own shortcut is
              // closer), so this pops the page under it only when no
              // sheet is open. On the shell maybePop respects the
              // tab PopScope instead of leaving the app.
              child: Shortcuts(
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.escape): _EscapeIntent(),
                },
                child: Actions(
                  actions: {
                    _EscapeIntent: CallbackAction<_EscapeIntent>(
                      onInvoke: (_) {
                        // Phase-9 audit: Esc while typing first
                        // leaves the field instead of discarding
                        // the whole editor.
                        final focus = FocusManager.instance.primaryFocus;
                        if (focus?.context?.widget is EditableText) {
                          focus?.unfocus();
                          return null;
                        }
                        _navigatorKey.currentState?.maybePop();
                        return null;
                      },
                    ),
                  },
                  child: SadafAmbient(child: child!),
                ),
              ),
            );
          },
        ),
      ),
      home: PinLockPage(
        lockService: widget.lockService,
        openDatabase: widget.openDatabase,
        onboardingGate: widget.onboardingGate,
      ),
    );
  }
}
