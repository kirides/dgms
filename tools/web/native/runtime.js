// What compiled Lua (compile.js) needs to run: tables, metatables, errors, coroutines and the libraries of Lua 5.1 (and utf8, bit).
// makeLua() -> R. R.G: the globals; R.load(source, name) -> a function, R.require is the host's (host.js).
'use strict';
(root => {
  const compile = root.compileLua || require('./compile.js').compile;

  function makeLua() {
    const R = {};
    // The named fields of a table lie in an object without a prototype of JavaScript's own, so any name is allowed. A table that takes what it
    // lacks from another (__index = table) has that table's fields as prototype.
    function H() {}
    const BARE = H.prototype = Object.create(null);
    const NONE = Object.freeze([]), VOID = NONE;
    let ids = 0;
    // h: fields with a name; a: 1, 2, 3 ... without a gap at the end; m: all other keys; ni: is there a __newindex?
    class Table {
      constructor(h, a) { this.h = h; this.a = a; this.m = null; this.mt = undefined; this.ni = false; this.id = 0; }
    }
    const own = Object.prototype.hasOwnProperty, has = (h, k) => own.call(h, k);
    class LuaError extends Error {
      constructor(value) { super(typeof value === 'string' ? value : tostring(value)); this.value = value; }
    }
    const shapes = new Map();
    R.shape = key => {
      let K = shapes.get(key);
      if (!K) {
        const names = key.split('\0');
        K = new Function(`return function(${names.map((_, i) => 'a' + i)}){${names.map((n, i) => `this[${JSON.stringify(n)}]=a${i};`).join('')}}`)();
        K.prototype = BARE;
        shapes.set(key, K);
      }
      return K;
    };
    const table = (a = NONE) => new Table(new H(), a);

    const type = v => v === undefined ? 'nil' : v instanceof Table ? 'table' : typeof v === 'object' ? 'userdata' : typeof v;
    const all = v => Array.isArray(v) ? v : [v];
    const first = v => Array.isArray(v) ? v[0] : v;
    const fail = (text, level) => { throw new LuaError(where(level || 1) + text); };

    // "src/x.lua:12: " of the Lua function that is running; level 2: of the one that called it
    function where(level) {
      const lines = frames(new Error().stack);
      const l = lines[level - 1];
      return l ? l + ': ' : '';
    }
    R.names = /((?:[\w.-]+\/)*[\w.-]+\.lua):(\d+)(?::\d+)?\)?$/;
    function frames(stack) {
      const out = [];
      for (const l of String(stack || '').split('\n')) { const m = R.names.exec(l.trim()); if (m) out.push(m[1] + ':' + m[2]); }
      return out;
    }
    // Any error as the value that Lua sees
    function caught(e) {
      if (e instanceof LuaError) return e.value;
      const at = frames(e && e.stack)[0];
      if (e instanceof RangeError && /call stack/.test(e.message)) return (at ? at + ': ' : '') + 'stack overflow';
      return (at ? at + ': ' : '') + (e && e.message || e);
    }

    // Reading and writing -------------------------------------------------------
    function raw(t, k) {
      switch (typeof k) {
        case 'string': return has(t.h, k) ? t.h[k] : undefined;
        case 'number': { if (k >= 1 && k <= t.a.length && (k | 0) === k) return t.a[k - 1]; }     // falls through
        default: return t.m === null ? undefined : t.m.get(k);
      }
    }
    function index(o, k) {
      if (o instanceof Table) {
        for (let n = 0; n < 100; n++) {
          const v = raw(o, k);
          if (v !== undefined || o.mt === undefined) return v;
          const i = raw(o.mt, '__index');
          if (i === undefined) return undefined;
          if (typeof i === 'function') return first(i(o, k));
          if (!(i instanceof Table)) return index(i, k);
          o = i;
        }
        fail('loop in gettable');
      }
      if (typeof o === 'string') return STRING.h[k];
      if (o !== null && typeof o === 'object' && o.h) return typeof k === 'string' ? o.h[k] : undefined;
      return fail(`attempt to index a ${type(o)} value (field '${tostring(k)}')`);
    }
    function put(t, k, v) {
      switch (typeof k) {
        case 'string':
          if (v === undefined) { if (has(t.h, k)) delete t.h[k]; } else t.h[k] = v;
          return;
        case 'number': {
          const n = t.a.length;
          if (k >= 1 && k <= n && (k | 0) === k) {
            if (v !== undefined) { t.a[k - 1] = v; return; }
            if (k < n) { t.a[k - 1] = undefined; return; }
            t.a.pop();
            while (t.a.length && t.a[t.a.length - 1] === undefined) t.a.pop();
            return;
          }
          if (k === n + 1 && v !== undefined) {
            if (n === 0 && t.a === NONE) t.a = [v]; else t.a.push(v);
            if (t.m !== null && t.m.size) {
              t.m.delete(k);
              for (let i = n + 2, x; (x = t.m.get(i)) !== undefined; i++) { t.a.push(x); t.m.delete(i); }
            }
            return;
          }
          if (k !== k) fail('table index is NaN');
          break;
        }
        case 'undefined': fail('table index is nil');
      }
      if (v === undefined) { if (t.m !== null) t.m.delete(k); return; }
      if (t.m === null) t.m = new Map();
      t.m.set(k, v);
    }
    function set(o, k, v) {
      if (!(o instanceof Table)) fail(`attempt to index a ${type(o)} value (field '${tostring(k)}')`);
      if (o.ni && raw(o, k) === undefined) {
        const f = raw(o.mt, '__newindex');
        if (typeof f === 'function') { f(o, k, v); return; }
        if (f !== undefined) { set(f, k, v); return; }
      }
      if (k === '__index' && o.asMeta) fail('__index is set after setmetatable: put it into the table before');
      put(o, k, v);
    }
    function setmetatable(t, mt) {
      if (!(t instanceof Table)) fail(`bad argument #1 to 'setmetatable' (table expected, got ${type(t)})`);
      t.mt = mt;
      t.ni = false;
      let base = BARE;
      if (mt) {
        for (const k of ['__eq', '__lt', '__le', '__add', '__sub', '__mul', '__div', '__concat', '__len', '__unm', '__gc'])
          if (raw(mt, k) !== undefined) fail(`metamethod ${k} is not supported in the browser`);
        t.ni = raw(mt, '__newindex') !== undefined;
        const i = raw(mt, '__index'), mode = raw(mt, '__mode');
        if (i instanceof Table) { base = i.h; mt.asMeta = i !== undefined; }
        if (mode && mode.includes('k') && t.m === null) t.m = new Weak();
      }
      if (Object.getPrototypeOf(t.h) !== base) Object.setPrototypeOf(t.h, base);
      return t;
    }
    // Weak keys; it can't be walked through
    class Weak {
      constructor() { this.objects = new WeakMap(); this.others = new Map(); this.size = 1; }
      for(k) { return typeof k === 'object' || typeof k === 'function' ? this.objects : this.others; }
      get(k) { return this.for(k).get(k); }
      set(k, v) { this.for(k).set(k, v); }
      delete(k) { this.for(k).delete(k); }
      [Symbol.iterator]() { return fail('a table with weak keys can not be walked through in the browser'); }
    }

    class Walk {
      constructor(t) { this.t = t; this.i = 0; this.keys = null; this.rest = null; this.k = undefined; this.v = undefined; }
      step() {
        const t = this.t;
        if (this.keys === null) {
          const a = t.a;
          while (this.i < a.length) {
            const v = a[this.i++];
            if (v !== undefined) { this.k = this.i; this.v = v; return true; }
          }
          this.keys = Object.keys(t.h);
          this.i = 0;
        }
        while (this.i < this.keys.length) {
          const k = this.keys[this.i++], v = t.h[k];
          if (v !== undefined && has(t.h, k)) { this.k = k; this.v = v; return true; }
        }
        if (t.m === null) return false;
        if (this.rest === null) this.rest = t.m[Symbol.iterator]();
        const r = this.rest.next();
        if (r.done) return false;
        this.k = r.value[0]; this.v = r.value[1];
        return true;
      }
    }
    const walks = new WeakMap();                                       // for next(t, k) by hand
    function next(t, k) {
      if (!(t instanceof Table)) fail(`bad argument #1 to 'next' (table expected, got ${type(t)})`);
      let w = k === undefined ? null : walks.get(t);
      if (!w || w.k !== k) {
        w = new Walk(t);
        if (k !== undefined) while (w.step() && w.k !== k);
      }
      if (!w.step()) { walks.delete(t); return undefined; }
      walks.set(t, w);
      return [w.k, w.v];
    }
    const checked = (t, f) => t instanceof Table ? t : fail(`bad argument #1 to '${f}' (table expected, got ${type(t)})`);

    function len(t) {
      if (t instanceof Table) return t.a.length;
      if (typeof t === 'string') return t.length;
      return fail(`attempt to get length of a ${type(t)} value`);
    }

    // Numbers and text ----------------------------------------------------------
    function tonumber(v, base) {
      if (typeof v === 'number') return v;
      if (typeof v !== 'string') return undefined;
      const s = v.trim();
      if (base !== undefined && base !== 10) {
        const n = parseInt(s, base);
        return s && [...s.toLowerCase()].every(c => parseInt(c, base) >= 0) ? n : undefined;
      }
      if (/^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$/.test(s) ) return Number(s);
      const m = /^([+-]?)(0[xX][0-9a-fA-F]+)$/.exec(s);
      return m ? (m[1] === '-' ? -Number(m[2]) : Number(m[2])) : undefined;
    }
    function general(v, digits, alt) {                                 // %.14g
      if (v === 0) return Object.is(v, -0) ? '-0' : '0';
      const e = Number(v.toExponential(digits - 1).split('e')[1]);
      let s = e < -4 || e >= digits ? v.toExponential(digits - 1) : v.toFixed(Math.max(0, digits - 1 - e));
      if (!alt && s.includes('.')) s = s.replace(/\.?0+(e|$)/, '$1');
      return s.replace(/e([+-])(\d)$/, 'e$10$2');
    }
    const special = v => v !== v ? 'nan' : v > 0 ? 'inf' : '-inf';
    const numberText = v => Number.isInteger(v) && Math.abs(v) < 1e14 ? (Object.is(v, -0) ? '-0' : String(v)) : Number.isFinite(v) ? general(v, 14) : special(v);
    const idOf = v => { let i = names.get(v); if (!i) names.set(v, i = '0x' + (++ids * 32 + 0x10000).toString(16).padStart(8, '0')); return i; };
    const names = new WeakMap();
    function tostring(v) {
      switch (typeof v) {
        case 'string': return v;
        case 'number': return numberText(v);
        case 'undefined': return 'nil';
        case 'boolean': return v ? 'true' : 'false';
        case 'function': return 'function: ' + idOf(v);
      }
      if (v instanceof Table) {
        const f = v.mt && raw(v.mt, '__tostring');
        return f ? first(f(v)) : 'table: ' + idOf(v);
      }
      return (v && v.kind || 'userdata') + ': ' + idOf(v);
    }
    const str = v => typeof v === 'string' ? v : typeof v === 'number' ? numberText(v) : fail(`attempt to concatenate a ${type(v)} value`);
    const S = (v, f, n) => typeof v === 'string' ? v : typeof v === 'number' ? numberText(v) : fail(`bad argument #${n || 1} to '${f}' (string expected, got ${v === undefined ? 'no value' : type(v)})`);
    const N = (v, f, n) => {
      if (typeof v === 'number') return v;
      const x = tonumber(v);
      return x !== undefined ? x : fail(`bad argument #${n || 1} to '${f}' (number expected, got ${v === undefined ? 'no value' : type(v)})`);
    };
    const MATH = { add: (a, b) => a + b, sub: (a, b) => a - b, mul: (a, b) => a * b, div: (a, b) => a / b, mod: (a, b) => a - Math.floor(a / b) * b, pow: Math.pow, unm: a => -a };
    function arith(op, a, b) {
      const x = tonumber(a), y = tonumber(b);
      if (x === undefined || y === undefined) fail(`attempt to perform arithmetic on a ${type(x === undefined ? a : b)} value`);
      return MATH[op](x, y);
    }
    function compare(op, a, b) {
      if (typeof a === 'string' && typeof b === 'string' || typeof a === 'number' && typeof b === 'number')
        return op === '<' ? a < b : op === '<=' ? a <= b : op === '>' ? a > b : a >= b;
      return fail(type(a) === type(b) ? `attempt to compare two ${type(a)} values` : `attempt to compare ${type(a)} with ${type(b)}`);
    }
    function callable(f, name) {
      if (typeof f === 'function') return f;
      const c = f instanceof Table && f.mt && raw(f.mt, '__call');
      if (c) return (...a) => c(f, ...a);
      return fail(`attempt to call ${name ? name + ' (' : ''}a ${type(f)} value${name ? ')' : ''}`);
    }
    function method(o, name) {
      const f = index(o, name);
      return typeof f === 'function' ? f : callable(f, `method '${name}'`);
    }

    // Coroutines are generators ---------------------------------------------------
    let running = null;
    class Coroutine { constructor(f) { this.f = f; this.it = null; this.status = 'suspended'; } }
    function gen(g) {
      const f = function (...a) {
        const r = g.apply(undefined, a).next();
        if (!r.done) fail('attempt to yield across a JavaScript function');
        return r.value;
      };
      f.gen = g;
      return f;
    }
    function* lazy(f, ...a) {
      if (f && f.gen) return yield* f.gen(...a);
      return callable(f)(...a);
    }
    function resume(co, a) {
      if (!(co instanceof Coroutine)) fail("bad argument #1 to 'resume' (coroutine expected)");
      if (co.status !== 'suspended') return [false, `cannot resume ${co.status === 'dead' ? 'dead' : 'non-suspended'} coroutine`];
      const before = running;
      if (before) before.status = 'normal';
      running = co;
      co.status = 'running';
      try {
        if (!co.it) {
          if (!co.f.gen) { const r = all(co.f(...a)); co.status = 'dead'; return [true, ...r]; }
          co.it = co.f.gen(...a);
          a = undefined;
        }
        const r = co.it.next(a);
        co.status = r.done ? 'dead' : 'suspended';
        return [true, ...all(r.value)];
      } catch (e) {
        co.status = 'dead';
        co.error = e;
        return [false, caught(e)];
      } finally {
        running = before;
        if (before) before.status = 'running';
      }
    }

    // Patterns of Lua -------------------------------------------------------------
    const isAlpha = c => c >= 65 && c <= 90 || c >= 97 && c <= 122, isDigit = c => c >= 48 && c <= 57;
    const CLASS = {
      a: isAlpha, d: isDigit, l: c => c >= 97 && c <= 122, u: c => c >= 65 && c <= 90, s: c => c === 32 || c >= 9 && c <= 13,
      w: c => isAlpha(c) || isDigit(c), x: c => isDigit(c) || c >= 65 && c <= 70 || c >= 97 && c <= 102, c: c => c < 32 || c === 127,
      g: c => c > 32 && c < 127, p: c => c > 32 && c < 127 && !isAlpha(c) && !isDigit(c), z: c => c === 0,
    };
    // A pattern is taken apart once: a list of steps
    const patterns = new Map();
    function pattern(p) {
      let out = patterns.get(p);
      if (out) return out;
      out = [];
      let i = 0;
      const bits = test => { const b = new Uint8Array(256); for (let c = 0; c < 256; c++) b[c] = test(c) ? 1 : 0; return b; };
      const classOf = c => { const f = CLASS[c.toLowerCase()]; return f ? (c === c.toLowerCase() ? f : x => !f(x)) : x => x === c.charCodeAt(0); };
      const one = () => {
        const c = p[i++];
        if (c === '%') { if (i >= p.length) fail('malformed pattern (ends with \'%\')'); return bits(classOf(p[i++])); }
        if (c === '.') return bits(() => true);
        if (c !== '[') return bits(x => x === c.charCodeAt(0));
        const not = p[i] === '^';
        if (not) i++;
        const tests = [];
        do {
          if (i >= p.length) fail("malformed pattern (missing ']')");
          const d = p[i++];
          if (d === '%') tests.push(classOf(p[i++]));
          else if (p[i] === '-' && i + 1 < p.length && p[i + 1] !== ']') { const lo = d.charCodeAt(0), hi = p.charCodeAt(i + 1); i += 2; tests.push(x => x >= lo && x <= hi); }
          else tests.push(x => x === d.charCodeAt(0));
        } while (p[i] !== ']');
        i++;
        return bits(x => tests.some(t => t(x)) !== not);
      };
      out.anchor = p[0] === '^';
      if (out.anchor) i++;
      while (i < p.length) {
        const c = p[i];
        if (c === '(') { i++; if (p[i] === ')') { i++; out.push({ k: 'here' }); } else out.push({ k: 'open' }); continue; }
        if (c === ')') { i++; out.push({ k: 'close' }); continue; }
        if (c === '$' && i + 1 === p.length) { i++; out.push({ k: 'end' }); continue; }
        if (c === '%' && p[i + 1] === 'b') { out.push({ k: 'balance', x: p.charCodeAt(i + 2), y: p.charCodeAt(i + 3) }); i += 4; continue; }
        if (c === '%' && p[i + 1] === 'f') { i += 2; out.push({ k: 'edge', set: one() }); continue; }
        if (c === '%' && isDigit(p.charCodeAt(i + 1))) { out.push({ k: 'back', n: +p[i + 1] - 1 }); i += 2; continue; }
        const set = one(), q = p[i];
        if (q === '*' || q === '+' || q === '-' || q === '?') i++;
        out.push({ k: q === '*' ? 'most' : q === '+' ? 'some' : q === '-' ? 'least' : q === '?' ? 'maybe' : 'one', set });
      }
      if (patterns.size > 500) patterns.clear();
      patterns.set(p, out);
      return out;
    }
    // Where the match of steps from n on ends that begins at i, or -1. caps: [from, to] each, to -1: open, -2: a place
    function run(s, i, steps, n, caps) {
      for (; n < steps.length; n++) {
        const t = steps[n];
        switch (t.k) {
          case 'one': if (i < s.length && t.set[s.charCodeAt(i)]) { i++; continue; } return -1;
          case 'most': case 'some': {
            let j = i;
            while (j < s.length && t.set[s.charCodeAt(j)]) j++;
            const least = t.k === 'some' ? i + 1 : i;
            if (n + 1 === steps.length) return j >= least ? j : -1;
            for (; j >= least; j--) { const r = run(s, j, steps, n + 1, caps); if (r >= 0) return r; }
            return -1;
          }
          case 'least':
            for (;;) {
              const r = run(s, i, steps, n + 1, caps);
              if (r >= 0) return r;
              if (i < s.length && t.set[s.charCodeAt(i)]) i++; else return -1;
            }
          case 'maybe':
            if (i < s.length && t.set[s.charCodeAt(i)]) { const r = run(s, i + 1, steps, n + 1, caps); if (r >= 0) return r; }
            continue;
          case 'open': case 'here': {
            caps.push([i, t.k === 'here' ? -2 : -1]);
            const size = caps.length, r = run(s, i, steps, n + 1, caps);
            if (r < 0) caps.length = size - 1;
            return r;
          }
          case 'close': {
            let c = caps.length - 1;
            while (c >= 0 && caps[c][1] !== -1) c--;
            if (c < 0) fail('invalid pattern capture');
            const cap = caps[c];
            cap[1] = i;
            const r = run(s, i, steps, n + 1, caps);
            if (r < 0) cap[1] = -1;
            return r;
          }
          case 'end': if (i === s.length) continue; return -1;
          case 'balance': {
            if (s.charCodeAt(i) !== t.x) return -1;
            let depth = 1, j = i + 1;
            for (; j < s.length; j++) { const c = s.charCodeAt(j); if (c === t.y) { if (--depth === 0) break; } else if (c === t.x) depth++; }
            if (j >= s.length) return -1;
            i = j + 1;
            continue;
          }
          case 'edge': if (!t.set[i ? s.charCodeAt(i - 1) : 0] && t.set[i < s.length ? s.charCodeAt(i) : 0]) continue; return -1;
          case 'back': { const c = caps[t.n], w = s.slice(c[0], c[1]); if (s.startsWith(w, i)) { i += w.length; continue; } return -1; }
        }
      }
      return i;
    }
    const got = (s, c) => c[1] === -1 ? fail('unfinished capture') : c[1] === -2 ? c[0] + 1 : s.slice(c[0], c[1]);
    const begin = (s, i) => i === undefined ? 0 : i > 0 ? i - 1 : i < 0 ? Math.max(0, s.length + i) : 0;
    function find(s, p, init, bare) {
      s = S(s, 'find'); p = S(p, 'find', 2);
      const from = begin(s, init);
      if (from > s.length) return undefined;
      if (bare !== undefined && bare !== false || !/[\^$*+?.([%-]/.test(p)) { const i = s.indexOf(p, from); return i < 0 ? undefined : [i + 1, i + p.length]; }
      const steps = pattern(p);
      for (let i = from; i <= s.length; i++) {
        const caps = [], e = run(s, i, steps, 0, caps);
        if (e >= 0) return [i + 1, e, ...caps.map(c => got(s, c))];
        if (steps.anchor) break;
      }
      return undefined;
    }
    function match(s, p, init) {
      s = S(s, 'match'); p = S(p, 'match', 2);
      const steps = pattern(p);
      for (let i = begin(s, init); i <= s.length; i++) {
        const caps = [], e = run(s, i, steps, 0, caps);
        if (e >= 0) return caps.length ? caps.map(c => got(s, c)) : s.slice(i, e);
        if (steps.anchor) break;
      }
      return undefined;
    }
    function gmatch(s, p) {
      s = S(s, 'gmatch');
      const steps = pattern(S(p, 'gmatch', 2));
      let i = 0;
      return () => {
        for (; i <= s.length; i++) {
          const caps = [], e = run(s, i, steps, 0, caps);
          if (e < 0) continue;
          const r = caps.length ? caps.map(c => got(s, c)) : s.slice(i, e);
          i = e === i ? e + 1 : e;
          return r;
        }
        return undefined;
      };
    }
    function gsub(s, p, by, most = Infinity) {
      s = S(s, 'gsub'); p = S(p, 'gsub', 2);
      if (typeof by === 'number') by = numberText(by);
      const steps = pattern(p);
      let i = 0, n = 0, out = '', kept = 0;
      while (n < most) {
        const caps = [], e = run(s, i, steps, 0, caps);
        if (e >= 0) {
          n++;
          const whole = s.slice(i, e);
          let r;
          if (typeof by === 'string') r = by.includes('%') ? by.replace(/%([\s\S])/g, (_, c) => {
            if (c === '0') return whole;
            if (!isDigit(c.charCodeAt(0))) return c;
            return caps.length ? tostring(got(s, caps[c - 1] || fail('invalid capture index'))) : whole;
          }) : by;
          else if (typeof by === 'function') r = first(by(...(caps.length ? caps.map(c => got(s, c)) : [whole])));
          else r = index(by, caps.length ? got(s, caps[0]) : whole);
          if (r === undefined || r === false) r = whole;
          else if (typeof r === 'number') r = numberText(r);
          else if (typeof r !== 'string') fail(`invalid replacement value (a ${type(r)})`);
          out += s.slice(kept, i) + r;
          kept = e;
        }
        if (e > i) i = e; else if (i < s.length) i++; else break;
        if (steps.anchor) break;
      }
      return [n ? out + s.slice(kept) : s, n];
    }

    function format(f, ...a) {
      let n = 0;
      return S(f, 'format').replace(/%(?:%|([-+ #0]*)(\d*)(?:\.(\d*))?([a-zA-Z]))/g, (all_, flags, width, precision, c) => {
        if (all_ === '%%') return '%';
        const v = a[n++], prec = precision === undefined ? undefined : +precision || 0;
        if (n > a.length) fail(`bad argument #${n + 1} to 'format' (no value)`);
        let s, sign = '';
        const num = () => { const x = N(v, 'format', n + 1); if (x < 0 || Object.is(x, -0)) { sign = '-'; return -x; } sign = flags.includes('+') ? '+' : flags.includes(' ') ? ' ' : ''; return x; };
        switch (c) {
          case 'd': case 'i': { const x = num(); s = Number.isFinite(x) ? BigInt(Math.floor(x)).toString() : '2147483648'; if (s === '0' && sign === '-') sign = ''; if (prec !== undefined) s = s.padStart(prec, '0'); break; }
          case 'u': s = String(Math.floor(N(v, 'format', n + 1))); break;
          case 'x': case 'X': case 'o': {
            let x = Math.trunc(N(v, 'format', n + 1));
            s = (x < 0 ? BigInt.asUintN(64, BigInt(x)) : BigInt(x)).toString(c === 'o' ? 8 : 16);
            if (prec !== undefined) s = s.padStart(prec, '0');
            if (flags.includes('#') && x !== 0) s = '0x' + s;
            if (c === 'X') s = s.toUpperCase();
            break;
          }
          case 'c': s = String.fromCharCode(N(v, 'format', n + 1)); break;
          case 'e': case 'E': case 'f': case 'F': case 'g': case 'G': {
            const x = num();
            if (!Number.isFinite(x)) s = x !== x ? 'nan' : 'inf';
            else if (c === 'f' || c === 'F') s = fixed(x, prec ?? 6);
            else if (c === 'e' || c === 'E') s = x.toExponential(prec ?? 6).replace(/e([+-])(\d)$/, 'e$10$2');
            else s = general(x, prec === 0 ? 1 : prec ?? 6, flags.includes('#'));
            if (c === 'E' || c === 'G') s = s.toUpperCase();
            break;
          }
          case 's': s = tostring(v); if (prec !== undefined) s = s.slice(0, prec); break;
          case 'q': return '"' + S(v, 'format', n + 1).replace(/[\\"\n]/g, '\\$&').replace(/\r/g, '\\r').replace(/\0/g, '\\000') + '"';
          default: fail(`invalid option '%${c}' to 'format'`);
        }
        const w = +width || 0;
        if (flags.includes('-')) return (sign + s).padEnd(w);
        if (flags.includes('0') && c !== 's') return sign + s.padStart(w - sign.length, '0');
        return (sign + s).padStart(w);
      });
    }
    // toFixed rounds the exact value like C does, but only up to 1e21 and 100 digits
    const fixed = (x, n) => x < 1e21 ? x.toFixed(Math.min(n, 100)) : BigInt(x).toString() + (n ? '.' + '0'.repeat(n) : '');

    const lib = o => { const t = table(); for (const k in o) t.h[k] = o[k]; return t; };
    const STRING = lib({
      find, match, gmatch, gsub, format,
      sub(s, i, j) {
        s = S(s, 'sub');
        const n = s.length;
        i = i === undefined ? 1 : i < 0 ? Math.max(1, n + Math.ceil(i) + 1) : i < 1 ? 1 : Math.floor(i);
        j = j === undefined ? n : j < 0 ? n + Math.ceil(j) + 1 : Math.floor(j);
        return s.slice(i - 1, Math.max(0, j));
      },
      byte(s, i, j) {
        if (typeof s === 'string' && j === undefined && i > 0) { const c = s.charCodeAt(i - 1); return c === c ? c : VOID; }
        if (typeof s === 'string' && i > 0 && j === i + 1 && j <= s.length) return [s.charCodeAt(i - 1), s.charCodeAt(i)];
        s = S(s, 'byte');
        i = i === undefined ? 1 : i < 0 ? s.length + i + 1 : i;
        j = j === undefined ? i : j < 0 ? s.length + j + 1 : Math.min(j, s.length);
        const out = [];
        for (let k = Math.max(1, i); k <= j && k <= s.length; k++) out.push(s.charCodeAt(k - 1));
        return out;
      },
      char(...a) {
        if (a.length === 1 && a[0] >= 0 && a[0] < 256) return String.fromCharCode(a[0]);
        for (let i = 0; i < a.length; i++) if (!(a[i] >= 0 && a[i] < 256)) fail(`bad argument #${i + 1} to 'char' (invalid value)`);
        return String.fromCharCode(...a);
      },
      rep: (s, n) => S(s, 'rep').repeat(Math.max(0, Math.floor(N(n, 'rep', 2)))),
      len: s => S(s, 'len').length,
      lower: s => S(s, 'lower').replace(/[A-Z]+/g, x => x.toLowerCase()),
      upper: s => S(s, 'upper').replace(/[a-z]+/g, x => x.toUpperCase()),
      reverse: s => [...S(s, 'reverse')].reverse().join(''),
    });
    // s:sub(...) is looked up like the field of a table
    Object.defineProperty(String.prototype, 'h', { value: STRING.h, configurable: true });

    // Each function is written out: the browser can only build Math.floor into the code that calls it when it is not one of many here.
    const math = lib({
      floor: x => Math.floor(typeof x === 'number' ? x : N(x, 'floor')), ceil: x => Math.ceil(typeof x === 'number' ? x : N(x, 'ceil')), abs: x => Math.abs(typeof x === 'number' ? x : N(x, 'abs')), sqrt: x => Math.sqrt(typeof x === 'number' ? x : N(x, 'sqrt')), sin: x => Math.sin(typeof x === 'number' ? x : N(x, 'sin')),
      cos: x => Math.cos(typeof x === 'number' ? x : N(x, 'cos')), tan: x => Math.tan(typeof x === 'number' ? x : N(x, 'tan')), asin: x => Math.asin(typeof x === 'number' ? x : N(x, 'asin')), acos: x => Math.acos(typeof x === 'number' ? x : N(x, 'acos')), atan: x => Math.atan(typeof x === 'number' ? x : N(x, 'atan')),
      exp: x => Math.exp(typeof x === 'number' ? x : N(x, 'exp')), log10: x => Math.log10(typeof x === 'number' ? x : N(x, 'log10')), rad: x => N(x, 'rad') * Math.PI / 180, deg: x => N(x, 'deg') * 180 / Math.PI,
      log: (x, b) => b === undefined ? Math.log(N(x, 'log')) : b === 10 ? Math.log10(x) : Math.log(x) / Math.log(b),
      atan2: (y, x) => Math.atan2(N(y, 'atan2'), N(x, 'atan2', 2)), pow: (a, b) => Math.pow(a, b), fmod: (a, b) => a % b,
      min(a, b, c) {
        if (typeof a === 'number' && typeof b === 'number' && arguments.length === 2) return b < a ? b : a;
        let m = N(a, 'min');
        for (let i = 1; i < arguments.length; i++) { const v = N(arguments[i], 'min', i + 1); if (v < m) m = v; }
        return m;
      },
      max(a, b, c) {
        if (typeof a === 'number' && typeof b === 'number' && arguments.length === 2) return b > a ? b : a;
        let m = N(a, 'max');
        for (let i = 1; i < arguments.length; i++) { const v = N(arguments[i], 'max', i + 1); if (v > m) m = v; }
        return m;
      },
      modf: x => { const i = Math.trunc(x); return [i, Number.isFinite(x) ? x - i : 0]; }, pi: Math.PI, huge: Infinity,
      frexp: x => { if (!x) return [0, 0]; const e = Math.floor(Math.log2(Math.abs(x))) + 1; return [x / 2 ** e, e]; }, ldexp: (m, e) => m * 2 ** e,
      random(a, b) {
        const r = random();
        if (a === undefined) return r;
        if (b === undefined) { b = a; a = 1; }
        if (a > b) fail("bad argument #1 to 'random' (interval is empty)");
        return Math.floor(r * (Math.floor(b) - Math.floor(a) + 1)) + Math.floor(a);
      },
      randomseed(s) { seed = Math.floor(s) >>> 0 || 1; },
    });
    let seed = (Math.random() * 2 ** 32) >>> 0 || 1;
    const random = () => { seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5; seed >>>= 0; return seed / 2 ** 32; };

    const tables = lib({
      concat(t, sep, i, j) {
        checked(t, 'concat');
        sep = sep === undefined ? '' : tostring(sep);
        const a = t.a;
        i = i === undefined ? 1 : i;
        j = j === undefined ? a.length : j;
        if (i === 1 && j === a.length && a.every(x => typeof x === 'string')) return a.join(sep);
        const out = [];
        for (let k = i; k <= j; k++) {
          const v = raw(t, k);
          out.push(typeof v === 'string' ? v : typeof v === 'number' ? numberText(v) : fail(`invalid value (${type(v)}) at index ${k} in table for 'concat'`));
        }
        return out.join(sep);
      },
      insert(t, ...r) {
        checked(t, 'insert');
        if (r.length < 2) { put(t, t.a.length + 1, r[0]); return VOID; }
        const [at, v] = r, n = t.a.length;
        if (at >= 1 && at <= n && v !== undefined) t.a.splice(at - 1, 0, v); else put(t, at, v);
        return VOID;
      },
      remove(t, at) {
        checked(t, 'remove');
        const n = t.a.length;
        if (n === 0) return undefined;
        if (at === undefined || at === n) { const v = t.a[n - 1]; put(t, n, undefined); return v; }
        if (at < 1 || at > n) return undefined;
        const v = t.a.splice(at - 1, 1)[0];
        while (t.a.length && t.a[t.a.length - 1] === undefined) t.a.pop();
        return v;
      },
      sort(t, before) {
        checked(t, 'sort');
        if (t.a.length < 2) return VOID;
        const less = before ? (a, b) => { const r = first(before(a, b)); return r !== undefined && r !== false; } : (a, b) => typeof a === 'number' && typeof b === 'number' ? a < b : compare('<', a, b);
        t.a.sort((a, b) => less(a, b) ? -1 : less(b, a) ? 1 : 0);
        return VOID;
      },
      maxn: t => { let n = t.a.length; if (t.m) for (const k of t.m.keys()) if (typeof k === 'number' && k > n) n = k; return n; },
    });
    const unpack = (t, i = 1, j = t.a.length) => {
      if (i === 1 && j === t.a.length) return t.a.slice();
      const out = [];
      for (let k = i; k <= j; k++) out.push(raw(t, k));
      return out;
    };

    const pcall = (f, ...a) => { try { return [true, ...all(callable(f)(...a))]; } catch (e) { return [false, caught(e)]; } };
    pcall.gen = function* (f, ...a) { try { return [true, ...all(yield* lazy(f, ...a))]; } catch (e) { return [false, caught(e)]; } };
    const xpcall = (f, handler, ...a) => {
      try { return [true, ...all(callable(f)(...a))]; } catch (e) {
        const before = R.failing;
        R.failing = e;                                                 // for debug.traceback in the handler
        try { return [false, ...all(handler(caught(e)))]; } finally { R.failing = before; }
      }
    };
    const yielding = () => fail(running ? 'attempt to yield across a JavaScript function' : 'attempt to yield from outside a coroutine');
    yielding.gen = function* (...a) { return yield a; };
    const co = lib({
      create: f => new Coroutine(callable(f)), resume: (c, ...a) => resume(c, a), status: c => c.status, running: () => running || undefined,
      yield: yielding,
      wrap: f => { const c = new Coroutine(callable(f)); return (...a) => { const r = resume(c, a); if (!r[0]) throw c.error || new LuaError(r[1]); return r.slice(1); }; },
    });

    // Text with one character per byte <-> UTF-16
    const utf8 = new TextDecoder(), bytes = new TextEncoder();
    const PLAIN = /^[\x00-\x7f]*$/;
    R.fromBytes = b => { let s = ''; for (let i = 0; i < b.length; i += 8192) s += String.fromCharCode.apply(null, b.subarray(i, i + 8192)); return s; };
    R.toBytes = s => { const b = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i); return b; };
    R.show = s => PLAIN.test(s) ? s : utf8.decode(R.toBytes(s));
    R.read = s => PLAIN.test(s) ? s : R.fromBytes(bytes.encode(s));
    const size = c => c < 0x80 ? 1 : c < 0xc0 ? 0 : c < 0xe0 ? 2 : c < 0xf0 ? 3 : 4;
    const at = (s, i, n) => i === undefined ? n : i < 0 ? s.length + i + 1 : i;
    const codepoint = (s, i) => {                                       // i from 0; null when it is no UTF-8
      const n = size(s.charCodeAt(i));
      if (!n || i + n > s.length) return null;
      let c = n === 1 ? s.charCodeAt(i) : s.charCodeAt(i) & (0x7f >> n);
      for (let k = 1; k < n; k++) { const b = s.charCodeAt(i + k); if ((b & 0xc0) !== 0x80) return null; c = c * 64 + (b & 63); }
      return [c, n];
    };
    const utf = lib({
      char: (...a) => R.read(String.fromCodePoint(...a)), charpattern: '[\0-\x7F\xC2-\xF4][\x80-\xBF]*',
      len(s, i, j) {
        i = at(s, i, 1) - 1; j = at(s, j, s.length);
        let n = 0;
        while (i < j) { const c = codepoint(s, i); if (!c) return [undefined, i + 1]; i += c[1]; n++; }
        return n;
      },
      offset(s, n, i) {
        const cont = k => (s.charCodeAt(k) & 0xc0) === 0x80;
        let p = at(s, i, n > 0 ? 1 : s.length + 1) - 1;
        if (n === 0) { while (p > 0 && cont(p)) p--; return p + 1; }
        if (cont(p)) fail('initial position is a continuation byte');
        if (n < 0) { while (n < 0 && p > 0) { do p--; while (p > 0 && cont(p)); n++; } } else { n--; while (n > 0 && p < s.length) { do p++; while (cont(p)); n--; } }
        return n === 0 ? p + 1 : undefined;
      },
      codepoint(s, i, j) {
        i = at(s, i, 1); j = at(s, j, i);
        const out = [];
        for (let p = i - 1; p < j;) { const c = codepoint(s, p) || fail('invalid UTF-8 code'); out.push(c[0]); p += c[1]; }
        return out;
      },
      codes: s => [(_, p) => { p = p === 0 ? 0 : p - 1 + codepoint(s, p - 1)[1]; if (p >= s.length) return undefined; return [p + 1, (codepoint(s, p) || fail('invalid UTF-8 code'))[0]]; }, s, 0],
    });
    const bit = lib({
      tobit: a => a | 0, bnot: a => ~a, band(a, b) { a &= b === undefined ? -1 : b; for (let i = 2; i < arguments.length; i++) a &= arguments[i]; return a; },
      bor(a, b) { a |= b; for (let i = 2; i < arguments.length; i++) a |= arguments[i]; return a; },
      bxor(a, b) { a ^= b; for (let i = 2; i < arguments.length; i++) a ^= arguments[i]; return a; },
      lshift: (a, n) => a << n, rshift: (a, n) => (a >>> n) | 0, arshift: (a, n) => a >> n, rol: (a, n) => a << n | a >>> (32 - n & 31), ror: (a, n) => a >>> n | a << (32 - n & 31),
      tohex: (a, n = 8) => (a >>> 0).toString(16).padStart(8, '0').slice(-n), bswap: a => (a >>> 24 | a >>> 8 & 0xff00 | a << 8 & 0xff0000 | a << 24) | 0,
    });

    function load(source, name) {
      const code = compile(source, name);
      const make = (0, eval)(`(function(R){${code}})\n//# sourceURL=${name}`);
      return make(R);
    }
    const G = lib({
      type: (...a) => a.length ? type(a[0]) : fail("bad argument #1 to 'type' (value expected)"), tostring, tonumber, next, setmetatable, pcall, xpcall, unpack,
      rawget: raw, rawset: (t, k, v) => { put(t, k, v); return t; }, rawequal: (a, b) => a === b,
      getmetatable: t => { const m = t instanceof Table ? t.mt : typeof t === 'string' ? META : undefined; return m && raw(m, '__metatable') || m; },
      pairs: t => [next, checked(t, 'pairs'), undefined], ipairs: t => [(s, i) => { const v = index(s, i + 1); return v === undefined ? undefined : [i + 1, v]; }, checked(t, 'ipairs'), 0],
      select: (n, ...a) => n === '#' ? a.length : a.slice(n < 0 ? a.length + n : n - 1),
      error(v, level = 1) { throw new LuaError(typeof v === 'string' && level > 0 ? where(level) + v : v); },
      assert: (...a) => { if (a[0] === undefined || a[0] === false) throw new LuaError(a.length > 1 ? a[1] : 'assertion failed!'); return a; },
      print: (...a) => { R.print(a.map(tostring).join('\t')); return VOID; },
      collectgarbage: what => what === 'count' ? (root.performance?.memory?.usedJSHeapSize || 0) / 1024 : 0,
      setfenv: (f, e) => { if (f && f.env) f.env(e); else fail('setfenv works only for loaded files in the browser'); return f; }, getfenv: () => G,
      loadstring: (s, n) => { try { return load(s, (n || 'string').replace(/^[@=]/, '')); } catch (e) { return [undefined, e.message]; } },
      _VERSION: 'Lua 5.1', string: STRING, math, table: tables, coroutine: co,
      debug: lib({ traceback(a, b) {
        const text = typeof a === 'string' ? a : typeof b === 'string' ? b : '';
        const e = a instanceof Coroutine ? a.error : R.failing;
        return `${text}${text ? '\n' : ''}stack traceback:\n\t${frames((e || new Error()).stack).join('\n\t')}`;
      } }),
      os: lib({ time(t) {
        if (!t) return Math.floor(Date.now() / 1000);
        const f = k => { const v = tonumber(index(t, k)); return v; };
        return Math.floor(new Date(f('year'), f('month') - 1, f('day'), f('hour') ?? 12, f('min') ?? 0, f('sec') ?? 0).getTime() / 1000);
      }, clock: () => performance.now() / 1000, date, getenv: () => undefined, difftime: (a, b) => a - b }),
    });
    const META = table();
    META.h.__index = STRING;
    G.h._G = G;
    const DAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    function date(f = '%c', t = Date.now() / 1000) {
      let d = new Date(t * 1000);
      if (f[0] === '!') { f = f.slice(1); d = new Date(t * 1000 + d.getTimezoneOffset() * 60000); }
      const yday = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(d.getFullYear(), 0, 1)) / 864e5) + 1;
      if (f.startsWith('*t')) return lib({ year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate(), hour: d.getHours(), min: d.getMinutes(), sec: d.getSeconds(), wday: d.getDay() + 1, yday, isdst: false });
      const two = n => String(n).padStart(2, '0');
      const F = { Y: () => d.getFullYear(), y: () => two(d.getFullYear() % 100), m: () => two(d.getMonth() + 1), d: () => two(d.getDate()), H: () => two(d.getHours()), I: () => two(d.getHours() % 12 || 12),
        M: () => two(d.getMinutes()), S: () => two(d.getSeconds()), p: () => d.getHours() < 12 ? 'AM' : 'PM', A: () => DAYS[d.getDay()], a: () => DAYS[d.getDay()].slice(0, 3), B: () => MONTHS[d.getMonth()],
        b: () => MONTHS[d.getMonth()].slice(0, 3), j: () => String(yday).padStart(3, '0'), w: () => d.getDay(), x: () => date('%m/%d/%y', t), X: () => date('%H:%M:%S', t), c: () => date('%a %b %d %H:%M:%S %Y', t), '%': () => '%' };
      return f.replace(/%(.)/g, (w, c) => F[c] ? F[c]() : w);
    }

    return Object.assign(R, {
      H, Table, NONE, VOID, LuaError, G, lib, table, all, first, index, set, raw, put, len, str, arith, compare, callable, method, gen, lazy, load, tostring, tonumber, fail, caught,
      frames, type, utf8: utf, bit, S, N, pcall, xpcall,
      num: v => typeof v === 'number' ? v : tonumber(v) ?? fail("'for' limit must be a number"),
      chunk: (f, env) => { f.env = env; return f; },
      list: a => { while (a.length && a[a.length - 1] === undefined) a.pop(); return a; },
      fill: (t, pairs) => { for (const [k, v] of pairs) if (v !== undefined) put(t, k, v); return t; },
      table: Object.assign((t => t instanceof Table ? t : fail(`bad argument #1 to 'ipairs' (table expected, got ${type(t)})`)), {}), newTable: table,
      walk: t => new Walk(checked(t, 'pairs')),
      print: s => console.log(R.show(s)),
    });
  }

  root.makeLua = makeLua;
  if (typeof module === 'object') module.exports = { makeLua };
})(globalThis);
