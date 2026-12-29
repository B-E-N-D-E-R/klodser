// Shared by the web page (GLSL) and the Mac screensaver (Metal). U is one flat list of vec4,
// filled by core.js. Lengths are in stud pitches (8 mm), z is up.
#define CAM U[0].xyz
#define NB int(U[4].z)
#define COLOURED (U[86].x > 0.5)         // on in every room now; off gives a dark room where bricks are nearly all reflection
#define DIM U[4].w
#define BX 1.9875
#define BY 0.9875
#define BZ 0.6
#define EDGE 0.0125                      // how far a corner is rounded: 0.1 mm
#define PLASTIC(id) U[93 + (id)].xyz     // the colour of a brick
#define SR 0.3
#define STOP 0.8125
#define SPREAD U[86].y                   // width of a reflection: 0.10 for plastic of roughness 0.25,
#define CORE 0.74                        // the share of light in that core,
#define TAIL 0.18                        // the share in the wide faint skirt around it,
#define MATTE 0.34
#define SKIRT 0.62                        // and the width of the skirt
#define SHADE 0.45                       // softness of the shadows bricks cast on each other

float inside(float x) { x = clamp(0.5 - 0.5 * x, 0.0, 1.0); return x * x * (3.0 - 2.0 * x); } // 1 well below -1, 0 above 1
float pool(vec2 q, vec2 s) {             // brightness of a softbox at q (0 is its middle, 0.5 its edge), blurred by s
    vec2 v = 0.0333 + s * s;
    return 0.16 / sqrt(v.x * v.y) * exp(-0.5 * dot(q * q, 1.0 / v));
}
vec3 lightsSeen(vec3 p, vec3 r, float k) { // the four softboxes along r, seen through a lobe of width k
    vec4 m = U[81];                     // the reflected lights follow the build as it turns, so it stays lit as it is at its best angle
    p.xy -= m.zw;
    p.xy = vec2(m.x * p.x + m.y * p.y, m.x * p.y - m.y * p.x) + m.zw;
    r.xy = vec2(m.x * r.x + m.y * r.y, m.x * r.y - m.y * r.x);
    vec3 c = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        vec4 a = U[8 + 4 * i], b = U[9 + 4 * i], d = U[10 + 4 * i];
        vec3 n = U[11 + 4 * i].xyz;
        float dn = dot(r, n);
        dn = min(dn, -0.12);
        float t = dot(a.xyz - p, n) / dn;
        if (t < 0.0) continue;
        vec3 q = p + r * t - a.xyz;
        vec2 z = vec2(a.w, b.w), u = vec2(dot(q, b.xyz), dot(q, d.xyz)) / z;
        c += U[24 + i].xyz * ((COLOURED ? 0.85 : CORE) * pool(u, k * t / (sqrt(-dn) * z)) + (COLOURED ? 0.07 : TAIL) * pool(u, SKIRT * t / z));
    }
    return c;
}
vec3 lightsOn(vec3 p, vec3 n) {          // matte light arriving at p, before the plastic's own colour
    vec3 c = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        vec4 a = U[8 + 4 * i], b = U[9 + 4 * i];
        vec3 l = a.xyz - p;
        float d2 = dot(l, l), d = sqrt(d2), w = 0.3 * sqrt(a.w * b.w) / d;
        l /= d;
        float cn = clamp((dot(n, l) + w) / (1.0 + w), 0.0, 1.0);
        c += U[24 + i].xyz * (a.w * b.w * max(-dot(l, U[11 + 4 * i].xyz), 0.0) / d2 * cn * mix(1.0, cn, 0.5) * MATTE);
    }
    return c;
}
vec2 bakeUV(vec3 q) {                    // where a point of the room sits in the baked picture of the room
    vec3 d = q - CAM;
    float f = max(dot(d, U[3].xyz), 1.0);
    return vec2(0.5 + 0.5 * dot(d, U[1].xyz) / (f * U[5].x), 0.5 - 0.5 * dot(d, U[2].xyz) / (f * U[5].y));
}
vec3 roomFrom(vec4 b, vec4 v) {
    return U[28].xyz * (b.x * v.x) + U[29].xyz * (b.y * v.y) + U[30].xyz * (b.z * v.z) + U[31].xyz * (b.w * v.w) + U[6].xyz;
}
vec3 roomSeen(vec3 p, vec3 r) {
    if (r.z > -0.01) return r.y > 0.0 ? roomFrom(TEXB(bakeUV(p + r * 110.0)), vec4(1.0)) : U[7].xyz;
    vec3 q = p - r * (p.z / r.z);
    return roomFrom(TEXB(bakeUV(q)), vec4(0.85));
}
float fresnel(float c) {                 // plastic, index 1.53
    c = clamp(c, 0.0, 1.0);
    float g = sqrt(2.3409 - 1.0 + c * c), a = (g - c) / (g + c), b = (c * (g + c) - 1.0) / (c * (g - c) + 1.0);
    return 0.5 * a * a * (1.0 + b * b);
}
float sdBox(vec3 p) {
    vec3 q = abs(p) - vec3(BX, BY, BZ);
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}
vec3 atRest(vec3 p, int j) { vec4 a = U[82 + j / 4]; p.z -= a[j - 4 * (j / 4)]; return p; } // where p will be once brick j has landed
float near_(int j) { vec4 a = U[82 + j / 4]; return 1.0 - smoothstep(5.0, 11.0, a[j - 4 * (j / 4)]); } // 0 for a brick still high up
float nearTo(int j, int k) { vec4 a = U[82 + j / 4], b = U[82 + k / 4]; return 1.0 - smoothstep(5.0, 11.0, a[j - 4 * (j / 4)] - b[k - 4 * (k / 4)]); } // 0 for a brick high above brick k
vec3 toWorld(int j, vec3 n) { return U[32 + 3 * j].xyz * n.x + U[33 + 3 * j].xyz * n.y + U[34 + 3 * j].xyz * n.z; }

float clearWay(vec3 p, vec3 r, float k, int self) { // how much gets through along r, judged at the closest pass of each brick
    float o = 1.0;
    for (int j = 0; j < NB; j++) {
        if (j == self) continue;
        vec4 A = U[32 + 3 * j], B = U[33 + 3 * j], C = U[34 + 3 * j];
        vec3 q = vec3(dot(A.xyz, p) + A.w, dot(B.xyz, p) + B.w, dot(C.xyz, p) + C.w);
        vec3 d = vec3(dot(A.xyz, r), dot(B.xyz, r), dot(C.xyz, r));
        if (COLOURED && dot(q, q) < 6.0) o *= mix(1.0, smoothstep(-0.005, 0.02, sdBox(q) + 0.05 * smoothstep(BZ - 0.06, BZ, q.z)), nearTo(j, self)); // squeezed against the neighbour, except at its open top edge
        float t = -dot(q, d);
        float w = 2.6 + k * t;
        if (t < 0.1 || dot(q, q) - t * t > w * w) continue;
        float m = min(sdBox(q + d * t), sdBox(q + d * t * 0.6));
        o *= mix(1.0, smoothstep(-1.0, 1.0, m / (k * t + 0.15)), smoothstep(0.1, 0.7, t) * nearTo(j, self));
    }
    return o;
}
float openness(vec3 p, vec3 n, int self) {         // how much of the light around p gets past the neighbours
    vec3 h = COLOURED ? vec3(0.45, 1.1, 2.4) : vec3(0.45, 0.9, 1.35), m = h;
    for (int j = 0; j < NB; j++) {
        if (j == self) continue;
        vec4 A = U[32 + 3 * j], B = U[33 + 3 * j], C = U[34 + 3 * j];
        vec3 q = vec3(dot(A.xyz, p) + A.w, dot(B.xyz, p) + B.w, dot(C.xyz, p) + C.w), d = vec3(dot(A.xyz, n), dot(B.xyz, n), dot(C.xyz, n));
        if (dot(q, q) > 24.0) continue;
        m = min(m, vec3(sdBox(q + d * h.x), sdBox(q + d * h.y), sdBox(q + d * h.z)));
    }
    return clamp(1.0 - 0.33 * dot(1.0 - max(m, vec3(0.0)) / h, vec3(1.0)), 0.0, 1.0);
}
vec3 around(vec3 n) {                    // light arriving from the room itself, from its six sides
    vec3 q = n * n;
    return U[n.x > 0.0 ? 87 : 88].xyz * q.x + U[n.y > 0.0 ? 89 : 90].xyz * q.y + U[n.z > 0.0 ? 91 : 92].xyz * q.z;
}
float studShade(vec2 a, vec3 d, float k) { // the eight studs shading the top they stand on, towards a light at d in the brick's own directions
    if (d.z < 0.02) return 1.0;
    vec2 g = d.xy * ((STOP - BZ) / d.z), c0 = clamp(floor(a + 0.5 * g) + 0.5, vec2(-1.5, -0.5), vec2(1.5, 0.5));
    float o = 1.0, gg = dot(g, g) + 1e-6, len = (STOP - BZ) / d.z;
    for (int s = 0; s < 9; s++) {        // only the nearest ones can matter
        vec2 c = c0 + vec2(float(s / 3) - 1.0, float(s - 3 * (s / 3)) - 1.0);
        if (abs(c.x) > 1.6 || abs(c.y) > 0.6) continue;
        float f = clamp(dot(c - a, g) / gg, 0.0, 1.0);
        o *= 1.0 - inside((length(c - a - g * f) - SR) / (0.5 * k * len * max(f, 0.15) + 0.012));
    }
    return o;
}
vec3 lit(vec3 p, vec3 n, int id, vec3 q) {       // light that sinks into the plastic at p and comes back out as its own colour
    if (!COLOURED) return PLASTIC(id) * lightsOn(p, n) * openness(p, n, id);
    vec3 c = vec3(0.0), al = PLASTIC(id);
    bool top = abs(q.z - BZ) < 0.004;
    for (int i = 0; i < 2; i++) {
        vec4 a = U[8 + 4 * i], b = U[9 + 4 * i];
        vec3 l = a.xyz - p;
        float d2 = dot(l, l), d = sqrt(d2), w = 0.3 * sqrt(a.w * b.w) / d;
        l /= d;
        float cn = dot(n, l);
        if (cn < -w) continue;
        if (cn < w) cn = (cn + w) * (cn + w) / (4.0 * w); // part of the lamp is below the horizon
        float k = SHADE * sqrt(a.w * b.w) / d, o = clearWay(p + n * 0.03, l, k, id);
        if (top) o *= studShade(q.xy, vec3(dot(U[32 + 3 * id].xyz, l), dot(U[33 + 3 * id].xyz, l), dot(U[34 + 3 * id].xyz, l)), k * 2.0);
        c += U[24 + i].xyz * (a.w * b.w * max(-dot(l, U[11 + 4 * i].xyz), 0.0) / d2 * cn * 0.3183 * o);
    }
    float o = openness(p, n, id);
    if (q.z > BZ + 0.002) o = max(o, openness(p, normalize(n + toWorld(id, vec3(0.0, 0.0, 1.0))), id)); // a stud can also look up, past the flat top beside it
    // in the gaps between bricks, light has already picked up their colour
    vec3 m = max(vec3(o), ((o * (2.0404 * al - 0.3324) - 4.7951 * al + 0.6417) * o + 2.7552 * al + 0.6903) * o);
    return al * (c + around(n) * m + al * c * ((1.0 - o) * o * 0.8));
}
vec3 hitColour(vec3 p, vec3 r, vec3 n, float k, int id) { // what a reflected brick looks like
    if (COLOURED) return PLASTIC(id) * (0.7 * lightsOn(p, n) + around(n)); // seen as a faint reflection only, so plain shading will do
    vec3 r2 = reflect(r, n);
    float c = max(dot(-r, n), 0.0), o = clearWay(p + n * 0.02, r2, k + SPREAD, id);
    return fresnel(c) * o * (lightsSeen(atRest(p, id), r2, k + SPREAD) + 0.8 * roomSeen(p, r2)) + (0.3 + 0.7 * o) * PLASTIC(id) * lightsOn(p, n);
}
// Everything seen along r from p on brick `self`, through a lobe that widens by k per unit of distance.
// Edges are softened by the width of the lobe where it meets them, so nothing needs sampling and nothing flickers.
vec3 trace(vec3 p, vec3 r, float k, int self, float lz) {
    vec3 c1 = vec3(0.0), c2 = vec3(0.0), c3 = vec3(0.0); // the three nearest bricks along the ray
    vec4 rest = vec4(0.0, 0.0, 0.0, 1.0); // and all behind them together: colour, and how much gets past
    float a1 = 0.0, a2 = 0.0, a3 = 0.0, t1 = 1e6, t2 = 1e6, t3 = 1e6;
    for (int j = 0; j < NB; j++) {
        vec4 A = U[32 + 3 * j], B = U[33 + 3 * j], C = U[34 + 3 * j];
        vec3 o = vec3(dot(A.xyz, p) + A.w, dot(B.xyz, p) + B.w, dot(C.xyz, p) + C.w);
        vec3 d = vec3(dot(A.xyz, r), dot(B.xyz, r), dot(C.xyz, r));
        float tc = -dot(o, d), rad = 2.36 + 1.2 * k * max(tc, 0.0);
        if (tc < -2.4 || dot(o, o) - tc * tc > rad * rad) continue;
        d += vec3(1e-5);
        vec3 inv = 1.0 / d, sg = sign(d), at0 = p, at1 = p, wb = vec3(0.0), side = vec3(0.0); vec2 ws = vec2(0.0); // what the ray meets: up to three faces of the box, the side and top of a stud
        float cov = 0.0, th = max(tc, 0.0), m0 = k * (max(tc, 0.0) + 2.3) + 0.02;
        vec3 e0 = -(o + sg * (vec3(BX, BY, STOP) + m0)) * inv, x0 = (sg * (vec3(BX, BY, STOP) + m0) - o) * inv;
        float near = max(max(e0.x, max(e0.y, e0.z)), 0.0);
        if (near >= min(x0.x, min(x0.y, x0.z)) || (a1 > 0.98 && near > t1)) continue;
        // the box: distance along a ray to a convex shape has a single lowest point, so halve towards it
        if (j != self) {
            if (sdBox(o + d * 0.02) < sdBox(o)) {
                float lo = 0.0, hi = max(tc, 0.0) + 2.6;
                for (int s = 0; s < 8; s++) {
                    float m = 0.5 * (lo + hi);
                    if (sdBox(o + d * (m + 0.004)) < sdBox(o + d * m)) lo = m; else hi = m;
                }
                float tb = 0.5 * (lo + hi);
                cov = inside(sdBox(o + d * tb) / (k * tb + 0.004));
                if (cov > 0.004) {
                    vec3 h = vec3(BX, BY, BZ), e = -(o + sg * h) * inv, x = (sg * h - o) * inv;
                    float tn = max(e.x, max(e.y, e.z)), tf = min(x.x, min(x.y, x.z));
                    th = tn < tf ? max(tn, 0.0) : tb;
                    at0 = p + r * th;
                    // which face is met first; near a corner two faces share the lobe
                    wb = clamp(1.0 + (e - tn) / (1.5 * k * th + 0.01), 0.0, 1.0);
                    wb /= wb.x + wb.y + wb.z;
                }
            }
        } else if (lz > BZ + 0.0005 && d.z < 0.0) {     // a stud reflecting the top it stands on
            th = (BZ - o.z) * inv.z;
            vec2 q = abs(o.xy + d.xy * th) - vec2(BX, BY);
            cov = inside(max(q.x, q.y) / (k * th + 0.004));
            at0 = p + r * th; wb.z = 1.0;
        }
        // the studs: the stretch of the ray between their foot and top, against eight upright cylinders
        float u0 = (BZ - o.z) * inv.z, u1 = (STOP - o.z) * inv.z;
        float s0 = max(min(u0, u1), max(tc - 2.5, 0.0)), s1 = min(max(u0, u1), max(tc, 0.0) + 2.5);
        vec3 e1 = -(o + sg * (vec3(1.8, 0.8, 1.0) + m0)) * inv, x1 = (sg * (vec3(1.8, 0.8, 1.0) + m0) - o) * inv;
        if (s1 > s0 + 0.01 && max(max(e1.x, e1.y), s0) < min(min(x1.x, x1.y), s1)) {
            vec2 a = o.xy + d.xy * s0, g = d.xy * (s1 - s0);
            float gg = dot(g, g) + 1e-6, cs = 0.0, ct = 0.0, ts = s0; vec2 ns = vec2(1.0, 0.0);
            for (int s = 0; s < 8; s++) {
                vec2 c = vec2(float(s / 2) - 1.5, float(s - 2 * (s / 2)) - 0.5) - a;
                float f = clamp(dot(c, g) / gg, 0.0, 1.0), t = mix(s0, s1, f), m = k * t + 0.006;
                if (t < 0.02 || (d.z > 0.0 && u0 > 0.0 && dot(c, c) < SR * SR)) continue; // inside its foot: the box is in the way
                vec2 e = g * f - c;
                float l = length(e), v = inside((l - SR) / m);
                if (v > cs) {
                    cs = v;
                    float in_ = sqrt(max(SR * SR - l * l, 0.0) / gg);
                    f = max(f - in_, 0.0); ts = mix(s0, s1, f); ns = normalize(g * f - c + vec2(1e-5, 0.0));
                }
                if (d.z < 0.0 && u1 >= s0) ct = max(ct, inside((length(c) - SR) / (k * s0 + 0.006)));
            }
            if (cs > 0.004) {
                float w = clamp(ct / cs, 0.0, 1.0), al = cs + cov - cs * cov;
                // coming from above the studs are in front of the box, from below they are behind it
                wb *= cov * (d.z < 0.0 ? 1.0 - cs : 1.0) / al;
                ws = vec2(1.0 - w, w) * cs * (d.z < 0.0 ? 1.0 : 1.0 - cov) / al;
                at1 = p + r * ts; side = vec3(ns, 0.0);
                th = cov > 0.5 ? min(th, ts) : ts; cov = al;
            }
        }
        if (cov < 0.004) continue;
        vec3 col = vec3(0.0);
        for (int h = 0; h < 5; h++) {
            float w = h == 0 ? wb.x : h == 1 ? wb.y : h == 2 ? wb.z : h == 3 ? ws.x : ws.y;
            if (w < 0.03) continue;
            vec3 n = h == 0 ? vec3(-sg.x, 0.0, 0.0) : h == 1 ? vec3(0.0, -sg.y, 0.0) : h == 2 ? vec3(0.0, 0.0, -sg.z) : h == 3 ? side : vec3(0.0, 0.0, 1.0);
            col += w * hitColour(h < 3 ? at0 : at1, r, toWorld(j, n), k, j);
        }
        vec4 back = th < t3 ? vec4(c3, a3) : vec4(col, cov);
        rest = vec4(mix(rest.xyz, back.xyz, back.w), rest.w * (1.0 - back.w));
        if (th < t2) { c3 = c2; a3 = a2; t3 = t2; } else if (th < t3) { c3 = col; a3 = cov; t3 = th; }
        if (th < t1) { c2 = c1; a2 = a1; t2 = t1; c1 = col; a1 = cov; t1 = th; }
        else if (th < t2) { c2 = col; a2 = cov; t2 = th; }
    }
    vec3 bg = vec3(0.0);
    if ((1.0 - a1) * (1.0 - a2) * (1.0 - a3) * rest.w > 0.01) bg = lightsSeen(atRest(p, self), r, k) + roomSeen(p, r);
    return mix(mix(mix(rest.xyz + bg * rest.w, c3, a3), c2, a2), c1, a1);
}
vec3 neutral(vec3 c) {                   // Khronos PBR Neutral tone mapping
    float x = min(c.r, min(c.g, c.b)), o = x < 0.08 ? x - 6.25 * x * x : 0.04;
    c -= o;
    float pk = max(c.r, max(c.g, c.b));
    if (pk < 0.76) return c;
    float np = 1.0 - 0.24 * 0.24 / (pk + 0.24 - 0.76);
    c *= np / pk;
    float g = 1.0 - 1.0 / (0.15 * (pk - np) + 1.0);
    return mix(c, vec3(np), g);
}
vec3 display(vec3 c, vec2 px) {          // to screen values, with a touch of noise so dark gradients do not band
    c = neutral(max(c, vec3(0.0)));
    c = mix(12.92 * c, 1.055 * pow(max(c, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
    vec3 q = fract(vec3(px.x, px.y, px.x) * 0.1031 + U[5].z); q += dot(q, q.yzx + 33.33);
    float a = fract((q.x + q.y) * q.z), b = fract((q.y + q.z) * q.x + 0.37);
    return c * DIM + (a + b - 1.0) / 255.0;
}
vec3 brickColour(vec3 p, vec3 q, vec3 m, int id) { // p in the room, q and its normal m on the brick itself
    if (abs(m.z) < 0.5 && abs(q.x) < 1.9 && abs(q.y) < 0.9) q.z = max(q.z, BZ + 0.001); // the foot of a stud belongs to the stud, not to the top of the box
    vec3 v = CAM - p, n = normalize(toWorld(id, m)), side = vec3(0.0);
    float px = -2.0 * dot(v, U[3].xyz) * U[2].w / U[4].y, bend = 0.0, near = 9.0; // px: size of one pixel here, near: distance to the closest edge
    v = normalize(v);
    if (q.z > BZ + 0.0005) {             // a stud, its only outer edge is round the top
        vec2 a = q.xy - floor(q.xy) - 0.5;
        float r = length(a);
        vec3 out_ = vec3(a / max(r, 1e-4), 0.0);
        if (m.z > 0.5) { side = out_; near = SR - r; }
        else {
            side = vec3(0.0, 0.0, 1.0); near = STOP - q.z;
            bend = px / (SR * (COLOURED ? max(dot(n, v), 0.12) : 1.0)); bend *= 0.5 * bend; // wider where the surface curves inside a pixel
        }
    } else {
        vec3 d = vec3(BX, BY, BZ) - abs(q) + 9.0 * abs(m);
        side = d.x < min(d.y, d.z) ? vec3(sign(q.x), 0.0, 0.0) : d.y < d.z ? vec3(0.0, sign(q.y), 0.0) : vec3(0.0, 0.0, sign(q.z));
        near = min(d.x, min(d.y, d.z));
    }
    // The corners are sharp. Real ones are rounded by a tenth of a millimetre, thinner than a pixel, so all they add is a hair of light.
    vec3 two = toWorld(id, side);
    float along = dot(two, v), band = px / sqrt(max(1.0 - along * along, 0.01)), edge = 0.0;
    if (near < band) edge = min(1.0, EDGE * 1.4 / px) * (1.0 - max(near, 0.0) / band) * smoothstep(0.0, 0.25, along);
    float c0 = max(dot(n, v), 0.001);
    vec3 col = fresnel(max(c0, 0.02)) * trace(p + n * 0.002, reflect(-v, n), sqrt(SPREAD * SPREAD + bend), id, q.z), sunk = lit(p, n, id, q);
    if (edge > 0.02) {
        vec3 c = vec3(0.0); float sum = 0.0;
        for (int i = 0; i < 5; i++) {
            float a = 0.15708 + 0.31416 * float(i);
            vec3 e = n * cos(a) + two * sin(a);
            float w = max(dot(e, v), 0.001); sum += w;
            c += w * fresnel(max(w, 0.02)) * trace(p + e * 0.002, reflect(-v, e), sqrt(SPREAD * SPREAD + 0.008), id, q.z);
        }
        col = mix(col, c / sum, edge);
        if (COLOURED) sunk = mix(sunk, 0.5 * (sunk + lit(p, two, id, q)), edge);
    }
    return col + sunk * (COLOURED ? 1.0 - fresnel(max(c0, 0.05)) : 1.0);
}
vec3 floorColour(vec2 uv) { return roomFrom(TEXB(uv), TEXV(uv)); }

// Share of each light that reaches a point of the floor, for the soft shadow under the build.
vec4 floorShadow(vec2 uv, vec2 px) {
    vec3 d = U[3].xyz + U[1].xyz * ((uv.x * 2.0 - 1.0) * U[5].x) + U[2].xyz * ((1.0 - uv.y * 2.0) * U[5].y);
    if (d.z > -0.05) return vec4(1.0);
    vec3 p = CAM - d * (CAM.z / d.z);
    if (p.y > 50.0) return vec4(1.0);
    vec4 res = vec4(1.0);
    float j0 = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
    for (int i = 0; i < 4; i++) {
        vec4 a = U[8 + 4 * i], b = U[9 + 4 * i]; vec3 e = U[10 + 4 * i].xyz;
        if (COLOURED && i == 3) break;
        bool sky = COLOURED && i == 2;
        int count = i == 0 ? 28 : sky ? 36 : COLOURED ? 24 : 14; float blocked = 0.0;
        for (int s = 0; s < count; s++) {
            vec4 x = fract(vec4(0.8566749, 0.7338919, 0.6287067, 0.5385973) * float(s) + j0 + vec4(0.0, 0.31, 0.57, 0.83));
            vec3 l = a.xyz + b.xyz * (a.w * 0.5 * (x.x + x.y - 1.0)) + e * (b.w * 0.5 * (x.z + x.w - 1.0));
            vec3 r = sky ? vec3(sqrt(x.x) * cos(6.2832 * x.z), sqrt(x.x) * sin(6.2832 * x.z), sqrt(1.0 - x.x)) : normalize(l - p);
            float shade = 0.0;
            for (int j = 0; j < NB; j++) {
                vec4 A = U[32 + 3 * j], B = U[33 + 3 * j], C = U[34 + 3 * j];
                vec3 o = vec3(dot(A.xyz, p) + A.w, dot(B.xyz, p) + B.w, dot(C.xyz, p) + C.w);
                vec3 q = vec3(dot(A.xyz, r), dot(B.xyz, r), dot(C.xyz, r));
                float tc = -dot(o, q);
                if (dot(o, o) - tc * tc > 5.6) continue;
                vec3 inv = 1.0 / (q + vec3(1e-5)), h = vec3(BX, BY, BZ + 0.06);
                vec3 y = -(o + sign(q) * h) * inv, z = (sign(q) * h - o) * inv;
                if (max(y.x, max(y.y, y.z)) < min(z.x, min(z.y, z.z))) shade = max(shade, near_(j));
            }
            blocked += shade;
        }
        float open = 1.0 - blocked / float(count);
        if (i == 0) res.x = open; else if (i == 1) res.y = open; else if (i == 2) res.z = open; else res.w = open;
    }
    return res;
}
