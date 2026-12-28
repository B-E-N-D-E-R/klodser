// node tests/look.js : draws nine pictures with the web version and writes their look down in tests/look.txt,
// as the average colour of 16 x 9 squares. The Mac build compares its own pictures with it. Run it after changing the light. Needs Playwright.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), read = f => fs.readFileSync(path.join(__dirname, '..', f), f.endsWith('2') ? undefined : 'utf8');
const PICTURES = [['black', 4.6], ['black', 17.3], ['black', 35], ['red', 35], ['yellow', 35], ['blue', 35], ['green', 35], ['white', 35], ['multicolour', 35]];
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }), p = await b.newPage();
  p.on('pageerror', e => { console.error(e.message); process.exit(1); });
  await p.setContent(`<style>@font-face{font-family:Figtree;font-weight:500;src:url(data:font/woff2;base64,${read('web/font/figtree-latin-500-normal.woff2').toString('base64')})}</style><canvas id="c" width="1920" height="1080"></canvas>`);
  await p.evaluate(() => { window.KEEP = 1; return document.fonts.load('500 20px Figtree'); });
  for (const f of ['src/core.js', 'src/rooms.js', 'web/gl.js']) await p.addScriptTag({ content: read(f) });
  await p.evaluate(s => { window.draw = KlodserGL(document.getElementById('c'), s, ROOMS.black, 'Figtree'); }, read('src/shade.glsl'));
  const lines = [];
  for (const [colour, time] of PICTURES) lines.push(`${colour} ${time} ` + await p.evaluate(([n, t]) => {
    draw.enter(ROOMS[n]); draw(Klodser.frame(t, 1920, 1080, ROOMS[n], { age: 9 }));
    const d = document.createElement('canvas'), x = d.getContext('2d', { willReadFrequently: true }); d.width = 1920; d.height = 1080; x.drawImage(document.getElementById('c'), 0, 0);
    let out = '';
    for (let j = 0; j < 9; j++) for (let i = 0; i < 16; i++) {
      const a = x.getImageData(i * 120, j * 120, 120, 120).data, s = [0, 0, 0]; for (let k = 0; k < a.length; k += 4) for (let c = 0; c < 3; c++) s[c] += a[k + c];
      out += s.map(v => Math.round(v / 14400).toString(16).padStart(2, '0')).join('');
    }
    return out;
  }, [colour, time]));
  fs.writeFileSync(path.join(__dirname, 'look.txt'), lines.join('\n') + '\n'); console.log(`${lines.length} pictures written to tests/look.txt`); await b.close();
})();
