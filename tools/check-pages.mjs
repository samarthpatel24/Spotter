// Syntax check for every inline <script> in web/ (and design/ when present locally), without running them. Run: node tools/check-pages.mjs
import {readFileSync,readdirSync,existsSync} from 'node:fs';
let bad=0;
for(const d of['../web/','../design/'].filter(d=>existsSync(new URL(d,import.meta.url))))for(const f of readdirSync(new URL(d,import.meta.url)).filter(f=>/\.(html|js)$/.test(f))){
 const src=readFileSync(new URL(d+f,import.meta.url),'utf8');
 const parts=f.endsWith('.js')?[src]:[...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
 parts.forEach((code,i)=>{try{new Function(code)}catch(e){bad++;console.log(`${f} script ${i+1}: ${e.message}`)}})}
console.log(bad?`${bad} broken`:'pages ok');process.exit(bad?1:0);
