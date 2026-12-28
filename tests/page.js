// node tests/page.js [folder for screenshots] : opens web/klodser.html in Chromium and uses it. Needs Playwright.
const { chromium } = require('playwright'), path = require('path'), shots = process.argv[2];
const url = 'file://' + path.join(__dirname, '..', 'web', 'klodser.html'), wait = ms => new Promise(r => setTimeout(r, ms));
let failed = 0; const check = (name, ok, note) => { if (!ok) failed++; console.log((ok ? 'ok    ' : 'FAILED') + ' ' + name + (ok || note === undefined ? '' : ': ' + JSON.stringify(note))); };

async function visit(browser, name, width, height, options, use) {
  const context = await browser.newContext({ viewport: { width, height }, ...options }), page = await context.newPage(), errors = [];
  page.on('pageerror', e => errors.push(e.message)); page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(url); await page.waitForSelector('#c.on'); await wait(1000);
  const see = () => page.evaluate(() => ({ colour: document.querySelector('[aria-checked=true]').dataset.c, button: document.getElementById('b').textContent, bar: +getComputedStyle(document.getElementById('bar')).opacity, picture: +getComputedStyle(document.getElementById('c')).opacity, stored: { ...localStorage } }));
  await use(page, see, n => shots && page.screenshot({ path: path.join(shots, `${name}-${n}.png`), timeout: 60000 }));
  check(`${name}: no errors`, !errors.length, errors); await context.close();
}

(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  await visit(browser, 'computer', 960, 540, {}, async (page, see, shot) => {
    await page.click('[data-c=yellow]'); await wait(1200); let s = await see();
    check('a click changes the colour, and it is remembered', s.colour === 'yellow' && s.stored['klodser-colour'] === 'yellow' && s.picture === 1, s); await shot('yellow');
    await page.keyboard.press('ArrowRight'); await wait(900); s = await see(); check('arrow keys work too', s.colour === 'blue', s);
    await wait(3600); s = await see(); check('the buttons hide after a while, also after a click', s.bar === 0, s);
    await page.evaluate(() => localStorage.setItem('klodser-build', '226')); await page.reload(); await page.waitForSelector('#c.on'); await wait(3000); s = await see();
    check('it comes back in the same colour', s.colour === 'blue', s); await shot('back');
  });
  await visit(browser, 'phone', 390, 700, { hasTouch: true, isMobile: true }, async (page, see, shot) => {
    await wait(3600); const dot = await page.locator('[data-c=red]').boundingBox(), before = await see();
    await page.touchscreen.tap(dot.x + dot.width / 2, dot.y + dot.height / 2); await wait(900); const s = await see();
    check('a tap that wakes the hidden buttons presses none of them', before.bar === 0 && s.bar > 0 && s.colour === 'black', [before, s]);
    await page.touchscreen.tap(dot.x + dot.width / 2, dot.y + dot.height / 2); await wait(1500); check('the next tap does', (await see()).colour === 'red'); await shot('red');
  });
  await visit(browser, 'less motion', 900, 600, { reducedMotion: 'reduce' }, async (page, see, shot) => {
    let s = await see(); check('a still picture and a Play button', s.button === 'Play' && s.bar === 1, s); await shot('still');
    await page.click('[data-c=white]'); await wait(900); s = await see(); check('colours work in the still picture', s.colour === 'white' && s.picture === 1, s); await shot('white');
    await page.click('#b'); await wait(900); s = await see(); check('Play starts it', s.button !== 'Play', s);
  });
  await browser.close(); process.exit(failed ? 1 : 0);
})();
