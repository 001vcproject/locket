// Sadaf navigation registries. Phase 2 Stage 3 (R-092),
// EXTENDING.md + CHECKPOINT_A section 5 (owner approved).
//
// Plain Dart lists, exactly as EXTENDING.md asks: a module, a
// setting or a Home card is added by adding one registry entry,
// never by redesigning a screen. Overflow rules live here so the
// shell, More and Home all enforce the same limits.
import 'package:material_ui/material_ui.dart';

/// One app module. [pinned] modules may sit on the bottom bar;
/// the rest are listed in More under «همه‌ی بخش‌ها».
class SadafModule {
  const SadafModule({
    required this.id,
    required this.title,
    required this.icon,
    required this.selectedIcon,
    this.pinned = false,
  });

  final String id;
  final String title;
  final IconData icon;
  final IconData selectedIcon;
  final bool pinned;
}

/// The module registry. Home and More are fixed ends of the bar;
/// the pinned modules between them are the owner's three.
const sadafModules = <SadafModule>[
  SadafModule(
    id: 'accounts',
    title: 'حساب‌ها',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet,
    pinned: true,
  ),
  SadafModule(
    id: 'notebook',
    title: 'دفترچه',
    icon: Icons.note_alt_outlined,
    selectedIcon: Icons.note_alt,
    pinned: true,
  ),
  SadafModule(
    id: 'vault',
    title: 'گاوصندوق',
    icon: Icons.lock_outline,
    selectedIcon: Icons.lock,
    pinned: true,
  ),
];

const sadafHomeModule = SadafModule(
  id: 'home',
  title: 'خانه',
  icon: Icons.home_outlined,
  selectedIcon: Icons.home,
  pinned: true,
);

const sadafMoreModule = SadafModule(
  id: 'more',
  title: 'بیشتر',
  icon: Icons.more_horiz,
  selectedIcon: Icons.more_horiz,
  pinned: true,
);

/// Bottom bar rule (EXTENDING.md): Home + at most three pinned
/// modules + More — never more than five.
List<SadafModule> sadafBarModules([List<SadafModule> modules = sadafModules]) {
  final pinned = modules.where((m) => m.pinned).take(3);
  return [sadafHomeModule, ...pinned, sadafMoreModule];
}

/// Modules that do not fit on the bar: listed in More under
/// «همه‌ی بخش‌ها». From 12 modules that list gets a search field.
List<SadafModule> sadafOverflowModules([
  List<SadafModule> modules = sadafModules,
]) {
  final onBar = sadafBarModules(modules).map((m) => m.id).toSet();
  return modules.where((m) => !onBar.contains(m.id)).toList();
}

bool sadafModuleListNeedsSearch([List<SadafModule> modules = sadafModules]) =>
    modules.length >= 12;

/// One Home card. Order in the registry is order on screen;
/// more than six cards sit behind «کارت‌های بیشتر».
class SadafHomeCard {
  const SadafHomeCard({required this.id, required this.build});
  final String id;
  final WidgetBuilder build;
}

const sadafHomeCardLimit = 6;

({List<SadafHomeCard> visible, List<SadafHomeCard> behindMore}) sadafHomeCards(
  List<SadafHomeCard> cards,
) => (
  visible: cards.take(sadafHomeCardLimit).toList(),
  behindMore: cards.skip(sadafHomeCardLimit).toList(),
);

/// One settings row / group (EXTENDING.md). Groups are one page
/// each; a group with more than 20 rows gets a search field.
class SadafSettingGroup {
  const SadafSettingGroup({
    required this.id,
    required this.title,
    required this.icon,
    required this.rowCount,
  });
  final String id;
  final String title;
  final IconData icon;
  final int rowCount;

  bool get needsSearch => rowCount > 20;
}

/// Filter chips overflow (EXTENDING.md): more than six filters
/// show five chips plus an «همه‌ی فیلترها» sheet.
({int visibleChips, bool allFiltersSheet}) sadafFilterOverflow(int count) =>
    count > 6
    ? (visibleChips: 5, allFiltersSheet: true)
    : (visibleChips: count, allFiltersSheet: false);

/// CHECKPOINT_A section 5 entry points (owner approved): where
/// each accounting/notebook surface opens from in the new
/// navigation. The screens themselves are rebuilt in their own
/// stages (Accounts 5, Notebook 6, More 10); this registry is
/// the single place those stages read the decision from.
abstract final class SadafRoutes {
  /// Monthly report: Accounts segment گزارش.
  static const monthlyReport = 'accounts/report';

  /// SMS senders / import / discrepancy: Accounts banners, card
  /// settings and Settings → حسابداری; Home only when action is
  /// needed (priority deck).
  static const smsSenders = 'accounts/senders';
  static const smsImport = 'accounts/import';
  static const discrepancy = 'accounts/discrepancy';

  /// Reminders and debts/checks: Notebook segments.
  static const reminders = 'notebook/reminders';
  static const obligations = 'notebook/obligations';

  /// Home avatar opens the profile (account, sync, devices).
  static const profile = 'profile';

  /// More: all modules + grouped settings + lock + sign-out.
  static const more = 'more';
}
