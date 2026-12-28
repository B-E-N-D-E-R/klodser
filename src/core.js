// The show itself: which brick drops where and when, and every number the picture needs.
// Plain JavaScript with no page access, so the web page and the Mac screensaver run the same file.
var Klodser = (function () {
  var H = 1.2, PI = Math.PI;
  var COUNT = [null, '1', '24', '1560', '119580', '10166403', '915103765', '85747377755', '8274075616387',
    '816630819554486', '82052796578652749', '8364925094730088313', '863071731980723687036',
    '89954228555531380536027', '9456800000000000000000000', '1001600000000000000000000000'];
  var EXACT = 13; // 14 and 15 are estimates, rounded to five figures
  var FIRST = 2.0, STEP = 1.55, HOLD = 9, FADE = 2.4, DARK = 0.5, N = 15;
  var PACE = .7;  // the times above are for full speed, the show runs at 70 % of it
  var LENGTH = (FIRST + STEP * (N - 1) + HOLD + FADE + DARK) / PACE;

  function rng(s) { s = (s * 2654435761 + 1013904223) >>> 0; return function () { s = (s + 0x6D2B79F5) >>> 0; var t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
  function commas(s) { return s.replace(/\B(?=(\d{3})+$)/g, ','); }
  function clamp(x, a, b) { return x < a ? a : x > b ? b : x; }
  function smooth(x) { x = clamp(x, 0, 1); return x * x * (3 - 2 * x); }

  function seen(b, k, yaw) { // how much of brick k shows past the bricks b, looking down at about 20 degrees
    var d = [.94 * Math.sin(-yaw), -.94 * Math.cos(-yaw), .342], w = k.o ? 2 : 4, h = 6 - w, all = 0, open = 0;
    function look(x, y, z, a) {
      all += a;
      if (!b.some(function (q) {
        var lo = [q.x, q.y, q.z * H], hi = [q.x + (q.o ? 2 : 4), q.y + (q.o ? 4 : 2), q.z * H + H], p = [x, y, z], t0 = .001, t1 = 1e9;
        for (var i = 0; i < 3; i++) { var u = (lo[i] - p[i]) / d[i], v = (hi[i] - p[i]) / d[i]; t0 = Math.max(t0, Math.min(u, v)); t1 = Math.min(t1, Math.max(u, v)); }
        return t0 < t1;
      })) open += a;
    }
    for (var i = 0; i < w; i++) for (var j = 0; j < h; j++) look(k.x + i + .5, k.y + j + .5, k.z * H + H, d[2]);
    for (i = 0; i < w; i++) look(k.x + i + .5, d[1] > 0 ? k.y + h : k.y, k.z * H + H / 2, H * Math.abs(d[1]));
    for (j = 0; j < h; j++) look(d[0] > 0 ? k.x + w : k.x, k.y + j + .5, k.z * H + H / 2, H * Math.abs(d[0]));
    return open / all;
  }
  // Drops bricks one at a time onto whatever is below, each spot picked at random.
  function plan(seed, yawOf) {
    for (var go = 0; ; go++) {
      var R = rng(seed * 977 + go), top = {}, b = [{ x: 0, y: 0, z: 0, o: R() < .5 ? 0 : 1 }];
      var put = function (k) { for (var i = 0; i < (k.o ? 2 : 4); i++) for (var j = 0; j < (k.o ? 4 : 2); j++) top[(k.x + i) + ',' + (k.y + j)] = k.z + 1; };
      put(b[0]);
      while (b.length < N) {
        var c = [], sum = 0, x0 = 99, x1 = -99, y0 = 99, y1 = -99, mx = 0, my = 0;
        b.forEach(function (k) { var w = k.o ? 2 : 4, h = 6 - w; x0 = Math.min(x0, k.x); x1 = Math.max(x1, k.x + w); y0 = Math.min(y0, k.y); y1 = Math.max(y1, k.y + h); mx += k.x + w / 2; my += k.y + h / 2; });
        mx /= b.length; my /= b.length;
        for (var o = 0; o < 2; o++) { var w = o ? 2 : 4, h = 6 - w;
          for (var x = x0 - w + 1; x < x1; x++) for (var y = y0 - h + 1; y < y1; y++) {
            var z = 0; for (var i = 0; i < w; i++) for (var j = 0; j < h; j++) z = Math.max(z, top[(x + i) + ',' + (y + j)] || 0);
            if (!z || z > 6) continue;
            if (Math.max(x1, x + w) - Math.min(x0, x) > 11 || Math.max(y1, y + h) - Math.min(y0, y) > 11) continue;
            var d = Math.hypot(x + w / 2 - mx, y + h / 2 - my), p = Math.exp(-d * d / 26) * Math.exp(-.28 * z);
            c.push([p, { x: x, y: y, z: z, o: o }]); sum += p;
          } }
        var hit = null;
        while (c.length && !hit) { // a brick must be in plain sight when it lands, the last one most of all
          var r = R() * sum, q = 0; while (q < c.length - 1 && (r -= c[q][0]) > 0) q++;
          if (!yawOf || seen(b, c[q][1], yawOf(b.length)) >= (b.length === N - 1 ? .6 : .35)) hit = c[q][1]; else { sum -= c[q][0]; c.splice(q, 1); }
        }
        if (!hit) break;
        b.push(hit); put(hit);
      }
      var layers = Math.max.apply(null, b.map(function (k) { return k.z; })) + 1;
      if (b.length === N && layers >= 6) return b;
    }
  }
  function middle(b, n) { // middle of the first n bricks
    var a = [99, -99, 99, -99, 99, -99];
    for (var i = 0; i < n; i++) { var k = b[i], w = k.o ? 2 : 4; a[0] = Math.min(a[0], k.x); a[1] = Math.max(a[1], k.x + w); a[2] = Math.min(a[2], k.y); a[3] = Math.max(a[3], k.y + 6 - w); a[4] = Math.min(a[4], k.z * H); a[5] = Math.max(a[5], k.z * H + H); }
    return [(a[0] + a[1]) / 2, (a[2] + a[3]) / 2, (a[4] + a[5]) / 2];
  }
  var plans = {};
  function show(i) { // the i-th build, with what is needed to animate it
    if (plans[i]) return plans[i];
    var R = rng(i + 5000), s = { mids: [], clear: [], quarter: Math.floor(R() * 4), way: R() < .5 ? -1 : 1, turn: [] };
    var b = s.bricks = plan(i + 1, function (n) { return yawAt(s, FIRST + STEP * n); });
    for (var n = 1, high = 0; n <= N; n++) { s.clear.push(Math.max(high - b[n - 1].z, 0) * H + .5); high = Math.max(high, b[n - 1].z + 1); s.mids.push(middle(b, n)); s.turn.push((R() < .5 ? -1 : 1) * (.25 + .3 * R())); }
    s.colour = []; // for the multicolour room: any of its six, but never the colour of a brick it touches
    for (var go = 0, stuck = true; stuck && go < 200; go++) { stuck = false; s.colour = []; b.forEach(function (k, n) {
      var w = k.o ? 2 : 4, free = [0, 1, 2, 3, 4, 5].filter(function (c) { return !b.some(function (q, m) {
        return m < n && s.colour[m] === c && Math.abs(q.z - k.z) < 2 && q.x <= k.x + w && k.x <= q.x + (q.o ? 2 : 4) && q.y <= k.y + 6 - w && k.y <= q.y + (q.o ? 4 : 2); }); });
      if (!free.length) { stuck = true; free = [0, 1, 2, 3, 4, 5]; }
      var used = free.map(function (c) { return s.colour.filter(function (x) { return x === c; }).length; }), least = Math.min.apply(null, used);
      free = free.filter(function (c, m) { return go || used[m] === least; }); s.colour.push(free[Math.floor(R() * free.length)]);
    }); }
    var keep = {}; keep[i] = s; if (plans[i - 1]) keep[i - 1] = plans[i - 1]; plans = keep; return s;
  }
  function mul(a, b) { var r = []; for (var i = 0; i < 3; i++) for (var j = 0; j < 3; j++) r.push(a[3 * i] * b[j] + a[3 * i + 1] * b[3 + j] + a[3 * i + 2] * b[6 + j]); return r; }
  function rotZ(a) { var c = Math.cos(a), s = Math.sin(a); return [c, -s, 0, s, c, 0, 0, 0, 1]; }
  function rotX(a) { var c = Math.cos(a), s = Math.sin(a); return [1, 0, 0, 0, c, -s, 0, s, c]; }
  function rotY(a) { var c = Math.cos(a), s = Math.sin(a); return [c, 0, s, 0, 1, 0, -s, 0, c]; }
  function app(m, v) { return [m[0] * v[0] + m[1] * v[1] + m[2] * v[2], m[3] * v[0] + m[4] * v[1] + m[5] * v[2], m[6] * v[0] + m[7] * v[1] + m[8] * v[2]]; }

  var FALL = 1.4, SOFT = .13;
  function height(x, from) { // height above its place, x seconds after touching down (negative = still falling)
    if (x >= 0) return 0;
    var w = -x / FALL; return from * (w * SOFT + (1 - SOFT) * Math.pow(w, 2.3)); // eases off, then lands with a little speed left
  }
  // The build turns slowly past its best angle, never stopping or going back while it is in view.
  var VIEW = 53 * PI / 180, SWEEP = 46 * PI / 180, FOLLOW = 1.5;
  function drift(s, t) { return s.way * SWEEP * (t / (LENGTH * PACE) - .5); }
  function yawAt(s, t, turn) { return turn !== undefined ? turn : s.quarter * PI / 2 + VIEW + drift(s, t); }
  // Rows that take a world point into each brick's own frame.
  function bricksAt(s, t, mid, turn, from, rise) {
    var b = s.bricks, m = [0, 0, 0], prev = [0, 0, 0], sink = 0, lx = 0, ly = 0, n = 0, rows = [], lift = [], i;
    for (i = 0; i < N; i++) {
      var x = t - FIRST - i * STEP;
      if (x > -FALL) n = i + 1;
      var g = i === 0 ? 1 : x <= 0 ? 0 : 1 - (1 + x / .55) * Math.exp(-x / .55), c = s.mids[i];
      for (var a = 0; a < 3; a++) m[a] += (c[a] - prev[a]) * g;
      prev = c;
      if (x > 0) { var e = Math.exp(-2.6 * x) * Math.sin(x * 2 * PI / 1.15), k = b[i], w = k.o ? 2 : 4; sink -= .2 * e; lx += (k.x + w / 2 - c[0]) * e; ly += (k.y + 3 - w / 2 - c[1]) * e; }
    }
    var R = mul(mul(rotX(-ly * .0032), rotY(lx * .0032)), rotZ(yawAt(s, t, turn)));
    var bob = .1 * Math.sin(t * .8);
    for (i = 0; i < n; i++) {
      var q = b[i], ww = q.o ? 2 : 4, y = t - FIRST - i * STEP, h = height(y, from), f = clamp((h - s.clear[i]) / 6, 0, 1); // straightens out before it reaches the build
      var own = mul(rotZ((q.o ? PI / 2 : 0) + s.turn[i] * smooth(f * 1.6)), rotX(s.turn[i] * .22 * smooth(f)));
      var M = mul(R, own), P = app(R, [q.x + ww / 2 - m[0], q.y + 3 - ww / 2 - m[1], q.z * H + H / 2 - m[2] + h]);
      P[2] += mid + sink + bob + rise; lift.push(h + rise);
      for (var r = 0; r < 3; r++) { var ax = [M[r], M[3 + r], M[6 + r]]; rows.push(ax[0], ax[1], ax[2], -(ax[0] * P[0] + ax[1] * P[1] + ax[2] * P[2])); }
    }
    return { rows: rows, n: n, lift: lift };
  }

  // The caption as single glyphs, so digits can glide in. Units: px on a 1920 px wide picture, from the bottom left.
  // It reads as one sentence over three lines: This is one of / 8,274,075,616,387 / ways to combine 8 bricks.
  var SMALL = 11.5, BIG = 20, LEFT = 64, SPACE = .244, words = []; // words: all the caption can ever need, so it can be drawn ahead
  [BIG, SMALL].forEach(function (z) { '0123456789,'.split('').forEach(function (d) { words.push([d, z]); }); });
  ['This is one of', 'about', 'ways to combine', 'bricks'].forEach(function (w) { words.push([w, SMALL]); });
  function digits(str, x, size) { return str.split('').map(function (d) { var p = { s: d, x: x, tab: true }; x += (d === ',' ? .29 : .6) * size; return p; }); }
  function opening(n) { var r = [{ s: 'This is one of', x: LEFT }]; if (n > EXACT) r.push({ s: 'about', x: LEFT + (5.911 + SPACE) * SMALL }); return r; }
  function closing(n) {
    var x = LEFT + (7.663 + SPACE) * SMALL, d = '' + n;
    return [{ s: 'ways to combine', x: LEFT }].concat(digits(d, x, SMALL), { s: 'bricks', x: x + (.6 * d.length + SPACE) * SMALL });
  }
  function caption(t, out, ink) {
    var gl = [], n = 0, i; for (i = 0; i < N; i++) if (t >= FIRST + i * STEP) n = i + 1;
    if (n < 2) return gl;               // one brick alone has nothing to combine with
    var since = t - FIRST - (n - 1) * STEP, gone = 1 - smooth(since / .18), come = smooth((since - .18) / .25);
    function word(p, y, size, alpha) { if (alpha * out > 0) gl.push({ s: p.s, x: p.x, y: y, size: size, a: alpha * out, tab: !!p.tab }); }
    function line(now, was, y) {        // what stays the same stands still, the rest goes before the new comes
      function has(l, p) { return l.some(function (q) { return q.s === p.s && q.x === p.x; }); }
      was.forEach(function (p) { if (!has(now, p)) word(p, y, SMALL, ink * gone); });
      now.forEach(function (p) { word(p, y, SMALL, ink * (has(was, p) ? 1 : come)); });
    }
    line(opening(n), n > 2 ? opening(n - 1) : [], 95);
    line(closing(n), n > 2 ? closing(n - 1) : [], 54);
    if (n > 2) digits(commas(COUNT[n - 1]), LEFT, BIG).forEach(function (p, j) { var g = smooth((since - j * .008) / .2); word(p, 71 + 3 * g, BIG, .97 * (1 - g)); });
    digits(commas(COUNT[n]), LEFT, BIG).forEach(function (p, j) { var g = smooth((since - .2 - j * .008) / .4); word(p, 71 - 5 * (1 - g), BIG, .97 * g); });
    return gl;
  }

  // room: numbers baked with the picture of the empty room (see rooms.js). w, h: size of the picture in pixels.
  function frame(time, w, h, room, opt) {
    opt = opt || {};
    var i = Math.floor(time / LENGTH), t = (time - i * LENGTH) * PACE, s = show(i), U = [];
    var over = clamp((t - (LENGTH * PACE - FADE - DARK)) / FADE, 0, 1), out = 1 - smooth(room.coloured ? over * 2 : over);
    var dim = (room.coloured ? 1 : Math.min(smooth((t + .1) / 1.8), out)) * smooth((opt.age === undefined ? 9 : opt.age) / 1.2); // a black room fades out between builds, a coloured one stays and the build lifts away
    var asp = w / h, tx = room.tan, ty = tx / asp, least = tx * 9 / 16; if (ty < least) { ty = least; tx = ty * asp; } if (tx < room.tan * .5) { tx = room.tan * .5; ty = tx / asp; }
    var far = 0; for (var e0 = 0; e0 < 3; e0++) far += room.fwd[e0] * ((e0 === 2 ? room.mid : 0) - room.pos[e0]);
    var from = Math.max(13, ty * far * 1.15 + 6); // starts out of sight above any shape of screen
    var b = opt.still ? { rows: opt.still, n: opt.still.length / 12 } : bricksAt(s, t, room.mid, opt.turn, from, room.coloured ? 1.25 * from * Math.pow(over, 2.4) : 0);
    var push = function (a, d) { U.push(a[0], a[1], a[2], d || 0); };
    push(room.pos, time); push(room.right, tx); push(room.up, ty); push(room.fwd, opt.still ? 0 : room.shift);
    U.push(w, h, b.n, opt.still ? 1 : dim); U.push(room.bake[0], room.bake[1], opt.still ? 0 : (Math.floor(time * 60) % 61) * .0137, 1);
    push(room.world); push(room.sky);
    room.lights.forEach(function (l) { push(l.pos, l.size[0]); push(l.x, l.size[1]); push(l.y); push(l.n); });
    room.lights.forEach(function (l) { push(l.rad); }); room.tint.forEach(function (c) { push(c); });
    for (var j = 0; j < 192; j++) U.push(b.rows[j] || 0);
    push(room.plastic);
    var fo = opt.still || room.coloured ? 0 : FOLLOW * (opt.turn !== undefined ? (opt.turn / PI * 180 % 90 - 53) * PI / 180 : drift(s, t));
    U.push(Math.cos(fo), Math.sin(fo), 0, 0);
    for (j = 0; j < 16; j++) U.push(b.lift && b.lift[j] || 0);
    U.push(room.coloured ? 1 : 0, room.spread || .1, 0, 0);
    for (j = 0; j < 6; j++) push(room.around ? room.around[j] : [0, 0, 0]);
    for (j = 0; j < 16; j++) push(room.plastics && !opt.still ? room.plastics[s.colour[j] || 0] : room.plastic);
    return { U: U, n: b.n, ink: room.ink || [.96, .97, .98], caption: opt.still ? [] : caption(t, out, room.coloured ? .96 : .86), t: t, index: i };
  }

  // One brick, true to size: 31.8 x 15.8 x 9.6 mm, studs 4.8 mm wide and 1.7 mm high, on an 8 mm grid. x y z nx ny nz per corner.
  function mesh() {
    var v = [], ix = [], h = [1.9875, .9875, .6];
    for (var f = 0; f < 6; f++) { var a = f >> 1, sg = f & 1 ? 1 : -1, p = (a + 1) % 3, q = (a + 2) % 3, k = v.length / 6;
      for (var i = 0; i < 4; i++) { var o = [0, 0, 0], d = [0, 0, 0]; d[a] = sg; o[a] = sg * h[a]; o[p] = (i & 2 ? 1 : -1) * h[p]; o[q] = (i & 1 ? 1 : -1) * h[q]; v.push(o[0], o[1], o[2], d[0], d[1], d[2]); }
      if (sg > 0) ix.push(k, k + 2, k + 3, k, k + 3, k + 1); else ix.push(k, k + 3, k + 2, k, k + 1, k + 3); }
    var S = 48, r = .3, z = .6, top = .8125, prof = [[r, z, 1, 0], [r, top, 1, 0], [r, top, 0, 1], [0, top, 0, 1]];
    for (var X = 0; X < 4; X++) for (var Y = 0; Y < 2; Y++) { var base = v.length / 6;
      prof.forEach(function (P, m) { for (var n = 0; n < S; n++) { var w = 2 * PI * n / S, C = Math.cos(w), D = Math.sin(w); v.push(X - 1.5 + P[0] * C, Y - .5 + P[0] * D, P[1], P[2] * C, P[2] * D, P[3]);
        if (m === 0 || m === 2) { var A = base + m * S + n, B = base + m * S + (n + 1) % S; ix.push(A, B, B + S, A, B + S, A + S); } } }); }
    return { v: v, i: ix };
  }
  // The picture of the empty room, w x h points with one value per light, from its spline grid.
  function grow(room) {
    var A = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/', G = room.grid, w = room.w, h = room.h, out = new Float32Array(w * h * 4);
    function parts(n) { var r = []; for (var i = 0; i < n; i++) { var x = i / (n - 1) * (G - 3), k = Math.min(Math.floor(x), G - 4), t = x - k, u = 1 - t; r.push([k, u * u * u / 6, (3 * t * t * t - 6 * t * t + 4) / 6, (-3 * t * t * t + 3 * t * t + 3 * t + 1) / 6, t * t * t / 6]); } return r; }
    var X = parts(w), Y = parts(h);
    for (var l = 0; l < room.coef.length; l++) {
      var c = [], s = room.coef[l]; for (var i = 0; i < G * G; i++) c.push(room.low[l] + room.step[l] * (64 * A.indexOf(s[2 * i]) + A.indexOf(s[2 * i + 1])));
      for (var y = 0; y < h; y++) for (var x = 0; x < w; x++) {
        var v = 0; for (var a = 0; a < 4; a++) for (var b = 0; b < 4; b++) v += Y[y][a + 1] * X[x][b + 1] * c[(Y[y][0] + a) * G + X[x][0] + b];
        out[4 * (y * w + x) + l] = Math.max(v, 0);
      }
    }
    return out;
  }
  return { words: words, frame: frame, mesh: mesh, grow: grow, LENGTH: LENGTH, plan: plan, COUNT: COUNT, commas: commas, PACE: PACE, times: { FIRST: FIRST, STEP: STEP, HOLD: HOLD, FADE: FADE } };
})();
