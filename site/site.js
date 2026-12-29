/* Spotter website: the wall of quiet, the hand-off into the desk scene, four snap notches.
   All spotters and numbers on this page are sample data. */
const $=(s,r=document)=>r.querySelector(s),$$=(s,r=document)=>[...r.querySelectorAll(s)];
const ic=n=>`<svg aria-hidden="true"><use href="#${n}"/></svg>`;
const clamp=(v,a=0,b=1)=>Math.min(b,Math.max(a,v)),lerp=(a,b,t)=>a+(b-a)*t,ease=t=>1-Math.pow(1-t,3);
const reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
const COLS=()=>innerWidth<760?5:10;   // the hero wall's columns, half of the outer ones past each edge
/* the one word a box says on the wall when its rule fires (the card keeps the full line), as a menu bar item peeks */
const PEEK={'Slow: 912 ms':'Slow','Build failed':'Failed','Rolled back':'Rollback','Reply from Sam':'Reply','Job finished':'Finished','New record':'Record','Almost full':'90% full'};
const C={warn:['var(--warn)','#ffcc00'],bad:['var(--bad)','#ff3b30'],best:['var(--best)','#bf5af2'],good:['var(--good)','#28c840'],run:['var(--run)','#0a84ff']};
const S=[['globe','API','182 ms','Slow: 912 ms','warn'],['branch','CI','3:12','Build failed','bad'],['agent','Claude','2','Needs you','warn'],['chart','Train','62%','New best','best'],
 ['bolt','Deploy','Live','Rolled back','bad'],['mail','Inbox','3','Reply from Sam','run'],['check','Today','3/5','All done','good'],['run','Jobs','2','Job finished','good'],
 ['globe','Uptime','99.9%','Down','bad'],['chart','Stripe','$1.2k','New record','best'],['agent','Codex','idle','Needs you','warn'],['branch','PRs','4','Approved','good'],
 ['run','Queue','14','Backed up','warn'],['globe','Status','OK','Incident','bad'],['chart','Disk','71%','Almost full','warn'],['bolt','Sentry','0','New error','bad']];
const pillHTML=s=>`${ic(s[0])}<span class="nm">${s[1]}</span><span>${s[2]}</span>`;
/* a seeded shuffle for the walls: no box matches the one left of it or above it */
const order=(n,len,cols)=>{const a=[];for(let i=0;i<n;i++){const x=Math.sin(i*12.9898+1)*43758.5453;let k=Math.floor((x-Math.floor(x))*len);while(k===a[i-1]||k===a[i-cols])k=(k+1)%len;a.push(k)}return a};
const rowsFor=(band,h)=>Math.ceil(Math.max(screen.height,innerHeight)*band/h)+1;   // enough rows for the tallest window this screen allows
const fitRows=(w,ps,cols,h)=>{const n=cols*Math.max(1,Math.floor((w.clientHeight+10)/h));ps.forEach((p,i)=>p.hidden=i>=n)};   // show only whole rows that fit the band
const fill=(w,n=32)=>{const o=order(n,S.length,COLS());w.innerHTML=Array.from({length:n},(_,i)=>{const k=o[i];return`<button type="button" class="pill" data-i="${k}" aria-label="${S[k][1]}: ${S[k][2]}">${pillHTML(S[k])}</button>`}).join('');return $$('.pill',w)};
const TILE={warn:'#ff9f0a',bad:'#ff3b30',best:'#bf5af2',good:'#28c840',run:'#0a84ff'};
const D=[
 {t:'API health',sub:'api.acme.dev/health · every 30 s',fig:'912 ms',fl:'Latency · your limit is 800 ms',h:[180,176,190,185,182,201,240,420,760,912],rows:[['Uptime','99.98%'],['Errors','3 in 5 min'],['Region','iad1']],act:['Mute 1 h','Open dashboard'],rule:{when:'latency_ms',above:800,for:'2m',say:'Slow: {value} ms'},tl:[['14:00','182 ms, steady'],['14:03','Latency climbs past 800 ms'],['14:05','Held for 2 min, so it calls'],['14:05','Hop, amber tint, “Slow: 912 ms”']]},
 {t:'CI · api main',sub:'build #482 · a1f9c3e fix: retry on 429',fig:'1:36',fl:'Stopped at Test · usually 3:12',h:[3.4,3.2,3.9,3.1,3.3,3.0,3.2,1.6],rows:[['Lint','passed 0:19'],['Test','2 failed'],['Deploy','skipped']],act:['Re-run','Open log'],rule:{when:'status',is:'failed',say:'Build failed',show:'banner'},tl:[['14:01','Build #482 starts'],['14:02','Lint passes'],['14:03','Test: 2 failures'],['14:03','Red hop, “Build failed”, banner']]},
 {t:'Claude Code',sub:'rerank · Claude Code',code:'pytest tests/ -x',fl:'Wants to run this command',rows:[['Waiting','12 s'],['Project','rerank']],act:['Deny','Allow'],rule:{when:'status',is:'needs_you',say:'Needs you'},tl:[['14:02','Editing src/orders/list.ts'],['14:04','Asks to run pytest'],['14:04','Hop, “Needs you”, badge 1'],['now','Allow or Deny right here']]},
 {t:'Training run',sub:'epoch 2 of 3 · 41 min left',fig:'0.731',fl:'Top-1 accuracy · best was 0.718',h:[.61,.65,.67,.69,.70,.71,.718,.731],rows:[['Loss','0.412'],['Speed','38 groups/s'],['Progress','62%']],act:['Open TensorBoard'],rule:{when:'evals[-1][1]',changes:true,better:'higher',say:'New best'},tl:[['13:20','Eval 6: 0.718'],['14:02','Eval 7: 0.731'],['14:02','Beats the best: purple, “New best”']]},
 {t:'Deploy · web',sub:'vercel · production',fig:'v2.4.0',fl:'Live again · v2.4.1 was rolled back',rows:[['Reason','5xx above 2%'],['At','14:06'],['By','auto rollback']],act:['Open deploy'],rule:{when:'state',is:'rolled_back',say:'Rolled back'},tl:[['14:04','v2.4.1 goes live'],['14:05','Errors rise to 4%'],['14:06','Rolled back: red hop']]},
 {t:'Inbox',sub:'work · every 1 min',fig:'3',fl:'Unread',rows:[['From','Sam Lee'],['Subject','Contract v2'],['Received','just now']],act:['Open Mail'],rule:{when:'unread',changes:true,say:'Reply from {from}'},tl:[['13:40','Inbox zero'],['14:05','Sam replies'],['14:05','Badge 3, “Reply from Sam”']]},
 {t:'Today',sub:'checklist · on this Mac',fig:'5/5',fl:'Done',rows:[['Meds','done'],['Stretch','done'],['Plan top 3','done']],act:['Reset tomorrow'],rule:{when:'done',is:'all',say:'All done',tone:'good'},tl:[['09:10','2 of 5'],['13:30','4 of 5'],['14:05','Last one ticked: “All done”']]},
 {t:'Jobs',sub:'spotter run',fig:'exit 0',fl:'npm run build · 1:07',rows:[['train','running 41:12'],['build','finished'],['migrate','finished']],act:['Open log'],rule:{when:'jobs[*].status',changes:true,say:'Job finished'},tl:[['14:03','spotter run -- npm run build'],['14:04','Exits 0'],['14:04','Green, “Job finished”']]},
 {t:'Uptime · marketing',sub:'acme.com · every 1 min',fig:'503',fl:'HTTP status · down for 2 min',h:[200,200,200,200,200,503,503,503],rows:[['Last OK','14:03'],['Checks failed','3'],['Region','fra1']],act:['Open site'],rule:{offline:true,for:'1m',say:'Down'},tl:[['14:03','200 OK'],['14:04','503'],['14:05','Still down after 1 min: “Down”']]},
 {t:'Stripe · today',sub:'every 5 min',fig:'$1,240',fl:'Revenue today · best day was $1,180',h:[200,380,520,700,860,990,1120,1240],rows:[['Orders','31'],['Refunds','0'],['Avg order','$40']],act:['Open Stripe'],rule:{when:'today',changes:true,better:'higher',say:'New record'},tl:[['12:00','$860'],['14:05','$1,240, a new high'],['14:05','Purple, “New record”']]},
 {t:'Codex',sub:'api-server · Codex',code:'npm install sharp',fl:'Wants to run this command',rows:[['Waiting','8 s'],['Project','api-server']],act:['Deny','Allow'],rule:{when:'status',is:'needs_you',say:'Needs you'},tl:[['14:03','Adding image resize'],['14:04','Asks to install sharp'],['14:04','Hop, “Needs you”']]},
 {t:'Pull requests',sub:'github · acme/api',fig:'#214',fl:'Add cursor pagination',rows:[['Reviews','2 approved'],['Checks','passing'],['Mergeable','yes']],act:['Open PR'],rule:{when:'prs[0].review',is:'approved',say:'Approved'},tl:[['11:20','PR #214 opened'],['14:01','Second approval'],['14:01','Green, “Approved”']]},
 {t:'Job queue',sub:'redis · default',fig:'214',fl:'Waiting · usually around 14',h:[12,15,14,16,40,90,160,214],rows:[['Workers','4 of 4 busy'],['Oldest','6 min'],['Failed','0']],act:['Open dashboard'],rule:{when:'waiting',above:100,say:'Backed up'},tl:[['13:58','14 waiting'],['14:02','Climbs past 100'],['14:02','Amber, “Backed up”']]},
 {t:'GitHub status',sub:'githubstatus.com',fig:'Actions',fl:'Degraded performance',rows:[['Since','13:52'],['Others','operational'],['Updates','2']],act:['Open status page'],rule:{when:'status.indicator',changes:true,say:'Incident'},tl:[['13:50','All operational'],['13:52','Actions degraded'],['13:52','Red, “Incident”']]},
 {t:'Disk',sub:'Macintosh HD',fig:'93%',fl:'Used · 31 GB free',h:[71,72,74,76,80,85,90,93],rows:[['Largest','~/Library/Caches'],['Growth','+8 GB today'],['Free','31 GB']],act:['Open Storage'],rule:{when:'used_pct',above:90,say:'Almost full'},tl:[['09:00','71%'],['14:00','Passes 90%'],['14:00','Amber, “Almost full”']]},
 {t:'Sentry · web',sub:'every 1 min',fig:'TypeError',fl:'Cannot read “id” of undefined',rows:[['Events','14'],['Users','6'],['First seen','2 min ago']],act:['Open issue'],rule:{when:'issues[0].id',changes:true,say:'New error'},tl:[['14:01','No new issues'],['14:03','New TypeError, 14 events'],['14:03','Red, “New error”']]}];
const spark=(h,c)=>{if(!h)return'';const mn=Math.min(...h),mx=Math.max(...h),W=388,H=54,p=4,pts=h.map((v,i)=>[p+i*(W-2*p)/(h.length-1),p+(H-2*p)*(1-(v-mn)/(mx-mn||1))]),d=pts.map((q,i)=>(i?'L':'M')+q[0].toFixed(1)+' '+q[1].toFixed(1)).join(' '),[lx,ly]=pts.at(-1);
 return`<svg class="sp" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none"><path d="${d} L${lx} ${H} L${p} ${H}Z" fill="${c}" opacity=".1"/><path d="${d}" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"/><circle cx="${lx}" cy="${ly}" r="3.5" fill="${c}"/></svg>`};
const popRich=(i,extra='')=>{const s=S[i],d=D[i],[c]=C[s[4]],t=TILE[s[4]];
 return`<div class="rp" style="--c:${c};--tile:${t}"><div class="hd"><span class="tile">${ic(s[0])}</span><div class="t"><b>${d.t}</b><small>${d.sub}</small></div><span class="st"><i></i>${s[3]}</span></div>
  <div class="big">${d.code?`<span class="v code">${d.code}</span>`:`<span class="v">${d.fig}</span>`}<small>${d.fl}</small></div>${spark(d.h,t)}
  <div class="rows">${d.rows.map(r=>`<div><span>${r[0]}</span><b>${r[1]}</b></div>`).join('')}</div>
  <div class="acts"><span class="meta">Updated 2 s ago</span>${extra}${d.act.map((a,k)=>`<button class="${k===d.act.length-1?'pri':''}" data-a="${a}">${a}</button>`).join('')}</div></div>`};
/* a card's own action changes the card, as it would in Spotter: the build restarts, the agent gets to work, the tint drains */
const tone=(rp,c,t)=>{rp.style.setProperty('--c',c);rp.style.setProperty('--tile',t)};
const say=(rp,w)=>{const st=$('.st',rp);st.lastChild.textContent=w;st.classList.remove('hop');void st.offsetWidth;st.classList.add('hop')};
const acts=(rp,names)=>{const a=$('.acts',rp),fl=$('.fl2',a);a.innerHTML=`<span class="meta">just now</span>${names.map((n,k)=>`<button type="button" class="${k===names.length-1?'pri':''}">${n}</button>`).join('')}`;if(fl)a.prepend(fl)};
const tick=(rp,fn,ms)=>{const t=setInterval(()=>rp.isConnected?fn():clearInterval(t),ms);setTimeout(()=>clearInterval(t),2600)};
const ACT={
 'Re-run':rp=>{tone(rp,C.run[0],TILE.run);say(rp,'Running');$('.big small',rp).textContent='Build #483 · started just now';const rs=$$('.rows b',rp);
  rs.forEach((b,k)=>{b.textContent=k?'waiting':'running…';b.style.color='var(--ink3)'});acts(rp,['Open log','Stop']);
  let n=0;const v=$('.big .v',rp);tick(rp,()=>v.textContent='0:'+String(++n).padStart(2,'0'),120);
  setTimeout(()=>{rs[0].textContent='passed 0:18';rs[0].style.color='var(--good)';rs[1].textContent='running…';rs[1].style.color='var(--run)'},900)},
 'Allow':rp=>{tone(rp,C.run[0],TILE.run);say(rp,'Working');$('.big small',rp).textContent='Running the command you allowed';const r=$('.rows div',rp);
  $('span',r).textContent='Running for';let n=0;tick(rp,()=>$('b',r).textContent=++n+' s',1000);$('b',r).textContent='0 s';acts(rp,[])},
 'Deny':rp=>{tone(rp,'var(--ink3)','#aeaeb2');say(rp,'Told not to');$('.big small',rp).textContent='Denied: it carries on without running it';acts(rp,[])},
 'Mute 1 h':rp=>{tone(rp,'var(--ink3)','#aeaeb2');say(rp,'Muted until 15:05');$$('svg.sp path,svg.sp circle',rp).forEach(x=>{for(const k of ['stroke','fill'])if(x.getAttribute(k)&&x.getAttribute(k)!=='none')x.setAttribute(k,'#aeaeb2')});acts(rp,['Unmute'])}};
/* a card with a history opens calm and replays its moment: the figure climbs, the chart draws on, and as it crosses the line the status hops to its word */
const replay=(rp,i)=>{const d=D[i],h=d.h,a=Math.floor(h.length/2),from=h[a],to=h.at(-1),v=$('.big .v',rp),sp=$('svg.sp',rp),st=$('.st',rp),word=st.lastChild.textContent,keep=[rp.style.getPropertyValue('--c'),rp.style.getPropertyValue('--tile')];
 const m=d.fig.match(/[\d,.]+/)[0],dec=(m.split('.')[1]||'').length,show=x=>d.fig.replace(m,m.includes(',')?Math.round(x).toLocaleString('en-US'):x.toFixed(dec));
 const paint=c=>$$('path,circle',sp).forEach(x=>{for(const k of ['stroke','fill']){const o=x.dataset[k]??=x.getAttribute(k)||'';if(o&&o!=='none')x.setAttribute(k,c||o)}});
 const reveal=t=>sp.style.clipPath=`inset(-4px ${(100*(1-t)).toFixed(2)}% -4px -4px)`;
 tone(rp,C.good[0],TILE.good);st.lastChild.textContent='Live';v.style.color='var(--ink)';v.textContent=show(from);paint('#aeaeb2');reveal(a/(h.length-1));
 return()=>{const line=d.rule.above??from+(to-from)*.7,t0=performance.now();let crossed=false;
  const f=now=>{if(!rp.isConnected)return;const q=clamp((now-t0)/1800),x=from+(to-from)*ease(q);v.textContent=show(x);reveal((a+(h.length-1-a)*q)/(h.length-1));
   if(!crossed&&x>=line){crossed=true;tone(rp,...keep);v.style.color='';paint();say(rp,word)}if(q<1)requestAnimationFrame(f);else v.textContent=d.fig};requestAnimationFrame(f)}};
/* buttons inside a popover answer like the app would: a real action changes the card; one that would open another app says so */
document.addEventListener('click',e=>{const b=e.target.closest('.rp .acts button[data-a]');if(!b)return;e.stopPropagation();const rp=b.closest('.rp'),a=b.dataset.a;
 if(ACT[a])return ACT[a](rp);
 $('.acts',rp).outerHTML=`<div class="done">Opens ${a.replace(/^Open /,'')} in your browser.</div>`});
/* the wall: spotlight + the nearest box comes to the cursor */
function wall(h,onPick){const w=$('.wall',h),ps=fill(w,(COLS())*rowsFor(.76,52));let rects=[];
 const cache=()=>{const hr=h.getBoundingClientRect(),wr=w.getBoundingClientRect(),ox=wr.left-hr.left,oy=wr.top-hr.top;rects=ps.map(p=>p.offsetParent?[ox+p.offsetLeft+p.offsetWidth/2,oy+p.offsetTop+p.offsetHeight/2]:[1e9,1e9])};   /* layout positions, read on every move: no transform (the scroll-away fall, the pull toward the cursor) can skew which box is nearest */
 const set=(p,x,y)=>{p.dataset.tx=x;p.dataset.ty=y;p.style.translate=`${x}px ${y}px`};
  h.addEventListener('pointermove',e=>{if(h._open)return;cache();const hr=h.getBoundingClientRect(),x=e.clientX-hr.left,y=e.clientY-hr.top;let near=-1,nd=1e9;
   rects.forEach((r,i)=>{const d=Math.hypot(r[0]-x,r[1]-y);if(d<nd){nd=d;near=i}});
   ps.forEach((p,i)=>{const dx=rects[i][0]-x,dy=rects[i][1]-y,d=Math.hypot(dx,dy);p.style.setProperty('--l',Math.max(0,1-d/210).toFixed(3));
     if(i===near&&nd<110){set(p,-dx*.35,-dy*.35);p.classList.add('hot');return}p.classList.remove('hot');
     if(d<180){const k=(180-d)/180*18/Math.max(d,1);set(p,dx*k,dy*k)}else set(p,0,0)})});
 const rest=()=>ps.forEach(p=>{set(p,0,0);p.style.setProperty('--l',0);p.classList.remove('hot')});
 h.addEventListener('pointerleave',rest);
 w.addEventListener('click',e=>{const p=e.target.closest('.pill');if(p&&!h._open){rest();onPick(p)}});
 return ps}
/* ---------- round 4 ---------- */
const one=o=>JSON.stringify(o).replace(/,"/g,', "').replace(/":/g,'": ').replace(/^\{/,'{ ').replace(/\}$/,' }');
const paint=t=>t.replace(/"([^"]+)":/g,'<span class="k">"$1"</span>:').replace(/: "([^"]*)"/g,': <span class="s">"$1"</span>').replace(/^(\s*)"([^"]*)"/gm,'$1<span class="s">"$2"</span>').replace(/: (-?[\d.]+|true|false)/g,': <span class="n">$1</span>');
const slug=s=>s.toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
/* the spotter's file, exactly as Spotter writes it (2-space JSON); the alert rule's lines are lit */
const fileHTML=i=>{const s=S[i],d=D[i],ag=!!d.code;
  const o={name:d.t,icon:s[0],sources:ag?{sessions:{url:'file://~/.config/spotter/agents/'}}:{data:{url:'https://…',every:'30s'}},bar:{blocks:['main']},
    blocks:[ag?{id:'main',type:'sessions'}:{id:'main',type:'value',title:d.fl.split(' · ')[0],value:d.rule.when||'value',...(d.h?{history:'history[*]'}:{})}],alerts:[d.rule]};
  const L=paint(JSON.stringify(o,null,2)).split('\n'),a=L.findIndex(l=>l.includes('"alerts"'));
  let sec='';   // each line knows its top-level part, so autoplay can light a different part each time
  return L.map((l,k)=>{const m=l.match(/^  <span class="k">"(\w+)"/);if(m)sec=m[1];if(k===L.length-1)sec='';return`<span class="ln${k>a&&k<L.length-2?' hlt':''}" data-sec="${sec}">${l}</span>`}).join('')};
/* answer buttons inside our scenes are ours, not the global demo handler's */
const own=(rp,onAnswer)=>{$$('button[data-a]',rp).forEach(b=>{const a=b.dataset.a;b.removeAttribute('data-a');b.dataset.b=a;b.onclick=e=>{e.stopPropagation();const d=rp.querySelector('.done');if(d)d.textContent=a==='Deny'?'Denied. It was told not to run it.':'Allowed. Claude is running pytest.';onAnswer?.(a)}});
  rp.insertAdjacentHTML('beforeend','<div class="done">Allowed. Claude is running pytest.</div>')};
const hop=b=>{b.classList.remove('hop');void b.offsetWidth;b.classList.add('hop')};
const fall=(all,p)=>{const ps=all.filter(q=>!q.hidden);ps.forEach((q,i)=>{const cols=COLS(),rows=Math.ceil(ps.length/cols),row=rows-1-Math.floor(i/cols),t=ease(clamp((p-row*.3/Math.max(1,rows-1)-(i%cols)*.01)/.4));q.style.transform=t?`translateY(${t*70}px) rotate(${t*((i%2)?4:-4)}deg)`:'';q.style.opacity=1-t;q.style.visibility=t>.99?'hidden':''})};

/* an overlay that grows out of the clicked box; any click closes it except on a button */
const openOver=(h,p,html,after,user)=>{h._open=1;h.classList.add('open');const o=document.createElement('div');o.className='ov';o.setAttribute('role','dialog');o.setAttribute('aria-label',p.getAttribute('aria-label'));o.innerHTML=html;h.append(o);
  const wl=$('.wall',h);wl.inert=true;   // the boxes behind stay out of the tab order while a card is open
  const card=o.querySelector('.flip'),r=p.getBoundingClientRect(),cr=card.getBoundingClientRect();card.style.transformOrigin='0 0';
  card.animate([{transform:`translate(${r.left-cr.left}px,${r.top-cr.top}px) scale(${r.width/cr.width},${r.height/cr.height})`,opacity:.4},{transform:'none',opacity:1}],{duration:725,easing:'cubic-bezier(.16,1,.3,1)'});
  requestAnimationFrame(()=>o.classList.add('on'));p.style.visibility='hidden';after?.(o);if(user)o.querySelector('button')?.focus({preventScroll:true});
  const close=fast=>{if(!o.isConnected||o._closing)return;o._closing=1;removeEventListener('keydown',esc);const fb=fast!==true&&o.querySelector('.flip.back');if(fb){fb.classList.remove('back');setTimeout(shrink,515)}else shrink()};
  const shrink=()=>{const cs=getComputedStyle(card),from={transform:cs.transform,opacity:cs.opacity};card.getAnimations().forEach(a=>a.cancel());   /* closed before it finished opening: start from where it is, but measure its real size, not the half-scaled one */
     const t=getComputedStyle(p).translate.split(' ').map(parseFloat),b=p.getBoundingClientRect(),r2={left:b.left-(t[0]||0),top:b.top-(t[1]||0),width:b.width,height:b.height},c2=card.getBoundingClientRect();   // the box's resting spot, not where its pull is still easing back from
    /* it shrinks back onto its own box, stays solid until it is nearly there, then hands over to the box */
    card.animate([from,{opacity:1,offset:.72},{transform:`translate(${r2.left-c2.left}px,${r2.top-c2.top}px) scale(${r2.width/c2.width},${r2.height/c2.height})`,opacity:0}],{duration:475,easing:'cubic-bezier(.4,0,.2,1)',fill:'forwards'});
    o.classList.remove('on');const back=o.contains(document.activeElement);setTimeout(()=>{p.style.visibility='';wl.inert=false;if(back)p.focus({preventScroll:true})},340);setTimeout(()=>{o.remove();h._open=0;h.classList.remove('open')},475)};
  const esc=e=>{if(e.key==='Escape')close()};addEventListener('keydown',esc);
  o.addEventListener('keydown',e=>{if(e.key!=='Tab')return;const fs=[...o.querySelectorAll('button')].filter(b=>!b.closest('[inert]')),i=fs.indexOf(document.activeElement);   // Tab stays inside the open card
    if(fs.length&&(e.shiftKey?i<=0:i===fs.length-1)){e.preventDefault();(e.shiftKey?fs.at(-1):fs[0]).focus({preventScroll:true})}});
  o.addEventListener('click',e=>{if(!e.target.closest('button'))close()});
  return close};

/* ---------- the desk: one scene every option drives ---------- */
const DESKFILE=['{','  "name": "API health",','  "sources": { "data": { "url": "https://api.acme.dev/health" } },','  "bar": { "blocks": ["latency"] },','  "alerts": [','    { "when": "latency_ms", "above": 800, "say": "Slow" }','  ]','}'];
function mkDesk(box,onAnswer){
  box.innerHTML=`<div class="desk"><div class="db">
    <button class="xbi" data-k="ag" style="--c:var(--warn);--tile:#ff9f0a">${ic('agent')}<span>Claude</span><span class="pk">&nbsp;Needs you</span><span class="badge off">1</span></button>
    <button class="xbi" style="--tile:#bf5af2">${ic('chart')}<span>62%</span></button>
    <button class="xbi" data-k="api" style="--c:var(--warn);--tile:#ff9f0a">${ic('globe')}<span class="v">182 ms</span><span class="pk">&nbsp;Slow</span><span class="dt"></span></button>
    <span style="padding:0 4px 0 8px">14:02</span></div>
   <div class="dp off" data-k="api" style="right:12px;top:36px">${popRich(0)}</div>
   <div class="dp off" data-k="ag" style="right:150px;top:36px">${popRich(2)}</div>
   <div class="fw2 off"><div class="tb2"><i></i><i></i><i></i><span>~/.config/spotter/spotters/api-health.json</span></div>${DESKFILE.map((l,k)=>`<span class="ln${k===5?' rl':''}">${paint(l)}</span>`).join('')}</div>
   <svg class="dcur" viewBox="0 0 24 24"><use href="#arrow"/></svg></div>`;
  const dk=$('.desk',box),api=$('.xbi[data-k=api]',dk),ag=$('.xbi[data-k=ag]',dk),dpA=$('.dp[data-k=api]',dk),dpG=$('.dp[data-k=ag]',dk),agRp=$('.rp',dpG),allow=$('button[data-a=Allow]',agRp),fw=$('.fw2',dk),rl=$('.rl',dk),cur=$('.dcur',dk);
  own($('.rp',dpA));own(agRp,onAnswer);
  /* the rest of the desktop: the app you're working in follows the story (a status page, then the agent's terminal; the file at the end) */
  const sk=(...w)=>w.map(x=>`<div class="sk" style="width:${x}%"></div>`).join(''),win=(cls,title,body)=>`<div class="xw main ${cls}" style="left:30px;top:52px;width:470px;height:330px"><div class="tb"><i></i><i></i><i></i><span>${title}</span></div>${body}</div>`;
  dk.insertAdjacentHTML('afterbegin',win('web','acme.dev · status',`<div class="pg"><b>API latency</b><small>p50 · last 15 min</small><svg viewBox="0 0 440 150" preserveAspectRatio="none"><path class="calm" d="M0 120 L60 118 L120 121 L180 117 L240 119 L300 116 L360 118 L440 117"/><path class="spike" d="M0 120 L60 118 L120 121 L180 117 L240 112 L300 96 L360 58 L440 20"/></svg>${sk(80,64)}</div>`)
    +win('term','claude · rerank',`<pre>$ claude\n› Running the tests for rerank\n  ⏺ Bash(pytest tests/ -x)\n\n  Waiting for permission…<span class="cu"></span></pre>`));
  $('.db',dk).insertAdjacentHTML('afterbegin','<span class="dbl"><b class="app">Safari</b><span>File</span><span>Edit</span><span>View</span><span>Go</span><span>Window</span></span>');   // inside the bar, above its blur
  const dvApp=$('.dbl .app',dk),dvWeb=$('.xw.web',dk),dvTerm=$('.xw.term',dk);
  let k=1,prev={},tgt=[700,160];const fit=()=>{k=box.clientWidth/900;dk.style.transform=`scale(${k})`};fit();new ResizeObserver(fit).observe(box);
  return{set(st){{const t=st.agentPop?'term':st.file?'':'web';dvWeb.classList.toggle('on',t==='web');dvTerm.classList.toggle('on',t==='term');dvWeb.classList.toggle('hot',(st.lat??182)>800);dvApp.textContent=t==='term'?'Terminal':t==='web'?'Safari':'TextEdit'}
    const lat=Math.round(st.lat??182);$('.v',api).textContent=lat+' ms';$('.big .v',dpA).textContent=lat+' ms';
    const called=lat>800;api.classList.toggle('called',called);api.classList.toggle('peek',called);if(called&&!prev.called)hop(api);
    const asking=!!st.ask&&!st.ok;ag.classList.toggle('called',asking);ag.classList.toggle('peek',asking);$('.badge',ag).classList.toggle('off',!asking);if(asking&&!prev.asking)hop(ag);
    dpA.classList.toggle('off',!st.apiPop);api.classList.toggle('open',!!st.apiPop);dpG.classList.toggle('off',!st.agentPop);ag.classList.toggle('open',!!st.agentPop);
    agRp.classList.toggle('ok',!!st.ok);allow.classList.toggle('press',!!st.press);fw.classList.toggle('off',!st.file);rl.classList.toggle('on',!!st.rule);
    cur.style.opacity=st.cur!=null?1:0;if(st.cur!=null){const dr=dk.getBoundingClientRect(),ar=allow.getBoundingClientRect(),c=ease(clamp(st.cur));if(ar.width)tgt=[(ar.left-dr.left+ar.width*.55)/k,(ar.top-dr.top+ar.height*.5)/k];const [tx,ty]=tgt;cur.style.translate=`${lerp(470,tx,c)}px ${lerp(380,ty,c)}px`}
    prev={called,asking}}}}


/* ---------- the page ---------- */
const stage=$('#stage'),show=$('#story'),nav=$('#nav'),hl=$('#hl'),per=$('.per',hl),cp=$('#cp'),box=$('#dkw'),capsEl=$('#caps'),caps=$$('.cap',capsEl),steps=$('#steps'),fd=$('#fd'),hint=$('.hint',stage),hs=$('.hs',stage);
let s=0,topAt=0,vh=innerHeight,heroClose=null,cur={lat:182},n0=-1,raf=0,wasTop=true,L={},fs0=60,w0=1;
const atTop=()=>s<8;

/* hero: a click opens the story and the card can flip to its file; left alone, it plays by itself */
/* boxes that spoke up on the wall, and when (the autoplay likes to open one that just did) */
const fired=new Map();
/* a box speaks up (F2): it takes its tone, its figure crossfades to its word, and two rings spread out from it on the wall's
   own layer (the box clips), so nothing is laid out again; after a few seconds it goes back the same way. A word with no room
   beside the name drops the name; with no room at all (phones) the box keeps only its icon, in its tone */
const speak=(p,i)=>{const s=S[i],v=p.lastElementChild,was=v.textContent,c=TILE[s[4]],life=3600+Math.random()*1400,w=p.parentNode;
 const fade=(t,after)=>{v.animate([{opacity:1},{opacity:0},{opacity:1}],{duration:reduce?1:500});setTimeout(()=>{v.textContent=t;after?.()},reduce?0:250)};
 const fit=()=>{const over=()=>p.scrollWidth>p.clientWidth+1;p.classList.toggle('tight',over());p.classList.toggle('tighter',over())};
 p.style.setProperty('--tile',c);p.classList.add('fire');fired.set(p,performance.now());fade(PEEK[s[3]]??s[3],fit);
 if(!reduce)for(const d of [0,420]){const r=document.createElement('span');r.className='ring';
   r.style.cssText=`left:${p.offsetLeft-1}px;top:${p.offsetTop-1}px;width:${p.offsetWidth+2}px;height:${p.offsetHeight+2}px;--tile:${c}`;w.append(r);
   r.animate([{opacity:.75,transform:'scale(1)'},{opacity:0,transform:'scale(1.35,1.9)'}],{duration:1100,delay:d,easing:'cubic-bezier(.2,.7,.3,1)'}).onfinish=()=>r.remove()}
 setTimeout(()=>{p.classList.remove('fire');fade(was,()=>p.classList.remove('tight','tighter'))},life);return life};
/* keeps three or four boxes speaking at once on a wall while `on()` holds; `ok(box)` says where one may speak */
const chatter=(boxes,on,ok)=>{const live=new Set();setInterval(()=>{if(document.hidden||!on()||live.size>=3+(Math.random()<.5)||Math.random()>.45)return;
  const c=boxes().filter(p=>!live.has(p)&&!p.hidden&&ok(p));if(!c.length)return;const p=c[Math.floor(Math.random()*c.length)];live.add(p);
  setTimeout(()=>live.delete(p),speak(p,+p.dataset.i)+700)},420)};
const hero=(()=>{let tm=[],last=-1,lastMode='',lastSec='';const FOCUS=['sources','bar','blocks','alerts'];
  const later=(fn,ms)=>tm.push(setTimeout(fn,ms)),stop=()=>{tm.forEach(clearTimeout);tm=[]},arm=ms=>{stop();if(!reduce)later(cycle,ms)};
  const pick=(p,user)=>{const i=+p.dataset.i,d=D[i],t=TILE[S[i][4]];
    /* Z3: a spotter with no history or command opens compact and widens when it flips to its file; the rest open full */
    heroClose=openOver(stage,p,`<div class="tell" style="--tile:${t}"><div class="flip${d.h||d.code?'':' c'}"><div class="inner">${popRich(i,'<button type="button" class="fl2" data-flip>See the file</button>')}<div class="file"><div class="fh"><span>~/.config/spotter/spotters/${slug(d.t)}.json</span><button type="button" data-flip>Back</button></div><pre>${fileHTML(i)}</pre></div></div></div>
      <div><div class="tl"><h3>What happened</h3>${d.tl.map(([tm,x],k)=>`<div class="step${k===d.tl.length-1?' hot':''}"><time>${tm}</time><span>${x}</span></div>`).join('')}</div><div class="rule"><h3>The rule that called it</h3><pre>"alerts": [${paint(one(d.rule))}]</pre></div></div></div>`,
    o=>{$$('.step',o).forEach((x,k)=>setTimeout(()=>x.classList.add('in'),137+k*158));setTimeout(()=>$('.rule',o).classList.add('in'),137+d.tl.length*158);
      const f=$('.flip',o);if(f.classList.contains('c'))$('.inner',f).style.height=$('.inner',f).offsetHeight+'px';   // a set height, so the flip can grow it
      const face=()=>{const b=f.classList.contains('back');$('.rp',f).inert=b;$('.file',f).inert=!b;return b};face();   // only the face you can see takes focus
      new MutationObserver(()=>{const b=face();if(o.contains(document.activeElement)||document.activeElement===document.body&&user)$(b?'.file [data-flip]':'.rp [data-flip]',f)?.focus({preventScroll:true})}).observe(f,{attributes:true,attributeFilter:['class']});
      o.addEventListener('click',e=>{if(e.target.closest('[data-flip]'))f.classList.toggle('back')})},user)};
  const ps=wall(stage,p=>{if(atTop())pick(p,true)});
  const cycle=()=>{if(!atTop()||document.hidden)return;
    if($('.wall',stage).contains(document.activeElement)){later(cycle,6600);return}   // a keyboard visitor is on a box: don't take their focus
    if(stage._open){heroClose?.();later(cycle,600);return}
    const vis=ps.filter(p=>!p.hidden);
    const recent=[...fired].filter(([p,t])=>performance.now()-t<7000&&!p.hidden&&ps.indexOf(p)!==last).map(([p])=>p);
    let k;if(recent.length&&Math.random()<.65)k=ps.indexOf(recent.at(-1));   // most often, the box that just spoke up
    else do k=ps.indexOf(vis[Math.floor(Math.random()*vis.length)]);while(k===last&&vis.length>1);last=k;pick(ps[k]);const ov=$$('.ov',stage).at(-1);
    /* three kinds of play: flip to the file and light one part of it (any card); press an action that does something in Spotter
       (Re-run, Allow, Mute); or replay a card's moment (cards with a history). A card that can't act or replay always flips */
    const ci=+ps[k].dataset.i,real=D[ci].act.find(a=>ACT[a]&&a!=='Deny'),can=real?'act':D[ci].h&&D[ci].rule.offline==null?'watch':'';
    const mode=can&&(lastMode==='file'||Math.random()<.5)?can:'file',sec=FOCUS[(FOCUS.indexOf(lastSec)+1+Math.floor(Math.random()*(FOCUS.length-1)))%FOCUS.length];lastMode=mode;
    if(mode==='file'){lastSec=sec;
      later(()=>{$$('.file .ln',ov).forEach(l=>l.classList.toggle('hlt',l.dataset.sec===sec));$('.flip',ov).classList.add('back')},1500);
      later(()=>{const pre=$('.file pre',ov),ls=$$('.hlt',pre);if(!ls.length)return;const pr=pre.getBoundingClientRect(),a=ls[0].getBoundingClientRect(),b=ls.at(-1).getBoundingClientRect();
        pre.scrollTo({top:pre.scrollTop+a.top-pr.top-(pre.clientHeight-(b.bottom-a.top))/2,behavior:'smooth'});setTimeout(()=>ls.forEach(l=>l.classList.add('ping')),335)},2100);
      later(()=>heroClose(),3500);later(cycle,8000)}   // 4.5 s of quiet wall between one card closing and the next opening
    else if(mode==='act'){later(()=>{const b=$$('.rp .acts button[data-a]',ov).find(x=>x.dataset.a===real);if(!b)return;b.classList.add('press');setTimeout(()=>{b.classList.remove('press');b.click()},240)},1700);
      later(()=>heroClose(),3900);later(cycle,8400)}   // closes about a second after the press shows its result
    else{const run=replay($('.rp',ov),ci);later(run,1100);later(()=>heroClose(),3900);later(cycle,8400)}};
  /* any pointer or key activity hands control to the visitor; it resumes after they go still */
  for(const ev of ['pointermove','pointerdown','keydown'])stage.addEventListener(ev,()=>{if(atTop())arm(6000)},{passive:true});
  document.addEventListener('mouseleave',()=>{if(atTop())arm(1135)});
  return{ps,wake:()=>arm(5000),stop,start:()=>arm(5000)};   // the first card opens after 5 s of quiet, and again after coming back to the top
})();

/* the hero wall: three or four boxes speak up at a time, never under the headline or in the faded edges; it goes on while the
   visitor moves the pointer, and stops while a card is open or the page is scrolled away */
chatter(()=>hero.ps,()=>atTop()&&!stage._open&&performance.now()-topAt>2000,p=>{if(p.classList.contains('hot'))return false;const r=p.getBoundingClientRect(),hr=hl.getBoundingClientRect(),cx=r.left+r.width/2;
  return cx>innerWidth*.16&&cx<innerWidth*.84&&r.top>0&&r.bottom<innerHeight&&!(r.right>hr.left&&r.left<hr.right&&r.bottom>hr.top&&r.top<hr.bottom)});

/* the desk scene: four notches, each plays one short change */
const desk=mkDesk(box,()=>{cur={...cur,ok:true};desk.set(cur)});
const P3=[{lat:182},{lat:912,apiPop:1},{lat:912,ask:1,agentPop:1},{lat:912,file:1,rule:1}];
const go=n=>{const from=cur.lat,to=P3[n].lat,t0=performance.now();cur={...P3[n],lat:from};stage.dataset.n=n;
  caps.forEach((c,i)=>c.classList.toggle('on',i===n-1));$$('b',steps).forEach((b,i)=>b.style.width=i<=n?'100%':'0');cancelAnimationFrame(raf);
  const tick=now=>{const q=reduce?1:ease(clamp((now-t0)/400));cur.lat=lerp(from,to,q);desk.set(cur);if(q<1)raf=requestAnimationFrame(tick)};raf=requestAnimationFrame(tick)};

const layout=()=>{vh=innerHeight;fitRows($('.wall',stage),hero.ps,COLS(),52);const W=document.documentElement.clientWidth,narrow=W<900;   // tablets stack too: side by side the desk is too small to read
  hl.style.fontSize='';hl.style.padding='0';fs0=parseFloat(getComputedStyle(hl).fontSize);w0=hl.getBoundingClientRect().width;hl.style.padding='';
  const x=narrow?Math.max(20,W*.05):Math.max(W*.05,40),dw=narrow?W-2*x:Math.min(Math.max(W*.5,W-2*x-616),(vh-130)*900/560,1200),dh=dw*560/900,colW=narrow?W-2*x:W-dw-2*x-56;
  L={W,x,fsE:Math.min(narrow?44:64,fs0*colW/w0)};stage.classList.remove('lean');Object.assign(capsEl.style,{left:x+'px',width:colW+'px'});capsEl.style.setProperty('--fs',L.fsE+'px');
  L.capTop=narrow?vh*.13:Math.max(110,Math.min(vh*.34,(vh-capsEl.offsetHeight)/2+20));   // wide: the tallest caption, with its detail rows, sits centred
  Object.assign(box.style,{width:dw+'px',left:(narrow?x:W-dw-x)+'px',top:(narrow?vh-dh-Math.max(vh*.06,24):(vh-dh)/2+24)+'px'});
  capsEl.style.top=L.capTop+'px';if(narrow)stage.classList.toggle('lean',L.capTop+capsEl.offsetHeight>parseFloat(box.style.top)-24);cp.style.left=x+'px';frame()};   // stacked: the detail rows show only where they clear the desk

/* the hand-off: the wall folds away, the headline becomes the first caption, its full stop becomes the nav's live dot */
const frame=()=>{s=Math.max(0,-show.getBoundingClientRect().top);const p=clamp(s/(2.6*vh)),{W}=L,sr=stage.getBoundingClientRect();
  fall(hero.ps,clamp(p/.42));
  const t=ease(clamp((p-.1)/.32)),u=ease(clamp((p-.2)/.3));
  Object.assign(hl.style,{fontSize:lerp(fs0,L.fsE,t)+'px',padding:`${lerp(40,0,t)}px ${lerp(80,0,t)}px`,left:lerp(W/2,L.x,t)+'px',top:lerp(vh/2,L.capTop,t)+'px',translate:`${lerp(-50,0,t)}% ${lerp(-50,0,t)}%`,
    background:t>=1?'none':`radial-gradient(closest-side,rgba(255,255,255,${.96*(1-t)}) 55%,rgba(255,255,255,0))`});
  hint.style.opacity=1-clamp(p/.06);hs.style.setProperty('--o',1-clamp(p/.06));
  Object.assign(box.style,{translate:`0 ${lerp(vh*.8,0,u)}px`,opacity:clamp(u*1.6),scale:lerp(.94,1,u)});
  const q=ease(clamp((p-.3)/.18)),landed=p>=.48;per.style.opacity=p<.3?1:0;nav.classList.toggle('on',p>=.46);nav.classList.toggle('wait',!landed);
  if(p>=.3&&!landed){const dr=per.getBoundingClientRect(),lr=$('.dot',nav).getBoundingClientRect(),sx=dr.left+dr.width*.42,sy=dr.bottom-dr.height*.2,ex=lr.left+lr.width/2,ey=lr.top+lr.height/2,sz=lerp(parseFloat(hl.style.fontSize)*.15,lr.width,q);
    fd.style.cssText=`width:${sz}px;height:${sz}px;translate:${lerp(sx,ex,q)-sz/2}px ${lerp(sy,ey,q)-sz/2-Math.sin(q*Math.PI)*60}px;opacity:1;background:${q>.6?'#28c840':'var(--ink)'}`}else fd.style.opacity=0;
  cp.style.top=hl.getBoundingClientRect().bottom-sr.top+16+'px';cp.style.setProperty('--o',clamp((p-.4)/.08));steps.classList.toggle('on',p>=.5);
  const n=s<1.05*vh?0:Math.min(3,Math.max(0,Math.round((s-1.3*vh)/vh)));if(n!==n0){n0=n;go(n)}
  if(!atTop()&&stage._open)heroClose?.(true);
  if(atTop()!==wasTop){wasTop=atTop();wasTop?(topAt=performance.now(),hero.wake()):hero.stop()}};

let fr=0;addEventListener('scroll',()=>{if(!fr)fr=requestAnimationFrame(()=>{fr=0;frame()})},{passive:true});
addEventListener('resize',layout);layout();if(atTop())hero.start();
/* W1 arrival: the wall ripples in from the headline, each box a small scale-up, then the headline comes into focus */
if(atTop()&&!reduce){const hr=hl.getBoundingClientRect(),cx=hr.left+hr.width/2,cy=hr.top+hr.height/2,E='cubic-bezier(.16,1,.3,1)';
  hero.ps.filter(p=>!p.hidden).forEach(p=>{const r=p.getBoundingClientRect();p.animate([{opacity:0,transform:'scale(.6)'},{opacity:1,transform:'none'}],{duration:520,delay:Math.hypot(r.left+r.width/2-cx,r.top+r.height/2-cy),easing:E,fill:'backwards'})});
  hl.animate([{opacity:0,filter:'blur(8px)'},{opacity:1,filter:'blur(0)'}],{duration:700,delay:150,easing:E,fill:'backwards'});
  hs.animate([{opacity:0},{opacity:1}],{duration:600,delay:500,easing:E,fill:'backwards'});
  hint.animate([{opacity:0},{opacity:1}],{duration:500,delay:1000,fill:'backwards'})}

/* copy the install command */
for(const b of $$('.brew')){const btn=$('button',b);btn.addEventListener('click',async()=>{
  try{await navigator.clipboard.writeText(b.dataset.copy);btn.textContent='Copied'}catch{const r=document.createRange();r.selectNodeContents($('code',b));getSelection().removeAllRanges();getSelection().addRange(r);btn.textContent='Press ⌘C'}
  clearTimeout(b.t);b.t=setTimeout(()=>btn.textContent='Copy',1800)})}

/* ---------- shared for the sections below ---------- */
const win=(q,a,b)=>clamp((q-a)/(b-a)),seed=i=>{const x=Math.sin(i*12.9898)*43758.5453;return x-Math.floor(x)};
const back=t=>{const c=1.70158,u=t-1;return 1+(c+1)*u*u*u+c*u*u},bounce=t=>{const n=7.5625,d=2.75;return t<1/d?n*t*t:t<2/d?n*(t-=1.5/d)*t+.75:t<2.5/d?n*(t-=2.25/d)*t+.9375:n*(t-=2.625/d)*t+.984375};
const mixHex=(a,b,t)=>{const h=s=>[1,3,5].map(i=>parseInt(s.slice(i,i+2),16)),A=h(a),B=h(b);return`rgb(${A.map((v,i)=>Math.round(v+(B[i]-v)*t)).join(',')})`};
const onScroll=fn=>{let r=0;const go=()=>{r=0;fn()};addEventListener('scroll',()=>{if(!r)r=requestAnimationFrame(go)},{passive:true});addEventListener('resize',fn);fn()};

/* ---------- agents: point at a name to see its line ---------- */
/* agents: a soft selection capsule glides to the row you point at and follows it as its detail opens */
{const rows=$$('.ag-row'),ul=$('.ag-list'),hl=document.createElement('div');hl.className='ag-hl';hl.setAttribute('aria-hidden','true');ul.prepend(hl);
 const place=()=>{const r=$('.ag-row.on',ul);if(r){hl.style.transform=`translateY(${r.offsetTop}px)`;hl.style.height=r.offsetHeight+'px';ul.style.setProperty('--t',r.style.getPropertyValue('--c'))}};
 const sl=$('.ag-head .slot'),per=$('.ag-head .per'),lk=$('.ag-lk'),
  say=(r,down)=>{const n=$('.ag-n',r).textContent,o=sl.lastElementChild,e=document.createElement('span');e.textContent=n+'.';e.style.cssText=r.style.cssText;if(r.classList.contains('grad'))e.className='grad';
   per.textContent=$('.ag-cap.allow',r)?'When it wants to run something, you Allow or Deny it from the menu bar.':'What it’s doing and when it’s done, right in the menu bar.';lk.textContent=n;
   if(reduce){sl.replaceChildren(e);return}
   const k=down?1:-1,ez='cubic-bezier(.16,1,.3,1)';o.classList.add('out');sl.append(e);
   o.animate([{transform:`translateY(${-70*k}%)`,opacity:0}],{duration:260,easing:'ease-in',fill:'forwards'}).onfinish=()=>o.remove();
   e.animate([{transform:`translateY(${70*k}%)`,opacity:0},{transform:'none',opacity:1}],{duration:420,delay:120,easing:ez,fill:'backwards'})};   /* down the list: the old name leaves upward and the new one rises from below; up the list: the reverse */
 rows.forEach(r=>{const go=()=>{const was=rows.indexOf($('.ag-row.on',ul));if(rows.indexOf(r)===was)return;rows.forEach(x=>x.classList.toggle('on',x===r));place();say(r,rows.indexOf(r)>was)};r.addEventListener('pointerenter',go);r.addEventListener('focus',go);r.addEventListener('click',go)});
 new ResizeObserver(place).observe(ul);rows.forEach(r=>new ResizeObserver(place).observe(r));place()}

/* ---------- anatomy: the page dims to black, then the file writes itself and its menu bar item follows ---------- */
{const sec=$('#anatomy'),lns=$$('.ln',sec),notes=$$('.note',sec),byPart=k=>lns.filter(l=>+l.dataset.p===k);
 const logs=$$('.log3 li',sec),rail=$$('.rail3>div',sec),mi=$('.mi',sec),mv=$('.mv',sec),src=$('.src',sec),stw=$('.stw',sec),blk=$('.blk3',sec),fig=$('.fig3',sec),path=$('.sp3 path',sec),pop=$('.pop3',sec);
 const light=k=>lns.forEach(l=>{const p=+l.dataset.p;l.classList.toggle('on',p===k||k===9&&p>=0);l.classList.toggle('dim',k>=0&&k<9&&p!==k)});
 const live=q=>{const has=a=>q>=a;mi.style.opacity=pop.style.opacity=has(.06)?1:0;
   src.textContent=has(.24)?'api.acme.dev/health · every 30 s':'no source yet';stw.classList.toggle('live',has(.24));
   const lat=Math.round(has(.78)?182+730*ease(win(q,.8,.94)):182),slow=lat>800;
   mv.textContent=has(.42)?lat+' ms':'API health';mi.classList.toggle('slow',slow);pop.classList.toggle('slow',slow);$('span',stw).textContent=slow?'Slow':has(.24)?'Live':'Waiting';
   if(slow&&!mi._slow){mi.classList.remove('hop');void mi.offsetWidth;mi.classList.add('hop')}mi._slow=slow;
   blk.classList.toggle('on',has(.6));fig.textContent=lat+' ms';
   logs.forEach((li,i)=>li.classList.toggle('on',i<5?has([.06,.24,.42,.6,.78][i]):slow));rail.forEach((d,i)=>{const t=win(q,.02+i*.18,.18+i*.18);$('b',d).style.width=t*100+'%';d.classList.toggle('on',t>0)});
   const H=[180,176,190,185,182,186,183,...Array.from({length:6},(_,i)=>182+(lat-182)*((i+1)/6))],mx=Math.max(400,...H);
   path.setAttribute('d',H.map((v,i)=>(i?'L':'M')+(i*300/(H.length-1)).toFixed(1)+' '+(58-50*(v-170)/(mx-170)).toFixed(1)).join(' '))};
 /* not tied to scroll: once the section is mostly on screen the page fades to black and the file builds itself, slowly, once */
 const draw=q=>{const k=Math.min(4,Math.floor(q/.18));
   lns.forEach(l=>{const pk=+l.dataset.p,own=pk<0?(l===lns[0]?0:4):pk,ls=pk<0?[l]:byPart(pk);l.style.setProperty('--r',clamp((q-.02-own*.18-ls.indexOf(l)*.03)/.05).toFixed(3))});
   light(q>.95?9:k);notes.forEach((n,i)=>{const t=i===k?ease(win(q,.02+i*.18,.07+i*.18)):0;n.style.opacity=t;n.style.translate=`0 ${(1-t)*12}px`});live(q)};
 const DUR=8000;let t0=0,played=false,run=0;draw(reduce?1:0);
 const play=()=>{if(played)return;played=true;if(reduce){draw(1);return}const g=++run;setTimeout(()=>{if(g!==run)return;t0=performance.now();const tick=now=>{if(g!==run)return;const q=clamp((now-t0)/DUR);draw(q);if(q<1)requestAnimationFrame(tick)};requestAnimationFrame(tick)},250)};
 /* scrolled back above it (the page is white again): start fresh next time; scrolled past it, it stays built */
 const reset=()=>{if(!played||reduce)return;played=false;run++;draw(0)};
 /* the lights follow the scroll (the page dims as the agents drift up and away); the build itself runs on its own slow timer once it is dark */
 const ag=$('#agents'),inn=$('.an-in',sec);
 onScroll(()=>{const r=sec.getBoundingClientRect(),vh=innerHeight,off=clamp((vh*.85-r.top)/(vh*.85)),on=clamp((vh*.6-r.bottom)/(vh*.6)),dark=ease(off)*(1-ease(on));
   document.body.style.backgroundColor=dark>0?mixHex('#ffffff','#0f1014',dark):'';
   nav.style.setProperty('--na',(.72+.24*dark).toFixed(3));   // stays white, not grey, over the dark page
   ag.style.opacity=1-clamp(off*1.4);ag.style.transform=off?`translateY(${-off*60}px)`:'';
   inn.style.opacity=reduce?1:win(off,.55,1)*(1-ease(on));inn.style.translate=`0 ${(1-ease(win(off,.55,1)))*24}px`;
   if(off>.75)play();else if(off<.02)reset()})}   // starts as the lights are going out, not only once the section reaches the very top

/* ---------- looks: nine slides, scroll sideways ---------- */
/* the looks' renders load when the section is about a screen and a half away, all at once, so no look pops in on its first swipe */
{const f=$('#lk');new IntersectionObserver((es,o)=>{if(es.some(e=>e.isIntersecting)){$$('img',f).forEach(i=>i.loading='eager');o.disconnect()}},{rootMargin:'150% 0px'}).observe(f)}
{const f=$('#lk'),trk=$('.track',f),names=$('.names',f),L=$('.arr.l',f),R=$('.arr.r',f),sl=$$('.slide',f),bs=$$('button',names);let cur=0,lock=0;
 const mark=i=>{cur=i;f.style.setProperty('--bg',sl[i].dataset.bg);bs.forEach((b,k)=>{b.classList.toggle('on',k===i);b.setAttribute('aria-pressed',k===i)});L.disabled=i===0;R.disabled=i===sl.length-1;
   names.scrollTo({left:bs[i].offsetLeft-names.clientWidth/2+bs[i].offsetWidth/2,behavior:'smooth'})};
 const go=i=>{i=clamp(i,0,sl.length-1);mark(i);clearTimeout(lock);lock=setTimeout(()=>lock=0,700);trk.scrollTo({left:i*trk.clientWidth,behavior:reduce?'auto':'smooth'})};
 names.addEventListener('click',e=>{const b=e.target.closest('button');if(b)go(+b.dataset.i)});L.onclick=()=>go(cur-1);R.onclick=()=>go(cur+1);
 trk.addEventListener('keydown',e=>{if(e.key==='ArrowRight'){e.preventDefault();go(cur+1)}if(e.key==='ArrowLeft'){e.preventDefault();go(cur-1)}});
 trk.addEventListener('scroll',()=>{if(lock)return;const i=Math.round(trk.scrollLeft/trk.clientWidth);if(i!==cur)mark(i)},{passive:true});
 addEventListener('resize',()=>trk.scrollTo({left:cur*trk.clientWidth}));mark(0)}

/* ---------- the close: the wall flies home, the logo's dot drops in as the full stop, the command unrolls ---------- */
{const sec=$('#close'),w=$('.cwall',sec),cc=$('.cc',sec),hh=$('.hh',sec),dot=$('.bigdot',hh),sub=$('.sub',sec),brew=$('.brew',sec),code=$('code',brew),gh=$('.gh',sec);
 const WP=[['globe','API','182 ms'],['branch','CI','3:12'],['agent','Claude','2'],['chart','Train','62%'],['bolt','Deploy','Live'],['mail','Inbox','3'],['check','Today','3/5'],['run','Jobs','2']];
 const cols=innerWidth<900?5:10,N=cols*rowsFor(.72,50);   // half of the outer columns run past each side, as on the hero wall
 const o=order(N,WP.length,cols);w.innerHTML=Array.from({length:N},(_,i)=>{const p=WP[o[i]];return`<div class="cbx" data-i="${o[i]}">${ic(p[0])}<span>${p[1]}</span><span>${p[2]}</span></div>`}).join('');const ps=$$('.cbx',w);
 const fit=()=>fitRows(w,ps,cols,50);fit();addEventListener('resize',fit);
 hh.setAttribute('aria-label','Get Spotter');hh.firstChild.replaceWith(...[...'Get Spotter'].map(c=>{const s=document.createElement('span');s.className='ch';s.setAttribute('aria-hidden','true');s.innerHTML=c===' '?'&nbsp;':c;return s}));
 sub.innerHTML=sub.textContent.split(' ').map(x=>`<span class="wm2"><span class="wi">${x}</span></span>`).join(' ');
 const chs=$$('.ch',hh),swi=$$('.wi',sub),sched=ps.map((_,i)=>({s:.02+seed(i+7)*.42,d:.16,dx:(seed(i)-.5)*1100,dy:180+seed(i+3)*420,rot:(seed(i+5)-.5)*120}));
 let fullW=0;
 onScroll(()=>{const r=sec.getBoundingClientRect(),q=reduce?1:clamp((innerHeight-r.top)/r.height);if(!fullW){brew.style.maxWidth='';fullW=brew.scrollWidth}
   ps.forEach((p,i)=>{if(p.hidden)return;const s=sched[i],t=clamp((q-s.s)/s.d);if(t<=0){p.style.opacity=0;return}const ex=ease(t),ey=back(t);p.style.opacity=Math.min(1,t*2.5);p.style.transform=t>=1?'':`translate(${(1-ex)*s.dx}px,${(1-ey)*s.dy}px) rotate(${(1-ex)*s.rot}deg)`});
   cc.style.setProperty('--halo',ease(win(q,.46,.72)).toFixed(3));   // the soft halo behind the words grows in with them
   chs.forEach((el,j)=>{const t=clamp((q-.5-j*.01)/.08);el.style.cssText=`opacity:${t};filter:blur(${(1-t)*8}px);transform:translateY(${(1-ease(t))*.25}em)`});
   const d=win(q,.66,.78),sq=d>=1?Math.max(0,1-(q-.78)/.03):0;dot.style.opacity=d>0?1:0;dot.classList.toggle('live',d>=1&&!sq);dot.style.transform=`translateY(${(1-bounce(d))*-4}em) scale(${1+sq*.35},${1-sq*.3})`;
   swi.forEach((el,j)=>{el.style.transform=`translateY(${(1-ease(clamp((q-.76-j*.008)/.06)))*110}%)`});
   const u=win(q,.82,.94),eu=ease(u);brew.style.opacity=Math.min(1,u*5);brew.style.maxWidth=eu>=.999?'':(44+(fullW-44)*eu)+'px';code.style.opacity=win(q,.88,.95);gh.style.opacity=win(q,.94,.99)});
 /* read every box first, then write: reading after each write forced a style pass per box on every move */
 sec.addEventListener('pointermove',e=>{const ls=ps.map(p=>{const b=p.getBoundingClientRect();return Math.max(0,1-Math.hypot(b.left+b.width/2-e.clientX,b.top+b.height/2-e.clientY)/200).toFixed(2)});ps.forEach((p,i)=>p.style.setProperty('--l',ls[i]))},{passive:true});
 sec.addEventListener('pointerleave',()=>ps.forEach(p=>p.style.setProperty('--l',0)));
 /* once every box has landed, three or four speak up at a time, as on the hero wall (not under the words in the middle) */
 let landed=false;onScroll(()=>{const r=sec.getBoundingClientRect();landed=r.top<innerHeight*.2&&r.bottom>innerHeight*.8&&(reduce||clamp((innerHeight-r.top)/r.height)>.62)});
 chatter(()=>ps,()=>landed,p=>{if(p.classList.contains('lit'))return false;const r=p.getBoundingClientRect(),cr=cc.getBoundingClientRect(),cx=r.left+r.width/2;
   return cx>innerWidth*.16&&cx<innerWidth*.84&&!(r.right>cr.left-20&&r.left<cr.right+20&&r.bottom>cr.top-10&&r.top<cr.bottom+10)});
 /* Copy sends a green wave out from the button through the wall */
 $('button',brew).addEventListener('click',()=>{if(reduce)return;const b=brew.getBoundingClientRect();ps.forEach(p=>{const pr=p.getBoundingClientRect(),dd=Math.hypot(pr.left+pr.width/2-b.left-b.width/2,pr.top+pr.height/2-b.top-b.height/2);setTimeout(()=>{p.classList.add('lit');setTimeout(()=>p.classList.remove('lit'),520)},dd*1.1)})})}

/* paging (wheel, trackpad, keys): a push has to build before the page moves on; full, the page glides the whole way to the
   next stop and the rest of that push is spent, so a flick moves one section. While you push, the page leans toward where it
   would go (a real scroll of up to 26 px, so the hand-off into the glide is seamless; ?lean=0 turns it off). Touch keeps the
   settle below. Anything that scrolls on its own (a card, the looks band sideways) keeps its own scroll. */
let pagedAt=0;
if($('#anatomy')){const NEED=80,STEP=50,LEAN=new URLSearchParams(location.search).get('lean')==='0'?0:26;
 const top=el=>el.getBoundingClientRect().top+scrollY,io=q=>q<.5?4*q*q*q:1-Math.pow(-2*q+2,3)/2;
 /* the stops: where each scroll-driven change ends (the same ranges the settle below uses), the hero, the desk's steps, the
    footer; a long stretch gets a stop every 0.85 screens, never inside a change, so nothing is skipped unread */
 const stops=()=>{const vh=innerHeight,max=document.documentElement.scrollHeight-vh,s0=top(show),an=$('#anatomy'),a0=top(an),a1=a0+an.offsetHeight,cl=$('#close'),c0=top(cl),ag=top($('#agents')),band=$('#looks .lk'),head=top($('#looks .lk-head'));
   const lk=top(band)+band.offsetHeight-head+88+16<=vh?head-88:top(band)-Math.max(0,(vh-band.offsetHeight)/2);
   const zones=[[s0,s0+1.3*vh],[s0+4.3*vh,ag],[a0-.85*vh,a0],[a1-.6*vh,lk],[Math.max(c0-vh,lk),c0+cl.offsetHeight-vh]];
   const fix=v=>Math.round(clamp(v,0,max)),p=[...new Set([...zones.map(z=>z[1]),s0,s0+2.3*vh,s0+3.3*vh,s0+4.3*vh,max].map(fix))].sort((x,y)=>x-y),out=[];
   const inZone=x=>zones.some(([z0,z1])=>x>fix(z0)+4&&x<fix(z1)-4);
   /* two stops within a quarter screen are one push's worth of nothing: keep the one that ends a change (the bottom always stays) */
   inner.clear();deskA=fix(s0+1.3*vh);deskB=fix(s0+4.3*vh);
   const ends=new Set([...zones.map(z=>fix(z[1])),max]);
   for(const v of p){const last=out.at(-1);
    if(last!=null&&v-last<vh*.25){if(ends.has(v)&&!ends.has(last))out[out.length-1]=v;else if(v===max)out.push(v);continue}
    if(last!=null)for(let x=last+vh*.85;x<v-vh*.3;x+=vh*.85)if(!inZone(x)){out.push(Math.round(x));inner.add(Math.round(x))}out.push(v)}
   return out};
 /* a move within a section (between the desk's steps, or to a reading stop inside a long section) takes a lighter push and a
    quicker glide than a move from one section to the next */
 const inner=new Set();let deskA=0,deskB=0;
 const within=(a,b)=>(a>=deskA-4&&b>=deskA-4&&a<=deskB+4&&b<=deskB+4)||inner.has(a)||inner.has(b);
 const next=(y,dir)=>{const S=stops();return dir>0?S.find(v=>v>y+4):S.findLast(v=>v<y-4)};
 let gl=0,gliding=false,base=null,acc=0,spent=false,quiet=0,lastAbs=0,low=Infinity,leanY=null,lr=0;
 const glide=to=>{const chain=gliding;cancelAnimationFrame(gl);cancelAnimationFrame(lr);lr=0;leanY=null;const from=scrollY,d=to-from;base=to;if(Math.abs(d)<2)return;gliding=true;
   const dur=reduce?0:within(from,to)?Math.min(650,Math.max(420,360+Math.abs(d)*.2)):Math.min(1200,Math.max(760,640+Math.abs(d)*.36)),t0=performance.now();
   const f=now=>{const q=dur?clamp((now-t0)/dur):1;scrollTo(0,from+d*(chain?ease(q):io(q)));pagedAt=performance.now();if(q<1)gl=requestAnimationFrame(f);else gliding=false};gl=requestAnimationFrame(f)};
 /* the lean eases toward its goal each frame */
 const leanTo=goal=>{if(!LEAN||base==null||gliding)return;const step=()=>{const y=leanY??scrollY;leanY=Math.abs(goal-y)<.5?goal:y+(goal-y)*.25;scrollTo(0,leanY);lr=leanY!==goal?requestAnimationFrame(step):0;if(!lr)leanY=null};
   cancelAnimationFrame(lr);lr=requestAnimationFrame(step)};
 const release=()=>{acc=0;spent=false;lastAbs=0;low=Infinity;if(!gliding&&base!=null)leanTo(base)};
 const ownScroll=(el,dy)=>{for(;el&&el!==document.body&&el!==document.documentElement;el=el.parentElement){const cs=getComputedStyle(el);
   if(/(auto|scroll)/.test(cs.overflowY)&&el.scrollHeight>el.clientHeight+1&&(dy>0?el.scrollTop+el.clientHeight<el.scrollHeight-1:el.scrollTop>0))return true}return false};
 addEventListener('wheel',e=>{if(e.ctrlKey||Math.abs(e.deltaX)>Math.abs(e.deltaY)||ownScroll(e.target,e.deltaY))return;
  const d=e.deltaMode===1?e.deltaY*16:e.deltaMode===2?e.deltaY*innerHeight:e.deltaY,abs=Math.abs(d);
  /* a flipped card's file scrolls itself: Safari hit-tests the turned face as the card, so ownScroll never sees the file */
  const file=[...document.querySelectorAll('.flip.back .file pre')].find(p=>{const r=p.getBoundingClientRect();return e.clientX>=r.left&&e.clientX<=r.right&&e.clientY>=r.top&&e.clientY<=r.bottom});
  e.preventDefault();if(file){file.scrollTop+=d;return}
  document.documentElement.style.scrollSnapType='none';pagedAt=performance.now();
  /* a new gesture: after a quiet gap, or a stroke that grows again after its momentum tail died down */
  /* momentum only ever falls: a stroke that rises again is a new swipe, even before the old one's tail has died */
  if(spent)low=Math.min(low,abs);const fresh=spent&&abs>=Math.max(8,low*2)&&abs>lastAbs+3;lastAbs=abs;clearTimeout(quiet);quiet=setTimeout(release,160);
  if(spent&&!fresh)return;if(spent){spent=false;acc=0;low=Infinity}
  if(!acc&&!gliding){const S=stops(),y=scrollY,k=S.reduce((b,v)=>Math.abs(v-y)<Math.abs(b-y)?v:b,S[0]);base=Math.abs(k-y)<40?k:null}
  if(acc&&Math.sign(d)!==Math.sign(acc))acc=0;   /* reversing starts over */
  const to=next(base??scrollY,Math.sign(d));if(to==null){acc=0;return}   /* nothing further this way */
  const need=within(base??scrollY,to)?STEP:NEED;acc+=d;const fill=clamp(Math.abs(acc)/need);leanTo(base==null?null:base+Math.sign(acc)*Math.pow(fill,.8)*LEAN);
  if(Math.abs(acc)>=need){spent=true;acc=0;glide(to)}},{passive:false});
 addEventListener('keydown',e=>{const t=e.target;if(e.metaKey||e.ctrlKey||e.altKey||t.closest?.('input,textarea,select,[contenteditable],.ov'))return;
  const k=e.key,dir=['ArrowDown','PageDown'].includes(k)||(k===' '&&!e.shiftKey&&!t.closest?.('button,a'))?1:['ArrowUp','PageUp'].includes(k)||(k===' '&&e.shiftKey)?-1:0;
  const end=k==='Home'?stops()[0]:k==='End'?stops().at(-1):null;if(!dir&&end==null)return;
  e.preventDefault();document.documentElement.style.scrollSnapType='none';pagedAt=performance.now();
  const to=end??next(base??scrollY,dir);if(to!=null)glide(to)})}

/* settle: a scroll that stops part-way through a scroll-driven change finishes it in the direction you were going (or backs
   out if you only nudged it), and a section top that stops near the top of the window lines up. Free scrolling elsewhere. */
if($('#anatomy')&&!reduce){let last=scrollY,t=0,held=false;
 const top=el=>el.getBoundingClientRect().top+scrollY,
  settle=()=>{if(held||performance.now()-pagedAt<1500)return;   /* paging has its own stops */const y=scrollY,vh=innerHeight,an=$('#anatomy'),a0=top(an),a1=a0+an.offsetHeight,s0=top(show),cl=$("#close"),c0=top(cl),ag=top($('#agents')),band=$('#looks .lk');
   /* the looks rest whole: heading just under the nav, band below it; a window too short for both shows the whole band instead */
   const head=top($('#looks .lk-head')),whole=top(band)+band.offsetHeight-head+88+16<=vh,lk=whole?head-88:top(band)-Math.max(0,(vh-band.offsetHeight)/2);
   const zones=[[s0,s0+1.3*vh],[s0+4.3*vh,ag],[a0-.85*vh,a0],[a1-.6*vh,lk],[Math.max(c0-vh,lk),c0+cl.offsetHeight-vh]],dir=Math.sign(y-last);let to=null;   // the ranges the scroll handlers above animate over; leaving the anatomy lands on the looks
   for(const[a,b]of zones)if(y>a+2&&y<b-2){const p=(y-a)/(b-a);to=dir>=0?(p>.2?b:a):(p<.8?a:b);break}
   if(to===null)for(const s of[ag,lk])if(Math.abs(y-s)<vh*.12){to=s;break}
   last=to??y;if(to!==null&&Math.abs(to-y)>2)scrollTo({top:to,behavior:'smooth'})},
  arm=()=>{clearTimeout(t);t=setTimeout(settle,140)};
 addEventListener('scroll',arm,{passive:true});
 for(const[on,off]of[['touchstart','touchend'],['mousedown','mouseup']]){addEventListener(on,()=>held=true,{passive:true});addEventListener(off,()=>{held=false;arm()},{passive:true})}}   // never while a finger or the scrollbar is held

/* clean addresses: links within the landing go to their spot without leaving #… in the address bar, and a link that arrives with one (/#get-spotter from the docs) lands, then the bar reads plain / */
document.addEventListener('click',e=>{const a=e.target.closest('a[href^="#"]:not(.skip),a[href="/"]');if(!a||e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
  const h=a.getAttribute('href'),t=h==='/'?null:document.getElementById(h.slice(1));if(h!=='/'&&!t)return;e.preventDefault();t?t.scrollIntoView():scrollTo(0,0);if(location.hash)history.replaceState(null,'','/')});
if(location.hash)addEventListener('load',()=>setTimeout(()=>history.replaceState(null,'',location.pathname+location.search),0));
