// Records tools/readme/hero.html into docs/media/readme-hero.gif: every frame is rendered at its exact time, then ffmpeg builds one palette for the loop.
// node tools/readme/record.mjs [fps=20] [width=1000]   Needs Google Chrome and ffmpeg.
import {execFileSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,mkdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const fps=+process.argv[2]||20,width=+process.argv[3]||1000,T=13,root=new URL('../../',import.meta.url).pathname;
const dir=mkdtempSync(join(tmpdir(),'spotter-hero-')),steps=[['size',1280,640]];
for(let i=0;i<T*fps;i++)steps.push(['eval',`__render(${i/fps});1`],['shot',join(dir,`f${String(i).padStart(4,'0')}.png`)]);
writeFileSync(join(dir,'steps.json'),JSON.stringify(steps));
execFileSync('node',[root+'tools/cdp.mjs',`file://${root}tools/readme/hero.html?record`,join(dir,'steps.json')],{stdio:['ignore','ignore','inherit']});
mkdirSync(root+'docs/media',{recursive:true});
const out=root+'docs/media/readme-hero.gif';
execFileSync('ffmpeg',['-loglevel','error','-y','-framerate',String(fps),'-i',join(dir,'f%04d.png'),'-vf',
  `scale=${width}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=192:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle`,'-loop','0',out],{stdio:'inherit'});
console.log(out,`(${T*fps} frames, frames kept in ${dir})`);

/* the stills (stills.html): measure each, then capture it at 2× on a transparent ground */
const page=s=>`file://${root}tools/readme/stills.html?s=${s}`,cdp=(url,st)=>{writeFileSync(join(dir,'st.json'),JSON.stringify(st));return execFileSync('node',[root+'tools/cdp.mjs',url,join(dir,'st.json')],{encoding:'utf8'})};
for(const s of ['looks','anatomy']){
  const [w,h]=JSON.parse(cdp(page(s),[['size',2000,1600],['wait',600],['eval',`JSON.stringify([document.getElementById('${s}').offsetWidth,document.getElementById('${s}').offsetHeight])`]]).match(/=> "(.*)"/)[1].replace(/\\"/g,'"'));
  const f=root+`docs/media/readme-${s}.png`;
  cdp(page(s),[['cdp','Emulation.setDefaultBackgroundColorOverride',{color:{r:0,g:0,b:0,a:0}}],['cdp','Emulation.setDeviceMetricsOverride',{width:w,height:h,deviceScaleFactor:2,mobile:false}],['wait',800],['shot',f]]);
  console.log(f,`${w}×${h} @2x`)}
