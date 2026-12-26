/* ================= Home, Accounts ================= */
const total=()=>D.banks.filter(b=>!b.hidden&&b.count!==false).reduce((s,b)=>s+b.bal,0);
const txRow=(t,o={})=>{const b=bank(t.b),inner=`<button class="item" data-tx="${t.id}" ${act('tx',t.id)} data-press><span class="ico ${t.v>0?'pos':''}">${ic(t.internal?'swap':t.v>0?'down':'up')}</span><span class="tx"><b>${t.t}</b><small>${b.name} · ${t.when}${t.cat?'':' · بدون دسته'}</small></span><span class="v ${t.v>0?'pos':''}">${money(t.v,{sign:true})}</span></button>`;return inner};
const attention=()=>{const a=[];
 if(V('sender','pending')==='pending')a.push({icon:'sms',tone:'',title:'فرستنده پیامک جدید',text:'برای شروع ردیابی، تأیید شما لازم است',cta:'بررسی',go:'senders'});
 if(V('disc','pending')==='pending')a.push({icon:'alert',tone:'warn',title:'مغایرت موجودی',text:'۱ مورد نیازمند بررسی شماست',cta:'بازبینی',go:'discrepancy'});
 if(D.rem.some(r=>r.g==='late'||r.g==='today'))a.push({icon:'clock',tone:'',title:'یادآوری سررسیدشده',text:fa(D.rem.filter(r=>r.g==='late'||r.g==='today').length)+' یادآوری امروز یا عقب‌افتاده داری',cta:'دیدن',go:'reminders'});
 if(V('suggest','on')==='on')a.push({icon:'link',tone:'pos',title:'پیشنهاد پیوند تراکنش',text:'۱ تراکنش شبیه قسط یا بدهی است؛ تأیید شما لازم است',cta:'بررسی',go:'notifications'});
 a.push({icon:'card',tone:'neg',title:'سررسید بدهی و چک',text:'۲ مورد عقب‌افتاده یا نزدیک سررسید داری',cta:'دیدن',go:'debts'});return a};
function spark(){return `<svg class="spark" viewBox="0 0 320 44" preserveAspectRatio="none" role="img" aria-label="${S.hidden?'روند موجودی، مبالغ پنهان است':'روند موجودی ۳۰ روز گذشته'}">${S.hidden?'':'<path d="M0 34C30 30 45 38 70 33S110 18 135 22s40 14 70 8 40-24 70-20 30 6 45-4" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" style="color:var(--c-accent)"/>'}</svg>`}
const frostOn=()=>S.hidden;
function homeBalance(){const none=V('acc')==='none';return `<section class="hero glass g-hero"><div class="top"><span class="note">موجودی کل</span><button class="icbtn" ${act('hide')} aria-label="${S.hidden?'نمایش مبالغ':'پنهان کردن مبالغ'}" data-press>${ic(S.hidden?'eyeoff':'eye')}</button></div>
 ${none?'<p class="note">هنوز حسابی تأیید نشده است</p>':`<div class="amt"><span class="frostwrap">${S.hidden?'<span class="money">••••••••</span><span class="frost" data-frost></span>':roll('total',total())}</span><span class="unit">تومان</span></div><small class="cap">مجموع ${fa(D.banks.filter(b=>!b.hidden).length)} حساب بانکی</small>${spark()}`}</section>`}
function homeDeck(){const a=attention();if(!a.length)return'';return `<div class="deck" aria-label="نیازمند توجه · ${fa(a.length)}">${a.slice(0,3).reverse().map((x,j,arr)=>{const d=arr.length-1-j;return `<div class="dcard glass g-control" data-depth="${d}" style="transform:translateY(${d*9}px) scale(${1-d*.05});z-index:${3-d}"><div class="t"><span class="ico ${x.tone}">${ic(x.icon)}</span><div><b>${x.title}</b><p>${x.text}</p></div></div><div class="f"><span class="cap">${d?'':'۱ از '+fa(a.length)+' · بکش برای مورد بعدی'}</span><button class="cta" ${act('go',x.go)} data-press>${x.cta}</button></div></div>`}).join('')}</div>`}
function homeMonth(){return h2('خلاصه این ماه',link('گزارش ماه','go','report'))+`<div class="flow"><div>واریز<b class="pos">${money(32000000)}</b></div><div>برداشت<b>${money(8417000)}</b></div><div>مانده ماه<b>${money(23583000)}</b></div></div>`}
function homeRecent(){return h2('تراکنش‌های اخیر',link('همه','allTx'))+(V('tx')==='none'||V('acc')==='none'?empty('wallet','وقتی پیامک بانکی برسد و فرستنده‌اش را تأیید کنید، تراکنش‌ها خودکار اینجا می‌آیند.',btn('دیدن حساب‌ها و فرستنده‌ها','tab',{arg:'accounts'})):`<div class="surface list" id="recent">${D.tx.slice(0,4).map(t=>txRow(t)).join('')}</div>`)}
const HOME_MAX=6;
SCREENS.home={tabbed:true,fab:['quick','افزودن'],render:()=>{const cards=S.demo?[...HOME_CARDS.slice(0,2),DEMO.card,...HOME_CARDS.slice(2)]:HOME_CARDS;
 const shown=cards.length>HOME_MAX&&!V('moreCards')?cards.slice(0,HOME_MAX):cards;
 return `<div class="scroll" id="homeScroll"><header class="head"><button class="avatar" ${act('profile')} aria-label="پروفایل" data-press>ن</button><div class="ttl"><small>شنبه ۶ دی</small><h1>سلام، نمونه</h1></div>${icbtn('search','go','جست‌وجو',{arg:'search'})}${icbtn('bell','go','اعلان‌ها',{arg:'notifications',badge:attention().length})}</header>${loadable(shown.map(c=>c.render()).join('')+(shown.length<cards.length?btn('کارت‌های بیشتر','var',{arg:'moreCards=1',cls:'text'}):''),5)}</div>`},
 mount:el=>{mountDeck(el);mountPull(el);mountFrost(el)}};
function mountFrost(el){const f=$('[data-frost]',el);if(!f||!V('wipe'))return;S.v.wipe='';const sp=new Spring(100,'frost',p=>f.style.clipPath=`inset(0 0 0 ${p}% round 14px)`);sp.set(100);sp.to(0);anim('frost-wipe')}
function mountDeck(el){const top=$('.dcard[data-depth="0"]',el);if(!top)return;let x0=0;const sp=new Spring(0,'deck',x=>top.style.transform=`translateX(${x}px) rotate(${x/28}deg)`);
 drag(top,{start:()=>{x0=sp.x;sp.set(x0)},move:dx=>{sp.set(x0+dx);anim('deck-swipe')},end:(dx,dy,vx)=>{if(Math.abs(sp.x)>GESTURE.deckPx||Math.abs(vx)>GESTURE.flingPxS){haptic('tap');sp.to(Math.sign(sp.x||vx)*440,vx,()=>{S.v.deck=(S.v.deck||0)+1;const box=top.parentElement;top.style.transform='';box.prepend(top);$$('.dcard',box).forEach((c,i,a)=>{const d=a.length-1-i;c.dataset.depth=d;c.style.zIndex=3-d;c.animate([{transform:c.style.transform},{transform:`translateY(${d*9}px) scale(${1-d*.05})`}],{duration:220/S.slow});c.style.transform=`translateY(${d*9}px) scale(${1-d*.05})`;$('.cap',c).textContent=d?'':'بکش برای مورد بعدی'});mountDeck(box.parentElement)})}else sp.to(0,vx)}})}
function mountPull(el){const s=$('.scroll',el);if(!s)return;let y0=null,dy=0,spin;
 s.addEventListener('pointerdown',e=>{if(s.scrollTop<=0&&!e.target.closest('.deck,.card,[data-swipe]'))y0=e.clientY});
 s.addEventListener('pointermove',e=>{if(y0===null)return;dy=Math.max(0,(e.clientY-y0))/2.2;if(dy>4){s.style.transform=`translateY(${dy}px)`;if(!spin){spin=document.createElement('div');spin.className='center';spin.style.cssText='position:absolute;top:52px;left:0;right:0';spin.innerHTML='<span class="spin" style="display:inline-block;color:var(--c-accent)"></span>';el.append(spin)}anim('pull-to-refresh')}});
 const end=()=>{if(y0===null)return;y0=null;const go=dy>GESTURE.pullPx;const sp=new Spring(dy,'card',y=>s.style.transform=y?`translateY(${y}px)`:'');dy=0;const fin=()=>sp.to(0,0,()=>{spin&&spin.remove();spin=null});if(go){haptic('tap');sp.to(56);setTimeout(()=>{fin();toast('موجودی‌ها با پیامک‌های بانکی تطبیق داده شدند')},900)}else fin()};
 s.addEventListener('pointerup',end);s.addEventListener('pointerleave',end);s.addEventListener('pointercancel',end)}
ACT.hide=()=>{S.hidden=!S.hidden;S.v.wipe=S.hidden?1:'';haptic('tick');render()};
ACT.allTx=()=>{S.v.accSeg='tx';setTab('accounts')};
ACT.profile=()=>openSheet('پروفایل',`<div class="stack">${list([row({icon:'user',title:'کاربر نمونه',sub:'sample@example.com'}),row({icon:'cloud',title:'حساب کاربری و همگام‌سازی',sub:'همه تغییرات فرستاده شده‌اند.',act:'go',arg:'account'}),row({icon:'shield',title:'دستگاه‌ها و نشست‌ها',act:'go',arg:'devices'}),row({icon:'gear',title:'تنظیمات',act:'go',arg:'settings'})])}</div>`);
/* add button morphs into the matching editor */
ACT.quick=()=>openSheet('افزودن',list([row({icon:'note',title:'یادداشت',act:'addKind',arg:'editor'}),row({icon:'clock',title:'یادآوری',act:'addKind',arg:'remEditor'}),row({icon:'key',title:'رمز جدید',act:'addKind',arg:'vaultEditor'}),row({icon:'chart',title:'گزارش ماه',act:'go',arg:'report'})]));
ACT.addKind=(id,el)=>{const run=()=>{closeSheet(true);S.stack.push({id,p:{}});render()};morph(el,run)};
ACT.fabNew=(id)=>morph($('#fab'),()=>{S.stack.push({id,p:{}});render()});

/* ---------- accounts ---------- */
let fan=0;
function cardHtml(b,o={}){return `<div class="card ${o.static?'static':''}" ${o.static?'':`data-card="${b.id}"`} role="button" tabindex="0" aria-label="${b.name}" style="background:var(--bank-${b.g})"><div class="r1"><span><span class="mark">${b.mark}</span>${b.name}</span><span class="cap" style="color:inherit">حساب بانکی</span></div><div class="bal"><small>موجودی</small><b>${money(b.bal)}</b> <small style="display:inline">تومان</small></div><div class="num">•••• ${b.tail}</div></div>`}
function accCards(){const vis=D.banks.filter(b=>!b.hidden);if(V('acc')==='none')return empty('wallet','پیامک‌های بانکی سه ماه گذشته خوانده می‌شوند؛ فرستنده هر بانک را یک بار تأیید می‌کنید و بعد کارت حساب و تراکنش‌ها خودکار اینجا می‌آیند.',btn('فرستنده‌های پیامک','go',{arg:'senders'}));
 const hid=D.banks.filter(b=>b.hidden);return `${V('sender','pending')==='pending'?banner('info','sms','فرستنده پیامک تازه‌ای در انتظار تأیید است','go','senders'):''}${V('disc','pending')==='pending'?banner('warn','alert','۱ مغایرت نیازمند بررسی','go','discrepancy'):''}<p class="cap center" style="margin-bottom:var(--s2)">مجموع موجودی ${fa(vis.length)} حساب: ${money(total())} تومان</p><div class="wallet">${vis.map(b=>cardHtml(b)).join('')}</div>
 <p class="cap center">برای باز شدن کارت‌ها، دسته را پایین بکش</p>
 ${hid.length?h2('حساب‌های پنهان')+list(hid.map(b=>row({icon:'eyeoff',title:b.name,sub:'•••• '+b.tail,act:'unhide',arg:b.id,end:'<span class="link">نمایش</span>'}))):''}
 ${h2('تراکنش‌های اخیر',link('همه','var','accSeg=tx'))}${list(D.tx.slice(0,3).map(t=>txRow(t)))}`}
function mountWallet(el){const w=$('.wallet',el);if(!w)return;const cards=$$('.card',w),n=cards.length,peek=56,open=146;
 const sp=new Spring(fan*100,'card',p=>{const q=p/100,step=peek+(open-peek)*q;cards.forEach((c,i)=>c.style.transform=`translateY(${i*step}px)`);w.style.height=204+(n-1)*step+'px'});sp.set(fan*100);
 cards.forEach(c=>{let s0;drag(c,{start:()=>{s0=sp.x;sp.set(s0)},move:(dx,dy)=>{const v=s0+dy/1.6;sp.set(v<0?v/4:v>100?100+(v-100)/4:v);anim('card-fan')},end:(dx,dy,vx,vy)=>{fan=(vy>GESTURE.flingPxS||(vy>-GESTURE.flingPxS&&sp.x>50))?1:0;haptic('tick');sp.to(fan*100,vy/1.6)},tap:()=>openAccount(c)});c.addEventListener('keydown',e=>e.key==='Enter'&&openAccount(c))})}
function openAccount(c){const id=c.dataset.card;haptic('tap');
 if(S.reduce){go('account1',{id});return}anim('card-morph');const first=c.getBoundingClientRect();
 S.stack.push({id:'account1',p:{id}});render();const t=$('.card.static'),last=t.getBoundingClientRect(),k=$('.app').offsetWidth/$('.app').getBoundingClientRect().width;
 const dy=(first.top-last.top)*k,sp=new Spring(dy,'morph',y=>t.style.transform=y?`translateY(${y}px)`:'');sp.set(dy);sp.to(0);
 $('.under1').animate([{opacity:0,transform:'translateY(48px)'},{opacity:1,transform:'none'}],{duration:380/S.slow,easing:'cubic-bezier(.2,.8,.2,1)'})}
const DAYS=['امروز','دیروز','۳ دی','۲ دی'];
function txList(){const f=V('txf','all'),cat=V('catf',''),acc=V('accf',''),q=V('q','');let l=D.tx.filter(t=>(f==='all'||(f==='in'&&t.v>0)||(f==='out'&&t.v<0)||(f==='none'&&!t.cat)||(f==='internal'&&t.internal))&&(!cat||t.cat===cat)&&(!acc||t.b===acc)&&(!q||t.t.includes(q)));
 if(V('tx')==='none')l=[];const lim=V('more')?99:5;
 return l.length?DAYS.map(d=>{const g=l.slice(0,lim).filter(t=>t.day===d);return g.length?`<p class="cap" style="margin:var(--s3) var(--s2) var(--s1)">${d}</p>${list(g.map(t=>txRow(t)))}`:''}).join('')+(l.length>lim?btn('نمایش بیشتر ('+fa(l.length-lim)+' تراکنش دیگر)','var',{arg:'more=1',cls:'text'}):''):empty('search','تراکنشی با این فیلتر پیدا نشد')}
function txView(){return `${field('',{ph:'جست‌وجو در تراکنش‌ها',val:V('q','')}).replace('<input','<input data-search="q"')}<div style="height:var(--s2)"></div>${chips('txf',[['all','همه'],['in','واریز'],['out','برداشت'],['none','بدون دسته'],['internal','انتقال داخلی']],'all')}<div class="wrap">${`<button class="chip ${V('catf')?'on':''}" ${act('catFilter')}>${V('catf')||'دسته'}</button><button class="chip ${V('accf')?'on':''}" ${act('accFilter')}>${V('accf')?bank(V('accf')).name:'همه حساب‌ها'}</button>`}</div><div id="txResults">${txList()}</div>`}
SCREENS.accounts={tabbed:true,render:()=>{const s=V('accSeg','cards');return `<div class="scroll">${head('حساب‌ها',{back:false,end:icbtn(S.hidden?'eyeoff':'eye','hide',S.hidden?'نمایش مبالغ':'پنهان کردن مبالغ')+icbtn('bell','go','اعلان‌ها',{arg:'notifications',badge:attention().length})})}${seg('accSeg',[['cards','کارت‌ها'],['tx','تراکنش‌ها'],['report','گزارش']],'cards')}${loadable(s==='cards'?accCards():s==='tx'?txView():reportBody(),4)}</div>`},mount:el=>{mountWallet(el);mountPull(el)}};
ACT.unhide=id=>{bank(id).hidden=false;render();toast('حساب دوباره نمایش داده می‌شود')};
SCREENS.account1={render:p=>{const b=bank(p.id||'a'),l=D.tx.filter(t=>t.b===b.id);return `<div class="scroll">${head(b.name,{end:icbtn('gear','cardSettings','تنظیمات کارت',{arg:b.id})})}${cardHtml(b,{static:true})}<div class="under1"><p class="cap center" style="margin:var(--s2)">آخرین به‌روزرسانی: ${b.upd}</p><div class="btns">${btn(S.hidden?'نمایش موجودی':'پنهان کردن موجودی','hide',{cls:'sec'})}${btn('به‌روزرسانی','refresh',{cls:'sec',icon:'repeat'})}</div>${h2('مشاهده تراکنش‌ها')}${l.length?list(l.map(t=>txRow(t))):empty('wallet','تراکنشی با این فیلتر پیدا نشد')}</div></div>`}};
ACT.refresh=(a,el)=>{const s=el.innerHTML;el.innerHTML='<span class="spin"></span>';setTimeout(()=>{el.innerHTML=s;toast('موجودی‌ها با پیامک‌های بانکی تطبیق داده شدند')},900)};
ACT.cardSettings=id=>{const b=bank(id),draw=()=>openSheet('تنظیمات '+b.name,`<div class="stack">${field('نام کارت',{val:b.name})}${btn('ذخیره نام','saveName',{arg:id,cls:'sec'})}${list([row({icon:'card',title:'بانک این حساب',sub:b.name,act:'bankPick',arg:id}),row({title:'اعلان تراکنش',sub:'برای هر پیامک تازه',act:'flip',arg:'notif_'+id+'=1',end:sw(V('notif_'+id,true))}),row({title:'شمارش در موجودی کل',act:'countTgl',arg:id,end:sw(b.count!==false)}),row({title:'پنهان کردن حساب',sub:'از فهرست و موجودی کل کنار می‌رود',act:'hideAcc',arg:id,end:sw(b.hidden)}),row({icon:'sms',title:'فرستنده پیامک',sub:'فرستنده: SAMPLE-BANK',act:'go',arg:'senders'})])}</div>`);draw()};
ACT.saveName=(id,el)=>{const v=$('input',sheet.el).value.trim();if(v)bank(id).name=v;closeSheet();render();toast('ذخیره شد')};
ACT.countTgl=id=>{const b=bank(id);b.count=b.count===false;ACT.cardSettings(id)};
ACT.hideAcc=id=>{bank(id).hidden=true;closeSheet(true);S.stack=[];render('pop');toast('حساب پنهان شد',['بازگردانی',()=>{bank(id).hidden=false;render()}])};
ACT.bankPick=id=>openSheet('این حساب مال کدام بانک است؟',list(['بانک ملت','بانک ملی','بانک رسالت','بانک صادرات','بانک تجارت','بانک سپه','بانک پاسارگاد','بانک سامان','بلوبانک','بانک مهر ایران','بانک کشاورزی','بانک مسکن','بانک رفاه','بانک پارسیان'].map(n=>row({title:n,act:'setBank',arg:id+'|'+n,end:bank(id).name===n?ic('check'):''}))));
ACT.setBank=a=>{const [id,n]=a.split('|');bank(id).name=n;closeSheet();render()};
ACT.catFilter=()=>openSheet('فیلتر دسته',list([row({title:'همه',act:'setf',arg:'catf='}),...D.cats.map(c=>row({title:c,act:'setf',arg:'catf='+c,end:V('catf')===c?ic('check'):''}))]));
ACT.accFilter=()=>openSheet('همه حساب‌ها',list([row({title:'همه حساب‌ها',act:'setf',arg:'accf='}),...D.banks.map(b=>row({title:b.name,sub:'•••• '+b.tail,act:'setf',arg:'accf='+b.id}))]));
ACT.setf=a=>{const [k,v]=a.split('=');S.v[k]=v;closeSheet();render()};

/* ---------- transaction detail: the row becomes the sheet ---------- */
function txBody(t){const b=bank(t.b),info=(k,v)=>`<div class="item"><span class="tx"><small>${k}</small></span><span class="v">${v}</span></div>`;
 return `<div class="stack"><div class="center"><span class="ico ${t.v>0?'pos':''}" style="margin:0 auto">${ic(t.v>0?'down':'up')}</span><div class="money" style="font-size:var(--fs-hero)">${money(t.v,{sign:true})}</div><div class="note">تومان · ${t.t}</div>${t.cat?`<span class="tag" id="catTag">${t.cat}</span>`:'<span class="tag warn" id="catTag">بدون دسته</span>'}</div>
 ${list([info('حساب',b.name+' •••• '+b.tail),info('تاریخ و ساعت',t.when),info('مانده پس از تراکنش',money(b.bal)+' تومان'),info('کانال','پایانه فروشگاهی')])}
 ${t.internal?banner('info','swap','این جابه‌جایی بین حساب‌های خودتان است و در درآمد و هزینه شمرده نمی‌شود')+btn('انتقال داخلی نیست','notInternal',{arg:t.id,cls:'sec'}):`${h2('دسته',link('ویرایش دسته‌ها','editCats',t.id))}${t.sug&&!t.cat?banner('info','check','پیشنهاد: '+t.sug,'pickCat',t.id+'|'+t.sug):''}<div class="wrap">${D.cats.slice(0,8).map(c=>`<button class="chip ${t.cat===c?'on':''}" ${act('pickCat',t.id+'|'+c)} data-press>${c}</button>`).join('')}<button class="chip" ${act('moreCats',t.id)}>بیشتر…</button><button class="chip" ${act('newCat',t.id)}>${'دسته تازه'}</button></div>${field('دلیل',{ph:'دلیل خودتان را بنویسید',val:t.why||''})}${btn('ثبت دلیل','saveWhy',{arg:t.id,cls:'sec'})}`}
 ${h2('پیوند دفترچه')}${t.linked?list([row({icon:'link',title:'به «'+t.linked+'» پیوند خورده است',act:'unlink',arg:t.id,end:'<span class="link">برداشتن پیوند</span>'})]):btn('پیوند دستی به بدهی، قسط، چک یا قبض','pickLinkItem',{arg:t.id,cls:'sec',icon:'link'})}</div>`}
ACT.tx=(id,el)=>{const t=D.tx.find(x=>x.id==id),open=()=>openSheet('',txBody(t),{re:()=>ACT.tx(id)});
 if(el&&!S.reduce&&el.animate){anim('row-to-sheet');el.animate([{transform:'scale(1)'},{transform:'scale(1.03)'},{transform:'scale(1)'}],{duration:180/S.slow})}open()};
ACT.pickCat=(a,el)=>{const [id,c]=a.split('|'),t=D.tx.find(x=>x.id==id),tag=$('#catTag',sheet.el);haptic('tick');anim('chip-fly');
 const done=()=>{t.cat=c;render();ACT.tx(id);toast('دسته «'+c+'» ثبت شد و برای پیشنهادهای بعدی یاد گرفته شد')};if(el&&tag)fly(el,tag,'tag',done);else done()};
ACT.moreCats=id=>openSheet('دسته',list(D.cats.map(c=>row({title:c,act:'pickCat2',arg:id+'|'+c}))));
ACT.pickCat2=a=>{const [id,c]=a.split('|');D.tx.find(x=>x.id==id).cat=c;render();ACT.tx(id);toast('دسته «'+c+'» ثبت شد')};
ACT.newCat=id=>{openSheet('دسته تازه',`<div class="stack">${field('نام دسته')}${btn('افزودن','addCat',{arg:id})}${btn('لغو','close',{cls:'text'})}</div>`)};
ACT.addCat=id=>{const v=$('input',sheet.el).value.trim();if(!v){$('.field',sheet.el).classList.add('err');return}D.cats.unshift(v);D.tx.find(x=>x.id==id).cat=v;render();ACT.tx(id)};
ACT.editCats=id=>openSheet('ویرایش دسته‌ها',list(D.cats.map((c,i)=>row({title:c,act:'renameCat',arg:i+'|'+id,end:ic('gear')}))));
ACT.renameCat=a=>{const [i,id]=a.split('|');openSheet('تغییر نام یا پنهان کردن دسته',`<div class="stack">${field('نام دسته',{val:D.cats[i]})}${btn('ذخیره نام','doRename',{arg:a})}${btn('پنهان کردن','hideCat',{arg:a,cls:'sec'})}</div>`)};
ACT.doRename=a=>{const [i,id]=a.split('|'),v=$('input',sheet.el).value.trim();if(v)D.cats[i]=v;ACT.tx(id);toast('نام دسته عوض شد')};
ACT.hideCat=a=>{const [i,id]=a.split('|');D.cats.splice(i,1);ACT.tx(id);toast('دسته پنهان شد؛ سابقه‌اش می‌ماند')};
ACT.saveWhy=id=>{D.tx.find(x=>x.id==id).why=$('input',sheet.el).value;closeSheet();toast('دلیل ثبت شد')};
ACT.notInternal=id=>{const t=D.tx.find(x=>x.id==id);t.internal=false;t.cat='';render();ACT.tx(id);toast('دیگر انتقال داخلی نیست و در درآمد و هزینه شمرده می‌شود')};
ACT.unlink=id=>{D.tx.find(x=>x.id==id).linked='';ACT.tx(id);toast('پیوند برداشته شد')};
ACT.pickLinkItem=id=>openSheet('پیوند دستی به دفترچه',V('pick')==='empty'?empty('link','مورد بازی در دفترچه برای این جهت تراکنش نیست. اول بدهی، قسط، چک یا یادآوری قبض بسازید.'):list(D.obl.map(o=>row({icon:'card',title:o.title,sub:'مانده '+money(o.total-o.paid)+' تومان',act:'confirmLink',arg:id+'|'+o.title}))));
ACT.confirmLink=a=>{const [id,name]=a.split('|');confirmSheet('پیوند این تراکنش؟','«'+name+'» تسویه می‌شود. پیوند فقط با تأیید شما ثبت می‌شود و هر وقت خواستید می‌توانید برش دارید.','تأیید پیوند',()=>{const t=D.tx.find(x=>x.id==id);if(t)t.linked=name;success('پیوند ثبت شد','chain',render)})};

/* ---------- new bank SMS arrives ---------- */
function incoming(){const id=Date.now(),t={id,t:'واریز بانکی',b:'b',v:2500000,when:'امروز، ۱۸:۰۰',cat:'',day:'امروز'};
 if(!['home','accounts'].includes(cur().id))setTab('home');D.tx.unshift(t);bank('b').bal+=t.v;
 const before=rolls.total;render();anim('new-transaction');haptic('success');const r=$(`[data-tx="${id}"]`);if(!r)return;
 r.animate([{opacity:0,transform:'translateY(-24px) scale(.97)'},{opacity:1,transform:'none'}],{duration:380/S.slow,easing:'cubic-bezier(.3,1.5,.5,1)'});
 const target=$('[data-roll="total"]');if(target&&!S.hidden&&before){rolls.total=before;const n=target.dataset.n;target.dataset.n=total()-t.v;rolls.total=before;mountRolls(target.parentElement);fly(r,target,'coin',()=>{target.dataset.n=n;mountRolls(target.parentElement)})}
 toast('پیامک بانکی تازه',['دیدن',()=>ACT.tx(id)])}
