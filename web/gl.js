// Draws one frame with WebGL2: soft shadow (small), room, bricks, caption.
function KlodserGL(canvas, shade, room, font) {
  var gl = canvas.getContext('webgl2', { antialias: true, alpha: false, powerPreference: 'low-power', preserveDrawingBuffer: !!window.KEEP });
  if (!gl) return null;
  var head = '#version 300 es\nprecision highp float;precision highp int;precision highp sampler2D;\nuniform vec4 U[109];uniform sampler2D bg,vis;\n#define TEXB(uv) texture(bg,uv)\n#define TEXV(uv) texture(vis,uv)\n';
  function prog(vs, fs) {
    var p = gl.createProgram();
    [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]].forEach(function (s) { var o = gl.createShader(s[0]); gl.shaderSource(o, s[1]); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(o)); gl.attachShader(p, o); });
    gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(p));
    gl.useProgram(p); ['bg', 'vis', 'atlas', 'raw'].forEach(function (n, i) { gl.uniform1i(gl.getUniformLocation(p, n), i); });
    return { p: p, U: gl.getUniformLocation(p, 'U') };
  }
  var full = head + 'out vec2 uv;void main(){vec2 q=vec2((gl_VertexID<<1)&2,gl_VertexID&2);uv=vec2(q.x,1.0-q.y);gl_Position=vec4(q*2.0-1.0,0.999999,1);}';
  var shadow = prog(full.replace('1.0-q.y', 'q.y'), head + shade + 'in vec2 uv;out vec4 o;void main(){o=floorShadow(uv,gl_FragCoord.xy);}');
  // the small shadow picture, smoothed over 6 x 6 of its pixels (so its middle sits half a pixel off)
  var soften = prog(full, '#version 300 es\nprecision highp float;uniform sampler2D raw;out vec4 o;void main(){ivec2 p=ivec2(gl_FragCoord.xy),e=textureSize(raw,0)-1;o=vec4(0.0);for(int i=-3;i<3;i++)for(int j=-3;j<3;j++)o+=texelFetch(raw,clamp(p+ivec2(i,j),ivec2(0),e),0);o/=36.0;}');
  // from screen position to position in the baked room
  var back = prog(full, head.replace('#define TEXV(uv) texture(vis,uv)', '#define TEXV(uv) texture(vis,(uv)+0.5/vec2(textureSize(vis,0)))') + shade +
    'in vec2 uv;out vec4 o;void main(){vec2 n=uv*2.0-1.0;n.x-=U[3].w;vec2 b=0.5+0.5*n*vec2(U[1].w,U[2].w)/U[5].xy;o=vec4(display(floorColour(b),gl_FragCoord.xy),1);}');
  var brick = prog(head + 'layout(location=0)in vec3 a;layout(location=1)in vec3 b;centroid out vec3 wp,lp,ln;flat out int id;void main(){id=gl_InstanceID;vec4 A=U[32+3*id],B=U[33+3*id],C=U[34+3*id];vec3 q=a-vec3(A.w,B.w,C.w);wp=A.xyz*q.x+B.xyz*q.y+C.xyz*q.z;lp=a;ln=b;vec3 d=wp-U[0].xyz;float f=dot(d,U[3].xyz);gl_Position=vec4(dot(d,U[1].xyz)/U[1].w+U[3].w*f,dot(d,U[2].xyz)/U[2].w,f-20.0,f);}',
    head + shade + 'centroid in vec3 wp,lp,ln;flat in int id;out vec4 o;void main(){o=vec4(display(brickColour(wp,lp,ln,id),gl_FragCoord.xy),1);}');
  var text = prog('#version 300 es\nlayout(location=0)in vec4 a;layout(location=1)in float b;out vec2 uv;out float al;void main(){uv=a.zw;al=b;gl_Position=vec4(a.xy,0,1);}', '#version 300 es\nprecision highp float;uniform sampler2D atlas;uniform vec3 ink;in vec2 uv;in float al;out vec4 o;void main(){o=vec4(ink,texture(atlas,uv).a*al);}');
  var ink = gl.getUniformLocation(text.p, 'ink');
  function tex(unit, f) { var t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]].forEach(function (p) { gl.texParameteri(gl.TEXTURE_2D, p[0], p[1]); }); f(); return t; }
  tex(0, function () {});
  function enter(r) { gl.activeTexture(gl.TEXTURE0); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, r.w, r.h, 0, gl.RGBA, gl.FLOAT, Klodser.grow(r)); } // the picture of an empty room
  enter(room);
  var VW = 256, VH = Math.round(VW * room.h / room.w), small = [1, 3].map(function (unit) {
    var t = tex(unit, function () { gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, VW, VH, 0, gl.RGBA, gl.UNSIGNED_BYTE, null); }), fb = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0); return { t: t, fb: fb };
  }), vis = small[0], raw = small[1];
  var m = Klodser.mesh(), va = gl.createVertexArray(); gl.bindVertexArray(va);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(m.v), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0); gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(m.i), gl.STATIC_DRAW);
  var tb = gl.createBuffer(), tv = gl.createVertexArray(); gl.bindVertexArray(tv); gl.bindBuffer(gl.ARRAY_BUFFER, tb);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 20, 0); gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 1, gl.FLOAT, false, 20, 16);
  // every word and digit the caption uses, drawn once for the size of the window
  var atlas = null, A = document.createElement('canvas'), at = tex(2, function () {});
  function letters(scale) {
    if (atlas && atlas.scale === scale) return;
    atlas = { scale: scale, map: {} }; A.width = 2048; A.height = 1024; var X = 2, Y = 2, row = 0, c = A.getContext('2d'); c.fillStyle = '#fff';
    Klodser.words.forEach(function (g) {
      var px = g[1] * scale; c.font = '500 ' + px + 'px ' + font + ', system-ui, sans-serif'; var w = c.measureText(g[0]).width, W = Math.ceil(w) + 4, H = Math.ceil(px * 1.35);
      if (X + W > 2046) { X = 2; Y += row + 2; row = 0; } c.fillText(g[0], X + 2, Y + Math.round(px)); atlas.map[g[0] + g[1]] = { x: X, y: Y, w: W, h: H, adv: w, base: Math.round(px) }; X += W + 2; row = Math.max(row, H);
    });
    gl.activeTexture(gl.TEXTURE2); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, A);
  }
  gl.enable(gl.CULL_FACE); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  function draw(f) {
    var W = canvas.width, H = canvas.height, u = new Float32Array(f.U);
    gl.bindVertexArray(va); gl.disable(gl.BLEND);
    gl.bindFramebuffer(gl.FRAMEBUFFER, raw.fb); gl.viewport(0, 0, VW, VH); gl.disable(gl.DEPTH_TEST);
    gl.useProgram(shadow.p); gl.activeTexture(gl.TEXTURE3); gl.bindTexture(gl.TEXTURE_2D, null); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, null); gl.uniform4fv(shadow.U, u); gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.bindFramebuffer(gl.FRAMEBUFFER, vis.fb); gl.activeTexture(gl.TEXTURE3); gl.bindTexture(gl.TEXTURE_2D, raw.t); gl.useProgram(soften.p); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, vis.t);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, W, H); gl.enable(gl.DEPTH_TEST); gl.clear(gl.DEPTH_BUFFER_BIT);
    gl.useProgram(brick.p); gl.uniform4fv(brick.U, u); if (f.n) gl.drawElementsInstanced(gl.TRIANGLES, m.i.length, gl.UNSIGNED_SHORT, 0, f.n);
    gl.useProgram(back.p); gl.uniform4fv(back.U, u); gl.depthFunc(gl.LEQUAL); gl.drawArrays(gl.TRIANGLES, 0, 3); gl.depthFunc(gl.LESS);
    var s = Math.max(W / 1920, Math.min(W / 470, H / 1000)); s = Math.round(s * 100) / 100; letters(s); if (!f.caption.length) return; var q = [];
    f.caption.forEach(function (g) { var k = atlas.map[g.s + g.size], x = g.x * s - 2, y = g.y * s; if (g.tab) x += ((g.s === ',' ? .29 : .6) * g.size * s - k.adv) / 2; var x0 = x / W * 2 - 1, x1 = (x + k.w) / W * 2 - 1, y1 = (y + k.base) / H * 2 - 1, y0 = (y + k.base - k.h) / H * 2 - 1, a = k.x / 2048, b = (k.x + k.w) / 2048, c = k.y / 1024, d = (k.y + k.h) / 1024;
      q.push(x0, y0, a, d, g.a, x1, y0, b, d, g.a, x1, y1, b, c, g.a, x0, y0, a, d, g.a, x1, y1, b, c, g.a, x0, y1, a, c, g.a); });
    gl.bindVertexArray(tv); gl.bindBuffer(gl.ARRAY_BUFFER, tb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(q), gl.DYNAMIC_DRAW); gl.disable(gl.DEPTH_TEST); gl.enable(gl.BLEND); gl.useProgram(text.p); gl.uniform3fv(ink, f.ink); gl.drawArrays(gl.TRIANGLES, 0, q.length / 5);
  }
  draw.enter = enter; return draw;
}
