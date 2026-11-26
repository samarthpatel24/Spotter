// Serves site/ the way Vercel does (site/vercel.json: cleanUrls, no trailing slash, 404.html). node tools/serve-site.mjs [port]
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {extname,join,normalize} from 'node:path';
const root=new URL('../site/',import.meta.url).pathname,port=+process.argv[2]||8794;
const TYPE={'.html':'text/html; charset=utf-8','.css':'text/css','.js':'text/javascript','.svg':'image/svg+xml','.webp':'image/webp','.png':'image/png','.json':'application/json','.txt':'text/plain','.xml':'application/xml','.mp4':'video/mp4'};
const send=async(res,code,f)=>{const b=await readFile(f);res.writeHead(code,{'content-type':TYPE[extname(f)]||'application/octet-stream'});res.end(b)};   // read first, so a missing file can fall through
createServer(async(req,res)=>{const u=new URL(req.url,'http://x'),p=decodeURIComponent(u.pathname);
  if(p.endsWith('.html')||p.length>1&&p.endsWith('/')){res.writeHead(308,{location:(p.replace(/(index)?\.html$|\/$/,'')||'/')+u.search});return res.end()}   // like cleanUrls + trailingSlash:false
  const f=normalize(join(root,p==='/'?'index.html':p));if(!f.startsWith(root))return res.writeHead(403).end();
  for(const c of [f,f+'.html'])try{return await send(res,200,c)}catch{}
  await send(res,404,join(root,'404.html'))}).listen(port,'127.0.0.1',()=>console.log(`site on http://127.0.0.1:${port}`));
