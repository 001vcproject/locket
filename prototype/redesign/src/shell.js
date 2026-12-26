/* ---------- sample data (invented; no real accounts or messages) ---------- */
const D={
 banks:[{id:'a',name:'بانک ملت',mark:'م',tail:'۴۱۲۸',bal:48250000,g:1,upd:'امروز، ۱۷:۴۲'},{id:'b',name:'بانک ملی',mark:'ل',tail:'۷۷۰۳',bal:12480000,g:2,upd:'امروز، ۰۹:۱۰'},{id:'c',name:'بانک رسالت',mark:'ر',tail:'۲۲۵۱',bal:6900000,g:3,upd:'دیروز، ۲۱:۳۰'},{id:'d',name:'بانک صادرات',mark:'ص',tail:'۹۰۱۶',bal:2150000,g:4,upd:'۲ دی، ۱۲:۰۵'}],
 tx:[{id:1,t:'خرید از فروشگاه رفاه',b:'a',v:-685000,when:'امروز، ۱۷:۴۲',cat:'',sug:'خرید روزانه و خواربار',day:'امروز'},{id:2,t:'واریز حقوق',b:'a',v:32000000,when:'امروز، ۰۹:۰۰',cat:'حقوق',day:'امروز'},{id:3,t:'انتقال',b:'b',v:-5000000,when:'دیروز، ۲۱:۳۰',cat:'انتقال داخلی',internal:true,day:'دیروز'},{id:4,t:'خرید اینترنتی',b:'c',v:-420000,when:'دیروز، ۱۴:۱۲',cat:'خوراک و رستوران',day:'دیروز'},{id:5,t:'پرداخت قبض برق',b:'a',v:-312000,when:'۳ دی، ۱۱:۰۰',cat:'قبوض و خدمات',day:'۳ دی',linked:'قبض برق'},{id:6,t:'برداشت بانکی',b:'b',v:-2000000,when:'۲ دی، ۱۹:۴۵',cat:'',day:'۲ دی'}],
 cats:['خرید روزانه و خواربار','خوراک و رستوران','حمل‌ونقل و سوخت','قبوض و خدمات','مسکن و اجاره','درمان و دارو','پوشاک','آموزش','سرگرمی و اشتراک‌ها','پرداخت قسط','کارمزد بانکی','هدیه و نیکوکاری','سایر هزینه‌ها','حقوق','سود بانکی','سایر درآمدها'],
 notes:[{id:1,title:'خرید آخر هفته',kind:'list',pin:true,items:[['شیر و ماست',true],['میوه',false],['نان سنگک',false]],when:'امروز، ۱۶:۲۰'},{id:2,title:'ایده‌های هدیه برای مادر',kind:'note',body:'گلدان سفالی، کتاب آشپزی، شال پشمی.',when:'دیروز، ۲۲:۰۵'},{id:3,title:'شماره‌ی تعمیرکار پکیج',kind:'note',body:'بعد از ظهرها تماس بگیرم.',when:'۲ دی'}],
 rem:[{id:1,title:'قبض گاز',g:'late',when:'دیروز ۱۰:۰۰',kind:'قبض'},{id:2,title:'تولد سارا',g:'today',when:'امروز ۲۰:۰۰',kind:'تولد'},{id:3,title:'تعویض روغن خودرو',g:'next',when:'۱۲ دی ۰۹:۰۰',kind:'سرویس خودرو'}],
 obl:[{id:1,title:'وام خودرو',kind:'قسط',person:'بانک رسالت',total:120000000,paid:50000000,due:'۱۰ دی',state:'باز'},{id:2,title:'قرض به علی',kind:'طلب',person:'علی',total:8000000,paid:3000000,due:'۱۵ دی',state:'پرداخت جزئی'},{id:3,title:'چک اجاره',kind:'چک صادره',person:'آقای رضایی',total:15000000,paid:0,due:'۴ دی',state:'عقب‌افتاده'}],
 vault:[{id:1,title:'ایمیل شخصی',kind:'password',user:'sample@example.com',secret:'Kq7#mT2v!pLx9',fav:true},{id:2,title:'پنل میزبانی',kind:'token',user:'',secret:'tok_demo_9f3a27c1b8'},{id:3,title:'حساب کاربری فروشگاه',kind:'totp',user:'sample',secret:'demo'},{id:4,title:'مودم خانه',kind:'password',user:'admin',secret:'Demo-Pass-1405'}]
};
const bank=id=>D.banks.find(b=>b.id===id);

/* ---------- registries: the app grows by adding entries here ---------- */
const MODULES=[ /* first three with pin:true go on the tab bar */
 {id:'accounts',title:'حساب‌ها',icon:'wallet',pin:true},{id:'notebook',title:'دفترچه',icon:'note',pin:true},{id:'vault',title:'گاوصندوق',icon:'vault',pin:true}];
const HOME_CARDS=[{id:'balance',render:()=>homeBalance()},{id:'attention',render:()=>homeDeck()},{id:'month',render:()=>homeMonth()},{id:'recent',render:()=>homeRecent()}];
const DEMO={module:{id:'demo',title:'اشتراک‌ها (نمونه‌ی آینده)',icon:'repeat',pin:true},card:{id:'demoCard',render:()=>h2('کارت نمونه‌ی آینده')+list([row({icon:'repeat',title:'نمونه: این کارت فقط جای رشد را نشان می‌دهد',sub:'با یک ورودی در HOME_CARDS اضافه شده'})])}};
const modules=()=>S.demo?[...MODULES,DEMO.module]:MODULES;
const tabs=()=>[{id:'home',title:'خانه',icon:'home'},...modules().filter(m=>m.pin).slice(0,3),{id:'more',title:'بیشتر',icon:'more'}];

/* ---------- router ---------- */
const SCREENS={};                       /* id -> {render, mount?, tabbed?, fab?} */
const cur=()=>S.stack.length?S.stack[S.stack.length-1]:{id:S.tab};
function render(mode){const r=cur(),def=SCREENS[r.id],view=$('#view'),old=$('.screen',view),sc=old&&old.dataset.id===r.id?$('.scroll',old)?.scrollTop:0;
 const el=document.createElement('div');el.className='screen'+(def.tabbed?' tabbed':'');el.dataset.id=r.id;
 el.innerHTML=def.render(r.p||{});view.replaceChildren(el);
 const s=$('.scroll',el);if(s){s.scrollTop=sc||0;const tf=$('#topfade');tf.style.opacity=s.scrollTop>4?1:0;s.addEventListener('scroll',()=>tf.style.opacity=s.scrollTop>4?1:0)}
 $('#tabbar').hidden=!def.tabbed&&!(S.win&&!def.nochrome);$('#edgefade').hidden=!def.tabbed;
 const f=$('#fab');f.hidden=!def.fab;f.classList.remove('away');if(s&&def.fab){let y=s.scrollTop;s.addEventListener('scroll',()=>{if(Math.abs(s.scrollTop-y)<8)return;f.classList.toggle('away',s.scrollTop>y&&s.scrollTop>40);y=s.scrollTop})}if(def.fab){f.dataset.arg=def.fab[0];f.setAttribute('aria-label',def.fab[1])}
 layoutTabs();mountRolls(el);mountSwipes(el);def.mount&&def.mount(el,r.p||{});
 if(mode&&!S.reduce){const x={push:-40,pop:40,tab:0}[mode];el.animate([{opacity:0,transform:`translateX(${x}px)`},{opacity:1,transform:'none'}],{duration:220*(1/S.slow),easing:'cubic-bezier(.2,.8,.2,1)'});anim(mode==='tab'?'fade-through':'page-'+mode)}
}
function go(id,p){closeSheet(true);S.stack.push({id,p});render('push')}
function back(){closeSheet(true);if(S.stack.length){S.stack.pop();render('pop')}else if(S.tab!=='home')setTab('home');else toast('برای خروج دوباره برگشت را بزنید')}
function setTab(id){closeSheet(true);const same=S.tab===id&&!S.stack.length;S.tab=id;S.stack=[];if(!same){S.v.load='';haptic('tick')}render(same?null:'tab')}

/* ---------- tab bar with liquid lens (RTL: index 0 is on the right) ---------- */
let lens,lensA,lensB;
function tabGeom(){const bar=$('#tabbar'),n=tabs().length,win=S.win;return {n,win,w:win?0:(bar.clientWidth-12)/n}}
function layoutTabs(){const bar=$('#tabbar'),T=tabs(),{n,win,w}=tabGeom();
 if(bar.dataset.n!=n+''+win){bar.dataset.n=n+''+win;bar.innerHTML='<div class="lens"></div>'+T.map((t,i)=>`<button class="tab" data-tab="${t.id}" data-press>${ic(t.icon)}<span>${t.title.split(' ')[0]}</span></button>`).join('');
  lens=$('.lens',bar);$$('.tab',bar).forEach(b=>b.addEventListener('click',()=>setTab(b.dataset.tab)));
  const paint=()=>{if(S.win)return;const lo=Math.min(lensA.x,lensB.x),hi=Math.max(lensA.x,lensB.x),{w}=tabGeom();lens.style.right=lo+'px';lens.style.width=hi-lo+w+'px'};
  lensA=new Spring(6,'lens',paint);lensB=new Spring(6,'card',paint);}
 const i=Math.max(0,T.findIndex(t=>t.id===S.tab));
 $$('.tab',bar).forEach((b,j)=>{b.classList.toggle('on',i===j);b.setAttribute('aria-current',i===j);if(win){b.style.top=12+j*68+'px';b.style.right=''}else{b.style.top='';b.style.right=6+j*w+'px';b.style.width=w+'px'}});
 if(win){lens.style.top=12+i*68+'px';lens.style.right='6px';lens.style.width='84px';return}
 lens.style.top='';const x=6+i*w;if(!lens.style.width){lensA.set(x);lensB.set(x)}else if(lensA.t!==x){anim('lens-stretch');lensA.to(x);lensB.to(x)}
}
function wireTabDrag(){const bar=$('#tabbar');let start,idx;drag(bar,{start:()=>{start=lensA.x},move:(dx)=>{if(S.win)return;const {w,n}=tabGeom(),x=Math.max(6,Math.min(6+(n-1)*w,start-dx));lensA.set(x);lensB.to(x);idx=Math.round((x-6)/w);anim('lens-drag')},end:()=>{if(S.win)return;const T=tabs()[idx];if(!T)return;if(T.id===S.tab){const x=6+idx*tabGeom().w;lensA.to(x);lensB.to(x)}else setTab(T.id)}})}

/* ---------- sheet ---------- */
let sheet=null;
function openSheet(title,body,o={}){closeSheet(true);const app=$('.app'),scrim=document.createElement('div'),el=document.createElement('div');
 scrim.className='scrim';el.className='sheet glass g-sheet';el.setAttribute('role','dialog');el.setAttribute('aria-label',title);
 el.innerHTML=`<div class="grab"><i></i></div><div class="body">${title?`<h3>${title}</h3>`:''}${body}</div>`;app.append(scrim,el);
 const H=el.offsetHeight+24,sp=new Spring(H,'sheet',y=>{el.style.transform=`translateY(${y}px)`;scrim.style.opacity=Math.max(0,1-y/H)});
 sheet={el,scrim,sp,H,o,title};sp.set(H);sp.to(0);anim('sheet-rise');
 scrim.addEventListener('click',()=>closeSheet());
 let y0=0;drag($('.grab',el),{start:()=>{y0=sp.x;sp.set(y0)},move:(dx,dy)=>{sp.set(y0+(dy<0?dy/4:dy));anim('sheet-drag')},end:(dx,dy,vx,vy)=>{if(dy>GESTURE.dismissPx||vy>GESTURE.flingPxS){sp.v=vy;closeSheet()}else sp.to(0,vy)}});
 mountRolls(el);o.mount&&o.mount(el);return el}
function closeSheet(now){if(!sheet)return;const s=sheet;sheet=null;const kill=()=>{s.el.remove();s.scrim.remove()};s.o.onClose&&s.o.onClose();if(now){live.delete(s.sp);kill()}else{anim('sheet-fall');s.scrim.style.pointerEvents='none';s.sp.to(s.H,undefined,kill)}}
/* confirmation sheet replaces centre dialogs (audit A12) */
function confirmSheet(title,text,yes,run,o={}){openSheet(title,`<div class="stack"><p class="note">${text}</p>${btn(yes,'confirm',{cls:o.danger?'danger':''})}${btn(o.no||'انصراف','close',{cls:'text'})}</div>`);ACT.confirm=()=>{closeSheet();run&&run()}}

/* ---------- toast, success moment, flying dot ---------- */
let toastT;
function toast(text,action){$$('.toast').forEach(x=>x.remove());clearTimeout(toastT);const t=document.createElement('div');t.className='toast glass g-control';t.setAttribute('role','status');t.innerHTML=`<span>${text}</span>${action?`<button class="link">${action[0]}</button>`:''}`;$('.app').append(t);if(action)$('button',t).onclick=()=>{t.remove();action[1]()};toastT=setTimeout(()=>t.remove(),TIME.toast)}
function success(label,kind,then){haptic('success');anim('success-'+kind);
 const art={check:'<path class="draw" d="M16 38l14 14 28-30"/>',chain:'<g class="pop"><path class="draw" d="M30 44l12-16M22 34l-6 8a10 10 0 0 0 15 13l7-8"/><path class="draw" d="M50 38l6-8a10 10 0 0 0-15-13l-7 8"/></g>',coin:'<circle class="draw" cx="36" cy="36" r="26"/><path class="draw" d="M24 37l8 8 16-18"/>'}[kind];
 const o=document.createElement('div');o.className='success';o.innerHTML=`<div class="box glass g-sheet pop"><svg viewBox="0 0 72 72">${art}</svg><div>${label}</div></div>`;$('.app').append(o);setTimeout(()=>{o.remove();then&&then()},S.reduce?400:TIME.success)}
function fly(from,to,cls,done){const app=$('.app').getBoundingClientRect(),k=$('.app').offsetWidth/app.width,a=from.getBoundingClientRect(),b=to.getBoundingClientRect();
 if(S.reduce){done&&done();return}const d=document.createElement('div');d.className=cls;$('.app').append(d);
 const pt=r=>[(r.left+r.width/2-app.left)*k-6,(r.top+r.height/2-app.top)*k-6],[x0,y0]=pt(a),[x1,y1]=pt(b);if(cls!=='coin'){d.textContent=from.textContent}
 d.animate([{transform:`translate(${x0}px,${y0}px)`},{transform:`translate(${(x0+x1)/2}px,${Math.min(y0,y1)-60}px) scale(1.15)`},{transform:`translate(${x1}px,${y1}px) scale(.8)`}],{duration:520/S.slow,easing:'cubic-bezier(.2,.8,.2,1)',fill:'forwards'}).onfinish=()=>{d.remove();done&&done()};d.style.left=d.style.top=0;d.style.position='absolute';d.style.zIndex=55}
/* container morph: a rectangle grows from the source into the next screen */
function morph(src,then,color){if(S.reduce||!src){then();return}anim('container-morph');
 const app=$('.app'),A=app.getBoundingClientRect(),k=app.offsetWidth/A.width,r=src.getBoundingClientRect(),box=[(r.left-A.left)*k,(r.top-A.top)*k,r.width*k,r.height*k],rad=parseFloat(getComputedStyle(src).borderRadius)||22;
 const d=document.createElement('div');d.className='morph';if(color)d.style.background=color;app.append(d);
 const W=app.offsetWidth,H=app.offsetHeight,sp=new Spring(0,'morph',p=>{const q=p/100,l=(a,b)=>a+(b-a)*q;d.style.cssText+=`;left:${l(box[0],0)}px;top:${l(box[1],0)}px;width:${l(box[2],W)}px;height:${l(box[3],H)}px;border-radius:${Math.max(0,l(rad,0))}px`});
 sp.set(0);sp.to(100,undefined,()=>{then();d.animate([{opacity:1},{opacity:0}],{duration:160/S.slow}).onfinish=()=>d.remove()})}

/* ---------- swipe rows ---------- */
function mountSwipes(root){$$('[data-swipe]',root).forEach(w=>{const it=$('.item',w);let x0=0;const sp=new Spring(0,'card',x=>{it.style.transform=x?`translateX(${x}px)`:'';const r=$('.swipe.r',w),l=$('.swipe.l',w);if(r)r.style.visibility=x>0?'visible':'hidden';if(l)l.style.visibility=x<0?'visible':'hidden'});
 const can=d=>w.dataset[d];drag(it,{start:()=>{x0=sp.x;sp.set(x0)},move:(dx)=>{let x=x0+dx;if((x>0&&!can('right'))||(x<0&&!can('left')))x/=5;sp.set(x);anim('row-swipe')},end:(dx,dy,vx)=>{const d=sp.x>GESTURE.swipePx&&can('right')?'right':sp.x<-GESTURE.swipePx&&can('left')?'left':null;if(!d){sp.to(0,vx);return}haptic('tap');sp.to(d==='right'?w.offsetWidth:-w.offsetWidth,vx,()=>ACT[w.dataset[d]](w.dataset.arg,w))}})})}
const swipeRow=(inner,o)=>`<div class="row-w" data-swipe data-arg="${o.arg}" ${o.right?`data-right="${o.right[1]}"`:''} ${o.left?`data-left="${o.left[1]}"`:''}>${o.right?`<span class="swipe r">${o.right[0]}</span>`:''}${o.left?`<span class="swipe l">${o.left[0]}</span>`:''}${inner}</div>`;

/* ---------- global actions ---------- */
const ACT={
 back,close:()=>closeSheet(),go:a=>go(a),tab:a=>setTab(a),
 var:(a)=>{const [k,v]=a.split('=');S.v[k]=v;rerender()},
 flip:(a,el)=>{const [k,d]=a.split('=');S.v[k]=!V(k,d==='1');$('.sw',el).classList.toggle('on',S.v[k]);$('.sw',el).setAttribute('aria-checked',S.v[k]);haptic('tick')},
 toast:a=>toast(a),
};
/* re-render what the user is looking at, keeping an open sheet */
function rerender(){if(sheet&&sheet.o.re){sheet.o.re()}else render()}
