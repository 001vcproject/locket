import 'package:material_ui/material_ui.dart';

import '../design/components.dart';
import '../design/states.dart';
import '../design/surfaces.dart';
import '../design/toast.dart';
import '../design/tokens.dart';

/// Component gallery (M08, developer only): every Sadaf component
/// in all states, rebuilt Stage 2 (R-092). Labels only; no sample
/// user data.
class ComponentGalleryPage extends StatefulWidget {
  const ComponentGalleryPage({super.key});
  @override
  State<ComponentGalleryPage> createState() => _ComponentGalleryPageState();
}

class _ComponentGalleryPageState extends State<ComponentGalleryPage> {
  int _chip = 0;
  int _segment = 0;
  bool _switchOn = true;
  bool _secretShown = false;
  int _pin = 3;

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: SadafSpace.s6),
      Text(
        title,
        style: SadafType.style(
          SadafType.title,
          FontWeight.w800,
          color: SadafColor.ink,
        ),
      ),
      const SizedBox(height: SadafSpace.s3),
      for (final c in children) ...[c, const SizedBox(height: SadafSpace.s3)],
    ],
  );

  @override
  Widget build(BuildContext context) {
    void toast(String m) => showSadafToast(context, message: m);
    return Scaffold(
      body: SadafAmbient(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              SadafHeader(
                title: 'گالری کامپوننت‌ها',
                onBack: () => Navigator.of(context).maybePop(),
                actions: [
                  SadafIconButton(
                    icon: Icons.notifications_outlined,
                    label: 'اعلان‌ها',
                    badge: 3,
                    glass: true,
                    onTap: () => toast('اعلان‌ها'),
                  ),
                ],
              ),
              _section('دکمه‌ها', [
                SadafButton(label: 'اصلی', onTap: () => toast('اصلی')),
                SadafButton(
                  label: 'فرعی',
                  kind: SadafButtonKind.secondary,
                  onTap: () => toast('فرعی'),
                ),
                SadafButton(
                  label: 'خطرناک',
                  kind: SadafButtonKind.danger,
                  onTap: () => toast('خطرناک'),
                ),
                SadafButton(
                  label: 'متنی',
                  kind: SadafButtonKind.text,
                  onTap: () => toast('متنی'),
                ),
                const SadafButton(label: 'غیرفعال', onTap: null),
                const SadafButton(
                  label: 'در حال انجام',
                  loading: true,
                  onTap: null,
                ),
                SadafButton(
                  label: 'موفق',
                  kind: SadafButtonKind.done,
                  onTap: () => toast('موفق'),
                ),
              ]),
              _section('ورودی‌ها', [
                const SadafField(label: 'پیش‌فرض', hint: 'بنویسید'),
                const SadafField(label: 'خطا', error: 'این بخش را پر کن'),
                const SadafField(label: 'موفق', success: true),
                const SadafField(label: 'غیرفعال', enabled: false),
              ]),
              _section('برچسب‌ها', [
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SadafTag(label: 'عادی'),
                    SadafTag(label: 'موفق', tone: SadafTone.pos),
                    SadafTag(label: 'هشدار', tone: SadafTone.warn),
                    SadafTag(label: 'خطا', tone: SadafTone.neg),
                  ],
                ),
              ]),
              _section('چیپ‌ها', [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < 5; i++)
                      SadafChip(
                        label: ['یک', 'دو', 'سه', 'چهار', 'پنج'][i],
                        selected: _chip == i,
                        onTap: () => setState(() => _chip = i),
                      ),
                    SadafChip(
                      label: 'همه‌ی فیلترها',
                      selected: false,
                      onTap: () => toast('همه‌ی فیلترها'),
                    ),
                  ],
                ),
                SadafSegmented(
                  labels: const ['روز', 'ماه', 'سال'],
                  selectedIndex: _segment,
                  onSelected: (i) => setState(() => _segment = i),
                ),
                Row(
                  children: [
                    SadafSwitch(
                      value: _switchOn,
                      label: 'روشن',
                      onChanged: (v) => setState(() => _switchOn = v),
                    ),
                    const SadafSwitch(
                      value: false,
                      label: 'خاموش غیرفعال',
                      onChanged: null,
                    ),
                  ],
                ),
              ]),
              _section('فهرست و ردیف', [
                SadafList(
                  children: [
                    SadafRow(
                      title: 'ردیف عادی',
                      caption: 'توضیح کوتاه',
                      icon: Icons.inbox_outlined,
                      showChevron: true,
                      onTap: () => toast('ردیف'),
                    ),
                    const SadafRow(
                      title: 'ردیف مثبت',
                      icon: Icons.arrow_downward,
                      tone: SadafTone.pos,
                      trailing: SadafTag(label: 'واریز', tone: SadafTone.pos),
                    ),
                    SadafSwipeRow(
                      onDone: () => toast('انجام شد'),
                      onSnooze: () => toast('تعویق یک ساعت'),
                      child: const SadafRow(
                        title: 'ردیف کشویی',
                        caption: 'به چپ یا راست بکشید',
                        icon: Icons.swipe_outlined,
                      ),
                    ),
                  ],
                ),
                const SadafBanner(text: 'بنر اطلاع‌رسانی'),
                SadafBanner(
                  text: 'بنر هشدار، برای دیدن بزنید',
                  icon: Icons.warning_amber_outlined,
                  tone: SadafTone.warn,
                  onTap: () => toast('بنر هشدار'),
                ),
              ]),
              _section('سطح‌ها', [
                const SadafHero(caption: 'موجودی کل', figure: '— تومان'),
                const SadafHero(caption: 'موجودی کل', figure: '', hidden: true),
                const SadafFlowTiles(
                  tiles: [('واریز', '—'), ('برداشت', '—'), ('مانده', '—')],
                ),
                SadafDeckShell(
                  cards: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(SadafRadius.lg),
                          border: Border.all(color: SadafColor.edge),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'کارت توجه ${i + 1}',
                          style: SadafType.style(
                            SadafType.body,
                            FontWeight.w600,
                            color: SadafColor.ink,
                          ),
                        ),
                      ),
                  ],
                ),
                const SadafBankCard(
                  bankName: 'بانک',
                  figure: '— تومان',
                  maskedTail: '•••• 0000',
                  gradient: [Color(0xFF1F4FB8), Color(0xFF0E2A6E)],
                ),
                const SadafBankCard(
                  bankName: 'بانک',
                  figure: '',
                  maskedTail: '•••• 0000',
                  gradient: [Color(0xFF0D6B61), Color(0xFF07413B)],
                  hidden: true,
                ),
              ]),
              _section('ناوبری و افزودن', [
                SadafTabBar(
                  items: const [
                    SadafTabItem(Icons.home_outlined, Icons.home, 'خانه'),
                    SadafTabItem(
                      Icons.account_balance_wallet_outlined,
                      Icons.account_balance_wallet,
                      'حساب‌ها',
                    ),
                    SadafTabItem(Icons.note_outlined, Icons.note, 'دفترچه'),
                    SadafTabItem(Icons.lock_outlined, Icons.lock, 'گاوصندوق'),
                    SadafTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
                  ],
                  selectedIndex: 0,
                  onSelected: (_) {},
                ),
                Row(
                  children: [
                    SadafAddButton(
                      label: 'افزودن',
                      onTap: () => toast('افزودن'),
                    ),
                    const SizedBox(width: SadafSpace.s4),
                    const SadafAddButton(
                      label: 'افزودن پنهان',
                      onTap: null,
                      visible: false,
                    ),
                    const SizedBox(width: SadafSpace.s4),
                    const SadafAvatar(initial: 'ل'),
                  ],
                ),
              ]),
              _section('شیت، پیام و موفقیت', [
                SadafButton(
                  label: 'نمایش شیت',
                  kind: SadafButtonKind.secondary,
                  onTap: () => showSadafSheet<void>(
                    context,
                    semanticLabel: 'شیت نمونه',
                    child: const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('محتوای شیت'),
                    ),
                  ),
                ),
                SadafButton(
                  label: 'نمایش پیام کوتاه',
                  kind: SadafButtonKind.secondary,
                  onTap: () => showSadafToast(
                    context,
                    message: 'انجام شد',
                    actionLabel: 'برگردان',
                    onAction: () {},
                  ),
                ),
                const SadafToast(
                  message: 'پیام کوتاه با دکمه',
                  actionLabel: 'برگردان',
                ),
                const Center(child: SadafSuccessOverlay(label: 'انجام شد')),
              ]),
              _section('رمز و کد', [
                Center(child: SadafPinDots(length: 4, filled: _pin)),
                Center(child: SadafPinDots(length: 6, filled: 6, error: true)),
                Center(
                  child: SadafKeypad(
                    onDigit: (d) => setState(() => _pin = (_pin + 1) % 5),
                    onBackspace: () =>
                        setState(() => _pin = _pin > 0 ? _pin - 1 : 0),
                  ),
                ),
                const Center(child: SadafTotp(code: '000000', secondsLeft: 18)),
                const Center(child: SadafTotp(code: '000000', secondsLeft: 4)),
                const Center(
                  child: SadafTotp(code: '', secondsLeft: 0, invalid: true),
                ),
                SadafSecretField(
                  secret: '••••',
                  shown: _secretShown,
                  onToggle: () => setState(() => _secretShown = !_secretShown),
                  onCopy: () => toast('کپی شد'),
                ),
              ]),
              _section('بارگذاری، خالی، خطا', [
                const SadafSkeleton(bars: 3),
                const SadafEmptyState(
                  icon: Icons.inbox_outlined,
                  message: 'حالت خالی',
                ),
                SadafErrorState(onRetry: () => toast('تلاش دوباره')),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
