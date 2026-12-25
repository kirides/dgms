// love.graphics, love.image and love.font on WebGL2: what the game uses of LÖVE 11.5, drawn in batches.
// makeGraphics(R, canvas, files) -> { graphics, image, font, frame(), resize() }; files.read(name) -> Uint8Array; files.fonts: name -> family of a FontFace; files.inflate(bytes) for PNG.
'use strict';
(root => {
  root.makeGraphics = (R, canvas, files) => {
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, preserveDrawingBuffer: false, powerPreference: 'default' });
    if (!gl) throw new Error('This browser has no WebGL 2.');
    const num = (v, d) => v === undefined ? d : typeof v === 'number' ? v : R.N(v, 'love.graphics');
    const fields = o => Object.assign(Object.create(null), o);
    // An object of LÖVE: the methods lie in h, as with tables (compile.js)
    const kind = (name, methods) => {
      const h = fields({ type: () => name, typeOf: (_, n) => n === name || n === 'Object', ...methods });
      const C = class { };
      C.prototype.h = h;
      C.prototype.kind = name;
      return C;
    };

    // Textures ------------------------------------------------------------------
    let memory = 0, bound = null;
    const lost = new FinalizationRegistry(t => { gl.deleteTexture(t.tex); if (t.fbo) gl.deleteFramebuffer(t.fbo); memory -= t.bytes; });
    const FILTER = { nearest: gl.NEAREST, linear: gl.LINEAR }, WRAP = { clamp: gl.CLAMP_TO_EDGE, repeat: gl.REPEAT, mirroredrepeat: gl.MIRRORED_REPEAT, clampzero: gl.CLAMP_TO_EDGE };
    let filterMin = 'linear', filterMag = 'linear';
    const size = {
      getWidth: t => t.w / t.dpi, getHeight: t => t.hh / t.dpi, getDimensions: t => [t.w / t.dpi, t.hh / t.dpi], getPixelWidth: t => t.w, getPixelHeight: t => t.hh,
      getPixelDimensions: t => [t.w, t.hh], getDPIScale: t => t.dpi, getFormat: t => t.format, getTextureType: () => '2d',
      setFilter(t, min, mag) {
        mag = mag ?? min;
        if (t.min === min && t.mag === mag) return;
        flush();
        t.min = min; t.mag = mag;
        gl.bindTexture(gl.TEXTURE_2D, bound = t.res.tex);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, FILTER[min]);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, FILTER[mag]);
      },
      getFilter: t => [t.min, t.mag, 1],
      setWrap(t, x, y) {
        flush();
        t.wrap = [x, y ?? x];
        gl.bindTexture(gl.TEXTURE_2D, bound = t.res.tex);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, WRAP[x]);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, WRAP[y ?? x]);
      },
      getWrap: t => t.wrap || ['clamp', 'clamp'],
      release(t) {
        if (!t.res.tex) return false;
        if (state.canvas === t) throw new R.LuaError('Cannot release a canvas that is drawn into');
        flush();
        gl.deleteTexture(t.res.tex);
        if (t.res.fbo) gl.deleteFramebuffer(t.res.fbo);
        if (bound === t.res.tex) bound = null;
        memory -= t.res.bytes;
        t.res.tex = null; t.res.bytes = 0;
        lost.unregister(t);
        return true;
      },
    };
    const Image = kind('Image', { ...size, replacePixels(t, data, _, __, x = 0, y = 0) { flush(); upload(t, data.data, data.w, data.hh, x, y, data.one); } });
    const Canvas = kind('Canvas', { ...size, newImageData: t => read(t), renderTo(t, f) { const old = state.canvas; G.setCanvas(t); f(); G.setCanvas(old); } });
    // rgb5a1 is made smaller on the way to the graphics card; in memory its px have four bytes like the others
    const FORMATS = {
      rgba8: { store: gl.RGBA8, order: gl.RGBA, size: 4 },
      rgb5a1: { store: gl.RGB5_A1, order: gl.RGBA, size: 2 },
      r8: { store: gl.R8, order: gl.RED, size: 1 },             // a single byte for each px, red
    };
    function texture(o, w, h, data, dpi = 1, format = 'rgba8') {
      flush();
      const most = gl.getParameter(gl.MAX_TEXTURE_SIZE);
      if (!(w > 0 && h > 0 && w <= most && h <= most)) R.fail(`Cannot create texture: ${w} x ${h} px`);
      o.w = w; o.hh = h; o.dpi = dpi; o.min = filterMin; o.mag = filterMag;
      const { store, order, size } = FORMATS[format];
      o.format = format;
      o.res = { tex: gl.createTexture(), fbo: null, bytes: w * h * size };
      memory += o.res.bytes;
      lost.register(o, o.res, o);
      gl.bindTexture(gl.TEXTURE_2D, bound = o.res.tex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, FILTER[o.min]);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, FILTER[o.mag]);
      gl.texImage2D(gl.TEXTURE_2D, 0, store, w, h, 0, order, gl.UNSIGNED_BYTE, data || null);
      return o;
    }
    function upload(t, data, w, h, x, y, one) {
      gl.bindTexture(gl.TEXTURE_2D, bound = t.res.tex);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, x, y, w, h, one ? gl.RED : gl.RGBA, gl.UNSIGNED_BYTE, data);
    }
    function read(t) {                                                 // t: a canvas, or null for the window
      flush();
      const w = t ? t.w : canvas.width, h = t ? t.hh : canvas.height, out = new Uint8Array(w * h * 4);
      gl.bindFramebuffer(gl.FRAMEBUFFER, t ? t.res.fbo : null);
      gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, out);
      if (!t) for (let y = 0, row = w * 4; y < h >> 1; y++) {           // the window lies upside down
        const a = out.slice(y * row, (y + 1) * row);
        out.copyWithin(y * row, (h - 1 - y) * row, (h - y) * row);
        out.set(a, (h - 1 - y) * row);
      }
      gl.bindFramebuffer(gl.FRAMEBUFFER, state.canvas ? state.canvas.res.fbo : null);
      return imageData(w, h, out);
    }

    // Pixels in memory ------------------------------------------------------------
    const byte = v => v <= 0 ? 0 : v >= 1 ? 255 : Math.floor(v * 255 + 0.5);
    const ImageData = kind('ImageData', {
      getWidth: d => d.w, getHeight: d => d.hh, getDimensions: d => [d.w, d.hh], getFormat: d => d.format, getSize: d => d.data.length,
      getString: d => R.fromBytes(d.data),
      setPixel(d, x, y, r, g, b, a) {
        if (!(x >= 0 && y >= 0 && x < d.w && y < d.hh)) R.fail('Attempt to set out-of-range pixel!');
        if (r instanceof R.Table) [r, g, b, a] = r.a;
        if (d.one) { d.data[Math.floor(y) * d.w + Math.floor(x)] = byte(r); return; }
        const i = (Math.floor(y) * d.w + Math.floor(x)) * 4, p = d.data;
        p[i] = byte(r); p[i + 1] = byte(g); p[i + 2] = byte(b); p[i + 3] = a === undefined ? 255 : byte(a);
      },
      getPixel(d, x, y) {
        if (!(x >= 0 && y >= 0 && x < d.w && y < d.hh)) R.fail('Attempt to get out-of-range pixel!');
        if (d.one) return [d.data[Math.floor(y) * d.w + Math.floor(x)] / 255, 0, 0, 1];
        const i = (Math.floor(y) * d.w + Math.floor(x)) * 4, p = d.data;
        return [p[i] / 255, p[i + 1] / 255, p[i + 2] / 255, p[i + 3] / 255];
      },
      mapPixel(d, f, x0 = 0, y0 = 0, w = d.w, h = d.hh) {
        four(d, 'mapPixel');
        const p = d.data;
        for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) {
          const i = (y * d.w + x) * 4, c = R.all(f(x, y, p[i] / 255, p[i + 1] / 255, p[i + 2] / 255, p[i + 3] / 255));
          p[i] = byte(c[0]); p[i + 1] = byte(c[1]); p[i + 2] = byte(c[2]); p[i + 3] = byte(c[3] ?? 1);
        }
      },
      paste(d, s, dx, dy, sx = 0, sy = 0, w = s.w, h = s.hh) {
        four(d, 'paste'); four(s, 'paste');
        if (dx < 0) { w += dx; sx -= dx; dx = 0; }
        if (dy < 0) { h += dy; sy -= dy; dy = 0; }
        w = Math.min(w, s.w - sx, d.w - dx); h = Math.min(h, s.hh - sy, d.hh - dy);
        for (let y = 0; y < h && w > 0; y++) d.data.set(s.data.subarray(((sy + y) * s.w + sx) * 4, ((sy + y) * s.w + sx + w) * 4), ((dy + y) * d.w + dx) * 4);
      },
      encode(d, format, name) {
        const c = document.createElement('canvas');
        c.width = d.w; c.height = d.hh;
        c.getContext('2d').putImageData(new root.ImageData(new Uint8ClampedArray(d.data), d.w, d.hh), 0, 0);
        const s = atob(c.toDataURL('image/png').split(',')[1]);
        if (name !== undefined) files.write(name, s);
        return files.data(s);
      },
      release: d => { d.data = new Uint8Array(0); return true; },
      clone: d => imageData(d.w, d.hh, d.data.slice(), d.format),
    });
    const imageData = (w, h, data, format = 'rgba8') => { const d = new ImageData(), one = format === 'r8'; d.w = w; d.hh = h; d.one = one; d.format = format; d.data = data || new Uint8Array(w * h * (one ? 1 : 4)); return d; };
    const four = (d, f) => { if (d.one) R.fail(`${f} is not supported for r8 in the browser`); };
    // A picture from a PNG file. The browser's own decoder answers later, and Lua does not wait.
    function fromPNG(b, name) {
      const no = why => R.fail(`Could not decode ${name}: ${why}`), at = new DataView(b.buffer, b.byteOffset, b.length), parts = [];
      if (b.length < 33 || at.getUint32(0) !== 0x89504e47) no('only PNG is supported in the browser');
      const w = at.getUint32(16), h = at.getUint32(20), [depth, type, , , laced] = b.subarray(24, 29), n = [1, 0, 3, 1, 2, 0, 4][type];
      let palette = null, clear = null;
      for (let i = 8; i + 12 <= b.length;) {
        const size = at.getUint32(i), tag = String.fromCharCode(...b.subarray(i + 4, i + 8)), d = b.subarray(i + 8, i + 8 + size);
        if (tag === 'PLTE') palette = d; else if (tag === 'tRNS') clear = d; else if (tag === 'IDAT') parts.push(d);
        i += size + 12;
      }
      if (!n || !w || !h || type === 3 && !palette) no('damaged');
      const packed = new Uint8Array(parts.reduce((k, d) => k + d.length, 0));
      parts.reduce((k, d) => { packed.set(d, k); return k + d.length; }, 0);
      let raw;
      try { raw = files.inflate(packed); } catch (e) { no(e.message); }
      const out = new Uint8Array(w * h * 4), step = Math.max(1, n * depth >> 3), most = (1 << Math.min(depth, 8)) - 1, wide = depth === 16 ? 2 : 1;
      let from = 0;
      const pass = (x0, y0, dx, dy) => {
        const pw = Math.ceil((w - x0) / dx), ph = Math.ceil((h - y0) / dy), size = Math.ceil(pw * n * depth / 8);
        if (pw <= 0 || ph <= 0) return;
        let up = new Uint8Array(size);
        for (let y = 0; y < ph; y++) {
          const how = raw[from++], row = raw.subarray(from, from += size);
          if (row.length < size || how > 4) no('damaged');
          if (how) for (let i = 0; i < size; i++) {
            const a = i >= step ? row[i - step] : 0, u = up[i], c = i >= step ? up[i - step] : 0;
            let v = a;
            if (how === 2) v = u;
            else if (how === 3) v = a + u >> 1;
            else if (how === 4) { const q = a + u - c, qa = Math.abs(q - a), qu = Math.abs(q - u), qc = Math.abs(q - c); v = qa <= qu && qa <= qc ? a : qu <= qc ? u : c; }
            row[i] += v;
          }
          up = row;
          for (let x = 0; x < pw; x++) {
            const o = ((y0 + y * dy) * w + x0 + x * dx) * 4, k = x * n * wide;
            const v = depth < 8 ? row[x * depth >> 3] >> 8 - depth - (x * depth & 7) & most : row[k];
            let alpha = 255;
            if (type === 3) {
              out[o] = palette[v * 3]; out[o + 1] = palette[v * 3 + 1]; out[o + 2] = palette[v * 3 + 2];
              if (clear && v < clear.length) alpha = clear[v];
            } else if (n < 3) {
              out[o] = out[o + 1] = out[o + 2] = v * 255 / most;
              if (n === 2) alpha = row[k + wide];
              else if (clear && (wide === 2 ? v << 8 | row[k + 1] : v) === (clear[0] << 8 | clear[1])) alpha = 0;
            } else {
              out[o] = v; out[o + 1] = row[k + wide]; out[o + 2] = row[k + 2 * wide];
              if (n === 4) alpha = row[k + 3 * wide];
              else if (clear && [0, 1, 2].every(j => (wide === 2 ? row[k + 2 * j] << 8 | row[k + 2 * j + 1] : row[k + j]) === (clear[2 * j] << 8 | clear[2 * j + 1]))) alpha = 0;
            }
            out[o + 3] = alpha;
          }
        }
      };
      if (laced) for (const l of [[0, 0, 8, 8], [4, 0, 8, 8], [0, 4, 4, 8], [2, 0, 4, 4], [0, 2, 2, 4], [1, 0, 2, 2], [0, 1, 1, 2]]) pass(...l); else pass(0, 0, 1, 1);
      return imageData(w, h, out);
    }
    function picture(from) {                                           // a name, a file or its bytes
      if (typeof from === 'string') { const b = files.read(from.replace(/^\/+/, '')); if (!b) R.fail(`Could not open file ${from}. Does not exist.`); return fromPNG(b, from); }
      if (from && from.kind === 'File') return fromPNG(R.toBytes(R.first(from.h.read(from))), from.h.getFilename(from));
      if (from && from.data instanceof Uint8Array) return fromPNG(from.data, 'a picture');
      return R.fail('A picture, a file or its name is expected');
    }
    function newImageData(w, h, format, bytes) {
      if (typeof w !== 'number') return picture(w);
      const one = format === 'r8';
      if (format !== undefined && !FORMATS[format]) R.fail(`Pixel format ${format} is not supported in the browser`);
      if (!(w > 0 && h > 0)) R.fail('Invalid image size.');
      let data;
      if (bytes !== undefined) {
        data = typeof bytes === 'string' ? R.toBytes(bytes) : bytes.data.slice();
        if (data.length !== w * h * (one ? 1 : 4)) R.fail('The size of the raw data does not match the size of the image.');
      }
      return imageData(w, h, data, format);
    }

    // Shaders -----------------------------------------------------------------------
    const HEAD = `#version 300 es
precision highp float; precision highp int;
#define extern uniform
#define Image sampler2D
#define number float
#define Texel texture
#define love_ScreenSize screen_
uniform vec4 screen_;`;
    const VERTEX = `${HEAD}
layout(location=0) in vec2 at; layout(location=1) in vec2 uv; layout(location=2) in vec4 colour;
out vec2 uv_; out vec4 colour_;
void main() { uv_ = uv; colour_ = colour; gl_Position = vec4(at.x * screen_.x - 1.0, (at.y * screen_.y - 1.0) * screen_.z, 0.0, 1.0); }`;
    const PLAIN = 'vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return Texel(t, uv) * c; }';
    const compile = (type, text) => {
      const s = gl.createShader(type);
      gl.shaderSource(s, text);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) R.fail('Error in shader: ' + gl.getShaderInfoLog(s));
      return s;
    };
    const Shader = kind('Shader', {
      send(s, name, ...values) {
        const u = s.uniforms[name];
        if (!u) R.fail(`Shader uniform '${name}' does not exist.\nA common error is to define but not use the variable.`);
        if (state.shader === s) flush();
        const v = values[0];
        if (u.unit !== undefined) { u.texture = v; return; }
        gl.useProgram(used = s.program);
        const list = v instanceof R.Table ? v.a : [v];
        switch (u.type) {
          case gl.FLOAT: gl.uniform1fv(u.at, u.size > 1 ? values : list); break;
          case gl.FLOAT_VEC2: gl.uniform2fv(u.at, list); break;
          case gl.FLOAT_VEC3: gl.uniform3fv(u.at, list); break;
          case gl.FLOAT_VEC4: gl.uniform4fv(u.at, list); break;
          case gl.INT: case gl.BOOL: gl.uniform1i(u.at, v); break;
          default: R.fail(`Type of uniform '${name}' is not supported in the browser`);
        }
      },
      hasUniform: (s, name) => !!s.uniforms[name],
      release: () => true, getWarnings: () => '',
    });
    let used = null;
    function newShader(text) {
      const s = new Shader(), p = s.program = gl.createProgram();
      // pixel coordinates count from the top, also in the window, which lies upside down
      const fragment = `${HEAD}
in vec2 uv_; in vec4 colour_; out vec4 out_; uniform sampler2D main_;
${text}
void main() { vec2 p = gl_FragCoord.xy; if (screen_.z < 0.0) p.y = screen_.w - p.y; out_ = effect(colour_, main_, uv_, p); }`;
      gl.attachShader(p, compile(gl.VERTEX_SHADER, VERTEX));
      gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fragment));
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) R.fail('Error in shader: ' + gl.getProgramInfoLog(p));
      gl.useProgram(used = p);
      s.uniforms = Object.create(null);
      let unit = 1;
      for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) {
        const a = gl.getActiveUniform(p, i), name = a.name.replace(/\[0\]$/, ''), u = { at: gl.getUniformLocation(p, a.name), type: a.type, size: a.size };
        if (name === 'main_') { gl.uniform1i(u.at, 0); continue; }
        if (a.type === gl.SAMPLER_2D) { u.unit = unit; gl.uniform1i(u.at, unit++); }
        s.uniforms[name] = u;
      }
      s.screen = gl.getUniformLocation(p, 'screen_');
      s.textures = Object.values(s.uniforms).filter(u => u.unit !== undefined);
      return s;
    }

    // Drawing ---------------------------------------------------------------------------
    // One vertex: x, y, u, v as float, the colour as 4 bytes. Everything is made of triangles, with places in px of the target.
    const MOST = 32768, buffer = new ArrayBuffer(MOST * 20), F = new Float32Array(buffer), U = new Uint32Array(buffer);
    const INDICES = MOST * 3, idx = new Uint16Array(INDICES);
    let nv = 0, ni = 0, tex = null, calls = 0, lastCalls = 0, switches = 0;
    const vao = gl.createVertexArray(), vbo = gl.createBuffer(), ibo = gl.createBuffer();
    gl.bindVertexArray(vao);
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo);
    for (const [i, n, type, norm, at] of [[0, 2, gl.FLOAT, false, 0], [1, 2, gl.FLOAT, false, 8], [2, 4, gl.UNSIGNED_BYTE, true, 16]]) {
      gl.enableVertexAttribArray(i);
      gl.vertexAttribPointer(i, n, type, norm, 20, at);
    }
    gl.disable(gl.DEPTH_TEST);
    gl.enable(gl.BLEND);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);

    const fresh = () => ({ r: 1, g: 1, b: 1, a: 1, back: [0, 0, 0, 1], font: null, shader: null, canvas: null, blend: 'alpha', alpha: 'alphamultiply', lineWidth: 1, lineStyle: 'smooth',
      lineJoin: 'miter', scissor: null, pointSize: 1, wire: false });
    let state = fresh(), pack = 0xffffffff;                            // pack: the colour as bytes
    // the transformation: x' = a x + c y + e, y' = b x + d y + f
    let a = 1, b = 0, c = 0, d = 1, e = 0, f = 0;
    const stack = [];
    const setPack = () => { pack = (byte(state.r) | byte(state.g) << 8 | byte(state.b) << 16 | byte(state.a) << 24) >>> 0; };
    let dirtyBlend = true;
    const white = texture(new Image(), 1, 1, new Uint8Array([255, 255, 255, 255]));
    const plain = newShader(PLAIN);

    function blend() {
      dirtyBlend = false;
      const one = state.alpha === 'premultiplied' ? gl.ONE : gl.SRC_ALPHA;
      gl.blendEquation(state.blend === 'subtract' ? gl.FUNC_REVERSE_SUBTRACT : state.blend === 'lighten' ? gl.MAX : state.blend === 'darken' ? gl.MIN : gl.FUNC_ADD);
      switch (state.blend) {
        case 'alpha': gl.blendFuncSeparate(one, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA); break;
        case 'add': case 'subtract': gl.blendFuncSeparate(one, gl.ONE, gl.ZERO, gl.ONE); break;
        case 'multiply': gl.blendFunc(gl.DST_COLOR, gl.ZERO); break;
        case 'replace': gl.blendFuncSeparate(one, gl.ZERO, gl.ONE, gl.ZERO); break;
        case 'screen': gl.blendFunc(one, gl.ONE_MINUS_SRC_COLOR); break;
        default: gl.blendFunc(gl.ONE, gl.ONE);
      }
    }
    function flush() {
      if (ni === 0) return;
      const s = state.shader || plain;
      if (used !== s.program) gl.useProgram(used = s.program);
      const t = state.canvas, w = t ? t.w : canvas.width, h = t ? t.hh : canvas.height;
      if (s.w !== w || s.high !== h || s.flip !== !t) { gl.uniform4f(s.screen, 2 / w, 2 / h, t ? 1 : -1, h); s.w = w; s.high = h; s.flip = !t; }
      for (const u of s.textures) {
        if (!u.texture || !u.texture.res.tex) continue;
        gl.activeTexture(gl.TEXTURE0 + u.unit);
        gl.bindTexture(gl.TEXTURE_2D, u.texture.res.tex);
        gl.activeTexture(gl.TEXTURE0);
      }
      if (dirtyBlend) blend();
      if (bound !== tex.res.tex) gl.bindTexture(gl.TEXTURE_2D, bound = tex.res.tex);
      gl.bufferData(gl.ARRAY_BUFFER, F.subarray(0, nv * 5), gl.STREAM_DRAW);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, idx.subarray(0, ni), gl.STREAM_DRAW);
      gl.drawElements(gl.TRIANGLES, ni, gl.UNSIGNED_SHORT, 0);
      nv = ni = 0;
      calls++;
    }
    function need(t, v, i) {
      if (t !== tex) {
        if (ni) flush();
        if (!t.res.tex) R.fail('Cannot draw a texture that was released.');
        tex = t;
      }
      if (nv + v > MOST || ni + i > INDICES) flush();
    }
    const vertex = (x, y, u, v, p) => {
      const i = nv++ * 5;
      F[i] = a * x + c * y + e; F[i + 1] = b * x + d * y + f; F[i + 2] = u; F[i + 3] = v; U[i + 4] = p;
    };
    function quad(t, x0, y0, x1, y1, u0, v0, u1, v1, p) {
      need(t, 4, 6);
      const n = nv;
      vertex(x0, y0, u0, v0, p); vertex(x1, y0, u1, v0, p); vertex(x1, y1, u1, v1, p); vertex(x0, y1, u0, v1, p);
      idx[ni] = n; idx[ni + 1] = n + 1; idx[ni + 2] = n + 2; idx[ni + 3] = n; idx[ni + 4] = n + 2; idx[ni + 5] = n + 3;
      ni += 6;
    }
    function fan(pts, n) {                                              // pts: x, y, x, y ...
      if (n < 3) return;
      need(white, n, (n - 2) * 3);
      const first = nv;
      for (let i = 0; i < n; i++) vertex(pts[2 * i], pts[2 * i + 1], 0, 0, pack);
      for (let i = 1; i < n - 1; i++) { idx[ni++] = first; idx[ni++] = first + i; idx[ni++] = first + i + 1; }
    }

    // Lines as LÖVE makes them (Polyline.cpp): two points for each corner, and with smooth lines a soft edge of one px around
    const pixel = () => 1 / Math.max(1e-6, Math.sqrt(Math.abs(a * d - b * c)));
    function polyline(p, n) {                                           // n points; closed when the last is the first
      if (n < 2) return;
      const px = pixel(), soft = state.lineStyle === 'smooth';
      let half = state.lineWidth / 2;
      if (soft) half = Math.max(0, half - px * 0.3);
      const strip = [];                                                 // x, y, normal x, normal y of one side; the other is opposite
      const loop = n > 2 && p[0] === p[2 * n - 2] && p[1] === p[2 * n - 1];
      if (state.lineJoin === 'none') {
        for (let i = 0; i < n - 1; i++) {
          const x = p[2 * i], y = p[2 * i + 1], X = p[2 * i + 2], Y = p[2 * i + 3], l = Math.hypot(X - x, Y - y);
          if (!l) continue;
          const nx = -(Y - y) / l * half, ny = (X - x) / l * half;
          strokes([x, y, nx, ny, X, Y, nx, ny], px, soft, false, half);
        }
        return;
      }
      let sx = loop ? p[0] - p[2 * n - 4] : p[2] - p[0], sy = loop ? p[1] - p[2 * n - 3] : p[3] - p[1];
      let sl = Math.hypot(sx, sy) || 1, nx = -sy / sl * half, ny = sx / sl * half;
      const corner = (x, y, X, Y) => {
        const dx = X - x, dy = Y - y, l = Math.hypot(dx, dy);
        if (!l) return;
        const mx = -dy / l * half, my = dx / l * half, det = sx * dy - sy * dx;
        if (Math.abs(det) / (sl * l) < 0.05 && sx * dx + sy * dy > 0) strip.push(x, y, nx, ny);
        else if (state.lineJoin === 'bevel') strip.push(x, y, nx, ny, x, y, mx, my);
        else { const k = ((mx - nx) * dy - (my - ny) * dx) / (det || 1e-9); strip.push(x, y, nx + sx * k, ny + sy * k); }
        sx = dx; sy = dy; sl = l; nx = mx; ny = my;
      };
      for (let i = 0; i < n - 1; i++) corner(p[2 * i], p[2 * i + 1], p[2 * i + 2], p[2 * i + 3]);
      const x = p[2 * n - 2], y = p[2 * n - 1];
      if (loop) corner(x, y, p[2], p[3]); else corner(x, y, x + sx, y + sy);
      strokes(strip, px, soft, loop, half);
    }
    function strokes(s, px, soft, loop, half) {
      const n = s.length / 4;
      if (n < 2) return;
      const side = soft ? 4 : 2, ends = soft && !loop ? 4 : 0, none = pack & 0xffffff;
      need(white, n * side + ends, (n - 1) * (side - 1) * 6 + ends * 6);
      if (n * side + ends > MOST) return;
      const first = nv;
      for (let i = 0; i < n; i++) {
        const x = s[4 * i], y = s[4 * i + 1], X = s[4 * i + 2], Y = s[4 * i + 3];
        if (soft) {
          const l = Math.hypot(X, Y), k = l > 0 ? px / l : 0;
          vertex(x + X + X * k, y + Y + Y * k, 0, 0, none);
          vertex(x + X, y + Y, 0, 0, pack);
          vertex(x - X, y - Y, 0, 0, pack);
          vertex(x - X - X * k, y - Y - Y * k, 0, 0, none);
        } else { vertex(x + X, y + Y, 0, 0, pack); vertex(x - X, y - Y, 0, 0, pack); }
      }
      const two = (p, q, r, t) => { idx[ni++] = p; idx[ni++] = q; idx[ni++] = r; idx[ni++] = q; idx[ni++] = t; idx[ni++] = r; };
      for (let i = 0; i < n - 1; i++) for (let k = 0; k < side - 1; k++) two(first + i * side + k, first + i * side + k + 1, first + (i + 1) * side + k, first + (i + 1) * side + k + 1);
      if (!ends) return;
      // soft ends: one px further along the line
      const cap = (i, j, at) => {
        const dx = s[4 * i] - s[4 * j], dy = s[4 * i + 1] - s[4 * j + 1], l = Math.hypot(dx, dy) || 1, X = s[4 * i + 2], Y = s[4 * i + 3], m = nv;
        vertex(s[4 * i] + X + dx / l * px, s[4 * i + 1] + Y + dy / l * px, 0, 0, none);
        vertex(s[4 * i] - X + dx / l * px, s[4 * i + 1] - Y + dy / l * px, 0, 0, none);
        two(at + 1, at + 2, m, m + 1);
      };
      cap(0, 1, first);
      cap(n - 1, n - 2, first + (n - 1) * side);
    }
    const outline = p => { p.push(p[0], p[1]); polyline(p, p.length / 2); };
    const shape = (mode, p) => { if (mode === 'line') outline(p); else fan(p, p.length / 2); };
    const parts = (rx, ry) => Math.max(8, Math.floor(Math.sqrt((rx + ry) / 2 * 20 / pixel())));
    function round(rx, ry, n) { return n === undefined ? parts(Math.abs(rx), Math.abs(ry)) : Math.max(3, Math.floor(n)); }
    const numbers = (list) => {                                         // of f(x, y, ...) or f({ x, y, ... })
      if (list.length === 1 && list[0] instanceof R.Table) {
        const t = list[0].a;
        if (t[0] instanceof R.Table) return t.flatMap(q => [q.a[0], q.a[1]]);
        return t.slice();
      }
      return list;
    };
    const colour = args => {                                            // r, g, b, a or a table
      const l = args[0] instanceof R.Table ? args[0].a : args;
      return [num(l[0], 1), num(l[1], 1), num(l[2], 1), num(l[3], 1)];
    };

    const Quad = kind('Quad', { getViewport: q => [q.x, q.y, q.w, q.hh], setViewport(q, x, y, w, h, sw, sh) { q.x = x; q.y = y; q.w = w; q.hh = h; if (sw) { q.sw = sw; q.sh = sh; } }, getTextureDimensions: q => [q.sw, q.sh], release: () => true });
    const Mesh = kind('Mesh', {
      setVertices(m, list) { m.v = list.a.map(row); }, setVertex(m, i, v) { m.v[i - 1] = row(v); }, setTexture(m, t) { m.texture = t; }, getVertexCount: m => m.v.length,
      setDrawRange() { R.fail('Mesh:setDrawRange is not supported in the browser'); }, release: () => true,
    });
    const row = v => { const q = v.a; return [q[0], q[1], q[2] ?? 0, q[3] ?? 0, q[4] ?? 1, q[5] ?? 1, q[6] ?? 1, q[7] ?? 1]; };

    // x, y, turn, scale, origin, shear, as love.graphics.draw takes them: into the transformation
    function place(x, y, r, sx, sy, ox, oy, kx, ky) {
      const C = r ? Math.cos(r) : 1, S = r ? Math.sin(r) : 0;
      const A = C * sx - ky * S * sy, B = S * sx + ky * C * sy, D = kx * C * sx - S * sy, E = kx * S * sx + C * sy;
      const X = x - ox * A - oy * D, Y = y - ox * B - oy * E;
      const na = a * A + c * B, nb = b * A + d * B, nc = a * D + c * E, nd = b * D + d * E, ne = a * X + c * Y + e, nf = b * X + d * Y + f;
      a = na; b = nb; c = nc; d = nd; e = ne; f = nf;
    }
    function draw(what, q, x, y, r, sx, sy, ox, oy, kx, ky) {
      if (!(q instanceof Quad)) { ky = kx; kx = oy; oy = ox; ox = sy; sy = sx; sx = r; r = y; y = x; x = q; q = null; }
      x = num(x, 0); y = num(y, 0); sx = num(sx, 1); sy = num(sy, sx);
      const A = a, B = b, CC = c, D = d, E = e, FF = f;
      place(x, y, r || 0, sx, sy, ox || 0, oy || 0, kx || 0, ky || 0);
      if (what instanceof Mesh) mesh(what);
      else if (what instanceof Image || what instanceof Canvas) {
        if (what === state.canvas) R.fail('Cannot render a Canvas to itself!');
        if (q) quad(what, 0, 0, q.w, q.hh, q.x / q.sw, q.y / q.sh, (q.x + q.w) / q.sw, (q.y + q.hh) / q.sh, pack);
        else quad(what, 0, 0, what.w / what.dpi, what.hh / what.dpi, 0, 0, 1, 1, pack);
      } else R.fail("bad argument #1 to 'draw' (Drawable expected, got " + R.type(what) + ')');
      a = A; b = B; c = CC; d = D; e = E; f = FF;
    }
    function mesh(m) {
      const n = m.v.length;
      need(m.texture || white, n, m.mode === 'triangles' ? n : (n - 2) * 3);
      const first = nv, s = state;
      for (const v of m.v) vertex(v[0], v[1], v[2], v[3], (byte(v[4] * s.r) | byte(v[5] * s.g) << 8 | byte(v[6] * s.b) << 16 | byte(v[7] * s.a) << 24) >>> 0);
      if (m.mode === 'triangles') for (let i = 0; i < n; i++) idx[ni++] = first + i;
      else for (let i = 0; i < n - 2; i++) { idx[ni++] = m.mode === 'fan' ? first : first + i; idx[ni++] = first + i + 1; idx[ni++] = first + i + 2; }
    }

    // Letters ---------------------------------------------------------------------------------
    // The browser draws each letter once, in white, into a sheet. Sizes and widths are rounded as LÖVE 11 does it, so that lines break alike.
    const pen = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
    const heads = new Map();
    function head(file) {                                                // what a line needs, from the tables of the TrueType file
      let t = heads.get(file);
      if (t) return t;
      const bytes = files.read(file);
      if (!bytes) R.fail(`Could not open file ${file}. Does not exist.`);
      const v = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), at = {};
      for (let i = 0; i < v.getUint16(4); i++) at[String.fromCharCode(...bytes.subarray(12 + 16 * i, 16 + 16 * i))] = v.getUint32(12 + 16 * i + 8);
      const unit = v.getUint16(at.head + 18), glyphs = new Set();
      t = { up: v.getInt16(at.hhea + 4) / unit, down: v.getInt16(at.hhea + 6) / unit, gap: v.getInt16(at.hhea + 8) / unit, glyphs };
      for (let i = 0, best = 0; i < v.getUint16(at.cmap + 2); i++) {
        const o = at.cmap + v.getUint32(at.cmap + 4 + 8 * i + 4), form = v.getUint16(o);
        if (form === 12 && best < 2) { best = 2; for (let g = 0; g < v.getUint32(o + 12); g++) { const p = o + 16 + 12 * g; for (let k = v.getUint32(p); k <= v.getUint32(p + 4); k++) glyphs.add(k); } }
        if (form === 4) {
          const n = v.getUint16(o + 6) / 2;
          for (let s = 0; s < n; s++) {
            const end = v.getUint16(o + 14 + 2 * s), from = v.getUint16(o + 16 + 2 * n + 2 * s), delta = v.getUint16(o + 16 + 4 * n + 2 * s), ro = o + 16 + 6 * n + 2 * s, range = v.getUint16(ro);
            for (let k = from; k <= end && k < 0xffff; k++) if (range ? v.getUint16(ro + range + 2 * (k - from)) : (k + delta) & 0xffff) glyphs.add(k);
          }
        }
      }
      heads.set(file, t);
      return t;
    }
    // One letter as { w, h, left, top (above the base line), advance in px, alpha }
    function rasterize(file, px, code, mono) {
      const css = `${px}px "${files.fonts[file]}"`;
      if (pen.font !== css) pen.font = css;
      const s = String.fromCodePoint(code), m = pen.measureText(s);
      const left = Math.floor(-m.actualBoundingBoxLeft) - 1, right = Math.ceil(m.actualBoundingBoxRight) + 1, top = Math.ceil(m.actualBoundingBoxAscent) + 1, low = Math.ceil(m.actualBoundingBoxDescent) + 1;
      const w = Math.max(0, right - left), h = Math.max(0, top + low), advance = Math.round(m.width);
      if (!w || !h || !s.trim()) return { w: 0, h: 0, left: 0, top: 0, advance, alpha: null };
      if (pen.canvas.width < w || pen.canvas.height < h) { pen.canvas.width = Math.max(pen.canvas.width, w); pen.canvas.height = Math.max(pen.canvas.height, h); pen.font = css; }
      pen.clearRect(0, 0, w, h);
      pen.fillStyle = '#fff';
      pen.fillText(s, -left, top);
      const rgba = pen.getImageData(0, 0, w, h).data, alpha = new Uint8Array(w * h);
      for (let i = 0; i < alpha.length; i++) alpha[i] = mono ? (rgba[4 * i + 3] > 127 ? 255 : 0) : rgba[4 * i + 3];
      return { w, h, left, top, advance, alpha };
    }
    const codes = s => PLAINTEXT.test(s) ? s : R.show(s);
    const PLAINTEXT = /^[\x00-\x7f]*$/;
    const Font = kind('Font', {
      getHeight: f => f.height, getBaseline: f => f.base, getAscent: f => f.up, getDescent: f => f.down, getLineHeight: f => f.line, setLineHeight(f, v) { f.line = v; },
      getDPIScale: f => f.dpi, getFilter: f => [f.min, f.mag, 1],
      setFilter(f, min, mag) { f.min = min; f.mag = mag ?? min; for (const s of f.sheets) size.setFilter(s.t, f.min, f.mag); },
      setFallbacks(f, ...more) { f.more = more; f.letters.clear(); },
      hasGlyphs: (f, ...texts) => texts.every(t => typeof t === 'number' ? has(f, t) : [...codes(t)].every(ch => has(f, ch.codePointAt(0)))),
      getWidth(f, text) { let most = 0; for (const l of codes(R.S(text, 'getWidth')).split('\n')) most = Math.max(most, width(f, l)); return most; },
      getWrap(f, text, limit) {
        const lines = wrap(f, text instanceof R.Table ? text.a.filter(x => typeof x === 'string').join('') : R.S(text, 'getWrap'), limit);
        return [lines.reduce((m, l) => Math.max(m, l.w), 0), R.newTable(lines.map(l => R.read(l.s)))];
      },
      release: () => true,
    });
    const has = (f, code) => f.image ? f.image.has(code) || f.more.some(m => has(m, code)) : head(f.file).glyphs.has(code) || f.more.some(m => has(m, code));
    function font(o) { const f = new Font(); return Object.assign(f, { letters: new Map(), sheets: [], more: [], line: 1, min: filterMin, mag: filterMag, dpi: 1, image: null }, o); }
    // A file of letters by its name, or as FileData, which knows it
    const fileOf = v => { const name = typeof v === 'string' ? v : v.name; return files.fonts[name] ? name : R.fail(`The browser can only use fonts of the game, not ${name}`); };
    function newFont(file, px, how, dpi) {
      if (file === undefined || typeof file === 'number') { dpi = how; how = px; px = file; file = files.usual; } else file = fileOf(file);
      px = num(px, 12); dpi = num(dpi, G.getDPIScale());
      const t = head(file), real = Math.max(1, Math.floor(px * dpi + 0.5));
      const up = Math.ceil(t.up * real), down = Math.floor(t.down * real), all = Math.round((t.up - t.down + t.gap) * real);
      return font({ file, real, dpi, mono: how === 'mono', up: Math.floor(up / dpi + 0.5), down: Math.floor(down / dpi + 0.5), height: Math.floor(all / dpi + 0.5), base: Math.floor(up / dpi + 0.5) });
    }
    function newImageFont(data, names, extra = 0) {
      const f = font({ image: new Map(), height: data.hh, up: 0, down: 0, base: 0, extra }), p = new Uint32Array(data.data.buffer, data.data.byteOffset, data.w * data.hh), edge = p[0];
      let x = 0;
      for (const ch of codes(names)) {
        while (x < data.w && p[x] === edge) x++;
        const from = x;
        while (x < data.w && p[x] !== edge) x++;
        f.image.set(ch.codePointAt(0), { data, x: from, w: x - from });
      }
      return f;
    }
    function letter(f, code) {
      let g = f.letters.get(code);
      if (g) return g;
      let from = f;
      if (!(f.image ? f.image.has(code) : head(f.file).glyphs.has(code))) from = f.more.find(m => has(m, code)) || f;
      if (from !== f) { g = letter(from, code); f.letters.set(code, g); return g; }
      if (f.image) {
        const c = f.image.get(code);
        if (!c) R.fail(`Font does not have the letter ${code}`);
        const h = c.data.hh, rgba = new Uint8Array(c.w * h * 4);
        for (let y = 0; y < h; y++) rgba.set(c.data.data.subarray((y * c.data.w + c.x) * 4, (y * c.data.w + c.x + c.w) * 4), y * c.w * 4);
        g = { ...stow(f, c.w, h, rgba), x: 0, y: 0, advance: c.w + f.extra };
      } else {
        const r = rasterize(f.file, f.real, code, f.mono), k = f.dpi;
        if (!r.w) g = { sheet: null, advance: Math.floor(r.advance / k + 0.5) };
        else {
          const rgba = new Uint8Array(r.w * r.h * 4).fill(255);
          for (let i = 0; i < r.alpha.length; i++) rgba[4 * i + 3] = r.alpha[i];
          g = { ...stow(f, r.w, r.h, rgba), x: r.left / k, y: f.base - r.top / k, advance: Math.floor(r.advance / k + 0.5) };
        }
      }
      f.letters.set(code, g);
      return g;
    }
    function stow(f, w, h, rgba) {
      let s = f.sheets[f.sheets.length - 1];
      if (s && s.x + w + 1 > s.t.w) { s.x = 1; s.y += s.row + 1; s.row = 0; }
      if (!s || s.y + h + 1 > s.t.hh || w + 2 > s.t.w) {
        const side = Math.max(w + 2, h + 2, Math.min(1024, Math.max(128, 2 ** Math.ceil(Math.log2(f.height * f.dpi * 8)))));
        s = { t: texture(new Image(), side, side), x: 1, y: 1, row: 0 };
        size.setFilter(s.t, f.min, f.mag);
        f.sheets.push(s);
      }
      flush();
      upload(s.t, rgba, w, h, s.x, s.y);
      const g = { sheet: s.t, w: w / f.dpi, h: h / f.dpi, u0: s.x / s.t.w, v0: s.y / s.t.hh, u1: (s.x + w) / s.t.w, v1: (s.y + h) / s.t.hh };
      s.x += w + 1;
      s.row = Math.max(s.row, h);
      return g;
    }
    const width = (f, s) => { let w = 0; for (const ch of s) if (ch !== '\r') w += ch === '\t' ? 4 * letter(f, 32).advance : letter(f, ch.codePointAt(0)).advance; return w; };
    // Lines not wider than limit; a line keeps the space at its end but does not count it
    function wrap(f, text, limit) {
      const out = [];
      for (const part of codes(text).split('\n')) {
        const s = [...part];
        let line = '', w = 0, before = 0, space = -1, atSpace = 0, trail = 0;
        for (let i = 0; i < s.length;) {
          const ch = s[i], next = w + (ch === '\t' ? 4 * letter(f, 32).advance : letter(f, ch.codePointAt(0)).advance);
          if (ch !== ' ' && next > limit) {
            if (line === '') i++;
            else {
              if (space >= 0) { line = line.slice(0, line.lastIndexOf(' ') + 1); w = atSpace; i = space + 1; } else w -= 0;
              out.push({ s: line, w: space >= 0 ? atSpace : w });
            }
            line = ''; w = 0; space = -1; before = 0; trail = 0;
            continue;
          }
          if (ch === ' ') { if (line === '' || line[line.length - 1] !== ' ') atSpace = w; space = i; trail = w; }
          line += ch; w = next; i++;
        }
        const end = line.replace(/ +$/, '');
        out.push({ s: line, w: end === line ? w : width(f, end) });
      }
      return out;
    }
    // Texts: "text" or { colour, "text", colour, "text", ... }. Answers [{ s, p: packed colour }]
    function pieces(text) {
      if (!(text instanceof R.Table)) return [{ s: codes(R.S(text, 'print')), p: pack }];
      const out = [];
      let p = pack;
      for (const v of text.a) {
        if (v instanceof R.Table) { const q = v.a, s = state; p = (byte(q[0] * s.r) | byte(q[1] * s.g) << 8 | byte(q[2] * s.b) << 16 | byte((q[3] ?? 1) * s.a) << 24) >>> 0; } else out.push({ s: codes(R.S(v, 'print')), p });
      }
      return out;
    }
    function row_(f, s, x, y, p) {
      for (const ch of s) {
        if (ch === '\r') continue;
        const g = letter(f, ch === '\t' ? 32 : ch.codePointAt(0));
        if (g.sheet) quad(g.sheet, x + g.x, y + g.y, x + g.x + g.w, y + g.y + g.h, g.u0, g.v0, g.u1, g.v1, p);
        x += ch === '\t' ? 4 * g.advance : g.advance;
      }
      return x;
    }
    const usualFont = () => state.font || (state.font = newFont(12));
    function within(x, y, r, sx, sy, ox, oy, kx, ky, paint) {
      const A = a, B = b, CC = c, D = d, E = e, FF = f;
      sx = num(sx, 1);
      place(num(x, 0), num(y, 0), r || 0, sx, num(sy, sx), ox || 0, oy || 0, kx || 0, ky || 0);
      paint();
      a = A; b = B; c = CC; d = D; e = E; f = FF;
    }

    // love.math.newTransform: only what src/core/batch.lua does with it. m: as a to f above
    const Transform = kind('Transform', {
      setMatrix(t, ...l) { if (l.length !== 16) R.fail('This form of setMatrix is not supported in the browser'); t.m = [l[0], l[4], l[1], l[5], l[3], l[7]]; return t; },
      getMatrix: ({ m }) => [m[0], m[2], 0, m[4], m[1], m[3], 0, m[5], 0, 0, 1, 0, 0, 0, 0, 1], release: () => true,
    });
    const newTransform = (...l) => { if (l.length) R.fail('This form of newTransform is not supported in the browser'); const t = new Transform(); t.m = [1, 0, 0, 1, 0, 0]; return t; };

    // love.graphics -------------------------------------------------------------------------------
    let shot = [];
    const G = {
      setColor(r, g, b, a) {
        const s = state;
        if (typeof r === 'number') { s.r = r; s.g = g ?? 0; s.b = b ?? 0; s.a = a ?? 1; } else { [s.r, s.g, s.b, s.a] = colour([r, g, b, a]); }
        setPack();
      },
      getColor: () => [state.r, state.g, state.b, state.a],
      setBackgroundColor(...l) { state.back = colour(l); }, getBackgroundColor: () => state.back.slice(),
      setFont(f) { if (!(f instanceof Font)) R.fail("bad argument #1 to 'setFont' (Font expected)"); state.font = f; }, getFont: usualFont,
      setNewFont(...l) { return state.font = newFont(...l); },
      setLineWidth(w) { state.lineWidth = num(w, 1); }, getLineWidth: () => state.lineWidth, setLineStyle(s) { state.lineStyle = s; }, getLineStyle: () => state.lineStyle,
      setLineJoin(s) { state.lineJoin = s; }, getLineJoin: () => state.lineJoin, setPointSize(n) { state.pointSize = n; }, getPointSize: () => state.pointSize,
      setBlendMode(m, alpha = 'alphamultiply') { if (m !== state.blend || alpha !== state.alpha) { flush(); state.blend = m; state.alpha = alpha; dirtyBlend = true; } }, getBlendMode: () => [state.blend, state.alpha],
      setShader(s) { if ((s || null) !== state.shader) { flush(); state.shader = s || null; } else flush(); }, getShader: () => state.shader || undefined,
      setDefaultFilter(min, mag) { filterMin = min; filterMag = mag ?? min; }, getDefaultFilter: () => [filterMin, filterMag, 1],
      setCanvas(t) {
        if (t instanceof R.Table) t = t.a[0];
        t = t || null;
        if (t === state.canvas) return;
        flush();
        const k = unit();
        state.canvas = t;
        rescale(k);
        target();
        switches++;
      },
      getCanvas: () => state.canvas || undefined,
      setScissor(x, y, w, h) {
        if (x === undefined) { if (state.scissor) { flush(); state.scissor = null; scissor(); } return; }
        if (w < 0 || h < 0) R.fail('Can\'t set scissor with negative width and/or height.');
        flush();
        state.scissor = [x, y, w, h];
        scissor();
      },
      getScissor: () => state.scissor ? state.scissor.slice() : R.VOID,
      intersectScissor(x, y, w, h) {
        const s = state.scissor;
        if (!s) return G.setScissor(x, y, w, h);
        const l = Math.max(x, s[0]), t = Math.max(y, s[1]);
        G.setScissor(l, t, Math.max(0, Math.min(x + w, s[0] + s[2]) - l), Math.max(0, Math.min(y + h, s[1] + s[3]) - t));
      },
      push(what) { stack.push(what === 'all' ? { m: [a, b, c, d, e, f], k: unit(), state: { ...state } } : { m: [a, b, c, d, e, f], k: unit(), state: null }); if (stack.length > 200) R.fail('Maximum stack depth reached (more pushes than pops?)'); },
      pop() {
        const s = stack.pop() || R.fail('Minimum stack depth reached (more pops than pushes?)');
        [a, b, c, d, e, f] = s.m;
        if (s.state) restore(s.state);
        rescale(s.k);
      },
      reset() { restore({ ...fresh(), canvas: null }); a = d = 1; b = c = e = f = 0; dpiOrigin(); },
      origin() { a = d = 1; b = c = e = f = 0; dpiOrigin(); },
      translate(x, y) { e += a * x + c * y; f += b * x + d * y; },
      scale(x, y = x) { a *= x; b *= x; c *= y; d *= y; },
      rotate(r) { const C = Math.cos(r), S = Math.sin(r), A = a * C + c * S, B = b * C + d * S; c = c * C - a * S; d = d * C - b * S; a = A; b = B; },
      // As in LÖVE, the parts of a matrix count in units of the window, not in px
      replaceTransform(t) { G.origin(); G.applyTransform(t); },
      applyTransform(t) { const [A, B, C, D, E, F] = t.m; e += a * E + c * F; f += b * E + d * F; [a, b, c, d] = [a * A + c * B, b * A + d * B, a * C + c * D, b * C + d * D]; },
      shear(x, y) { const A = a + c * y, B = b + d * y; c += a * x; d += b * x; a = A; b = B; },
      transformPoint(x, y) { const k = unit(); return [(a * x + c * y + e) / k, (b * x + d * y + f) / k]; },
      inverseTransformPoint(x, y) { const k = unit(), D = a * d - b * c; x = x * k - e; y = y * k - f; return [(d * x - c * y) / D, (a * y - b * x) / D]; },
      clear(...l) {
        flush();
        const q = l.length && l[0] !== undefined ? colour(l[0] instanceof R.Table ? l : [l[0], l[1] ?? 0, l[2] ?? 0, l[3]]) : state.back;
        gl.clearColor(...q);
        gl.clear(gl.COLOR_BUFFER_BIT);
      },
      draw,
      rectangle(mode, x, y, w, h, rx, ry, n) {
        if (!rx && !ry) {
          if (mode === 'fill') quad(white, x, y, x + w, y + h, 0, 0, 0, 0, pack); else outline([x, y, x + w, y, x + w, y + h, x, y + h]);
          return;
        }
        ry = ry ?? rx;
        rx = Math.min(rx, Math.abs(w / 2)); ry = Math.min(ry, Math.abs(h / 2));
        n = Math.max(1, Math.floor((n ?? Math.max(1, parts(Math.min(rx, w), Math.min(ry, h)))) / 4)) + 1;
        const p = [];
        for (const [cx, cy, from] of [[x + rx, y + ry, Math.PI], [x + w - rx, y + ry, Math.PI * 1.5], [x + w - rx, y + h - ry, 0], [x + rx, y + h - ry, Math.PI / 2]])
          for (let i = 0; i <= n; i++) { const t = from + Math.PI / 2 * i / n; p.push(cx + Math.cos(t) * rx, cy + Math.sin(t) * ry); }
        shape(mode, p);
      },
      circle(mode, x, y, r, n) { G.ellipse(mode, x, y, r, r, n); },
      ellipse(mode, x, y, rx, ry = rx, n) {
        n = round(rx, ry, n);
        const p = [];
        for (let i = 0; i < n; i++) { const t = i / n * 2 * Math.PI; p.push(x + rx * Math.cos(t), y + ry * Math.sin(t)); }
        shape(mode, p);
      },
      arc(mode, kindOf, x, y, r, from, to, n) {
        if (typeof kindOf === 'number') { n = to; to = from; from = r; r = y; y = x; x = kindOf; kindOf = 'pie'; }
        n = round(r, r, n);
        if (r <= 0 || from === to) return;
        if (Math.abs(from - to) >= 2 * Math.PI) return G.circle(mode, x, y, r, n);
        const p = kindOf === 'pie' ? [x, y] : [];
        for (let i = 0; i <= n; i++) { const t = from + (to - from) * i / n; p.push(x + r * Math.cos(t), y + r * Math.sin(t)); }
        if (mode === 'line' && kindOf === 'open') polyline(p, p.length / 2); else shape(mode, p);
      },
      line(...l) { const p = numbers(l); polyline(p, p.length / 2); },
      polygon(mode, ...l) { const p = numbers(l); if (p.length < 6) R.fail('Need at least three vertices to draw a polygon'); shape(mode, p); },
      points(...l) { const p = numbers(l), s = state.pointSize * pixel() / 2; for (let i = 0; i < p.length; i += 2) quad(white, p[i] - s, p[i + 1] - s, p[i] + s, p[i + 1] + s, 0, 0, 0, 0, pack); },
      print(text, ...l) {
        let ft = usualFont();
        if (l[0] instanceof Font) ft = l.shift();
        within(...l.slice(0, 9), ...Array(Math.max(0, 9 - l.length)).fill(undefined), () => {
          let x = 0, y = 0;
          for (const piece of pieces(text)) piece.s.split('\n').forEach((s, i) => { if (i) { x = 0; y += Math.floor(ft.height * ft.line + 0.5); } x = row_(ft, s, x, y, piece.p); });
        });
      },
      printf(text, ...l) {
        let ft = usualFont();
        if (l[0] instanceof Font) ft = l.shift();
        const [x, y, limit, align = 'left', ...rest] = l, all = pieces(text), lines = wrap(ft, text instanceof R.Table ? text.a.filter(v => typeof v === 'string').join('') : R.S(text, 'printf'), limit);
        // the colour of each letter, when there is more than one
        let left = null;
        if (all.length > 1) left = all.map(q => ({ p: q.p, s: [...q.s] }));
        within(x, y, ...rest.slice(0, 7), ...Array(Math.max(0, 7 - rest.length)).fill(undefined), () => {
          lines.forEach((line, i) => {
            const Y = Math.floor(i * ft.height * ft.line + 0.5);
            let X = align === 'right' ? Math.floor(limit - line.w) : align === 'center' ? Math.floor((limit - line.w) / 2) : 0;
            const extra = align === 'justify' && i < lines.length - 1 && line.w >= limit / 2 ? (limit - line.w) / Math.max(1, (line.s.trimEnd().match(/ /g) || []).length) : 0;
            if (!left && !extra) return row_(ft, line.s, X, Y, all[0].p);
            for (const ch of line.s) {
              let p = all[0].p;
              if (left) { while (left.length > 1 && (!left[0].s.length || left[0].s[0] === '\n' && left[0].s.shift())) if (!left[0].s.length) left.shift(); p = left[0].p; left[0].s.shift(); }
              X = row_(ft, ch, X, Y, p) + (ch === ' ' ? extra : 0);
            }
          });
        });
      },
      newImage(data) { if (!(data instanceof ImageData)) data = picture(data); return texture(new Image(), data.w, data.hh, data.data, 1, data.format); },
      newCanvas(w, h, options) {
        const dpi = options instanceof R.Table ? R.index(options, 'dpiscale') ?? G.getDPIScale() : G.getDPIScale();
        w = Math.floor((w ?? G.getWidth()) * dpi + 0.5); h = Math.floor((h ?? G.getHeight()) * dpi + 0.5);
        const t = texture(new Canvas(), w, h, null, dpi);
        t.res.fbo = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, t.res.fbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t.res.tex, 0);
        gl.bindFramebuffer(gl.FRAMEBUFFER, state.canvas ? state.canvas.res.fbo : null);
        return t;
      },
      newQuad(x, y, w, h, sw, sh) { const q = new Quad(); q.x = x; q.y = y; q.w = w; q.hh = h; if (typeof sw === 'number') { q.sw = sw; q.sh = sh; } else { q.sw = sw.w / sw.dpi; q.sh = sw.hh / sw.dpi; } return q; },
      newMesh(list, mode = 'fan') {
        if (!(list instanceof R.Table) || list.a[0] && list.a[0].a[0] instanceof R.Table) R.fail('This form of newMesh is not supported in the browser');
        const m = new Mesh(); m.v = list.a.map(row); m.mode = mode; m.texture = null; return m;
      },
      newShader: text => { const s = newShader(R.show(text)); return s; },
      newFont, newImageFont,
      getWidth: () => canvas.width / G.getDPIScale(), getHeight: () => canvas.height / G.getDPIScale(), getDimensions: () => [G.getWidth(), G.getHeight()],
      getPixelWidth: () => canvas.width, getPixelHeight: () => canvas.height, getPixelDimensions: () => [canvas.width, canvas.height], getDPIScale: () => root.devicePixelRatio || 1,
      getStats: () => R.lib({ drawcalls: lastCalls, canvasswitches: switches, texturememory: memory, images: 0, canvases: 0, fonts: 0, shaderswitches: 0 }),
      getRendererInfo() { const x = gl.getExtension('WEBGL_debug_renderer_info'); return ['WebGL', '2', String(x ? gl.getParameter(x.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR)), String(x ? gl.getParameter(x.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER))]; },
      getImageFormats: () => R.lib(Object.fromEntries(Object.keys(FORMATS).map(k => [k, true]))),
      getSystemLimits: () => R.lib({ texturesize: gl.getParameter(gl.MAX_TEXTURE_SIZE) }), getSupported: () => R.lib({ glsl3: true, fullnpot: true }),
      isActive: () => !gl.isContextLost(), isCreated: () => true, isGammaCorrect: () => false,
      captureScreenshot(to) { shot.push(to); },
      flushBatch: () => flush(),
      present() {
        flush();
        if (shot.length) {
          const todo = shot;
          shot = [];
          for (const to of todo) { const d = read(null); if (typeof to === 'function') to(d); else d.h.encode(d, 'png', to); }
        }
        lastCalls = calls;
        calls = switches = 0;
      },
    };
    // The window counts in larger px than the screen has; canvases with a scale of their own do not
    const unit = () => state.canvas ? state.canvas.dpi : G.getDPIScale();
    // The transformation leads to px of the target: it goes along when the next target counts otherwise. k: the unit it was made for
    const rescale = k => { const n = unit() / k; if (n !== 1) { a *= n; b *= n; c *= n; d *= n; e *= n; f *= n; } };
    const dpiOrigin = () => { const k = unit(); a = d = k; };
    function target() {
      const t = state.canvas;
      gl.bindFramebuffer(gl.FRAMEBUFFER, t ? t.res.fbo : null);
      gl.viewport(0, 0, t ? t.w : canvas.width, t ? t.hh : canvas.height);
      scissor();
    }
    function scissor() {
      const s = state.scissor;
      if (!s) { gl.disable(gl.SCISSOR_TEST); return; }
      const k = unit(), x = Math.floor(s[0] * k), y = Math.floor(s[1] * k), w = Math.floor(s[2] * k), h = Math.floor(s[3] * k);
      gl.enable(gl.SCISSOR_TEST);
      gl.scissor(x, state.canvas ? y : canvas.height - y - h, w, h);
    }
    function restore(s) {
      flush();
      const other = s.canvas !== state.canvas;
      state = s;
      if (other) target(); else scissor();
      dirtyBlend = true;
      setPack();
    }

    // love.font -------------------------------------------------------------------------------------
    const GlyphData = kind('GlyphData', { getWidth: g => g.w, getHeight: g => g.hh, getDimensions: g => [g.w, g.hh], getAdvance: g => g.advance, getBearing: g => [g.left, g.top], getString: g => g.alpha ? R.fromBytes(g.alpha) : '' });
    const Rasterizer = kind('Rasterizer', {
      hasGlyphs: (r, s) => [...codes(s)].every(ch => head(r.file).glyphs.has(ch.codePointAt(0))),
      getGlyphData(r, s) { const x = rasterize(r.file, r.px, typeof s === 'number' ? s : codes(s).codePointAt(0), r.mono), g = new GlyphData(); g.w = x.w; g.hh = x.h; g.left = x.left; g.top = x.top; g.advance = x.advance; g.alpha = x.alpha; return g; },
    });

    return {
      gl, graphics: R.lib(G), resize: () => { flush(); if (!state.canvas) target(); },
      image: R.lib({ newImageData }),
      font: R.lib({ newTrueTypeRasterizer(file, px = 12, how = 'normal') { file = fileOf(file); head(file); const r = new Rasterizer(); r.file = file; r.px = px; r.mono = how === 'mono'; return r; } }),
      newTransform,
      begin: () => { state.canvas = null; target(); G.origin(); },
    };
  };
})(globalThis);
