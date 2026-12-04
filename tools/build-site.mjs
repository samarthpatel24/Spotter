// Builds site/docs.html and site/changelog.html from the repo's markdown, so the site never drifts from the docs.
// node tools/build-site.mjs
// ponytail: a small markdown subset (headings, paragraphs, lists, tables, fences, inline code/bold/italic/links);
// swap in a real parser if the docs start using more.
import {readFileSync,writeFileSync,readdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
const root=new URL('..',import.meta.url).pathname,read=p=>readFileSync(root+p,'utf8');
const REPO='https://github.com/samarthpatel24/Spotter/blob/main/';
const esc=s=>s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
/* GitHub's heading ids, so the same #links work on GitHub and on the site */
const slug=s=>s.toLowerCase().replace(/<[^>]+>|&[a-z]+;/g,'').replace(/[^\w\- ]/g,'').trim().replace(/ /g,'-');
const link=(href,from)=>/^[a-z]+:|^#/.test(href)?href:REPO+new URL(href,'file:///'+from).pathname.slice(1);
const inline=(s,from)=>{const codes=[];s=s.replace(/`([^`]+)`/g,(_,c)=>`\u0000${codes.push(esc(c))-1}\u0000`);
  s=esc(s).replace(/\*\*([^*]+)\*\*/g,'<strong>$1</strong>').replace(/(^|[^*])\*([^*]+)\*/g,'$1<em>$2</em>')
    .replace(/\[([^\]]+)\]\(([^)]+)\)/g,(_,t,h)=>`<a href="${esc(link(h,from))}">${t}</a>`);
  return s.replace(/\u0000(\d+)\u0000/g,(_,i)=>`<code>${codes[i]}</code>`)};

/* small labels over the docs' sections (headings ending "(native app)" get "Native app") */
const EY={'overview':'Get started','quick-start':'Get started','the-file':'Format','sources-and-values':'Format','settingsjson':'Setup','blocks':'Reference','alerts':'Reference','looks-and-states':'Reference','command-line':'Reference'};
const LOOKS=[['system','System'],['pitwall','Pit wall'],['paper','Paper'],['night','Night'],['papaya','Papaya'],['green','Racing green'],['graphite','Graphite'],['dune','Dune'],['signal','Signal']];
/* a .webp's pixel size from its header (VP8X, as cwebp writes them), halved: the renders are 2x */
const webpSize=src=>{const b=readFileSync(root+'site'+src);if(b.toString('latin1',12,16)!=='VP8X')throw Error(src+': expected a VP8X webp');return[(b.readUIntLE(24,3)+1)/2,(b.readUIntLE(27,3)+1)/2].map(Math.round)};
/* a site/ path in the markdown (../site/media/x.webp) is served from the site root (/media/x.webp) */
const asset=(href,from)=>{const p=new URL(href,'file:///'+from).pathname.slice(1);return p.startsWith('site/')?p.slice(4):link(href,from)};
/* JSON colours, as on the landing: keys, strings, numbers and literals; one pass so nothing inside a string is touched */
const paint=c=>c.replace(/("(?:[^"\\\n]|\\.)*")(\s*:)?|\b(-?\d+(?:\.\d+)?|true|false|null)\b/g,(m,str,colon,lit)=>str?(colon?`<span class="k">${str}</span>${colon}`:`<span class="s">${str}</span>`):`<span class="n">${lit}</span>`);
function md(src,from){
  const L=src.replace(/\r/g,'').split('\n'),out=[],toc=[];let i=0;
  const para=[];const flush=()=>{if(para.length){out.push(`<p>${inline(para.join(' '),from)}</p>`);para.length=0}};
  while(i<L.length){const l=L[i];
    if(/^```/.test(l)){flush();const lang=l.slice(3).trim(),b=[];i++;while(i<L.length&&!/^```/.test(L[i]))b.push(L[i++]);i++;
      const code=esc(b.join('\n'));out.push(`<pre><code${lang?` class="lang-${lang}"`:''}>${lang==='json'||/^\s*[{[]/.test(code)?paint(code):code}</code></pre>`);continue}
    if(/^>\s?/.test(l)){flush();const b=[];while(i<L.length&&/^>\s?/.test(L[i]))b.push(L[i++].replace(/^>\s?/,''));   // > **Tip:** / > **Note:** become callouts
      const t=b.join(' '),m=t.match(/^\*\*(Tip|Note):\*\*\s*(.*)/);out.push(m?`<aside class="call ${m[1].toLowerCase()}"><b>${m[1]}</b><div>${inline(m[2],from)}</div></aside>`:`<blockquote>${inline(t,from)}</blockquote>`);continue}
    /* ![alt](src) on its own line: a popover picture beside the text; title "looks" adds a switch for every look */
    const im=l.match(/^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]+)")?\)$/);
    if(im){flush();const src=asset(im[2],from);
      const [w,h]=webpSize(src);   // its real size, so the page doesn't shift when it loads
      out.push(`<figure class="shot${im[3]==='looks'?' looks':''}"><img src="${esc(src)}" alt="${esc(im[1])}" width="${w}" height="${h}" loading="lazy" decoding="async">${im[3]==='looks'?`<figcaption role="group" aria-label="Looks">${LOOKS.map(([id,n],k)=>`<button type="button" data-look="${id}" aria-pressed="${!k}">${n}</button>`).join('')}</figcaption>`:''}</figure>`);i++;continue}
    const h=l.match(/^(#{1,3})\s+(.*)/);
    if(h){flush();const n=h[1].length;let t=inline(h[2],from);const id=slug(t);let ey=EY[id]||'';   // the id keeps the full heading, so old links still land
      if(n===2&&/\s*\(native app\)$/.test(t)){t=t.replace(/\s*\(native app\)$/,'');ey='Native app'}
      if(n===2)toc.push([id,t]);out.push(`${n===2&&ey?`<p class="ey">${ey}</p>`:''}<h${n}${n>1?` id="${id}"`:''}>${t}</h${n}>`);i++;continue}
    if(/^\|/.test(l)){flush();const rows=[];while(i<L.length&&/^\|/.test(L[i]))rows.push(L[i++]);
      const cells=r=>r.replace(/^\||\|$/g,'').split(/(?<!\\)\|/).map(c=>inline(c.trim(),from));
      const [hd,,...body]=rows;out.push(`<div class="scroll"><table><thead><tr>${cells(hd).map(c=>`<th>${c}</th>`).join('')}</tr></thead><tbody>${body.map(r=>`<tr>${cells(r).map(c=>`<td>${c}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`);continue}
    const li=l.match(/^(\s*)([-*]|\d+\.)\s+(.*)/);
    if(li){flush();const ord=/\d/.test(li[2]),items=[];
      while(i<L.length){const m=L[i].match(/^(\s*)([-*]|\d+\.)\s+(.*)/);
        if(m&&m[1].length<2){items.push(m[3]);i++}else if(items.length&&/^\s{2,}\S/.test(L[i])){items[items.length-1]+=' '+L[i].trim();i++}else break}
      out.push(`<${ord?'ol':'ul'}>${items.map(t=>`<li>${inline(t,from)}</li>`).join('')}</${ord?'ol':'ul'}>`);continue}
    if(!l.trim()){flush();i++;continue}
    para.push(l.trim());i++}
  flush();return{html:out.join('\n'),toc};
}

const page=(title,desc,current,body)=>`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<!-- page transitions live here, not in the stylesheet (a page shown before its stylesheet loads would skip them); each title is its own, so one never squashes into the other. Links prerender on hover, so the next page is ready when you click -->
<style>@view-transition{navigation:auto}.nav{view-transition-name:nav}.nav .tab{view-transition-name:nav-tab}::view-transition-group(*){animation-duration:.35s;animation-timing-function:cubic-bezier(.16,1,.3,1)}h1{view-transition-name:match-element;view-transition-class:title}::view-transition-old(root){animation:.2s ease-in both vt-out}::view-transition-old(*.title){animation:.12s ease-in both vt-out}::view-transition-new(*.title){animation:.42s cubic-bezier(.16,1,.3,1) .1s both vt-in}::view-transition-new(root){animation:.42s cubic-bezier(.16,1,.3,1) .12s both vt-in}@keyframes vt-out{to{opacity:0;transform:scale(.97)}}@keyframes vt-in{from{opacity:0;transform:translateY(18px)}}@media (prefers-reduced-motion:reduce){::view-transition-group(*),::view-transition-old(*),::view-transition-new(*){animation:none!important}}</style>
<script type="speculationrules">{"prerender":[{"where":{"href_matches":"/*"},"eagerness":"moderate"}]}</script>
<title>${title}</title>
<meta name="description" content="${desc}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Spotter">
<meta property="og:title" content="${title}">
<meta property="og:description" content="${desc}">
${current?`<link rel="canonical" href="https://spotter.sammatrix.in/${current}">
<meta property="og:url" content="https://spotter.sammatrix.in/${current}">`:'<meta name="robots" content="noindex">'}
<meta property="og:image" content="https://spotter.sammatrix.in/media/og.jpg">
<meta property="og:image:type" content="image/jpeg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Spotter: quiet until it matters. A Mac menu bar where one item says Slow: 912 ms and another has its CI popover open, beside the Spotter wordmark.">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#ffffff">
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="stylesheet" href="/docs.css">
</head>
<body>
<!-- generated by tools/build-site.mjs; edit the markdown, not this file -->
<a class="skip" href="#main">Skip to content</a>
<header class="nav">
  <a class="wm" href="/" aria-label="Spotter home">Spotter<span class="dot" aria-hidden="true"></span></a>
  <a href="/docs"${current==='docs'?' aria-current="page"><span class="tab" aria-hidden="true"></span':''}>Docs</a>
  <a href="/changelog"${current==='changelog'?' aria-current="page"><span class="tab" aria-hidden="true"></span':''}>Changelog</a>
  <a class="hide-xs" href="https://github.com/samarthpatel24/Spotter">GitHub</a>
  <a class="go" href="/#get-spotter">Get Spotter</a>
</header>
${body}
<footer class="foot"><a class="wm" href="/">Spotter<span class="dot" aria-hidden="true"></span></a><nav aria-label="Footer"><a href="/docs">Docs</a><a href="/changelog">Changelog</a><a href="/templates">Templates</a><a href="/install">Install</a><a href="https://github.com/samarthpatel24/Spotter">GitHub</a></nav><small>MIT licence</small></footer>
${current==='docs'?`<script>/* highlight the section in view */
const as=[...document.querySelectorAll('.toc a')],io=new IntersectionObserver(es=>{for(const e of es)if(e.isIntersecting)as.forEach(a=>a.classList.toggle('on',a.hash==='#'+e.target.id))},{rootMargin:'-20% 0px -70% 0px'});
document.querySelectorAll('.prose h2[id]').forEach(h=>io.observe(h));
/* the look switch under the Looks picture */
for(const f of document.querySelectorAll('.shot.looks')){const img=f.querySelector('img'),bs=[...f.querySelectorAll('button')];
  bs.forEach(b=>b.onclick=()=>{img.src=img.src.replace(/[a-z]+(-[a-z]+\.webp)$/,b.dataset.look+'$1');img.alt='The CI popover in the '+b.textContent+' look';bs.forEach(x=>x.setAttribute('aria-pressed',x===b))})}</script>`:''}
</body>
</html>
`;

const docs=md(read('docs/spotter-files.md'),'docs/spotter-files.md');
writeFileSync(root+'site/docs.html',page('Spotter docs','Every field of a spotter file, sources and values, blocks, alerts, looks, settings.json, background jobs, coding agent hooks and the command line.','docs',
  `<main id="main" class="doc"><nav class="toc" aria-label="On this page"><b>On this page</b>${docs.toc.map(([id,t])=>`<a href="#${id}">${t}</a>`).join('')}</nav><article class="prose">${docs.html}</article></main>`));
const log=md(read('CHANGELOG.md'),'CHANGELOG.md');
writeFileSync(root+'site/changelog.html',page('Spotter changelog','What changed in each version of Spotter.','changelog',
  `<main id="main" class="doc one"><article class="prose">${log.html}</article></main>`));
writeFileSync(root+'site/404.html',page('Page not found · Spotter','This page does not exist.','',
  `<main id="main" class="doc one"><article class="prose"><h1>Page not found</h1><p>Nothing lives at this address. Go <a href="/">back to Spotter</a>, or read the <a href="/docs">docs</a>.</p></article></main>`));
/* every page's CSS and JS carry a hash of their contents (?v=…), so browsers keep them a year and fetch again only when they change */
// the templates page shows (and its Add to Spotter links carry) each template exactly as the app ships it
{const p=root+'site/templates.html',FX='Tests/SpotterCoreTests/Fixtures/';
 writeFileSync(p,readFileSync(p,'utf8').replace(/(id="src-([a-z0-9-]+)"[^>]*><code>)[\s\S]*?(<\/code>)/g,(m,a,name,b)=>{try{return a+esc(read(FX+name+'.json').trimEnd())+b}catch{return m}}))}
const ver=f=>createHash('sha256').update(readFileSync(root+'site/'+f)).digest('hex').slice(0,10);
for(const f of readdirSync(root+'site').filter(f=>f.endsWith('.html'))){const p=root+'site/'+f,t=readFileSync(p,'utf8'),u=t.replace(/(href|src)="\/([a-z]+\.(?:css|js))(?:\?v=[0-9a-f]+)?"/g,(_,a,n)=>`${a}="/${n}?v=${ver(n)}"`);if(u!==t)writeFileSync(p,u)}
console.log(`docs.html: ${docs.toc.length} sections · changelog.html, 404.html written`);
