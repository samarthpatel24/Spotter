// Self-check for whenOf() in web/demo.html (field cards show moments as "5 min ago"). Run: node tools/check-when.mjs
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const src=readFileSync(new URL('../web/demo.html',import.meta.url),'utf8').match(/^function whenOf[\s\S]*?(?=^function fieldsOf)/m)[0];
const whenOf=new Function(src+';return whenOf')();
const now=Date.now();
assert.equal(whenOf('updated_at',new Date(now-300e3).toISOString()),'5 min ago');
assert.equal(whenOf('ts',Math.round(now/1000)-7200),'2 h ago');
assert.equal(whenOf('createdAt',now-3*86400e3),'3 d ago');
assert.equal(whenOf('started',now+120e3),'in 2 min');
assert.equal(whenOf('count',1764140000),null);       // a big number under a plain key is not a time
assert.equal(whenOf('name','2024 plan'),null);
console.log('whenOf ok');
