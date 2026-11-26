/* Spotter kit: shared builders for system.html, app.html and brand.html. Needs spotter.css. */
const $=(s,r=document)=>r.querySelector(s),$$=(s,r=document)=>[...r.querySelectorAll(s)];
/* Icons: 24 grid, 1.8 stroke, round caps. Two-tone: soft fills (class "f") sit under the strokes, like SF Symbols' hierarchical style. */
const sv=d=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d.replace(/<(\w+) f /g,'<$1 fill="currentColor" fill-opacity=".22" stroke="none" ').replace(/<(\w+) s /g,'<$1 fill="currentColor" stroke="none" ')}</svg>`;
const I={
 chart:sv('<path f d="M4 16.5l4.5-5 3.5 3 7.5-8V20H4z"/><path d="M4 4v16h16"/><path d="M4.5 16l4-4.5 3.5 3 7-7.5"/><circle s cx="19" cy="7" r="1.6"/>'),
 agent:sv('<rect f x="2.5" y="4" width="19" height="16" rx="3.5"/><rect x="2.5" y="4" width="19" height="16" rx="3.5"/><path d="M7 9.5l3 2.5-3 2.5M12.5 15H17"/>'),
 branch:sv('<circle f cx="6" cy="5.5" r="2.4"/><circle f cx="6" cy="18.5" r="2.4"/><circle f cx="18" cy="8" r="2.4"/><circle cx="6" cy="5.5" r="2.4"/><circle cx="6" cy="18.5" r="2.4"/><circle cx="18" cy="8" r="2.4"/><path d="M6 8v8M18 10.4c0 4.6-7 3.4-11 6"/>'),
 timer:sv('<circle f cx="12" cy="13.5" r="7.5"/><circle cx="12" cy="13.5" r="7.5"/><path d="M12 9.5v4l2.6 1.8M9.5 2.8h5M12 2.8V6M18.6 6.2l1.4-1.4"/>'),
 globe:sv('<circle f cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.6 2.6 3.8 5.6 3.8 9s-1.2 6.4-3.8 9M12 3c-2.6 2.6-3.8 5.6-3.8 9s1.2 6.4 3.8 9"/>'),
 chat:sv('<path f d="M12 3.5c5 0 9 3.4 9 7.7s-4 7.6-9 7.6c-1 0-2-.1-2.9-.4L4.5 20.3l1.2-3.8C4.2 15.1 3 13.2 3 11.2 3 6.9 7 3.5 12 3.5z"/><path d="M12 3.5c5 0 9 3.4 9 7.7s-4 7.6-9 7.6c-1 0-2-.1-2.9-.4L4.5 20.3l1.2-3.8C4.2 15.1 3 13.2 3 11.2 3 6.9 7 3.5 12 3.5z"/><circle s cx="8.2" cy="11.2" r="1.15"/><circle s cx="12" cy="11.2" r="1.15"/><circle s cx="15.8" cy="11.2" r="1.15"/>'),
 check:sv('<rect s x="3" y="4" width="5.5" height="5.5" rx="1.6"/><rect f x="3" y="14.5" width="5.5" height="5.5" rx="1.6"/><rect x="3" y="14.5" width="5.5" height="5.5" rx="1.6"/><path d="M11.5 6.8H21M11.5 17.2H21"/><path d="M4.4 6.8l1.1 1.1 1.8-2" style="stroke:var(--cut,var(--bg-solid))" stroke-width="1.5"/>'),
 search:sv('<circle f cx="10.5" cy="10.5" r="6.5"/><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5 20.5 20.5"/>'),
 send:sv('<path d="M12 19V5M6 11l6-6 6 6"/>'),
 gear:sv('<path f d="M10.3 2.6h3.4l.6 2.6 1.9 1.1 2.6-.8 1.7 2.9-2 1.9v2.2l2 1.9-1.7 2.9-2.6-.8-1.9 1.1-.6 2.6h-3.4l-.6-2.6-1.9-1.1-2.6.8-1.7-2.9 2-1.9v-2.2l-2-1.9 1.7-2.9 2.6.8 1.9-1.1z"/><path d="M10.3 2.6h3.4l.6 2.6 1.9 1.1 2.6-.8 1.7 2.9-2 1.9v2.2l2 1.9-1.7 2.9-2.6-.8-1.9 1.1-.6 2.6h-3.4l-.6-2.6-1.9-1.1-2.6.8-1.7-2.9 2-1.9v-2.2l-2-1.9 1.7-2.9 2.6.8 1.9-1.1z"/><circle cx="12" cy="12" r="2.8"/>'),
 list:sv('<rect f x="3" y="3.5" width="18" height="17" rx="3.5"/><rect x="3" y="3.5" width="18" height="17" rx="3.5"/><path d="M7.5 9h9M7.5 12.5h9M7.5 16h5.5"/>'),
 key:sv('<rect f x="2" y="6" width="20" height="12.5" rx="3"/><rect x="2" y="6" width="20" height="12.5" rx="3"/><path d="M6 10h.01M9.3 10h.01M12.6 10h.01M15.9 10h.01M18 10h.01M7.5 14.5h9"/>'),
 bell:sv('<path f d="M6 9a6 6 0 1 1 12 0c0 6 2.5 8 2.5 8h-17S6 15 6 9z"/><path d="M6 9a6 6 0 1 1 12 0c0 6 2.5 8 2.5 8h-17S6 15 6 9zM10 20.5a2.2 2.2 0 0 0 4 0"/>'),
 x:sv('<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>'),
 warn:sv('<path f d="M10.3 4.2a2 2 0 0 1 3.4 0l7.6 13.2a2 2 0 0 1-1.7 3H4.4a2 2 0 0 1-1.7-3z"/><path d="M10.3 4.2a2 2 0 0 1 3.4 0l7.6 13.2a2 2 0 0 1-1.7 3H4.4a2 2 0 0 1-1.7-3z"/><path d="M12 9.5v4"/><circle s cx="12" cy="16.6" r="1.1"/>'),
 off:sv('<path d="M5 12.5a7 7 0 0 1 2-4.6M10 6.2A7 7 0 0 1 19 12.5M8.5 15.5a4 4 0 0 1 7 0M3 3l18 18"/><circle s cx="12" cy="19" r="1.2"/>'),
 pause:sv('<rect s x="6.5" y="5" width="3.6" height="14" rx="1.2"/><rect s x="13.9" y="5" width="3.6" height="14" rx="1.2"/>'),
 play:sv('<path s d="M7.5 5.3v13.4a1 1 0 0 0 1.5.9l10.6-6.7a1 1 0 0 0 0-1.8L9 4.4a1 1 0 0 0-1.5.9z"/>'),
 plus:sv('<path d="M12 5v14M5 12h14"/>'),minus:sv('<path d="M5 12h14"/>'),
 refresh:sv('<path d="M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7"/>'),
 file:sv('<path f d="M14 2.8H7a2 2 0 0 0-2 2v14.4a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7.8z"/><path d="M14 2.8H7a2 2 0 0 0-2 2v14.4a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7.8zM14 2.8v5h5M9 13h6M9 16.5h4"/>'),
 ok:sv('<circle f cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="9"/><path d="M8 12.3l2.7 2.7L16 9.6"/>'),
 info:sv('<circle f cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="9"/><path d="M12 11v5.5"/><circle s cx="12" cy="7.8" r="1.15"/>'),
 lock:sv('<rect f x="4.5" y="10.5" width="15" height="10.5" rx="2.5"/><rect x="4.5" y="10.5" width="15" height="10.5" rx="2.5"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/><circle s cx="12" cy="15.7" r="1.3"/>'),
 link:sv('<path d="M10 14a4.2 4.2 0 0 0 6 0l3-3a4.2 4.2 0 0 0-6-6l-1 1M14 10a4.2 4.2 0 0 0-6 0l-3 3a4.2 4.2 0 0 0 6 6l1-1"/>'),
 grid:sv('<rect s x="3.5" y="3.5" width="7.5" height="7.5" rx="2"/><rect f x="13" y="3.5" width="7.5" height="7.5" rx="2"/><rect x="13" y="3.5" width="7.5" height="7.5" rx="2"/><rect f x="3.5" y="13" width="7.5" height="7.5" rx="2"/><rect x="3.5" y="13" width="7.5" height="7.5" rx="2"/><rect s x="13" y="13" width="7.5" height="7.5" rx="2"/>'),
 palette:sv('<path f d="M12 3a9 9 0 1 0 0 18c1.2 0 2-.8 2-2 0-1.4-1.2-1.6-1.2-2.8 0-1 .8-1.7 1.8-1.7H17a4 4 0 0 0 4-4C21 6.5 17 3 12 3z"/><path d="M12 3a9 9 0 1 0 0 18c1.2 0 2-.8 2-2 0-1.4-1.2-1.6-1.2-2.8 0-1 .8-1.7 1.8-1.7H17a4 4 0 0 0 4-4C21 6.5 17 3 12 3z"/><circle s cx="7.5" cy="11.5" r="1.3"/><circle s cx="10" cy="7.3" r="1.3"/><circle s cx="15" cy="7.6" r="1.3"/>'),
 crop:sv('<rect f x="7" y="7" width="10" height="10" rx="1"/><path d="M6 2.5V16a2 2 0 0 0 2 2h13.5M18 21.5V8a2 2 0 0 0-2-2H2.5"/>'),
 page:sv('<rect f x="2.5" y="4" width="19" height="16" rx="3"/><rect x="2.5" y="4" width="19" height="16" rx="3"/><path d="M2.5 9h19"/><circle s cx="6" cy="6.6" r=".9"/><circle s cx="8.8" cy="6.6" r=".9"/><path d="M6.5 13h7M6.5 16h4.5"/>'),
 drag:sv('<circle s cx="9" cy="6" r="1.3"/><circle s cx="15" cy="6" r="1.3"/><circle s cx="9" cy="12" r="1.3"/><circle s cx="15" cy="12" r="1.3"/><circle s cx="9" cy="18" r="1.3"/><circle s cx="15" cy="18" r="1.3"/>'),
 pen:sv('<path f d="M4 20h4L19 9l-4-4L4 16z"/><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4"/>'),
 eye:sv('<path f d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>'),
 user:sv('<circle f cx="12" cy="8" r="4"/><circle cx="12" cy="8" r="4"/><path d="M4.5 20.5a7.5 7.5 0 0 1 15 0"/>'),
 folder:sv('<path f d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/><path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>'),
 bolt:sv('<path f d="M13.5 2.5L4.5 14h7l-1 7.5 9-11.5h-7z"/><path d="M13.5 2.5L4.5 14h7l-1 7.5 9-11.5h-7z"/>'),
 code:sv('<path d="M8.5 7.5 4 12l4.5 4.5M15.5 7.5 20 12l-4.5 4.5M13.5 5l-3 14"/>'),
 counter:sv('<circle f cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/>'),
 log:sv('<rect f x="3" y="3.5" width="18" height="17" rx="3.5"/><path d="M7.5 8h9M7.5 12h9M7.5 16h5.5"/><rect x="3" y="3.5" width="18" height="17" rx="3.5"/>'),
 table:sv('<rect f x="3" y="4" width="18" height="5" rx="1"/><rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9h18M3 14.5h18M9.5 9v11"/>'),
 progress:sv('<rect x="2.5" y="8.5" width="19" height="7" rx="3.5"/><rect s x="4.5" y="10.5" width="9.5" height="3" rx="1.5"/>'),
 value:sv('<path f d="M4 17a8 8 0 1 1 16 0z"/><path d="M4 17a8 8 0 1 1 16 0"/><path d="M12 17l3.8-5.2"/><circle s cx="12" cy="17" r="1.6"/>'),
 back:sv('<path d="M15 6l-6 6 6 6"/>'),next:sv('<path d="M9 6l6 6-6 6"/>'),
 pin:sv('<path f d="M9 3.5h6l-1 6.5 3.2 3H6.8L10 10z"/><path d="M9 3.5h6l-1 6.5 3.2 3H6.8L10 10zM12 13v7.5"/>'),
 dot:sv('<circle s cx="12" cy="12" r="4"/>'),
 blank:sv('<rect x="4" y="4" width="16" height="16" rx="4.5" stroke-dasharray="3.2 2.6"/><path d="M12 8.5v7M8.5 12h7"/>'),
 mail:sv('<rect f x="2.5" y="5" width="19" height="14" rx="3"/><rect x="2.5" y="5" width="19" height="14" rx="3"/><path d="M3.5 7l8.5 6 8.5-6"/>'),
 mic:sv('<rect f x="9" y="3" width="6" height="11" rx="3"/><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/>'),
 photo:sv('<rect f x="3" y="4.5" width="18" height="15" rx="3"/><rect x="3" y="4.5" width="18" height="15" rx="3"/><circle cx="8.5" cy="9.5" r="1.6"/><path d="M3.5 17l5-5 4 4 2.5-2.5 5.5 5"/>'),
 qr:sv('<rect x="3.5" y="3.5" width="6.5" height="6.5" rx="1.2"/><rect x="14" y="3.5" width="6.5" height="6.5" rx="1.2"/><rect x="3.5" y="14" width="6.5" height="6.5" rx="1.2"/><path d="M14 14h2.5v2.5M20.5 14v6.5H17M14 20.5h.01"/>'),
 phone:sv('<rect f x="6.5" y="2.5" width="11" height="19" rx="2.5"/><rect x="6.5" y="2.5" width="11" height="19" rx="2.5"/><path d="M11 18.5h2"/>'),
 muted:sv('<path d="M6 9a6 6 0 0 1 9.6-4.8M18 9c0 6 2.5 8 2.5 8H8M10 20.5a2.2 2.2 0 0 0 4 0M3 3l18 18"/>'),
 users:sv('<circle f cx="9" cy="8" r="3.5"/><circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.6a3.5 3.5 0 0 1 0 6.8M18.5 20a6.5 6.5 0 0 0-3-5.5"/>'),
 more:sv('<circle s cx="5.5" cy="12" r="1.5"/><circle s cx="12" cy="12" r="1.5"/><circle s cx="18.5" cy="12" r="1.5"/>')};
/* system tints for symbol tiles, as in macOS System Settings */
const TINT={chart:'blue',agent:'graphite',branch:'orange',timer:'red',globe:'teal',chat:'green',check:'indigo',search:'graphite',gear:'graphite',list:'blue',key:'graphite',bell:'red',palette:'pink',crop:'pink',page:'indigo',user:'blue',code:'graphite',info:'blue',grid:'blue',bolt:'yellow',counter:'mint',log:'graphite',table:'teal',progress:'indigo',value:'blue',link:'cyan',lock:'graphite',file:'blue',folder:'blue',blank:'graphite',plus:'graphite',mail:'blue',eye:'purple',pin:'orange'};
const sym=(name,z=28,tint)=>`<span class="sym t-${tint||TINT[name]||'blue'}" style="--z:${z}px">${I[name]||''}</span>`;
const withIc=(h,ic)=>h.replace('<div class="pop-h">','<div class="pop-h">'+sym(ic,32));

/* ---------- small builders ---------- */
const figs=s=>[...s].map(c=>`<span>${c}</span>`).join('');
const fig=(v,cls='')=>`<span class="fig ${cls}" data-v="${v}">${figs(v)}</span>`;
const val=(k,v,o={})=>`<div class="val"><div><span class="k">${k}</span>${o.sub?`<span class="sub">${o.sub}</span>`:''}</div><div>${fig(v,[o.flap?'flap':'',o.size||'',o.cls||''].join(' '))}${o.u?`<span class="u">${o.u}</span>`:''}</div></div>`;
const blk=(t,meta,body,cls='')=>`<section class="blk ${cls}">${t?`<div class="blk-h"><span class="cap">${t}</span><span>${meta||''}</span></div>`:''}${body}</section>`;
const pop=o=>`<div class="pop ${o.cls||''}"${o.w?` style="width:${o.w}px"`:''}><div class="pop-h"><div><h3 class="pop-t">${o.t}</h3><p class="pop-s">${o.s}</p></div><span class="state ${o.st}">${o.word}</span></div><div class="pop-b">${o.blocks}</div><div class="pop-f">${o.foot}</div></div>`;
const TOP1=[.648,.661,.672,.684,.69,.701,.698,.712];
function chart(ys,o={}){
 const w=o.w||328,h=o.h||96,hiBetter=o.hi!==false,L=32,R=8,T=8,B=16,n=ys.length,lo=Math.min(...ys),hi=Math.max(...ys),p=(hi-lo)*.15||1,y0=lo-p,y1=hi+p;
 const f=o.fmt||(v=>v.toFixed(3).replace(/^0\./,'.'));
 /* o.xs: real x values (markers are then in x units too); otherwise x is the index */
 const X=o.xs||ys.map((_,i)=>i),x0=X[0],x1=X[n-1],px=x=>L+(x-x0)/((x1-x0)||1)*(w-L-R);
 const sx=i=>px(X[i]),sy=v=>T+(1-(v-y0)/(y1-y0))*(h-T-B),P=ys.map((v,i)=>[sx(i).toFixed(1),sy(v).toFixed(1)]);
 const bi=ys.indexOf(hiBetter?hi:lo),li=n-1;let g=`<svg class="chart" viewBox="0 0 ${w} ${h}" role="img" aria-label="${o.label||'Chart'}, from ${f(ys[0])} to ${f(ys[li])}">`;
 for(const v of[hi,lo])g+=`<line class="grid" x1="${L}" x2="${w-R}" y1="${sy(v).toFixed(1)}" y2="${sy(v).toFixed(1)}"/><text class="ax" x="${L-6}" y="${(sy(v)+3.5).toFixed(1)}" text-anchor="end">${f(v)}</text>`;
 for(const m of o.markers||[])g+=`<line class="mk" x1="${px(m).toFixed(1)}" x2="${px(m).toFixed(1)}" y1="${T}" y2="${h-B}"/>`;
 g+=`<path class="area" d="M${P.map(q=>q.join(' ')).join(' L')} L${sx(li).toFixed(1)} ${h-B} L${L} ${h-B}Z"/><polyline class="line" points="${P.map(q=>q.join(',')).join(' ')}"/>`;
 if(bi!==li)g+=`<circle class="mark-best" cx="${P[bi][0]}" cy="${P[bi][1]}" r="3.5"/>`;
 g+=`<circle class="mark-${bi===li?'best':'now'}" cx="${P[li][0]}" cy="${P[li][1]}" r="4"/>`;
 return g+`<text class="ax" x="${L}" y="${h-3}">${o.x0||'eval 1'}</text><text class="ax" x="${w-R}" y="${h-3}" text-anchor="end">${o.x1||'eval '+n}</text></svg>`}
/* field cards (connect a source, the demo's field picker): a tiny trend line, and the value drawn by kind */
const spark=ys=>{const w=72,h=22,lo=Math.min(...ys),mx=Math.max(...ys),r=(mx-lo)||1,P=ys.map((v,i)=>[(i/((ys.length-1)||1)*(w-3)).toFixed(1),(h-3-(v-lo)/r*(h-6)).toFixed(1)]);
 return`<svg class="spark" viewBox="0 0 ${w} ${h}" aria-hidden="true"><polyline points="${P.map(p=>p.join(',')).join(' ')}"/><circle cx="${P.at(-1)[0]}" cy="${P.at(-1)[1]}" r="2"/></svg>`};
const KIND={value:['value','Value'],progress:['progress','Progress'],chart:['chart','Chart'],status:['ok','Status'],log:['log','Log'],table:['table','Table']};
const fvis=f=>f.pct!=null?`<span class="fc-v col"><span class="fc-fig">${f.v}</span>${track(f.pct)}</span>`
 :f.lines?`<span class="fc-v col"><span class="fc-log">${f.lines.map(l=>`<code>${l}</code>`).join('')}</span></span>`
 :f.pill?`<span class="fc-v"><span class="pill ${f.pill}">${f.v}</span></span>`
 :`<span class="fc-v"><span class="fc-fig ${f.cls||''}">${f.v}${f.unit?`<small>${f.unit}</small>`:''}</span>${f.spark?.length>1?spark(f.spark):''}</span>`;
const track=(pct,ticks=[])=>`<div class="track" role="progressbar" aria-valuenow="${pct}" aria-valuemin="0" aria-valuemax="100"><i style="width:${pct}%"></i>${ticks.map(t=>`<b style="left:${t}%"></b>`).join('')}</div>`;

/* ---------- popovers ---------- */
const train=(flap,full=true)=>pop({t:'Reranker fine-tune',s:'Epoch 2 of 3 · step 4,120 of 6,000',st:'live',word:'Live',
 blocks:blk(null,'',val('Top-1','0.712',{sub:'Best so far · baseline 0.648',cls:'is-best',flap})+val('MRR','0.784',{sub:'Up 0.009 since the last eval',cls:'is-good',flap})+val('Loss','0.318',{sub:'Down 0.012 in 10 min',flap})+(full?val('Speed','41.2',{u:'groups/s',flap,size:'sm'}):''))
  +blk('Progress','68%',track(68,[33.3,66.6])+`<div class="meta"><span>ETA <b>38 min</b></span><span>Step <b>4,120</b> of 6,000</span><span>2 checkpoints</span></div>`)
  +blk('Top-1 by eval','8 evals',chart(TOP1,{label:'Top-1 by eval'}))
  +(full?blk('Log','last 3 lines',`<ul class="log"><li><time>21:52</time><span>eval 8 top1=0.712 mrr=0.784</span></li><li><time>21:52</time><span>saved checkpoint best.pt</span></li><li><time>21:54</time><span>step 4120 loss=0.318</span></li></ul>`):''),
 foot:`<button class="btn" type="button">Open run</button><button class="btn ghost" type="button">Edit</button><span class="pop-meta">Updated 2 s ago</span>`});
/* sessions block: Claude Code (or any agent) sessions. Data comes from Claude Code hooks and ~/.claude session files. */
const SESS={
 need:[{k:'api',branch:'fix/auth-retry',model:'Sonnet',wait:'1m',tool:'Bash',ask:'Wants to run a command',cmd:'npm test -- --watch=false'}],
 work:[{k:'spotter',branch:'main',model:'Opus',time:'4m',act:['pen','Editing web/system.html'],tasks:[3,5],ctx:62,add:128,del:14,
   say:'Moved the shared builders into kit.js and added the sessions block. Next: screenshots in light and dark.',
   todo:[['Move builders to kit.js',1],['Add icon set picker',1],['Redesign the Claude Code popover',1],['Screenshot light and dark',2],['Update DESIGN.md',0]],
   files:[['web/kit.js','+96','−31'],['web/spotter.css','+24','−2'],['web/system.html','+8','−6']]},
  {k:'research',branch:'notes',model:'Opus',time:'11m',act:['agent','3 subagents searching the web'],tasks:[1,4],ctx:84,add:0,del:0}],
 recent:[{k:'docs',st:'done',time:'12m ago',what:'Updated README.md',add:42,del:8},{k:'infra',st:'fail',time:'20m ago',what:'Tests failed: 2 of 48',add:17,del:3}]};
const tag=(t,ic)=>`<span class="tag">${ic?I[ic]:''}${t}</span>`;
const meter=(p,label)=>`<span class="meter${p>=80?' hi':''}" title="${label} ${p}%"><i><b style="width:${p}%"></b></i>${label} ${p}%</span>`;
const diff=(a,d)=>a||d?`<span class="diff"><span class="add">+${a}</span> <span class="del">−${d}</span></span>`:'';
function sessNeed(s){return`<div class="sess-need" data-sess="${s.k}"><div class="sess-l1"><span class="sess-st need"></span><b>${s.k}</b>${tag(s.branch,'branch')}${tag(s.model)}<time>waiting ${s.wait}</time></div>
 <div class="sess-ask">${I.agent}${s.ask}</div><div class="code">${s.cmd}</div>
 <div class="acts"><button class="btn ghost" type="button" data-ans="deny">Deny</button><span style="flex:1"></span><button class="btn" type="button" data-ans="always">Always allow</button><button class="btn pri" type="button" data-ans="allow">Allow</button></div></div>`}
function sessRow(s,open){return`<div class="sess${open?' open':''}" data-sess="${s.k}" role="button" tabindex="0" aria-expanded="${!!open}">
 <span class="sess-st work"></span><div class="sess-main"><div class="sess-l1"><b>${s.k}</b>${tag(s.branch,'branch')}${tag(s.model)}<time>${s.time}</time></div>
 <div class="sess-l2">${I[s.act[0]]}<span>${s.act[1]}</span></div>
 <div class="sess-l3">${s.tasks[1]?`<span class="meter task"><i><b style="width:${s.tasks[0]/s.tasks[1]*100}%"></b></i>${s.tasks[0]} of ${s.tasks[1]} tasks</span>`:''}${s.ctx!=null?meter(s.ctx,'context'):''}${diff(s.add,s.del)}</div>
 ${s.todo?`<div class="sess-more"><p class="say">${s.say}</p><ul class="todo">${s.todo.map(([t,d])=>`<li class="${['','done','now'][d]}">${d===1?I.ok:d===2?'<span class="sess-st work"></span>':'<span class="ring"></span>'}${t}</li>`).join('')}</ul>
  <div class="files">${s.files.map(([f,a,d])=>`<span>${I.file}<code>${f}</code><span class="diff"><span class="add">${a}</span> <span class="del">${d}</span></span></span>`).join('')}</div>
  <div class="acts">${'<button class="btn" type="button">Open in terminal</button><button class="btn ghost" type="button">Show diff</button>'}</div></div>`:''}</div></div>`}
const sessRecent=s=>`<div class="sess sess-sm" data-sess="${s.k}"><span class="sess-st ${s.st}"></span><div class="sess-main"><div class="sess-l1"><b>${s.k}</b><span class="sess-what ${s.st==='fail'?'is-bad':''}">${s.what}</span>${diff(s.add,s.del)}<time>${s.time}</time></div></div></div>`;
const sessions=(o={})=>(o.need!==false?blk(`Needs you <span class="cnt">${SESS.need.length}</span>`,'',SESS.need.map(sessNeed).join('')):'')
 +blk(`Working <span class="cnt">${SESS.work.length}</span>`,'',SESS.work.map((s,i)=>sessRow(s,o.open!==false&&i===0)).join(''))
 +(o.recent!==false?blk('Recent','',SESS.recent.map(sessRecent).join('')):'');
const claude=()=>pop({t:'Claude Code',s:'4 sessions · 1 needs you · $3.42 today',st:'warn',word:'Needs you',w:440,blocks:sessions(),
 foot:`<button class="btn" type="button">Open terminal</button><button class="btn ghost" type="button">New session</button><span class="pop-meta">1.2M tokens today</span>`});
/* expand a session row; answer a permission request */
document.addEventListener('click',e=>{const a=e.target.closest('.sess-need [data-ans]');
 if(a){const n=a.closest('.sess-need'),k=n.dataset.sess,t={allow:['good','ok',`Allowed. <b>${k}</b> is running the command.`],always:['good','ok',`Always allowed for <b>${k}</b> in this project.`],deny:['','x',`Denied. <b>${k}</b> was told not to run it.`]}[a.dataset.ans];
  n.outerHTML=`<div class="notice ${t[0]}" style="margin:0">${I[t[1]]}<div>${t[2]}</div></div>`;return}
 const r=e.target.closest('.sess[aria-expanded]');if(r&&!e.target.closest('.sess-more .btn')){const o=!r.classList.contains('open');r.classList.toggle('open',o);r.setAttribute('aria-expanded',o)}});
document.addEventListener('keydown',e=>{const r=e.target.closest?.('.sess[aria-expanded],.wa-chat[role=button]');if(r&&(e.key==='Enter'||e.key===' ')&&e.target===r){e.preventDefault();r.click()}});
/* WhatsApp, as a webapp block can really see it. The badge comes from the page title "(3) WhatsApp" (unread chats).
   Previews come from the notifications WhatsApp Web raises itself: only with previews on, never for muted chats.
   Profile photos come with those notifications too (their icon); people who hide theirs get WhatsApp's default avatar.
   Spotter never sends messages or marks chats read; Reply opens the real WhatsApp window on that chat. */
/* sample profile photos, standing in for the notification icons */
const waPic=(bg,shirt,skin,hair)=>'data:image/svg+xml,'+encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect width="48" height="48" fill="${bg}"/><path d="M7 48c1.6-9.5 8-14.5 17-14.5S39.4 38.5 41 48z" fill="${shirt}"/><rect x="20.5" y="26" width="7" height="9" rx="3" fill="${skin}"/><circle cx="24" cy="20.5" r="8.5" fill="${skin}"/><path d="M15.2 21c-.6-7.4 3.6-11.5 8.8-11.5s9.4 4.1 8.8 11.5c-1.1-3.6-4.2-5.6-8.8-5.6s-7.7 2-8.8 5.6z" fill="${hair}"/></svg>`);
const WA_PICS={Priya:waPic('#cfe0e8','#3f6e9e','#c48f6c','#2a1f1b'),Mum:waPic('#efe3cf','#8c4a5b','#d6a684','#8a8784')};
const WA=[{n:'Priya',pic:WA_PICS.Priya,t:'21:54',c:2,lines:[['','Are we still on for 6?','','','21:53'],['','I can bring the notes','','','21:54']]},
 {n:'Dev team',grp:1,t:'21:40',c:3,lines:[['Arjun','Build passed on main','','','21:31'],['Meera','','photo','Photo','21:36'],['Arjun','Deploying at 10','','','21:40']]},
 {n:'Mum',pic:WA_PICS.Mum,t:'21:12',c:1,lines:[['','','mic','Voice message, 0:14','21:12']]}];
/* WhatsApp's own default avatars, for chats without a photo */
const WA_ONE='<svg viewBox="0 0 48 48" fill="currentColor" aria-hidden="true"><circle cx="24" cy="19" r="8.2"/><path d="M8.5 44c1.4-8.2 7.6-12.6 15.5-12.6S38.1 35.8 39.5 44z"/></svg>';
const WA_GRP='<svg viewBox="0 0 48 48" fill="currentColor" aria-hidden="true"><circle cx="31" cy="18" r="5.5" opacity=".7"/><path d="M27.5 30.4c1.1-.3 2.3-.4 3.5-.4 6 0 10.4 3 11.4 8.8H33c-1-3.5-2.8-6.3-5.5-8.4z" opacity=".7"/><circle cx="19" cy="20" r="6.5"/><path d="M6 42c1-6.6 6-10 13-10s12 3.4 13 10z"/></svg>';
const waAv=x=>`<span class="wa-av${x.pic?'':' none'}">${x.pic?`<img src="${x.pic}" alt="">`:x.grp?WA_GRP:WA_ONE}</span>`;
const waPrev=([who,txt,ic,label])=>`${who?`${who}: `:''}${ic?`${I[ic]}${label}`:txt}`;
/* one chat in the list, like WhatsApp Web: photo, name, time (green when unread), last line, unread count */
const waRow=(x,i)=>`<li class="wa-chat${x.c?' unread':''}"${x.grp?' data-grp':''}${i!=null?` data-chat="${i}" role="button" tabindex="0" aria-label="${x.n}${x.c?`, ${x.c} unread`:''}"`:''}>${waAv(x)}<span class="wa-main"><span class="wa-l1"><b>${x.n}</b><time>${x.t}</time></span><span class="wa-l2"><span class="txt">${waPrev(x.lines.at(-1))}</span>${x.c?`<span class="unread">${x.c}</span>`:''}</span></span></li>`;
const waList=(L,click,show='all',cls='')=>`<ul class="wa-list ${cls}" data-show="${show}">${L.map((x,i)=>waRow(x,click?i:null)).join('')}</ul>`;
const waTabs=(on='all')=>`<div class="wa-tabs" role="group" aria-label="Show chats">${[['all','All'],['unread','Unread'],['groups','Groups']].map(([k,t])=>`<button type="button" data-watab="${k}" aria-pressed="${k===on}">${t}</button>`).join('')}</div>`;
/* a chat opened in the popover: its last few lines as bubbles on the chat wallpaper. No composer: Spotter never sends */
const WA_COLS=['#c2477f','#2f7ed8','#c4622d','#1c9a72','#8a5cd6'];
const waThread=x=>{const col=n=>WA_COLS[[...n].reduce((a,c)=>a+c.charCodeAt(0),0)%WA_COLS.length];
 return`<div class="wa-thread"><div class="wa-th"><button class="ib" type="button" data-wa-back aria-label="Back to chats">${I.back}</button>${waAv(x)}<span><b>${x.n}</b><small>${x.grp?'Group · ':''}Last ${x.lines.length} from notifications</small></span></div>
 <div class="wa-wall">${x.lines.map(([who,txt,ic,label,t],i)=>{const first=!i||x.lines[i-1][0]!==who;return`<div class="wa-bub${first?' tail':''}">${x.grp&&who&&first?`<b style="color:${col(who)}">${who}</b>`:''}<span>${ic?`${I[ic]}${label}`:txt}</span><time>${t||x.t}</time></div>`}).join('')}</div>
 <div class="wa-reply"><button class="btn pri" type="button" data-wa-open>Reply in WhatsApp</button><span>Opens this chat in the WhatsApp window</span></div></div>`};
/* static pages: open a chat, go back, filter. The demo handles these itself on live data */
document.addEventListener('click',e=>{const t=e.target.closest('[data-watab]');if(t){const b=t.closest('.blk');$$('[data-watab]',b).forEach(x=>x.setAttribute('aria-pressed',x===t));const l=$('.wa-list',b);if(l)l.dataset.show=t.dataset.watab;return}
 const c=e.target.closest('.wa-chat[data-chat]'),bk=e.target.closest('[data-wa-back]'),b=(c||bk)?.closest('.blk');if(!b)return;
 if(c){b._list=b.innerHTML;b.innerHTML=waThread(WA[+c.dataset.chat]);$('[data-wa-back]',b).focus()}else if(b._list){b.innerHTML=b._list;b._list=null}});
const waSrc=`<p class="wa-src">${I.info}<span>Previews and photos come from WhatsApp’s own notifications, so muted chats and chats without previews only show in WhatsApp.</span></p>`;
const chats=()=>pop({t:'WhatsApp',s:'3 unread chats · linked device',st:'run',word:'3 unread',w:400,
 blocks:blk('Since you last looked','6 messages',waTabs()+waList(WA,true))+waSrc,
 foot:`<button class="btn pri" type="button">Open WhatsApp</button><button class="btn ghost" type="button" title="Clears this list in Spotter. WhatsApp still shows the chats as unread.">Clear list</button><span class="pop-meta">Synced 21:54</span>`});
/* the webapp block's other states, as bodies (the demo's live block uses these) and as whole popovers */
const waLinkBody=()=>`<div class="wa-link"><div class="qr">${I.qr}<small>WhatsApp shows its QR code here</small></div><ol><li>Open WhatsApp on your phone</li><li>Go to <b>Settings › Linked devices</b></li><li>Tap <b>Link a device</b> and scan the code</li></ol><p class="muted">Spotter becomes a linked device, like WhatsApp Web. Messages stay in WhatsApp; Spotter keeps only the last few previews, in memory.</p></div>`;
const waNoPrevBody=(n=3)=>blk(null,'',`<div class="val"><div><span class="k">Unread chats</span><span class="sub">From the WhatsApp tab title</span></div>${fig(String(n),'hero')}</div>`)+`<div class="notice">${I.info}<div><b>Previews are off in WhatsApp.</b> Spotter can count unread chats but not show who wrote. Turn on <b>Settings › Notifications › Show previews</b> in WhatsApp.</div></div>`;
const waOutBody=(last=WA[0])=>`<div class="notice warn">${I.phone}<div><b>WhatsApp logged this Mac out.</b> Linked devices are signed out after the phone has been offline for about 14 days, or when the device is removed on the phone.<div class="acts"><button class="btn pri" type="button">Link again</button></div></div></div>`+(last?blk('Before logout','',waList([last],false,'all','is-dim')):'');
const waLink=()=>pop({t:'WhatsApp',s:'Not linked yet',st:'idle',word:'Not linked',w:400,blocks:waLinkBody(),
 foot:`<button class="btn" type="button">Link with phone number instead</button>`});
const waNoPrev=()=>pop({t:'WhatsApp',s:'Linked device',st:'run',word:'3 unread',w:400,blocks:waNoPrevBody(3),
 foot:`<button class="btn pri" type="button">Open WhatsApp</button>`});
const waOut=()=>pop({t:'WhatsApp',s:'Linked device',st:'bad',word:'Logged out',w:400,blocks:waOutBody(),
 foot:`<span class="pop-meta" style="margin-left:0">Last synced Mon 18:20</span>`});
const daily=()=>pop({t:'Today',s:'Wednesday 25 November',st:'idle',word:'2 of 4 done',
 blocks:blk('Focus timer','Session 3 of 4',`<div class="val" style="padding-block:2px"><span class="k">Writing</span>${fig('24:13','hero is-run')}</div><div style="display:flex;gap:6px;padding:4px 8px 0"><button class="btn pri" type="button">Pause</button><button class="btn ghost" type="button">Reset</button></div>`)
  +blk('Checklist','2 of 4',[['Stand-up notes','9:30',1],['Reply to recruiter','',1],['Update resume','',0],['Gym','18:00',0]].map(([t,m,d])=>`<label class="check${d?' done':''}"><input type="checkbox"${d?' checked':''}><span>${t}</span><small>${m}</small></label>`).join(''))
  +blk('Links','',`<ul class="links">${[['G','GitHub status','All normal'],['C','Calendar','3 events'],['R','Resume.pdf','Edited Mon']].map(([f,t,h])=>`<li><a href="#popover"><span class="fav">${f}</span>${t}<span class="h">${h}</span></a></li>`).join('')}</ul>`),
 foot:`<button class="btn ghost" type="button">Edit</button><span class="pop-meta">Local</span>`});

const SPOT=[['Reranker fine-tune','Top-1 0.712 · 38 min left','live','Live','chart'],['Claude Code','api wants to run npm test','warn','Needs you','agent'],['WhatsApp','3 unread','run','3 new','chat'],['CI pipeline','Failed on main, 20 min ago','bad','Failed','branch'],['GitHub status','All systems normal','live','OK','globe'],['Focus timer','24:13 left','run','Running','timer'],['Today','2 of 4 done','idle','Idle','check']];

const replay=(el,cls)=>{el.classList.remove(cls);void el.offsetWidth;el.classList.add(cls)};
const opt=(list,cur)=>list.map(([v,t])=>`<option value="${v}"${v===cur?' selected':''}>${t}</option>`).join('');
const tg=(on,label)=>`<button type="button" class="toggle" role="switch" aria-checked="${on}" aria-label="${label}"></button>`;
const row=(t,s,ctl)=>`<div class="row"><div>${t}${s?`<small>${s}</small>`:''}</div>${ctl}</div>`;
const rec=(v,label)=>`<button type="button" class="field rec" aria-label="Shortcut for ${label}: ${v}">${v}</button>`;
const KEYN=e=>e.code.startsWith('Key')?e.code.slice(3):e.code.startsWith('Digit')?e.code.slice(5):e.code==='Space'?'Space':e.key.length===1?e.key.toUpperCase():e.key;

/* bar call: hop and tint a bar item; optionally peek a short label for ~2.2 s and bump its badge */
function callBar(bi,{tone='warn',hop=true,peek='',badge}={}){if(!bi)return;
 bi.classList.remove('call','call-warn','call-bad','call-good','call-run');void bi.offsetWidth;
 bi.classList.add('call','call-'+tone);if(!hop)bi.style.animation='none';
 clearTimeout(bi._ct);bi._ct=setTimeout(()=>{bi.classList.remove('call','call-'+tone);bi.style.animation=''},1600);
 if(badge!=null){const b=bi.querySelector('.badge');if(b){b.textContent=badge;b.classList.remove('bump');void b.offsetWidth;b.classList.add('bump')}}
 if(peek){let p=bi.querySelector('.peek');if(!p){p=document.createElement('span');p.className='peek';bi.append(p)}p.textContent=peek;
  requestAnimationFrame(()=>bi.classList.add('peeking'));clearTimeout(bi._pt);bi._pt=setTimeout(()=>bi.classList.remove('peeking'),2200)}}
/* the calls the demos replay: which item, how, and the peek text */
const CALLS=[['Loss above 2','train',{tone:'warn',peek:'Loss 2.41'}],['Claude needs you','claude',{tone:'warn',peek:'Needs you'}],['New WhatsApp message','wa',{tone:'run',peek:'Priya',badge:4}],['Build failed','ci',{tone:'bad',peek:'Failed'}],['New best','train',{tone:'good',hop:false,peek:'Best 0.721'}]];

/* ---------- page chrome shared by the three pages ---------- */
const PAGES=[['system.html','Components'],['app.html','App screens'],['brand.html','Brand'],['directions.html','Directions']];
function pageBar(sections){const here=location.pathname.split('/').pop()||'system.html';
 $('#pagebar').innerHTML=`<h1>Spotter</h1><nav class="pages" aria-label="Pages">${PAGES.map(([h,t])=>`<a href="${h}"${h===here?' aria-current="page"':''}>${t}</a>`).join('')}</nav>
 <nav class="secs" aria-label="Sections">${sections.map(([id,t])=>`<a href="#${id}">${t}</a>`).join('')}</nav>
 <div class="tools"><div class="seg" role="group" aria-label="Appearance" id="appear">${['light','dark','auto'].map(a=>`<button type="button" data-a="${a}">${a[0].toUpperCase()+a.slice(1)}</button>`).join('')}</div>
 <label>Reduce motion <button type="button" class="toggle" role="switch" aria-checked="false" id="rm" aria-label="Reduce motion"></button></label></div>`;
 $('#appear').onclick=e=>{const b=e.target.closest('button');if(b)setAppear(b.dataset.a)};
 $('#rm').onclick=()=>setMotion($('#rm').getAttribute('aria-checked')!=='true');
 const Q=new URLSearchParams(location.search);setAppear(Q.get('appearance')||'auto');setMotion(Q.get('motion')==='reduce')}
function setAppear(a){document.body.dataset.appearance=a;$$('#appear button').forEach(b=>b.setAttribute('aria-pressed',b.dataset.a===a));$$('.set-appear').forEach(s=>s.value=a);window.onAppear?.()}
function setMotion(on){if(on)document.body.dataset.motion='reduce';else delete document.body.dataset.motion;$('#rm')?.setAttribute('aria-checked',on)}
matchMedia('(prefers-color-scheme: dark)').addEventListener('change',()=>window.onAppear?.());
document.addEventListener('click',e=>{const t=e.target.closest('.toggle');if(t&&t.id!=='rm'&&!t.disabled)t.setAttribute('aria-checked',t.getAttribute('aria-checked')!=='true')});
document.addEventListener('change',e=>{const c=e.target.closest('.check');if(c)c.classList.toggle('done',e.target.checked);if(e.target.matches('.set-appear'))setAppear(e.target.value)});
/* key recorder: click a .rec, press a shortcut. Esc cancels, Delete clears. */
let recording=null;
document.addEventListener('click',e=>{const r=e.target.closest('.rec');if(!r||recording)return;recording=r;r.dataset.was=r.textContent;r.classList.add('listening');r.textContent='Type shortcut'});
document.addEventListener('keydown',e=>{if(!recording)return;e.preventDefault();e.stopPropagation();const r=recording;
 if(['Shift','Control','Alt','Meta'].includes(e.key))return;
 if(e.key==='Escape')r.textContent=r.dataset.was;
 else if(e.key==='Backspace'||e.key==='Delete')r.textContent='Not set';
 else if(!(e.ctrlKey||e.altKey||e.metaKey)){r.textContent='Add ⌘, ⌥ or ⌃';setTimeout(()=>{if(recording!==r)r.textContent=r.dataset.was},1200)}
 else r.textContent=(e.ctrlKey?'⌃':'')+(e.altKey?'⌥':'')+(e.shiftKey?'⇧':'')+(e.metaKey?'⌘':'')+KEYN(e);
 r.classList.remove('listening');recording=null},true);

/* ---------- logo options. brand.html saves the pick in localStorage("spotter-logo"); every page uses it ---------- */
const g24=(d,sw=2)=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const DOT=(x,y,r)=>`<circle cx="${x}" cy="${y}" r="${r}" fill="currentColor" stroke="none"/>`;
const LOGOS={
 lens:{name:'Sightline',idea:'A lens with the pupil turned to the corner: watching what you are not looking at.',bg:['#3a7bff','#1c3fd1'],d:`<circle cx="12" cy="12" r="8.5"/>${DOT(14.6,9.4,2.7)}`},
 board:{name:'Pit board',idea:'The board a crew holds over the wall to tell the driver one thing, at a glance.',bg:['#ff5147','#c8102e'],d:`<rect x="3.5" y="4" width="17" height="11" rx="2.2"/><path d="M7.5 9.5h6"/>${DOT(16.5,9.5,1.5)}<path d="M12 15v5.5"/>`},
 call:{name:'The call',idea:'A spotter talks in the driver’s ear. A point that speaks up when it matters.',bg:['#ff9f1a','#e8590c'],d:`${DOT(6.5,12,2.6)}<path d="M11.5 7.5a6.4 6.4 0 0 1 0 9M15.5 4.5a11 11 0 0 1 0 15"/>`},
 apex:{name:'Apex',idea:'The inside of a corner, the one point a spotter watches hardest.',bg:['#2fbf71','#0b7a43'],d:`<path d="M4 20.5V14a10 10 0 0 1 10-10h6.5"/>${DOT(10.5,10.5,2.5)}`},
 glance:{name:'Glance',idea:'The product itself: one small pill in the menu bar with a signal in it.',bg:['#5e5ce6','#3634a3'],d:`<rect x="2.5" y="7.5" width="19" height="9" rx="4.5"/>${DOT(7.3,12,1.9)}<path d="M11.5 12h6"/>`},
 bino:{name:'Binoculars',idea:'The spotter’s actual tool, drawn as two plain lenses.',bg:['#4b5563','#1f2937'],d:`<circle cx="7" cy="15" r="4.2"/><circle cx="17" cy="15" r="4.2"/><path d="M10.8 13.3h2.4M4.2 11.5 6.5 5h3l1 6M19.8 11.5 17.5 5h-3l-1 6"/>`},
 mark:{name:'Spot mark',idea:'A crosshair with a centre point: something pinned and kept in view.',bg:['#1c1c1e','#000000'],fg:'#ffd60a',d:`<circle cx="12" cy="12" r="7.5"/><path d="M12 1.8v3.4M12 18.8v3.4M1.8 12h3.4M18.8 12h3.4"/>${DOT(12,12,2)}`},
 s:{name:'Track S',idea:'The letter S drawn as a racing line, with the car as the dot.',bg:['#bf5af2','#7d2ae8'],d:`<path d="M17.5 6.2C15.6 4 8 3.6 8 8.2c0 4.6 9 3.4 9 8 0 4.5-7.2 4.4-9.6 2.2"/>${DOT(17.5,6.2,2)}`}};
let LOGO_ID='s';  /* Track S, picked by the user */try{const v=localStorage.getItem('spotter-logo');if(LOGOS[v])LOGO_ID=v}catch{}
const logoGlyph=(id=LOGO_ID)=>g24(LOGOS[id].d);
/* macOS app icon: rounded square, gradient, white glyph */
const appIcon=(id=LOGO_ID,size=64)=>{const L=LOGOS[id];return`<span class="appicon" style="--s:${size}px;--a:${L.bg[0]};--b:${L.bg[1]};color:${L.fg||'#fff'}">${g24(L.d,2.1)}</span>`};
I.logo=logoGlyph();

/* ---------- UI options picked on app.html: icon set, icon box, corners. Saved in localStorage("spotter-ui") ---------- */
const ICON_KEYS="chart agent branch timer globe chat check search gear list key bell palette crop page user code info grid bolt counter log table progress value link lock file folder blank plus mail eye pin warn ok x pen refresh pause play drag off send minus back next more".split(' ');
const ICONSETS={
 tabler:{name:'Tabler',by:'Bundled with Spotter (@tabler/icons 3.24, MIT)',bundled:true,styles:[['1.5','Light'],['1.8','Regular'],['2.2','Bold']],stroke:true,url:(n)=>`https://cdn.jsdelivr.net/npm/@tabler/icons@3.24.0/icons/outline/${n}.svg`,
  names:"chart-line terminal-2 git-branch stopwatch world message-circle list-check search settings list keyboard bell palette crop app-window user code info-circle layout-grid bolt circle-plus align-left table progress gauge link lock file-text folder square-dashed plus mail eye pin alert-triangle circle-check x pencil refresh player-pause player-play grip-vertical wifi-off arrow-up minus chevron-left chevron-right dots"},
 spotter:{name:'Spotter',by:'Drawn for Spotter, two-tone',styles:[['duo','Two-tone']]},
 lucide:{name:'Lucide',by:'lucide-static 0.460, ISC',styles:[['1.5','Light'],['1.8','Regular'],['2.2','Bold']],stroke:true,url:(n)=>`https://cdn.jsdelivr.net/npm/lucide-static@0.460.0/icons/${n}.svg`,
  names:"chart-line square-terminal git-branch timer globe message-circle list-checks search settings list keyboard bell palette crop app-window user code info layout-grid zap circle-plus scroll-text table hourglass gauge link lock file-text folder square-dashed plus mail eye pin triangle-alert circle-check x pencil refresh-cw pause play grip-vertical wifi-off arrow-up minus chevron-left chevron-right ellipsis"},
 phosphor:{name:'Phosphor',by:'@phosphor-icons/core 2.1, MIT',styles:[['regular','Regular'],['duotone','Duotone'],['fill','Fill'],['bold','Bold']],url:(n,s)=>`https://cdn.jsdelivr.net/npm/@phosphor-icons/core@2.1.1/assets/${s}/${n}${s==='regular'?'':'-'+s}.svg`,
  names:"chart-line terminal-window git-branch timer globe chat-circle-dots list-checks magnifying-glass gear-six list-dashes keyboard bell palette crop browser user code info squares-four lightning plus-circle scroll table hourglass gauge link lock file-text folder selection plus envelope eye push-pin warning check-circle x pencil-simple arrow-clockwise pause play dots-six-vertical wifi-slash arrow-up minus caret-left caret-right dots-three"},
 material:{name:'Material Symbols',by:'Rounded, @material-symbols/svg-400 0.24, Apache 2.0',styles:[['outline','Outline'],['fill','Filled']],url:(n,s)=>`https://cdn.jsdelivr.net/npm/@material-symbols/svg-400@0.24.0/rounded/${n}${s==='fill'?'-fill':''}.svg`,
  names:"monitoring terminal fork_right timer language chat checklist search settings list keyboard notifications palette crop web person code info grid_view bolt add_circle receipt_long table hourglass speed link lock description folder check_box_outline_blank add mail visibility keep warning check_circle close edit refresh pause play_arrow drag_indicator wifi_off arrow_upward remove chevron_left chevron_right more_horiz"}};
/* ?box=tint&corners=round in the URL previews a variant without saving it */
/* picked by the user: Tabler regular, continuous corners. Box style: hairline until they pick one */
const UI_DEF={v:2,set:'tabler',style:'1.8',box:'hairline',corners:'continuous'};
let UI={...UI_DEF};try{const s=JSON.parse(localStorage.getItem('spotter-ui')||'{}');Object.assign(UI,s);
 /* v2: the user chose hairline boxes; move older saved picks onto it once */
 if(s.v!==2){UI.box='hairline';UI.v=2;localStorage.setItem('spotter-ui',JSON.stringify(UI))}}catch{}
{const q=new URLSearchParams(location.search);for(const x of['box','corners'])if(q.get(x))UI[x]=q.get(x)}
const SPOTTER_ICONS={...I};
/* library SVGs are third-party files: parse them, keep only the drawing, never scripts or handlers */
function cleanSvg(txt,set,style){const doc=new DOMParser().parseFromString(txt,'image/svg+xml'),svg=doc.querySelector('svg');if(!svg)return'';
 svg.querySelectorAll('script,foreignObject,style').forEach(n=>n.remove());
 svg.querySelectorAll('*').forEach(n=>[...n.attributes].forEach(a=>{if(/^on/i.test(a.name)||/href/i.test(a.name))n.removeAttribute(a.name)}));
 ['width','height','class','id'].forEach(a=>svg.removeAttribute(a));svg.setAttribute('aria-hidden','true');
 if(ICONSETS[set].stroke)svg.setAttribute('stroke-width',style);
 if(set==='material')svg.setAttribute('fill','currentColor');
 return svg.outerHTML}
const tablerIcons=w=>typeof TABLER==='undefined'?null:Object.fromEntries(Object.entries(TABLER).map(([k,d])=>[k,`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`]));
async function loadIconSet(set,style){if(set==='spotter')return null;if(ICONSETS[set].bundled)return tablerIcons(style);const key=`spotter-icons-${set}-${style}`;
 try{const c=JSON.parse(localStorage.getItem(key)||'null');if(c)return c}catch{}
 const S=ICONSETS[set],names=S.names.split(' '),out={};
 await Promise.all(names.map(async(n,i)=>{const r=await fetch(S.url(n,style));if(!r.ok)throw new Error(`${n}: ${r.status}`);out[ICON_KEYS[i]]=cleanSvg(await r.text(),set,style)}));
 try{localStorage.setItem(key,JSON.stringify(out))}catch{}return out}
function applyUIIcons(){Object.assign(I,SPOTTER_ICONS);if(UI.set==='spotter')return;
 if(ICONSETS[UI.set]?.bundled){Object.assign(I,tablerIcons(UI.style)||{});return}
 try{const c=JSON.parse(localStorage.getItem(`spotter-icons-${UI.set}-${UI.style}`)||'null');if(c)Object.assign(I,c)}catch{}}
function applyUIAttrs(){const r=document.documentElement;r.dataset.iconbox=UI.box;r.dataset.corners=UI.corners}
applyUIAttrs();
applyUIIcons();
