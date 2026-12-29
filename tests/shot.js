// node tests/shot.js <colour> <width> <height> <out-prefix> <seconds>[,<seconds>...] : saves single frames from the browser version. Needs Playwright.
const {chromium}=require('playwright'),fs=require('fs');const [,,colour,W,H,out,times]=process.argv;
(async()=>{const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});const p=await b.newPage({viewport:{width:+W,height:+H}});
p.on('console',m=>console.log('page:',m.text()));p.on('pageerror',e=>console.log('ERR',e.message));
const font=fs.readFileSync(__dirname+'/../web/font/figtree-latin-500-normal.woff2').toString('base64');
await p.setContent(`<style>@font-face{font-family:Figtree;font-weight:500;src:url(data:font/woff2;base64,${font})}body{margin:0}canvas{display:block}</style><canvas id=c width=${W} height=${H}></canvas>`);
await p.evaluate(()=>{window.KEEP=1;return document.fonts.load('500 20px Figtree')});
for(const f of['src/core.js','src/rooms.js','web/gl.js'])await p.addScriptTag({content:fs.readFileSync(__dirname+'/../'+f,'utf8')});
await p.evaluate(([s,c])=>{window.ROOM=ROOMS[c];window.draw=KlodserGL(document.getElementById('c'),s,ROOM,'Figtree')},[fs.readFileSync(__dirname+'/../src/shade.glsl','utf8'),colour]);
for(const t of times.split(',')){const d=await p.evaluate(t=>{const c=document.getElementById('c');draw(Klodser.frame(+t,c.width,c.height,ROOM));return c.toDataURL('image/png')},t);
fs.writeFileSync(`${out}${t}.png`,Buffer.from(d.split(',')[1],'base64'));console.log(`${out}${t}.png`)}
await b.close()})();
