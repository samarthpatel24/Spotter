// Tiny Chrome driver for checks: node cdp.mjs <url> <steps.json> ; steps: [["key","Space",{"alt":1}],["type","cla"],["wait",500],["eval","js"],["shot","out.png"],["click","css"],["size",390,800],["cdp","Method",{}]]
import {spawn} from 'node:child_process';
import {writeFileSync,readFileSync,mkdtempSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const [url,stepsFile]=process.argv.slice(2),steps=JSON.parse(readFileSync(stepsFile,'utf8'));
const dir=mkdtempSync(join(tmpdir(),'spotter-cdp-')),port=9333+Math.floor(Math.random()*500);
const ch=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless=new','--disable-gpu','--hide-scrollbars',`--remote-debugging-port=${port}`,`--user-data-dir=${dir}`,'--window-size=1360,800','about:blank'],{stdio:'ignore'});
const wait=ms=>new Promise(r=>setTimeout(r,ms));
let ws,id=0;const pend=new Map(),logs=[];
for(let i=0;i<50;i++){try{const t=await(await fetch(`http://127.0.0.1:${port}/json`)).json();const pg=t.find(x=>x.type==='page');if(pg){ws=new WebSocket(pg.webSocketDebuggerUrl);break}}catch{}await wait(100)}
await new Promise(r=>ws.onopen=r);
ws.onmessage=m=>{const d=JSON.parse(m.data);if(d.id&&pend.has(d.id)){pend.get(d.id)(d);pend.delete(d.id)}
 if(d.method==='Runtime.exceptionThrown')logs.push('EXC '+d.params.exceptionDetails.exception?.description);
 if(d.method==='Runtime.consoleAPICalled'&&d.params.type==='error')logs.push('ERR '+d.params.args.map(a=>a.value).join(' '))};
const send=(method,params={})=>new Promise(r=>{const i=++id;pend.set(i,r);ws.send(JSON.stringify({id:i,method,params}))});
await send('Runtime.enable');await send('Page.enable');
await send('Page.navigate',{url});await wait(2500);
const MOD={alt:1,ctrl:2,meta:4,shift:8};
for(const [kind,a,b] of steps){
 if(kind==='wait')await wait(a);
 else if(kind==='key'){const m=Object.keys(b||{}).reduce((x,k)=>x|MOD[k],0);const code=a,key=b?.key||(code.startsWith('Key')?code.slice(3).toLowerCase():code.startsWith('Digit')?code.slice(5):{Space:' ',Enter:'Enter',Escape:'Escape',ArrowDown:'ArrowDown',ArrowUp:'ArrowUp',Backspace:'Backspace'}[code]||code);
  const vk={Space:32,Enter:13,Escape:27,ArrowDown:40,ArrowUp:38,ArrowLeft:37,ArrowRight:39,Tab:9,Backspace:8}[code]||(code.startsWith('Key')?code.charCodeAt(3):code.startsWith('Digit')?code.charCodeAt(5):0);
  await send('Input.dispatchKeyEvent',{type:'rawKeyDown',modifiers:m,code,key,windowsVirtualKeyCode:vk});await send('Input.dispatchKeyEvent',{type:'keyUp',modifiers:m,code,key,windowsVirtualKeyCode:vk});await wait(150)}
 else if(kind==='type'){await send('Input.insertText',{text:a});await wait(150)}
 else if(kind==='click'){await send('Runtime.evaluate',{expression:`document.querySelector(${JSON.stringify(a)}).click()`});await wait(300)}
 else if(kind==='eval'){const r=await send('Runtime.evaluate',{expression:a,returnByValue:true});console.log(a.slice(0,60),'=>',JSON.stringify(r.result?.result?.value??r.result?.exceptionDetails?.text))}
 else if(kind==='cdp'){const r=await send(a,b||{});if(r.error)console.log(a,'=>',r.error.message)}   // any DevTools method, e.g. ["cdp","Emulation.setEmulatedMedia",{"features":[{"name":"prefers-reduced-motion","value":"reduce"}]}]
 else if(kind==='size'){await send('Emulation.setDeviceMetricsOverride',{width:a,height:b,deviceScaleFactor:1,mobile:false});await wait(300)}
 else if(kind==='shot'){const r=await send('Page.captureScreenshot',{format:'png'});writeFileSync(a,Buffer.from(r.result.data,'base64'))}}
console.log('errors:',logs.length?logs:'none');ws.close();ch.kill();process.exit(0);
