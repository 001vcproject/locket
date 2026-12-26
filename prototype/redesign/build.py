"""Builds prototype/redesign/index.html from src/. Usage: python3 build.py <fonts_dir> <out.html>"""
import base64, pathlib, sys
here = pathlib.Path(__file__).parent
src = here / 'src' if (here / 'src').is_dir() else here
fonts, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
faces = ''.join(
    "@font-face{font-family:'Vazirmatn';font-weight:%s;src:url(data:font/ttf;base64,%s) format('truetype')}\n"
    % (w, base64.b64encode((fonts / f'Vazirmatn-{n}.ttf').read_bytes()).decode())
    for n, w in (('Regular', '400'), ('Medium', '500'), ('SemiBold', '600'), ('Bold', '700 900')))
read = lambda n: (src / n).read_text(encoding='utf-8')
css = read('tokens.css') + read('styles.css')
js = ''.join(read(n) for n in ('core.js', 'shell.js', 's_home.js', 's_acc2.js', 's_note.js', 's_vault.js', 's_entry.js', 'panel.js'))
panel_buttons = [('rm', 'کاهش حرکت'), ('slow', 'حرکت آهسته ۰٫۲۵×'), ('rt', 'کاهش شفافیت'), ('hc', 'کنتراست بیشتر'),
                 ('lp', 'دستگاه ضعیف'), ('demo', 'نمونه‌ی رشد آینده'), ('win', 'چیدمان ویندوز')]
actions = [('sms', 'رسیدن پیامک تازه'), ('lock', 'قفل کردن'), ('onboard', 'شروع از نصب اول')]
row = lambda items: '<div class="row">' + ''.join(f'<button class="pb" data-p="{k}">{v}</button>' for k, v in items) + '</div>'
html = f'''<!doctype html>
<html lang="fa" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>لاکت — صدف</title>
<style>/* Vazirmatn, SIL Open Font License 1.1 */
{faces}{css}</style></head><body>
<button class="panel-toggle">پنل</button>
<div class="stage">
<aside class="panel" aria-label="پنل کنترل پروتوتایپ">
<h1>لاکت — طرح صدف</h1><p>این پنل جزو برنامه نیست. رمز نمونه: ۱۲۳۴</p>
<h2>پرش به صفحه یا حالت</h2><select id="jump"></select>
<h2>رویدادها</h2>{row(actions)}
<h2>دسترسی‌پذیری، سرعت، چیدمان</h2>{row(panel_buttons)}
<h2>شدت شیشه (شفاف ← رنگی)</h2><input type="range" id="glassR" min="0" max="100" value="50">
<h2>انیمیشن در حال اجرا</h2><div id="anim">-</div>
</aside>
<div class="frame"><div class="app">
<span class="amb a"></span><span class="amb b"></span><span class="amb c"></span><span class="amb d"></span>
<div class="status" aria-hidden="true"><span>۱۸:۰۰</span><span>▮▮▮ ▭</span></div>
<div id="view"></div>
<div class="topfade" id="topfade"></div><div class="edgefade" id="edgefade"></div>
<nav class="tabbar glass g-nav" id="tabbar" aria-label="بخش‌ها"></nav>
<button class="fab" id="fab" data-press hidden><svg class="i" viewBox="0 0 24 24"><path d="M12 5v14M5 12h14"/></svg></button>
</div></div></div>
<script>
{js}
</script></body></html>'''
out.write_text(html, encoding='utf-8')
print(out, len(html))
