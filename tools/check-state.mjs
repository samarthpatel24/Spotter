// Self-check for stateOf() in web/demo.html: a source that fails after a good poll reads Offline, then Live again. Run: node tools/check-state.mjs
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const src=readFileSync(new URL('../web/demo.html',import.meta.url),'utf8').match(/^function stateOf[\s\S]*?(?=^\/\* the menu bar icon)/m)[0];
const RT={t:{data:{},err:{}}};
const stateOf=new Function('R','firstSrc','ev','parseDur','human','TONE','LOC',src+';return stateOf')(
  id=>RT[id],p=>Object.keys(p.sources||{})[0],(e,d)=>d?.[e],()=>600,s=>s,{},{});
const p={id:'t',sources:{a:{url:'http://x'}},blocks:[]};
assert.equal(stateOf(p).text,'Connecting');
RT.t.data.a={ok:1};assert.equal(stateOf(p).text,'Live');
RT.t.err.a='down';assert.equal(stateOf(p).text,'Offline');   // cached data must not mask the outage
delete RT.t.err.a;assert.equal(stateOf(p).text,'Live');
console.log('stateOf ok');
