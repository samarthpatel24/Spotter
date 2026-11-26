// Renders real popovers for the website's looks section from the prototype engine (web/demo.html):
// every look × a few templates, transparent background, no shadow (the site adds it), as WebP. node tools/capture-looks.mjs [out-dir]
// Needs Google Chrome and python3. Uses scratch folders; your spotters are untouched.
// ponytail: rendered from the browser prototype; re-capture from the native app once it reaches parity.
import {spawn} from 'node:child_process';
import {writeFileSync,readFileSync,mkdirSync,mkdtempSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const out=process.argv[2]||'site/media/looks',root=new URL('..',import.meta.url).pathname;
const tmp=mkdtempSync(join(tmpdir(),'spotter-looks-')),dir=join(tmp,'spotters');mkdirSync(dir);mkdirSync(out,{recursive:true});
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const P=8800+Math.floor(Math.random()*500),port=9400+Math.floor(Math.random()*400),chdir=mkdtempSync(join(tmpdir(),'spotter-cdp-'));
const kids=[spawn('python3',['serve.py',String(P)],{cwd:root+'web',env:{...process.env,SPOTTER_DIR:dir},stdio:'ignore'}),
  spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless=new','--hide-scrollbars',`--remote-debugging-port=${port}`,`--user-data-dir=${chdir}`,'about:blank'],{stdio:'ignore'})];
process.on('exit',()=>{kids.forEach(k=>k.kill());rmSync(tmp,{recursive:true,force:true})});
let url;for(let i=0;i<60&&!url;i++){try{url=(await(await fetch(`http://127.0.0.1:${port}/json`)).json()).find(x=>x.type==='page')?.webSocketDebuggerUrl}catch{}if(!url)await wait(100)}
const ws=new WebSocket(url);await new Promise(r=>ws.onopen=r);let id=0;const pend=new Map();
ws.onmessage=m=>{const d=JSON.parse(m.data);if(d.id&&pend.has(d.id)){pend.get(d.id)(d);pend.delete(d.id)}};
const send=(method,params={})=>new Promise(r=>{const i=++id;pend.set(i,r);ws.send(JSON.stringify({id:i,method,params}))});
const js=async e=>(await send('Runtime.evaluate',{expression:e,awaitPromise:true,returnByValue:true})).result?.result?.value;
await send('Page.enable');await send('Runtime.enable');
await send('Emulation.setDeviceMetricsOverride',{width:1500,height:1100,deviceScaleFactor:2,mobile:false});
await send('Emulation.setDefaultBackgroundColorOverride',{color:{r:0,g:0,b:0,a:0}});
await send('Page.addScriptToEvaluateOnNewDocument',{source:`try{localStorage.setItem('spotter-welcomed','true')}catch{}
  document.addEventListener('DOMContentLoaded',()=>{const s=document.createElement('style');s.textContent='html,body{background:transparent!important}.desk{display:none!important}';document.head.append(s)})`});
const load=async()=>{await send('Page.navigate',{url:`http://127.0.0.1:${P}/demo.html`});await wait(2200);
  await js(`(()=>{try{const t0=toast;toast=m=>/^POST /.test(m)||t0(m)}catch{}try{Object.keys(TIPS).forEach(k=>TIP_SEEN[k]=1);store.set('spotter-tips',TIP_SEEN)}catch{}return 1})()`)};

const html=readFileSync(root+'web/demo.html','utf8'),TPL=new Function(`const IN_APP=false;${html.slice(html.indexOf('const TPL='),html.indexOf('/* simulated edits'))};return TPL`)();
const LOOKS=new Function(`return ${html.match(/const LOOKS=(\[[^;]*\]);/)[1]}`)(),PICK=['ci','claude','routine','focus'];
writeFileSync(join(tmp,'settings.json'),JSON.stringify({order:PICK}));
const write=look=>PICK.forEach(t=>writeFileSync(join(dir,t+'.json'),JSON.stringify({...TPL[t].cfg,look:{...TPL[t].cfg.look,theme:look}},null,2)));
write('system');await load();await js(`(()=>{document.querySelector('#appear [data-a=light]')?.click();return 1})()`);
const made=[];
for(const [look] of LOOKS){write(look);await load();
  for(const t of PICK){
    await js(`(()=>{document.body.click();document.querySelector('#items [data-id^="${t}"]').click();return 1})()`);await wait(1400);
    await js(`(()=>{const s=document.createElement('style');s.id='still';s.textContent='*,*::before,*::after{animation:none!important;transition:none!important}#pop{box-shadow:none!important}';document.head.append(s);return 1})()`);await wait(1200);   // digits mid-roll otherwise
    const r=await js(`(()=>{const r=document.querySelector('#pop').getBoundingClientRect();return [r.x,r.y,r.width,r.height]})()`);
    const pad=2,clip={x:r[0]-pad,y:r[1]-pad,width:r[2]+pad*2,height:r[3]+pad*2,scale:1};   // no shadow: lossy WebP turns faint shadow pixels pale; the site draws the shadow
    const f=join(out,`${look}-${t}.webp`);writeFileSync(f,Buffer.from((await send('Page.captureScreenshot',{format:'webp',quality:90,clip})).result.data,'base64'));made.push(f);await js(`document.getElementById('still')?.remove()`)}}
console.log(made.length,'images in',out);process.exit(0);
