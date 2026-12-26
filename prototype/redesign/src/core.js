'use strict';
/* ---------- tokens used by scripts (mirrored in tokens.json) ---------- */
const SPRING={ /* mass, stiffness, damping */
 press:{m:1,k:600,d:38}, lens:{m:1,k:380,d:30}, sheet:{m:1,k:320,d:32}, card:{m:1,k:260,d:26},
 morph:{m:1,k:300,d:31}, digit:{m:1,k:210,d:24}, deck:{m:1,k:280,d:24}, frost:{m:1,k:180,d:26}, hinge:{m:1.1,k:170,d:19}};
const GESTURE={dismissPx:120,flingPxS:700,deckPx:96,swipePx:96,pullPx:72,fanPx:48,slop:8,lensStretch:.12};
const HAPTIC={tick:'selectionClick',tap:'lightImpact',success:'mediumImpact',warn:'heavyImpact'};
const TIME={toast:3200,success:1100,reveal:10000,copyClear:30,scanStep:90};

/* ---------- state ---------- */
const S={tab:'home',stack:[],hidden:false,demo:false,reduce:false,slow:1,win:false,v:{}};
const V=(k,d)=>S.v[k]!==undefined?S.v[k]:d;               /* per-state variants for the panel */
const $=(q,el=document)=>el.querySelector(q), $$=(q,el=document)=>[...el.querySelectorAll(q)];
const fa=s=>String(s).replace(/\d/g,d=>'۰۱۲۳۴۵۶۷۸۹'[d]);
const sep=n=>fa(Math.abs(Math.round(n)).toString().replace(/\B(?=(\d{3})+$)/g,'٬'));
const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
function anim(name){const a=$('#anim');if(a)a.textContent=name+(S.reduce?' (reduced)':'');}
function haptic(n){const a=$('#anim');if(a)a.dataset.h=HAPTIC[n];if(navigator.vibrate&&navigator.userActivation?.hasBeenActive)navigator.vibrate(n==='warn'?20:8);}

/* ---------- spring engine: interruptible, keeps velocity ---------- */
const live=new Set();let last=0;
class Spring{
 constructor(x,p,on){this.x=x;this.t=x;this.v=0;this.p=SPRING[p];this.on=on;this.done=null}
 to(t,v,done){this.t=t;if(v!==undefined)this.v=v;this.done=done||null;
  if(S.reduce){this.x=t;this.v=0;this.on(t);const d=this.done;this.done=null;d&&d();return this}
  live.add(this);if(live.size===1){last=performance.now();requestAnimationFrame(tick)}return this}
 set(x){live.delete(this);this.x=this.t=x;this.v=0;this.on(x);return this}
 step(dt){const {m,k,d}=this.p;for(let i=0;i<4;i++){const h=dt/4;this.v+=(-k*(this.x-this.t)-d*this.v)/m*h;this.x+=this.v*h}
  if(Math.abs(this.x-this.t)<.05&&Math.abs(this.v)<.05){this.x=this.t;this.v=0;live.delete(this);this.on(this.x);const f=this.done;this.done=null;f&&f();}else this.on(this.x)}
}
function tick(now){const dt=Math.min(.033,(now-last)/1000)*S.slow;last=now;[...live].forEach(s=>s.step(dt));if(live.size)requestAnimationFrame(tick)}
/* pointer drag with velocity (px/s) */
function drag(el,{start,move,end,tap}){
 el.addEventListener('pointerdown',e=>{if(e.button>0)return;const x0=e.clientX,y0=e.clientY,sc=el.closest('.frame').getBoundingClientRect().width/el.closest('.frame').offsetWidth;
  let on=false,h=[[x0,y0,performance.now()]];start&&start(e);
  const mv=ev=>{const dx=(ev.clientX-x0)/sc,dy=(ev.clientY-y0)/sc;if(!on&&Math.hypot(dx,dy)>GESTURE.slop)on=true;h.push([ev.clientX,ev.clientY,performance.now()]);if(h.length>5)h.shift();if(on&&move)move(dx,dy,ev)};
  const up=ev=>{removeEventListener('pointermove',mv);removeEventListener('pointerup',up);removeEventListener('pointercancel',up);
   const a=h[0],b=h[h.length-1],t=Math.max(16,b[2]-a[2])/1000,dx=(ev.clientX-x0)/sc,dy=(ev.clientY-y0)/sc;
   if(on){const k=e=>e.stopPropagation();el.addEventListener('click',k,{capture:true,once:true});setTimeout(()=>el.removeEventListener('click',k,true),60);end&&end(dx,dy,(b[0]-a[0])/t/sc,(b[1]-a[1])/t/sc)}else tap&&tap(ev)};
  addEventListener('pointermove',mv);addEventListener('pointerup',up);addEventListener('pointercancel',up)});
}

/* ---------- icons (drawn for Locket, 24px grid) ---------- */
const P={home:'M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z',wallet:'M4 7h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7zm0 0l11-3v3m1 6h2',note:'M6 3h9l4 4v14H6zM9 11h7M9 15h7',vault:'M7 11V8a5 5 0 0 1 10 0v3M5 11h14v10H5zM12 15v2',more:'M5 5h5v5H5zM14 5h5v5h-5zM5 14h5v5H5zM14 14h5v5h-5z',bell:'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4',search:'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zm5 12l5 5',eye:'M2 12s4-6 10-6 10 6 10 6-4 6-10 6-10-6-10-6zm10-3a3 3 0 1 0 0 6 3 3 0 0 0 0-6z',eyeoff:'M3 3l18 18M6 7c-2.500 2-4 5-4 5s4 6 10 6c2 0 3-.5 4.500-1.3M10 6.2C10.600 6 11.300 6 12 6c6 0 10 6 10 6s-1 1.500-2.500 3',back:'M9 5l7 7-7 7',fwd:'M15 5l-7 7 7 7',plus:'M12 5v14M5 12h14',check:'M5 13l4 4L19 7',x:'M6 6l12 12M18 6L6 18',dots:'M12 5v.1M12 12v.1M12 19v.1',sms:'M4 5h16v11H9l-5 4zM8 10h8',alert:'M12 4l9 16H3zM12 10v4M12 17v.1',link:'M10 14l4-4M8 12l-3 3a3 3 0 0 0 4 4l3-3M16 12l3-3a3 3 0 0 0-4-4l-3 3',clock:'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zm0 4v5l3 2',card:'M3 6h18v12H3zM3 10h18M7 15h4',chart:'M5 20V10M12 20V4M19 20v-7',lock:'M7 11V8a5 5 0 0 1 10 0v3M5 11h14v10H5z',gear:'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.600 5.600l2 2M16.400 16.400l2 2M18.400 5.600l-2 2M7.600 16.400l-2 2',up:'M12 19V5M6 11l6-6 6 6',down:'M12 5v14M6 13l6 6 6-6',swap:'M7 7h12l-4-4M17 17H5l4 4',copy:'M9 9h11v11H9zM5 15H4V4h11v1',star:'M12 4l2.500 5 5.500.8-4 3.900 1 5.500-5-2.600-5 2.600 1-5.500-4-3.900 5.500-.8z',trash:'M5 7h14M10 4h4M7 7l1 13h8l1-13',key:'M15 4a5 5 0 1 0 0 10 5 5 0 0 0 0-10zM11.500 12.500L4 20M7 17l2 2',finger:'M6 11a6 6 0 0 1 12 0c0 4-1 7-2 9M9 20c1.500-3 1.500-6 1.500-9a1.500 1.500 0 0 1 3 0c0 4-.5 7-1.500 10M6 17c.5-2 .5-4 0-6',user:'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c1-5 15-5 16 0',cloud:'M7 18a4 4 0 0 1 0-8 5 5 0 0 1 10-1 4.500 4.500 0 0 1 0 9z',box:'M4 8l8-4 8 4v8l-8 4-8-4zM4 8l8 4 8-4M12 12v8',del:'M9 5h12v14H9l-6-7zM12 9l6 6M18 9l-6 6',square:'M6 5h12a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z',grip:'M5 9h14M5 15h14',pin:'M9 4h6l-1 6 3 4H7l3-4zM12 14v6',shield:'M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6z',repeat:'M5 12a7 7 0 0 1 12-5l2 2V4M19 12a7 7 0 0 1-12 5l-2-2v5'};
const ic=(n,cls='')=>`<svg class="i ${cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="${P[n]||P.box}"/></svg>`;

/* ---------- templates (shared components) ---------- */
const act=(a,arg)=>`data-act="${a}"${arg!==undefined?` data-arg="${esc(arg)}"`:''}`;
const head=(title,o={})=>`<header class="head ${o.back!==false?'sub':''}">${o.back!==false?`<button class="icbtn glass g-control" ${act('back')} aria-label="بازگشت" data-press>${ic('back')}</button>`:''}<div class="ttl">${o.sub?`<small>${o.sub}</small>`:''}<h1>${title}</h1></div>${o.end||''}</header>`;
const icbtn=(icon,a,label,o={})=>`<button class="icbtn glass g-control" ${act(a,o.arg)} aria-label="${label}" data-press>${ic(icon)}${o.badge?`<span class="badge">${fa(o.badge)}</span>`:''}</button>`;
const btn=(label,a,o={})=>`<button class="btn ${o.cls||''}" ${act(a,o.arg)} ${o.off?'disabled':''} data-press>${o.busy?'<span class="spin"></span>':o.icon?ic(o.icon):''}<span>${label}</span></button>`;
const field=(label,o={})=>{const id='f'+(field.n=(field.n||0)+1),t=o.area?`<textarea id="${id}" rows="${o.area}" placeholder="${o.ph||''}">${o.val||''}</textarea>`:`<input id="${id}" class="${o.ltr?'ltr':''}" type="${o.type||'text'}" value="${esc(o.val||'')}" placeholder="${o.ph||''}">`;
 return `<div class="field ${o.err?'err':o.ok?'ok':''}"><label for="${id}">${label}</label><div class="box">${t}${o.end||''}</div>${o.err?`<p class="msg">${o.err}</p>`:o.hint?`<p class="hint">${o.hint}</p>`:''}</div>`};
const CHIP_MAX=6;
const chips=(key,list,def)=>`<div class="chips">${(list.length>CHIP_MAX?list.slice(0,CHIP_MAX-1):list).map(([v,l])=>`<button class="chip ${V(key,def)===v?'on':''}" ${act('var',key+'='+v)} data-press>${l}</button>`).join('')}${list.length>CHIP_MAX?`<button class="chip" ${act('allChips',key+'|'+list.map(x=>x.join(':')).join(';'))}>همه‌ی فیلترها</button>`:''}</div>`;
const seg=(key,list,def)=>{const i=Math.max(0,list.findIndex(x=>x[0]===V(key,def))),w=100/list.length;return `<div class="seg glass g-control"><i style="width:calc(${w}% - var(--s2));right:calc(${i*w}% + var(--s1))"></i>${list.map(([v,l],j)=>`<button class="${i===j?'on':''}" ${act('var',key+'='+v)}>${l}</button>`).join('')}</div>`};
const row=(o)=>`<button class="item" ${o.act?act(o.act,o.arg):''} data-press>${o.icon?`<span class="ico ${o.tone||''}">${ic(o.icon)}</span>`:''}<span class="tx"><b>${o.title}</b>${o.sub?`<small>${o.sub}</small>`:''}</span>${o.end!==undefined?o.end:o.act?ic('fwd'):''}</button>`;
const list=rows=>`<div class="surface list">${rows.join('')}</div>`;
const sw=(on,a,arg)=>`<span class="sw ${on?'on':''}" role="switch" aria-checked="${!!on}"></span>`;
const toggle=(title,sub,key,def)=>row({title,sub,act:'flip',arg:key+'='+(def?1:0),end:sw(V(key,def))});
const banner=(tone,icon,text,a,arg)=>`<${a?'button':'div'} class="banner ${tone}" ${a?act(a,arg)+' data-press':''}>${ic(icon)}<span>${text}</span></${a?'button':'div'}>`;
const empty=(icon,text,cta)=>`<div class="empty"><span class="ico">${ic(icon)}</span><p>${text}</p>${cta||''}</div>`;
const skeleton=n=>`<div aria-label="در حال بارگذاری">${'<div class="skel"></div>'.repeat(n||4)}</div>`;
const errorState=()=>empty('alert','داده‌ها خوانده نشد.',btn('دوباره تلاش کنید','var',{arg:'load='}));
const loadable=(body,n)=>V('load')==='loading'?skeleton(n):V('load')==='error'?errorState():body;
const h2=(t,end='')=>`<div class="h2"><b>${t}</b>${end}</div>`;
const link=(l,a,arg)=>`<button class="link" ${act(a,arg)}>${l}</button>`;
const money=(toman,o={})=>`<span class="ltr ${o.cls||''}">${S.hidden?'••••••':(o.sign?(toman<0?'−':'+'):'')+sep(toman)}</span>`;
const roll=(id,n)=>`<span class="money" data-roll="${id}" data-n="${n}"></span>`;

/* per-digit odometer; keeps previous value per id */
const rolls={};
function mountRolls(root){$$('[data-roll]',root).forEach(el=>{const id=el.dataset.roll,str=sep(+el.dataset.n),prev=rolls[id]||str;rolls[id]=str;
 const fd='۰۱۲۳۴۵۶۷۸۹';el.innerHTML=[...str].map(c=>fd.includes(c)?`<span class="dg"><i>${[...fd].map(d=>`<span>${d}</span>`).join('')}</i></span>`:`<span class="sep">${c}</span>`).join('');
 $$('.dg',el).forEach((d,i)=>{const col=d.firstChild,to=fd.indexOf([...str].filter(c=>fd.includes(c))[i]);
  const old=[...prev].filter(c=>fd.includes(c)),from=prev.length===str.length?fd.indexOf(old[i]):to;
  const s=new Spring(from,'digit',x=>col.style.transform=`translateY(${-x*1.3}em)`);s.set(from);if(from!==to){anim('digit-roll');s.to(to)}})})}
