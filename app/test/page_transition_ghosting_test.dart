// R-094 part 3: page transitions must not ghost/overlap the
// previous page (owner video: Senders <-> Home text collision,
// tab bar showing over the incoming page), and sender rows must
// not repeat the sender id twice.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/tokens.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:material_ui/material_ui.dart';

Widget _app({bool reduceMotion = false}) => MaterialApp(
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
  locale: const Locale('fa', 'IR'),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: SadafAmbient(child: child!),
  ),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            const Text('خانهٔ نمونه'),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                SadafPageRoute<void>(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: Builder(
                      builder: (context) => Scaffold(
                        backgroundColor: Colors.transparent,
                        body: Column(
                          children: [
                            const Text('فرستنده‌های نمونه'),
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('برگشت'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('باز کردن فرستنده‌ها'),
            ),
          ],
        ),
        bottomNavigationBar: const SizedBox(
          key: ValueKey('tab-bar'),
          height: 72,
          child: Center(child: Text('نوار تب')),
        ),
      ),
    ),
  ),
);

/// Opacities of every Opacity ancestor of [finder]'s widget.
List<double> _ancestorOpacities(WidgetTester tester, Finder finder) => [
  for (final w in tester.widgetList<Opacity>(
    find.ancestor(of: finder, matching: find.byType(Opacity)),
  ))
    w.opacity,
];

Rect _incomingBackdropRect(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('sadaf-route-backdrop')).last);

void main() {
  setUp(() => hideAmountsSetting.value = false);
  tearDown(() => hideAmountsSetting.value = false);

  testWidgets('push: opaque page slides in, no fade ghost, '
      'tab bar covered by the incoming page', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('باز کردن فرستنده‌ها'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    // Mid-push: the incoming page is a solid sheet sliding in
    // from the left (RTL), not a translucent fade over Home.
    expect(find.text('فرستنده‌های نمونه'), findsOneWidget);
    expect(
      _ancestorOpacities(tester, find.text('فرستنده‌های نمونه')),
      everyElement(1.0),
      reason: 'incoming page must never be translucent (ghosting)',
    );
    final backdrop = _incomingBackdropRect(tester);
    expect(backdrop.left, lessThan(0));
    expect(backdrop.right, inExclusiveRange(0, 390));
    expect(backdrop.top, 0);
    // The sheet is full height, so where it has arrived it
    // covers the shell tab bar instead of the tab bar floating
    // over the incoming page.
    expect(backdrop.bottom, 844);
    expect(backdrop.contains(const Offset(10, 800)), isTrue);

    await tester.pumpAndSettle();
    expect(_incomingBackdropRect(tester), const Rect.fromLTWH(0, 0, 390, 844));
  });

  testWidgets('pop: opaque page slides out revealing Home, '
      'no fade ghost', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('باز کردن فرستنده‌ها'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('برگشت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    expect(find.text('فرستنده‌های نمونه'), findsOneWidget);
    expect(
      _ancestorOpacities(tester, find.text('فرستنده‌های نمونه')),
      everyElement(1.0),
      reason: 'outgoing page must never be translucent (ghosting)',
    );
    final backdrop = _incomingBackdropRect(tester);
    expect(backdrop.left, lessThan(0));
    expect(backdrop.right, inExclusiveRange(0, 390));
    expect(backdrop.bottom, 844);

    await tester.pumpAndSettle();
    expect(find.text('فرستنده‌های نمونه'), findsNothing);
    expect(find.text('خانهٔ نمونه'), findsOneWidget);
  });

  testWidgets('reduce motion: push lands instantly, fully on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pumpAndSettle();

    await tester.tap(find.text('باز کردن فرستنده‌ها'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    final rect = tester.getRect(find.text('فرستنده‌های نمونه'));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(390));
    await tester.pumpAndSettle();
  });

  testWidgets('sender rows show the sender id exactly once '
      '(pending, approved, rejected)', (tester) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    Future<void> sender(String id, String status) => db
        .into(db.smsSenders)
        .insert(
          SmsSendersCompanion.insert(
            id: 'sender:$id',
            createdAt: now,
            updatedAt: now,
            senderId: id,
            bank: 'blu',
            status: status,
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
    await sender('PENDING-BANK', 'pending');
    await sender('APPROVED-BANK', 'approved');
    await sender('REJECTED-BANK', 'rejected');
    await db
        .into(db.smsInboxItems)
        .insert(
          SmsInboxItemsCompanion.insert(
            id: 'inbox-approved-1',
            createdAt: now,
            updatedAt: now,
            sender: 'APPROVED-BANK',
            kind: 'transaction',
            fingerprint: 'inbox-approved-1',
            receivedAt: now,
            bank: 'blu',
            direction: const Value('credit'),
            amountRial: const Value(25000000),
            balanceRial: const Value(284500000),
            accountTail: const Value('0001'),
            status: 'recorded',
          ),
        );

    // Tall surface so every section is built (ListView is lazy).
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SadafAmbient(child: SmsSendersPage(database: db)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final id in ['PENDING-BANK', 'APPROVED-BANK', 'REJECTED-BANK']) {
      final occurrences = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => (t.data ?? '').contains(id))
          .fold<int>(0, (sum, t) => sum + id.allMatches(t.data ?? '').length);
      expect(occurrences, 1, reason: '$id repeated in its row');
    }
    // Status lines survive the dedup.
    expect(find.textContaining('ردیابی فعال است'), findsOneWidget);
    expect(find.textContaining('پیامک‌هایش ثبت نمی‌شوند'), findsOneWidget);
    // R-082 detail lines survive too: the approved row caption
    // must not truncate last balance/date/count away.
    expect(find.textContaining('آخرین موجودی'), findsOneWidget);
    expect(find.textContaining('آخرین تراکنش'), findsOneWidget);
    expect(find.textContaining('۱ تراکنش'), findsOneWidget);
    final caption = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => (t.data ?? '').contains('آخرین موجودی'));
    expect(caption.maxLines, greaterThan(2));
  });
}
