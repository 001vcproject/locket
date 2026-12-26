/* ================= boot and control panel (outside the phone) ================= */
const clickAct=e=>{const el=e.target.closest('[data-act]');if(!el||!el.closest('.app'))return;const f=ACT[el.dataset.act];if(f){e.stopPropagation();f(el.dataset.arg,el)}};
/* state catalogue: [inventory id, name, screen, vars, tab, extra] */
const STATES=[];const st=(id,name,screen,v={},o={})=>STATES.push({id,name,screen,v,o});
st('E01','ساخت رمز','pinSetup');st('E01','رمزها یکی نیستند','pinSetup',{pinMis:1});
[['','قفل'],['wrong','رمز نادرست'],['wait','انتظار'],['checking','در حال بررسی'],['cancel','اثر انگشت لغو'],['unknown','اثر انگشت ناشناخته'],['unavail','اثر انگشت نیست'],['storage','ذخیره امن نیست'],['prep','آماده‌سازی']].forEach(([k,n])=>st('E02',n,'unlock',{lock:k}));
st('E03','خوش‌آمد اندروید','welcome');st('E03','خوش‌آمد ویندوز','welcome',{plat:'win'});
st('E04','دسترسی‌ها','permissions');st('E04','دسترسی رد شده','permissions',{p_sms:'denied',p_auto:'denied'});st('E04','دسترسی داده شده','permissions',{p_sms:1,p_ntf:1});
st('E05','ساخت حساب','obAccount',{auth:'up'});
[['intro','اسکن: شروع'],['run','اسکن: پیشرفت'],['error','اسکن: خطا'],['done','اسکن: پایان'],['empty','اسکن: خالی']].forEach(([k,n])=>st('E06',n,'scan',{scan:k,scanN:300}));
st('S01','ورود','account',{accState:'out'});['bad','unverified','rate','offline','server'].forEach(k=>st('S01','ورود: خطای '+k,'account',{accState:'out',authErr:k}));st('S01','ورود: در حال انجام','account',{accState:'out',authBusy:1});
['weak','invite','exists'].forEach(k=>st('S02','ثبت‌نام: '+k,'account',{accState:'out',auth:'up',authErr:k}));st('S02','ثبت‌نام: ایمیل تأیید','account',{accState:'out',authOk:'verify'});
st('S03','بازیابی رمز','account',{accState:'out',auth:'reset'});st('S03','پیوند فرستاده شد','account',{accState:'out',auth:'reset',authOk:'sent'});
['admin','user','removed','unconfigured'].forEach(k=>st('S04','حساب: '+k,'account',{accState:k}));st('S04','حساب: بارگذاری','account',{load:'loading'});
['ok','syncing','offline','wifi','unread','failed','queued','never'].forEach(k=>st('S05','همگام‌سازی: '+k,'account',{accState:'user',sync:k}));
['setup','locked','unknown','wrong','newer','ready'].forEach(k=>st('S06','رمزنگاری: '+k,'account',{accState:'user',enc:k},{bottom:true}));
st('S07','کلید بازیابی','account',{accState:'user'},{run:()=>ACT.recovery()});
st('S08','خروج بدون ذخیره','account',{accState:'user'},{run:()=>{ACT.recovery();closeSheet()}});
st('S09','داده‌ی حساب دیگر','account',{accState:'foreign'});st('S09','تأیید انتقال','account',{accState:'foreign'},{run:()=>ACT.foreign('move')});st('S09','تأیید پاک‌کردن','account',{accState:'foreign'},{run:()=>ACT.foreign('erase')});
st('S10','کد دعوت','account',{accState:'admin',invite:1},{bottom:true});st('S10','دعوت: خطا','account',{accState:'admin',invErr:1},{bottom:true});
['','out','error','empty','removed'].forEach(k=>st('S11','دستگاه‌ها '+(k||'فهرست'),'devices',{dev:k}));
st('S12','منوی دستگاه','devices',{},{run:()=>ACT.devMenu(2)});st('S12','تغییر نام','devices',{},{run:()=>ACT.devName(2)});st('S12','حذف دستگاه','devices',{},{run:()=>ACT.devDel(2)});st('S12','خروج از همه','devices',{},{run:()=>ACT.outAll()});
st('H01','نوار پایین','home');st('H01','خروج با دو بار برگشت','home',{},{run:()=>back()});
st('H02','خانه','home');st('H02','مبالغ پنهان','home',{},{hidden:true});st('H02','بدون حساب','home',{acc:'none'});st('H02','بارگذاری','home',{load:'loading'});st('H02','خطا','home',{load:'error'});
st('H03','کارت‌های توجه','home');st('H04','دکمه‌ی افزودن','home',{},{run:()=>ACT.quick()});
st('H05','جست‌وجو: خالی','search');st('H05','جست‌وجو: نتیجه','search',{sq:'خرید'});st('H05','جست‌وجو: هیچ','search',{sq:'zzz'});
st('H06','اعلان‌ها','notifications');st('H06','اعلان‌ها: خالی','notifications',{notif:'empty'});st('H06','اعلان‌ها: بارگذاری','notifications',{load:'loading'});
st('C01','کارت‌ها','accounts');st('C01','بدون حساب','accounts',{acc:'none'});st('C01','صفحه‌ی حساب','account1');st('C01','پروفایل','home',{},{run:()=>ACT.profile()});
st('C02','تنظیمات کارت','account1',{},{run:()=>ACT.cardSettings('a')});st('C03','انتخاب بانک','account1',{},{run:()=>ACT.bankPick('a')});
st('C04','تراکنش‌ها','accounts',{accSeg:'tx'});st('C04','تراکنش‌ها: خالی','accounts',{accSeg:'tx',tx:'none'});
st('C05','فیلتر دسته','accounts',{accSeg:'tx'},{run:()=>ACT.catFilter()});st('C05','فیلتر حساب','accounts',{accSeg:'tx'},{run:()=>ACT.accFilter()});
st('C06','جزئیات تراکنش','accounts',{accSeg:'tx'},{run:()=>ACT.tx(1)});st('C06','انتقال داخلی','accounts',{accSeg:'tx'},{run:()=>ACT.tx(3)});st('C06','پیوندخورده','accounts',{accSeg:'tx'},{run:()=>ACT.tx(5)});
st('C07','دسته‌ی تازه','accounts',{},{run:()=>ACT.newCat(1)});st('C08','ویرایش دسته‌ها','accounts',{},{run:()=>ACT.editCats(1)});st('C08','تغییر نام دسته','accounts',{},{run:()=>ACT.renameCat('0|1')});
['','empty','locked'].forEach(k=>st('C09','فرستنده‌ها '+(k||'فهرست'),'senders',{senders:k}));
['idle','windows','noperm','running','cancelled','done'].forEach(k=>st('C10','وارد کردن: '+k,'import',{imp:k,impN:120}));
['off','req','on','denied','windows'].forEach(k=>st('C11','اجازه‌ی پیامک: '+k,'tracking',{trk:k}));
['pending','reviewed','rejected','adjusted','completed','empty','locked'].forEach(k=>st('C12','مغایرت: '+k,'discrepancy',{disc:k}));
st('C13','تأیید اصلاح','discrepancy',{},{run:()=>ACT.discAdjust()});
st('C14','گزارش ماهانه','accounts',{accSeg:'report'});st('C14','گزارش: ماه خالی','report',{month:2});st('C14','گزارش: قفل','report',{report:'locked'});
st('N01','دفترچه','notebook');['pin','list','arch','trash'].forEach(k=>st('N01','دفترچه: '+k,'notebook',{nf:k}));st('N01','دفترچه: خالی','notebook',{notes:'empty'});
st('N02','نوع مورد تازه','notebook',{},{run:()=>ACT.fabNote()});st('N03','ویرایشگر یادداشت','editor',{},{p:{id:2}});st('N03','ویرایشگر چک‌لیست','editor',{},{p:{id:1}});
st('N04','منوی یادداشت','editor',{},{p:{id:2},run:()=>ACT.noteMenu(2)});st('N05','حذف همیشگی یادداشت','editor',{},{p:{id:2},run:()=>ACT.noteForever(2)});
st('N06','یادآوری‌ها','notebook',{nbSeg:'rem'});['empty'].forEach(()=>st('N06','یادآوری: خالی','reminders',{rem:'empty'}));['notif','exact','win'].forEach(k=>st('N06','یادآوری: اجازه '+k,'reminders',{remperm:k}));
st('N07','منوی یادآوری','reminders',{},{run:()=>ACT.remMenu(1)});st('N08','یادآوری جدید','remEditor');st('N08','همه‌ی فیلدها','remEditor',{adv:1});st('N08','خطای عنوان','remEditor',{remErr:1});st('N08','ویرایش','remEditor',{remEdit:1,adv:1});
st('N09','تقویم شمسی','remEditor',{},{run:()=>ACT.datePick()});
st('N10','بدهی و چک','notebook',{nbSeg:'debt'});st('N10','بدهی: خالی','debts',{debt:'empty'});
st('N11','جزئیات قسط','obl',{},{p:{id:1}});st('N11','جزئیات چک','obl',{},{p:{id:3}});st('N11','پیدا نشد','obl',{obl:'missing'},{p:{id:1}});
st('N12','مورد جدید','oblEditor');st('N12','اقساط','oblEditor',{ok:'اقساط',adv:1});st('N12','چک','oblEditor',{ok:'چک صادره',adv:1});st('N12','خطا','oblEditor',{oblErr:'a'});
st('N13','تسویه نقدی','obl',{},{p:{id:2},run:()=>ACT.cash(2)});st('N14','حذف مورد','obl',{},{p:{id:2},run:()=>ACT.oblDel(2)});
st('N15','پیشنهاد پیوند','obl',{},{p:{id:1}});st('N15','مبلغ نزدیک','obl',{link:'near'},{p:{id:1}});
st('N16','انتخاب تراکنش','obl',{},{p:{id:2},run:()=>ACT.pickTx(2)});st('N16','انتخاب مورد','accounts',{},{run:()=>ACT.pickLinkItem(1)});st('N16','انتخاب: خالی','accounts',{pick:'empty'},{run:()=>ACT.pickLinkItem(1)});
st('N17','تأیید پیوند','accounts',{},{run:()=>ACT.confirmLink('1|وام خودرو')});
st('V01','گاوصندوق','vault');['fav','password','token','totp','trash'].forEach(k=>st('V01','گاوصندوق: '+k,'vault',{vf:k}));st('V01','گاوصندوق: خالی','vault',{vault:'empty'});
st('V02','نوع مورد تازه','vault',{},{run:()=>ACT.fabVault()});
st('V03','رمز پوشیده','vaultItem',{},{p:{id:1}});st('V03','رمز آشکار','vaultItem',{rev:1},{p:{id:1}});st('V03','کد یک‌بارمصرف','vaultItem',{},{p:{id:3}});st('V03','کلید نامعتبر','vaultItem',{vitem:'badkey'},{p:{id:3}});st('V03','دیگر نیست','vaultItem',{vitem:'gone'},{p:{id:1}});
['password','token','totp'].forEach(k=>st('V04','ویرایشگر '+k,'vaultEditor',{},{p:{kind:k}}));st('V04','خطای ویرایشگر','vaultEditor',{vErr:'k'},{p:{kind:'totp'}});
st('V05','سازنده‌ی رمز','vaultEditor',{},{p:{kind:'password'},run:()=>ACT.gen()});st('V06','منوی مورد','vaultItem',{},{p:{id:1},run:()=>ACT.vMenu(1)});
st('V07','انتقال به سطل','vaultItem',{},{p:{id:1},run:()=>ACT.vTrash(1)});st('V07','حذف همیشگی','vaultItem',{},{p:{id:1},run:()=>ACT.vForever(1)});st('V07','مورد مشابه','vaultEditor',{},{p:{kind:'password'},run:()=>confirmSheet('مورد مشابهی هست','«ایمیل شخصی» با همین نام کاربری در گاوصندوق هست. باز هم ذخیره شود؟','باز هم ذخیره شود')});
st('M01','بیشتر','more');st('M02','تنظیمات','settings');['profile','security','accounting','notifications','sync','look','about'].forEach(k=>st('M02','تنظیمات: '+k,'group',{},{p:{id:k}}));st('M02','اثر انگشت ثبت نشده','group',{bio:'none'},{p:{id:'security'}});
st('M03','قفل خودکار','group',{},{p:{id:'security'},run:()=>ACT.pick('autolock|قفل خودکار|فوری،۱ دقیقه،۵ دقیقه،۱۵ دقیقه')});st('M04','تأیید رمز','group',{},{p:{id:'security'},run:()=>ACT.bio()});
['','loading','saved','cancel','fail','wrong','bad','newer','restored'].forEach(k=>st('M05','پشتیبان '+k,'backup',{bk:k}));
st('M06','ساخت گذرواژه','backup',{},{run:()=>ACT.bkSheet('make')});st('M06','گذرواژه‌ی بازیابی','backup',{},{run:()=>ACT.bkSheet('restore')});st('M07','تأیید بازیابی','backup',{},{run:()=>ACT.restoreConfirm()});
st('M08','گالری کامپوننت‌ها','gallery');
st('G01','اسکلت بارگذاری','accounts',{load:'loading'});st('G01','خطا و تلاش دوباره','vault',{load:'error'});st('G01','حالت خالی','notebook',{notes:'empty'});
st('G02','پیام کوتاه','home',{},{run:()=>toast('حذف شد',['بازگردانی',()=>{}])});
st('G03','اعلان پیامک','system');st('G04','اعلان یادآوری','system');st('G06','اجازه‌های سیستم','permissions');

const TABS_OF={home:'home',accounts:'accounts',account1:'accounts',notebook:'notebook',vault:'vault',vaultItem:'vault',more:'more',group:'more'};
const SEED=JSON.stringify(D),SEED2=JSON.stringify([senders,devs]);
function jump(i){const s=STATES[i];clearInterval(timer);closeSheet(true);$$('.toast,.success,.morph,.app>.screen').forEach(x=>x.remove());
 Object.assign(D,JSON.parse(SEED));const [a,b]=JSON.parse(SEED2);senders.splice(0,9,...a);devs.splice(0,9,...b);for(const k in rolls)delete rolls[k];
 const keep={text:S.v.text,glass:S.v.glass};S.v={...keep,...s.v};S.hidden=!!s.o.hidden;pin='';fan=0;S.tab=TABS_OF[s.screen]||'home';
 S.stack=s.screen===S.tab?[]:[{id:s.screen,p:s.o.p||{}}];render();s.o.run&&s.o.run();if(s.o.bottom){const sc=$('.screen .scroll');sc.scrollTop=sc.scrollHeight}$('#jump').value=i}
function glass(v){S.v.glass=+v;const a=app(),t=v/100,set=(k,lo,hi)=>a.style.setProperty(k,(lo+(hi-lo)*t).toFixed(2));
 if(a.matches('.rt,.hc,.lp'))return['--g-nav','--g-control','--g-sheet','--g-hero'].forEach(k=>a.style.removeProperty(k));set('--g-nav',.66,.92);set('--g-control',.66,.9);set('--g-sheet',.8,.96);set('--g-hero',.40,.78)}
function syncPanel(){$$('[data-p]').forEach(b=>{const k=b.dataset.p,on={rm:S.reduce,slow:S.slow<1,demo:S.demo,win:S.win,rt:app().classList.contains('rt'),hc:app().classList.contains('hc'),lp:app().classList.contains('lp')}[k];if(on!==undefined)b.classList.toggle('on',on)})}
function panel(k){if(k==='rm')S.reduce=!S.reduce;else if(k==='slow'){S.slow=S.slow<1?1:.25;app().style.setProperty('--slow',1/S.slow)}else if(k==='demo')S.demo=!S.demo;
 else if(k==='win'){S.win=!S.win;app().classList.toggle('win',S.win);$('.stage').classList.toggle('win',S.win);$('#tabbar').dataset.n='';fit()}else if(k==='sms')return incoming();else if(k==='lock')return ACT.lockNow();else if(k==='onboard'){S.v.pinStage='1';return jump(0)}
 else{app().classList.toggle(k);glass(V('glass',50))}syncPanel();render()}
function fit(){const f=$('.frame'),st_=$('.stage');if(innerWidth<=700){f.style.transform='';return}const w=S.win?960:390,h=S.win?640:844,k=Math.min(1,(innerHeight-40)/h,(innerWidth-390)/w);f.style.transform=`scale(${k})`;f.style.margin=`${(k-1)*h/2}px ${(k-1)*w/2}px`;render()}
addEventListener('DOMContentLoaded',()=>{
 $('#jump').innerHTML=STATES.map((s,i)=>`<option value="${i}">${s.id} · ${s.name}</option>`).join('');
 $('#jump').onchange=e=>{jump(+e.target.value);$('.panel').classList.remove('open')};
 $$('[data-p]').forEach(b=>b.onclick=()=>{panel(b.dataset.p);$('.panel').classList.remove('open')});
 $('#glassR').oninput=e=>glass(+e.target.value);
 document.addEventListener('input',e=>{if(e.target.matches('[data-glass]'))glass(+e.target.value)});
 document.addEventListener('click',clickAct);
 $('#fab').addEventListener('click',e=>{e.stopPropagation();const a=$('#fab').dataset.arg;haptic('tap');ACT[a]&&ACT[a]()});
 $('.panel-toggle').onclick=()=>$('.panel').classList.toggle('open');
 addEventListener('keydown',e=>{if(e.key==='Escape'){sheet?closeSheet():back()}else if(cur().id==='unlock'||cur().id==='pinSetup'){if(/^\d$/.test(e.key))ACT.key(+e.key);if(e.key==='Backspace')ACT.key('del')}});
 wireTabDrag();addEventListener('resize',fit);fit();jump(STATES.findIndex(s=>s.id==='E02'));
});
window.PROTO={STATES,jump,S,panel};
