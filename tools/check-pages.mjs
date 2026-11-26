// Syntax check for every inline <script> in web/*.html and every web/*.js, without running them. Run: node tools/check-pages.mjs
import {readFileSync,readdirSync} from 'node:fs';
const dir=new URL('../web/',import.meta.url);let bad=0;
for(const f of readdirSync(dir).filter(f=>/\.(html|js)$/.test(f))){
 const src=readFileSync(new URL(f,dir),'utf8');
 const parts=f.endsWith('.js')?[src]:[...src.matchAll(/<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
 parts.forEach((code,i)=>{try{new Function(code)}catch(e){bad++;console.log(`${f} script ${i+1}: ${e.message}`)}})}
console.log(bad?`${bad} broken`:'pages ok');process.exit(bad?1:0);
