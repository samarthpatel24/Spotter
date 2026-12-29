// Syntax check for every inline <script> in site/ (and design/ when present locally), without running them; and the site's
// ?v= stamps must match its CSS and JS (else run node tools/build-site.mjs). Run: node tools/check-pages.mjs
import {readFileSync,readdirSync,existsSync} from 'node:fs';
import {createHash} from 'node:crypto';
let bad=0;
for(const d of['../site/','../design/'].filter(d=>existsSync(new URL(d,import.meta.url))))for(const f of readdirSync(new URL(d,import.meta.url)).filter(f=>/\.(html|js)$/.test(f))){
 const src=readFileSync(new URL(d+f,import.meta.url),'utf8');
 const parts=f.endsWith('.js')?[src]:[...src.matchAll(/<script(?![^>]*\bsrc=)(?![^>]*speculationrules)[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
 for(const m of src.matchAll(/<script type="speculationrules">([\s\S]*?)<\/script>/g))try{JSON.parse(m[1])}catch(e){bad++;console.log(`${f} speculation rules: ${e.message}`)}
 if(d==='../site/')for(const [,n,v] of src.matchAll(/="\/([a-z]+\.(?:css|js))(?:\?v=([0-9a-f]+))?"/g)){const h=createHash('sha256').update(readFileSync(new URL(d+n,import.meta.url))).digest('hex').slice(0,10);if(v!==h){bad++;console.log(`${f}: /${n} stamp is stale; run node tools/build-site.mjs`)}}
 parts.forEach((code,i)=>{try{new Function(code)}catch(e){bad++;console.log(`${f} script ${i+1}: ${e.message}`)}})}
// the Claude Code plugin and its marketplace entry: valid JSON with what /plugin needs (CI has no claude command)
try{const j=p=>JSON.parse(readFileSync(new URL('../'+p,import.meta.url),'utf8'));
 const m=j('.claude-plugin/marketplace.json'),pl=j('claude-plugin/.claude-plugin/plugin.json'),h=j('claude-plugin/hooks/hooks.json');
 if(!pl.name||!/^\d+\.\d+\.\d+$/.test(pl.version||''))throw Error('plugin.json needs a name and a version like 1.2.3');
 if(!m.name||!m.plugins?.some(x=>x.name===pl.name&&x.source==='./claude-plugin'))throw Error('marketplace.json must list the plugin at ./claude-plugin');
 if(!h.hooks||!Object.keys(h.hooks).length)throw Error('hooks.json has no hooks');
 for(const f of readdirSync(new URL('../claude-plugin/skills/',import.meta.url))){const t=readFileSync(new URL(`../claude-plugin/skills/${f}/SKILL.md`,import.meta.url),'utf8');
  if(!/^---\nname: [a-z0-9-]+\ndescription: .+\n---\n/.test(t))throw Error(`skills/${f}/SKILL.md needs name and description front matter`)}
}catch(e){bad++;console.log(`plugin: ${e.message}`)}
console.log(bad?`${bad} broken`:'pages ok');process.exit(bad?1:0);
