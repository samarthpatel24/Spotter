// Records the website's clips from the prototype engine (web/demo.html), which runs the same pages as the Mac app.
// node tools/record-clips.mjs <out-dir>     needs Google Chrome, ffmpeg, python3. Uses scratch folders; your spotters are untouched.
// ponytail: clips come from the browser prototype; re-record from the native app with screencapture once it reaches parity.
import {spawn,execFileSync} from 'node:child_process';
import {writeFileSync,readFileSync,mkdirSync,mkdtempSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const out=process.argv[2]||'site/media',root=new URL('..',import.meta.url).pathname;
const tmp=mkdtempSync(join(tmpdir(),'spotter-clips-')),dir=join(tmp,'spotters'),feed=join(tmp,'feed');
mkdirSync(dir);mkdirSync(feed);mkdirSync(out,{recursive:true});
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const P=8800+Math.floor(Math.random()*500),FEED=P+1;   // fresh ports, so a leftover server can't answer for this run
const api=(o)=>writeFileSync(join(feed,'api.json'),JSON.stringify({latency_ms:180,uptime:99.98,errors:0,...o}));
api({});
const spotter=(icon,name)=>({name,icon,sources:{api:{url:`http://127.0.0.1:${FEED}/api.json`,every:'1s'}},
  bar:{blocks:['latency']},alerts:[{when:'latency_ms',above:800,say:'Slow: {value} ms',tone:'warn'}],
  blocks:[{id:'latency',type:'value',title:'Latency',value:'latency_ms',unit:'ms',better:'lower'},{id:'uptime',type:'value',title:'Uptime',value:'uptime',unit:'%'}]});
process.on('exit',()=>kids.forEach(k=>k.kill()));
const kids=[spawn('python3',['serve.py',String(P)],{cwd:root+'web',env:{...process.env,SPOTTER_DIR:dir},stdio:'ignore'}),
  spawn('python3',['-m','http.server',String(FEED),'--bind','127.0.0.1'],{cwd:feed,stdio:'ignore'})];
const chdir=mkdtempSync(join(tmpdir(),'spotter-cdp-')),port=9400+Math.floor(Math.random()*400);
kids.push(spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless=new','--hide-scrollbars',`--remote-debugging-port=${port}`,`--user-data-dir=${chdir}`,'about:blank'],{stdio:'ignore'}));
let ws,id=0;const pend=new Map();let frames=null;
let url;for(let i=0;i<60&&!url;i++){try{url=(await(await fetch(`http://127.0.0.1:${port}/json`)).json()).find(x=>x.type==='page')?.webSocketDebuggerUrl}catch{}if(!url)await wait(100)}
ws=new WebSocket(url);await new Promise(r=>ws.onopen=r);
const send=(method,params={})=>new Promise(r=>{const i=++id;pend.set(i,r);ws.send(JSON.stringify({id:i,method,params}))});
ws.onmessage=m=>{const d=JSON.parse(m.data);if(d.id&&pend.has(d.id)){pend.get(d.id)(d);pend.delete(d.id)}
  if(d.method==='Page.screencastFrame'){send('Page.screencastFrameAck',{sessionId:d.params.sessionId});if(frames)frames.push([d.params.metadata.timestamp,d.params.data])}};
const js=async e=>(await send('Runtime.evaluate',{expression:e,awaitPromise:true,returnByValue:true})).result?.result?.value;
const click=sel=>js(`(()=>{const e=document.querySelector(${JSON.stringify(sel)});if(!e)return 'missing ${sel}';e.click();return 'ok'})()`);
await send('Page.enable');await send('Runtime.enable');
await send('Emulation.setDeviceMetricsOverride',{width:840,height:525,deviceScaleFactor:2,mobile:false});
const URL_=`http://127.0.0.1:${P}/demo.html`;
// the prototype's desktop window and notes stay out of the clips; so do its debug toasts ("POST demo://...")
await send('Page.addScriptToEvaluateOnNewDocument',{source:`try{localStorage.setItem('spotter-welcomed','true')}catch{}`});   // past the first-run welcome, which adds starter templates
await send('Page.addScriptToEvaluateOnNewDocument',{source:`document.addEventListener('DOMContentLoaded',()=>{const s=document.createElement('style');s.textContent='.desk{display:none!important}';document.head.append(s)})`});
const load=async(q='',settle=2200)=>{await send('Page.navigate',{url:URL_+q});await wait(settle);
  await js(`(()=>{try{const t0=toast;toast=m=>/^POST /.test(m)||t0(m)}catch{}return 1})()`)};

// setup: the engine's own templates (TPL in demo.html) plus our API spotter, written as plain files before the first load
const html=readFileSync(root+'web/demo.html','utf8'),TPL=new Function(`const IN_APP=false;${html.slice(html.indexOf('const TPL='),html.indexOf('/* simulated edits'))};return TPL`)();
for(const t of ['focus','ci','claude'])writeFileSync(join(dir,t+'.json'),JSON.stringify(TPL[t].cfg,null,2));
writeFileSync(join(dir,'api.json'),JSON.stringify(spotter('globe','API health'),null,2));
writeFileSync(join(tmp,'settings.json'),JSON.stringify({order:['focus','ci','claude','api']}));
await load();await click('#appear [data-a=light]');
await js(`(()=>{Object.keys(TIPS).forEach(k=>TIP_SEEN[k]=1);store.set('spotter-tips',TIP_SEEN);return 1})()`);   // no first-run tour in the clips
const item=n=>`#items [data-id^="${n}"]`;
await load();console.log('bar:',await js(`JSON.stringify({files:FILES.on,ids:PANELS.map(p=>p.id)})`));

async function record(name,script,{fresh=false}={}){
  if(!fresh){await load();await js(`document.body.click()`);await wait(400)}
  frames=[];if(fresh){await send('Page.navigate',{url:URL_});await wait(120)}   // catch the items arriving on launch
  await send('Page.startScreencast',{format:'jpeg',quality:92,maxWidth:1920,maxHeight:1200});
  if(fresh){await wait(1600);await js(`(()=>{try{const t0=toast;toast=m=>/^POST /.test(m)||t0(m)}catch{}return 1})()`)}
  await script();await send('Page.stopScreencast');const f=frames;frames=null;
  const fd=join(tmp,name);mkdirSync(fd);let list='';
  if(!f.length)throw new Error(name+': no frames captured');
  f.forEach(([t,data],i)=>{const fn=join(fd,`f${String(i).padStart(4,'0')}.jpg`);writeFileSync(fn,Buffer.from(data,'base64'));
    const dur=i+1<f.length?Math.max(1/60,f[i+1][0]-t):.5;list+=`file '${fn}'\nduration ${dur.toFixed(4)}\n`});
  list+=`file '${join(fd,`f${String(f.length-1).padStart(4,'0')}.jpg`)}'\n`;writeFileSync(join(fd,'list.txt'),list);
  execFileSync('ffmpeg',['-y','-loglevel','error','-f','concat','-safe','0','-i',join(fd,'list.txt'),'-vf','fps=30,scale=1600:-2,format=yuv420p','-c:v','libx264','-crf','22','-preset','slow','-movflags','+faststart','-an',join(out,name+'.mp4')]);
  execFileSync('ffmpeg',['-y','-loglevel','error','-i',join(out,name+'.mp4'),'-ss','1.2','-frames:v','1','-vf','scale=1600:-2','-q:v','4',join(out,name+'.jpg')]);
  console.log(name,f.length,'frames');
}

await record('glance',async()=>{await wait(600);console.log(await click(item('ci')));await wait(2600);console.log(await click(item('claude')));await wait(2600);await click(item('claude'));await wait(900)},{fresh:true});
await record('alerts',async()=>{api({});await wait(1600);api({latency_ms:912,errors:3});await wait(3600);console.log(await click(item('api')));await wait(2600);api({})});
await record('agents',async()=>{await wait(600);console.log(await click(item('claude')));await wait(2400);console.log(await click('[data-ans=allow]'));await wait(3200)});
await record('files',async()=>{await wait(600);console.log(await click(item('api')));await wait(1800);
  writeFileSync(join(dir,'api.json'),JSON.stringify({...spotter('bolt','API · production'),bar:{blocks:['latency','uptime']}},null,2));await wait(3800)});

ws.close();rmSync(tmp,{recursive:true,force:true});rmSync(chdir,{recursive:true,force:true});
