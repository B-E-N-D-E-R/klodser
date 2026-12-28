// node tests/show.js : checks the show itself (src/core.js) without drawing anything.
const fs = require('fs'), src = f => fs.readFileSync(__dirname + '/../src/' + f, 'utf8');
const run = (code, name) => new Function(code + ';return ' + name)();
const K = run(src('core.js').replace('return { words: words,', 'return { show: show, seen: seen, yawAt: yawAt, words: words,'), 'Klodser'), ROOMS = run(src('rooms.js'), 'ROOMS');
let failed = 0; const check = (name, ok, note) => { if (!ok) failed++; console.log((ok ? 'ok    ' : 'FAILED') + ' ' + name + (note ? ': ' + note : '')); };

// Every number handed to the picture is a real number, in every colour.
let bad = 0, n = 0, start = performance.now();
for (const c in ROOMS) for (let t = 0; t < K.LENGTH * 2; t += 1 / 12) { const f = K.frame(t, 1920, 1080, ROOMS[c]); n++; if (f.U.length !== 436 || f.U.some(x => !isFinite(x))) bad++; }
check('numbers for the picture', !bad, `${n} pictures, ${((performance.now() - start) / n).toFixed(2)} ms each`);

// The caption: the right count for every number of bricks, and nothing drawn that was not prepared.
const known = new Set(K.words.map(w => w.join('|'))), said = [];
for (let b = 1; b <= 15; b++) {
  const f = K.frame((2 + 1.55 * b - .05) / K.PACE, 1920, 1080, ROOMS.black), row = y => f.caption.filter(g => Math.abs(g.y - y) < 1).sort((a, b) => a.x - b.x).map(g => g.tab ? g.s : ' ' + g.s + ' ').join('').trim();
  if (f.caption.some(g => !known.has(g.s + '|' + g.size))) check('caption glyphs', false, 'at ' + b);
  said.push([row(95), row(71), row(54)].join(' ').replace(/ +/g, ' ').trim());
}
check('caption', said[0] === '' && said[1] === 'This is one of 24 ways to combine 2 bricks' && said[7] === 'This is one of 8,274,075,616,387 ways to combine 8 bricks' && said[14] === 'This is one of about 1,001,600,000,000,000,000,000,000,000 ways to combine 15 bricks', said[14]);

// Falling bricks never cut into the build, and every brick can be seen when it lands.
const back = (U, j, p) => [0, 1, 2].map(r => { const b = 4 * (32 + 3 * j + r); return U[b] * p[0] + U[b + 1] * p[1] + U[b + 2] * p[2] + U[b + 3]; });
const out = (U, j, q) => [0, 1, 2].map(i => [0, 1, 2].reduce((s, r) => { const b = 4 * (32 + 3 * j + r); return s + U[b + i] * (q[r] - U[b + 3]); }, 0));
let cut = 0;
for (let s = 0; s < 25; s++) for (let t = 0; t < 26; t += .05) {
  const f = K.frame(s * K.LENGTH + t / K.PACE, 1920, 1080, ROOMS.black), U = f.U;
  for (let j = 1; j < f.n; j++) if (t < 2 + j * 1.55) for (let x = -1.95; x <= 1.96; x += .39) for (const y of [-.95, 0, .95]) for (const z of [-.58, .58]) {
    const w = out(U, j, [x, y, z]);
    for (let k = 0; k < j; k++) { const q = back(U, k, w); if (Math.min(1.9875 - Math.abs(q[0]), .9875 - Math.abs(q[1]), .6 - Math.abs(q[2])) > .03) cut++; }
  }
}
check('no brick falls through another', !cut, '25 builds');
let hidden = 0, odd = 0;
for (let i = 0; i < 1000; i++) {
  const s = K.show(i); if (s.bricks.length !== 15) odd++;
  for (let k = 1; k < 15; k++) if (K.seen(s.bricks.slice(0, k), s.bricks[k], K.yawAt(s, 2 + 1.55 * k)) < (k === 14 ? .599 : .349)) hidden++;
}
check('every brick lands in plain sight', !hidden && !odd, '1,000 builds');
process.exit(failed ? 1 : 0);
