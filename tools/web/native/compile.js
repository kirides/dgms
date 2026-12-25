// Lua 5.1 to JavaScript. compile(source, name) -> the text of a JavaScript function body that is given `R` (runtime.js) and returns the chunk.
//
// How Lua looks in JavaScript:
//   nil undefined, numbers and booleans as they are, strings: one character per byte, tables: R.Table, functions: functions.
//   A call that gives not exactly one value gives an Array of them. No Lua value is ever an Array.
//   t.name is read as t.h.name, so that the browser can remember where it lies; what is not there goes to R.index (metatables, errors).
//   Every line of Lua stays on its line, so that a JavaScript stack names the lines of the Lua files.
//   Functions that may yield become generators (R.gen): those that call something named as such a function, see `yields`.
'use strict';
(root => {
  const KEY = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while'.split(' '));
  const LEFT = { or: 1, and: 2, '<': 3, '>': 3, '<=': 3, '>=': 3, '~=': 3, '==': 3, '..': 5, '+': 6, '-': 6, '*': 7, '/': 7, '%': 7, '^': 10 };
  const RIGHT = { ...LEFT, '..': 4, '^': 9 };
  const UNARY = 8;

  function lex(src, name) {
    const out = [];
    let i = 0, line = 1;
    if (src.includes('\r')) src = src.replace(/\r\n?/g, '\n');
    const n = src.length;
    const fail = m => { throw new SyntaxError(`${name}:${line}: ${m}`); };
    if (src[0] === '#') while (i < n && src[i] !== '\n') i++;
    const long = () => {                                               // at [[ or [=[ ; returns the text or null
      let j = i + 1, eq = 0;
      while (src[j] === '=') { j++; eq++; }
      if (src[j] !== '[') return null;
      const close = ']' + '='.repeat(eq) + ']', end = src.indexOf(close, j + 1);
      if (end < 0) fail('unfinished long string');
      let s = src.slice(j + 1, end);
      i = end + close.length;
      for (const c of s) if (c === '\n') line++;
      return s[0] === '\n' ? s.slice(1) : s;
    };
    const ESC = { n: '\n', t: '\t', r: '\r', a: '\x07', b: '\b', f: '\f', v: '\v', '\n': '\n' };
    const number = /0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/y, word = /[A-Za-z_]\w*/y;
    while (i < n) {
      const c = src[i], at = line;
      if (c === '\n') { line++; i++; continue; }
      if (c === ' ' || c === '\t') { i++; continue; }
      if (c === '-' && src[i + 1] === '-') {
        i += 2;
        if (src[i] === '[' && long() !== null) continue;
        while (i < n && src[i] !== '\n') i++;
        continue;
      }
      word.lastIndex = i;
      let m = word.exec(src);
      if (m) { i = word.lastIndex; out.push({ t: KEY.has(m[0]) ? m[0] : 'name', v: m[0], line: at }); continue; }
      number.lastIndex = i;
      m = number.exec(src);
      if (m) { i = number.lastIndex; if (/\w/.test(src[i] || '')) fail('malformed number'); out.push({ t: 'number', v: Number(m[0]), line: at }); continue; }
      if (c === '"' || c === "'") {
        let s = '';
        for (i++; src[i] !== c; i++) {
          if (i >= n || src[i] === '\n') fail('unfinished string');
          if (src[i] !== '\\') { s += src[i]; continue; }
          const e = src[++i], d = /\d{1,3}/y;
          d.lastIndex = i;
          const dec = d.exec(src);
          if (dec) { s += String.fromCharCode(+dec[0]); i += dec[0].length - 1; }
          else if (e === 'x' && /^[0-9a-fA-F]{2}$/.test(src.substr(i + 1, 2))) { s += String.fromCharCode(parseInt(src.substr(i + 1, 2), 16)); i += 2; }
          else { if (e === '\n') line++; s += e in ESC ? ESC[e] : e; }
        }
        i++;
        out.push({ t: 'string', v: s, line: at });
        continue;
      }
      if (c === '[') { const s = long(); if (s !== null) { out.push({ t: 'string', v: s, line: at }); continue; } }
      const three = src.substr(i, 3), two = src.substr(i, 2);
      const op = three === '...' ? three : ['==', '~=', '<=', '>=', '..'].includes(two) ? two : c;
      if (!'+-*/%^#<>=(){}[];:,...==~=<=>='.includes(op) || op === '~') fail(`unexpected symbol near '${c}'`);
      i += op.length;
      out.push({ t: op, line: at });
    }
    out.push({ t: 'eof', line });
    return out;
  }

  // Tree: { k: kind, line, ... }. Locals are one object per declaration: { name, js, sets: values given to it, param, taint }.
  function parse(src, name) {
    const toks = lex(src, name);
    let p = 0, tok = toks[0], fn = null, scope = null, serial = 0;
    const next = () => { const t = tok; tok = toks[++p]; return t; };
    const fail = m => { throw new SyntaxError(`${name}:${tok.line}: ${m} near '${tok.v ?? (tok.t === 'eof' ? '<eof>' : tok.t)}'`); };
    const take = t => tok.t === t ? next() : null;
    const need = t => tok.t === t ? next() : fail(`'${t}' expected`);
    const declare = (n, more) => {
      const l = { name: n, js: `${n}$${++serial}`, sets: [], fn, ...more };
      scope.names.set(n, l);
      return l;
    };
    const find = n => { for (let s = scope; s; s = s.up) if (s.names.has(n)) return s.names.get(n); return null; };
    const inScope = f => { scope = { up: scope, names: new Map() }; const r = f(); scope = scope.up; return r; };
    const block = () => inScope(body);
    const ends = () => ['eof', 'end', 'else', 'elseif', 'until'].includes(tok.t);
    function body() {
      const out = [];
      while (!ends()) {
        const s = statement();
        if (s) out.push(s);
        take(';');
        if (s && (s.k === 'return' || s.k === 'break')) { if (!ends()) fail("'end' expected"); break; }
      }
      return out;
    }
    function func(line, self) {
      const f = { k: 'function', line, params: [], up: fn, vararg: false, calls: [] };
      fn = f;
      inScope(() => {
        if (self) f.params.push(declare('self', { param: true }));
        need('(');
        while (tok.t !== ')') {
          if (take('...')) { f.vararg = true; break; }
          f.params.push(declare(need('name').v, { param: true }));
          if (!take(',')) break;
        }
        need(')');
        f.body = body();
      });
      f.end = tok.line;
      need('end');
      fn = f.up;
      return f;
    }
    function variable(t) {
      const l = find(t.v);
      return l ? { k: 'local', l, line: t.line } : { k: 'global', name: t.v, line: t.line };
    }
    function table() {
      const t = { k: 'table', line: tok.line, list: [], named: [] };
      need('{');
      while (tok.t !== '}') {
        if (tok.t === 'name' && toks[p + 1].t === '=') {
          const key = { k: 'string', v: next().v, line: tok.line };
          next();
          t.named.push([key, expr()]);
        } else if (take('[')) {
          const key = expr();
          need(']'); need('=');
          t.named.push([key, expr()]);
        } else { t.list.push(expr()); }
        if (!take(',') && !take(';')) break;
      }
      need('}');
      return t;
    }
    function primary() {
      let e;
      if (tok.t === 'name') e = variable(next());
      else if (tok.t === '(') { const line = next().line; const inner = expr(); need(')'); e = { k: 'paren', e: inner, line }; } else fail('unexpected symbol');
      for (;;) {
        const line = tok.line;
        if (take('.')) e = { k: 'index', o: e, i: { k: 'string', v: need('name').v, line }, line };
        else if (take('[')) { e = { k: 'index', o: e, i: expr(), line }; need(']'); }
        else if (take(':')) { const m = need('name').v; e = call({ k: 'method', o: e, name: m, line }); }
        else if (tok.t === '(' || tok.t === 'string' || tok.t === '{') e = call({ k: 'call', f: e, line });
        else return e;
      }
    }
    function call(c) {
      if (tok.t === 'string') { const t = next(); c.args = [{ k: 'string', v: t.v, line: t.line }]; }
      else if (tok.t === '{') c.args = [table()];
      else {
        need('(');
        c.args = [];
        if (tok.t !== ')') do c.args.push(expr()); while (take(','));
        need(')');
      }
      if (fn) fn.calls.push(c);
      return c;
    }
    function simple() {
      const line = tok.line;
      switch (tok.t) {
        case 'number': case 'string': { const t = next(); return { k: t.t, v: t.v, line }; }
        case 'nil': case 'true': case 'false': return { k: next().t, line };
        case '...': next(); if (!fn.vararg) fail("cannot use '...' outside a vararg function"); return { k: 'vararg', line };
        case '{': return table();
        case 'function': next(); return func(line);
        default: return primary();
      }
    }
    function expr(limit = 0) {
      let e;
      const line = tok.line;
      if (tok.t === 'not' || tok.t === '-' || tok.t === '#') {
        const op = next().t;
        const a = expr(UNARY);
        e = op === '-' && a.k === 'number' ? { k: 'number', v: -a.v, line } : { k: 'unary', op, a, line };
      } else e = simple();
      while (LEFT[tok.t] > limit) { const op = next(); e = { k: 'binary', op: op.t, a: e, b: expr(RIGHT[op.t]), line: op.line }; }
      return e;
    }
    const list = () => { const out = [expr()]; while (take(',')) out.push(expr()); return out; };
    function statement() {
      const line = tok.line;
      switch (tok.t) {
        case ';': next(); return null;
        case 'if': {
          const s = { k: 'if', line, tests: [], other: null };
          do { next(); const c = expr(); need('then'); s.tests.push([c, block()]); } while (tok.t === 'elseif');
          if (take('else')) s.other = block();
          s.end = need('end').line;
          return s;
        }
        case 'while': { next(); const c = expr(); need('do'); const b = block(); return { k: 'while', line, c, b, end: need('end').line }; }
        case 'do': { next(); const b = block(); return { k: 'do', line, b, end: need('end').line }; }
        case 'repeat': next(); return inScope(() => { const b = body(); need('until'); return { k: 'repeat', line, b, c: expr() }; });
        case 'for': {
          next();
          const first = need('name').v;
          if (take('=')) {
            const from = expr(); need(','); const to = expr(); const step = take(',') ? expr() : null; need('do');
            return inScope(() => { const v = declare(first, { counter: true }); const b = block(); return { k: 'for', line, v, from, to, step, b, end: need('end').line }; });
          }
          const names = [first];
          while (take(',')) names.push(need('name').v);
          need('in');
          const e = list(); need('do');
          return inScope(() => { const v = names.map(n => declare(n, { param: true })); const b = block(); return { k: 'forin', line, v, e, b, end: need('end').line }; });
        }
        case 'function': {
          next();
          let t = variable(need('name')), self = false;
          while (tok.t === '.' || tok.t === ':') {
            self = next().t === ':';
            t = { k: 'index', o: t, i: { k: 'string', v: need('name').v, line }, line };
            if (self) break;
          }
          const f = func(line, self);
          if (t.k === 'local') t.l.sets.push(f);
          return { k: 'assign', line, to: [t], from: [f] };
        }
        case 'local': {
          next();
          if (take('function')) {
            const l = declare(need('name').v);
            const f = func(line);
            l.sets.push(f);
            return { k: 'local', line, v: [l], e: [f] };
          }
          const names = [need('name').v];
          while (take(',')) names.push(need('name').v);
          const e = take('=') ? list() : [];
          const v = names.map(n => declare(n));
          v.forEach((l, i) => l.sets.push(e[i] || (e.length && many(e[e.length - 1]) ? null : { k: 'nil' })));
          return { k: 'locals', line, v, e };
        }
        case 'return': { next(); const e = ends() || tok.t === ';' ? [] : list(); return { k: 'return', line, e }; }
        case 'break': next(); return { k: 'break', line };
        default: {
          const e = primary();
          if (tok.t === '=' || tok.t === ',') {
            const to = [e];
            while (take(',')) to.push(primary());
            need('=');
            const from = list();
            to.forEach((t, i) => {
              if (t.k !== 'local' && t.k !== 'global' && t.k !== 'index') fail('syntax error');
              if (t.k === 'local') { t.l.changed = true; t.l.sets.push(from[i] || (many(from[from.length - 1]) ? null : { k: 'nil' })); }
            });
            return { k: 'assign', line, to, from };
          }
          if (e.k !== 'call' && e.k !== 'method') fail('syntax error');
          return { k: 'callstat', line, e };
        }
      }
    }
    const main = { k: 'function', line: 1, params: [], vararg: true, calls: [], up: null };
    fn = main;
    main.body = inScope(body);
    if (tok.t !== 'eof') fail("'<eof>' expected");
    main.end = tok.line;
    return main;
  }

  const many = e => e.k === 'call' || e.k === 'method' || e.k === 'vararg';

  function walk(node, visit) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) { for (const x of node) walk(x, visit); return; }
    if (!node.k) return;
    visit(node);
    for (const key in node) if (key !== 'l' && key !== 'up' && key !== 'calls' && key !== 'v') walk(node[key], visit);
  }

  // Which functions may yield. Only what stands in this file: a function that calls coroutine.yield, or a local or a name of this file that may.
  // `shared` keeps the names for the files that come later: src/rom/lescript.lua uses what src/rom/mapscript.lua has made.
  // What slips through is no wrong result but an error, "attempt to yield across a JavaScript function".
  const shared = { names: new Set(['yield', 'ask', 'serve', 'halt']), inside: new Set(['ops']) };         // set.ops of src/rom/mapscript.lua are the commands of another game
  // What can't be seen from a file alone: these arguments and fields may yield there
  const ASKED = { 'src/store.lua': ['step', 'write', 'pack'], 'src/rom/pack.lua': ['step'], 'src/library.lua': ['step', 'write', 'roms', 'files'],
    'src/scenes/title.lua': ['roms'], 'src/archive.lua': ['step', 'files', 'read'], 'src/lzma.lua': ['step'], 'tests/test_library.lua': ['step'] };
  function yields(main, file) {
    const asked = ASKED[file] || [];
    const { inside } = shared, funcs = [], names = asked.length ? new Set([...shared.names, ...asked]) : shared.names;
    const holds = e => !!e && (e.k === 'local' ? !!e.l.inside : e.k === 'index' ? e.i.k === 'string' && inside.has(e.i.v) : e.k === 'paren' ? holds(e.e) :
      e.k === 'binary' && (e.op === 'and' || e.op === 'or') && (holds(e.a) || holds(e.b)));
    const may = e => {
      if (!e) return false;
      switch (e.k) {
        case 'function': return !!e.gen;
        case 'local': return !!e.l.taint || !!e.l.param && asked.includes(e.l.name);
        case 'global': return names.has(e.name);
        case 'index': return e.i.k === 'string' ? names.has(e.i.v) : holds(e.o);
        case 'paren': return may(e.e);
        case 'binary': return (e.op === 'and' || e.op === 'or') && (may(e.a) || may(e.b));
        default: return false;
      }
    };
    walk(main, n => { if (n.k === 'function') funcs.push(n); });
    if (!asked.length && !/\b(yield|ask|halt)\b/.test(main.src)) return;
    for (let more = true; more;) {
      more = false;
      const mark = (o, key) => { if (!o[key]) { o[key] = true; more = true; } };
      const name = n => { if (!names.has(n)) { names.add(n); more = true; } };
      for (const f of funcs) if (!f.gen && f.calls.some(c => c.k === 'method' ? names.has(c.name) : may(c.f))) mark(f, 'gen');
      walk(main, n => {
        if (n.k === 'call' && n.f.k === 'local') for (const f of n.f.l.sets) if (f?.k === 'function') f.params.forEach((l, i) => { if (may(n.args[i])) mark(l, 'taint'); });
        if (n.k === 'locals' || n.k === 'local') n.v?.forEach?.((l, i) => { if (may(n.e[i])) mark(l, 'taint'); });
        if (n.k === 'locals') n.v.forEach((l, i) => { if (holds(n.e[i]) || n.e[i]?.k === 'table' && n.e[i].named.some(x => may(x[1]))) mark(l, 'inside'); });
        if (n.k === 'table') for (const [key, v] of n.named) if (key.k === 'string' && may(v)) name(key.v);
        if (n.k === 'assign') n.to.forEach((t, i) => {
          if (holds(n.from[i])) { if (t.k === 'local') mark(t.l, 'inside'); else if (t.k === 'index' && t.i.k === 'string' && !inside.has(t.i.v)) { inside.add(t.i.v); more = true; } }
          if (!may(n.from[i])) return;
          if (t.k === 'local') mark(t.l, 'taint'); else if (t.k === 'global') name(t.name);
          else { if (t.i.k === 'string') name(t.i.v); if (t.o.k === 'local') mark(t.o.l, 'inside'); }
        });
      });
    }
    main.yielding = { may, names };
  }

  const plain = /^[A-Za-z_$][\w$]*$/;
  const text = s => JSON.stringify(s).replace(/\u2028/g, '\\u2028').replace(/\u2029/g, '\\u2029');
  const field = s => plain.test(s) ? '.' + s : `[${text(s)}]`;
  const NUMBER = new Set(['+', '-', '*', '/', '%', '^']);

  function compile(src, name) {
    const main = parse(src, name);
    main.src = src;
    yields(main, name);
    const Y = main.yielding;
    let line = 1, fn = main;
    const shapes = new Map();

    // Is this surely a number? A local is one when all it is ever given are numbers.
    const number = e => {
      if (!e) return false;
      switch (e.k) {
        case 'number': return true;
        case 'paren': return number(e.e);
        case 'unary': return e.op === '-' || e.op === '#';
        case 'binary': return NUMBER.has(e.op) || (e.op === 'and' || e.op === 'or') && number(e.a) && number(e.b);
        case 'local': return isNumber(e.l);
        default: return false;
      }
    };
    const isNumber = l => {
      if (l.number !== undefined) return l.number;
      if (l.param) return l.number = false;
      l.number = true;                                                 // assumed while its own values are looked at, x = x + 1
      const all = l.sets.every(number);
      if (!all) l.number = false;
      return l.number;
    };
    // an assumption may have been wrong for locals that depend on each other: repeat until nothing changes
    const locals = [];
    walk(main, n => { if (n.k === 'locals' || n.k === 'for') locals.push(...[].concat(n.v)); });
    for (const l of locals) isNumber(l);
    for (let again = true; again;) {
      again = false;
      for (const l of locals) if (l.number && !l.sets.every(number)) { l.number = false; again = true; }
    }
    const string = e => e.k === 'string' || e.k === 'binary' && e.op === '..' || e.k === 'paren' && string(e.e);
    const boolean = e => e.k === 'true' || e.k === 'false' || e.k === 'unary' && e.op === 'not' ||
      e.k === 'binary' && ['==', '~=', '<', '>', '<=', '>='].includes(e.op) || e.k === 'paren' && boolean(e.e);

    // Text is built in order; at(line) breaks lines so that it stands where the Lua does.
    const at = l => { if (l <= line) return ''; const s = '\n'.repeat(l - line); line = l; return s; };
    const temp = () => { if (fn.free.length) return fn.free.pop(); const t = '_' + ++fn.temps; return t; };
    const done = t => { if (t[0] === '_') fn.free.push(t); };
    const simple = e => e.k === 'local' || e.k === 'number' || e.k === 'string' || e.k === 'paren' && simple(e.e);
    // The value in a form that can be named twice: [text that works it out and is used first, text for later]
    const twice = (e, keep) => {
      if (simple(e)) { const s = one(e); return [s, s, null]; }
      const s = one(e), t = temp();
      return [`(${t}=${s})`, t, t];
    };
    const changes = e => { let r = false; walk(e, n => { if (n.k === 'call' || n.k === 'method' || n.k === 'function') r = true; }); return r; };
    // two operands, each of them for use more than once: [prelude, a, b, free]
    function pair(ea, eb) {
      let a, b, pre = '';
      const ts = [];
      if (ea.k === 'number' || ea.k === 'string' || ea.k === 'local' && !(ea.l.changed && changes(eb))) a = one(ea);
      else { const s = one(ea); a = temp(); ts.push(a); pre += `${a}=${s},`; }
      if (simple(eb)) b = one(eb); else { const s = one(eb); b = temp(); ts.push(b); pre += `${b}=${s},`; }
      return [pre, a, b, () => ts.forEach(done)];
    }

    const truth = e => {                                               // as a JavaScript condition
      const s = at(e.line);
      if (e.k === 'paren') return s + truth(e.e);
      if (e.k === 'true') return s + 'true';
      if (e.k === 'false' || e.k === 'nil') return s + 'false';
      if (boolean(e)) return s + one(e);
      if (e.k === 'binary' && e.op === 'and') return `${s}(${truth(e.a)}&&${truth(e.b)})`;
      if (e.k === 'binary' && e.op === 'or') return `${s}(${truth(e.a)}||${truth(e.b)})`;
      if (number(e) || string(e)) return `${s}(${one(e)},true)`;
      const [a, b, t] = twice(e);
      if (t) done(t);
      return `${s}(${a}!==undefined&&${b}!==false)`;
    };

    function index(o, i) {
      if (i.k === 'string') {
        const [a, b, t] = twice(o);
        if (t) done(t);
        return `(${a}?.h?.${plain.test(i.v) ? i.v : `[${text(i.v)}]`}??R.index(${b},${text(i.v)}))`;
      }
      const [pre, a, b, free] = pair(o, i);
      free();
      if (number(i)) return `(${pre}${a}?.a?.[${b}-1]??R.index(${a},${b}))`;
      return `(${pre}typeof ${b}==='number'?${a}?.a?.[${b}-1]??R.index(${a},${b}):R.index(${a},${b}))`;
    }

    const args = list => {                                             // for a call, with commas
      let s = '';
      list.forEach((e, i) => {
        if (i) s += ',';
        s += i === list.length - 1 && many(e) ? (e.k === 'vararg' ? '...va' : `...R.all(${multi(e)})`) : one(e);
      });
      return s;
    };
    const values = list => list.length === 1 && many(list[0]) ? (list[0].k === 'vararg' ? 'va' : `R.all(${multi(list[0])})`) : `[${args(list)}]`;
    const label = e => text(e.k === 'local' ? `local '${e.l.name}'` : e.k === 'global' ? `global '${e.name}'` : e.k === 'index' && e.i.k === 'string' ? `field '${e.i.v}'` : '');

    // A call or ..., with all its values
    function multi(e) {
      const s = at(e.line);
      if (e.k === 'vararg') return s + 'va';
      const lazy = fn.gen && (e.k === 'method' ? Y.names.has(e.name) : Y.may(e.f) || e.f.k === 'global' && e.f.name === 'pcall');
      if (e.k === 'method') {
        const [a, b, t] = twice(e.o);
        const f = `${a}?.h?.${e.name}??R.method(${b},${text(e.name)})`;
        const rest = e.args.length ? ',' + args(e.args) : '';
        if (t) done(t);
        return lazy ? `${s}(yield* R.lazy(${f},${b}${rest}))` : `${s}(${f})(${b}${rest})`;
      }
      if (lazy) { const f = one(e.f); return `${s}(yield* R.lazy(${f}${e.args.length ? ',' + args(e.args) : ''}))`; }
      if (e.f.k === 'local') return `${s}(typeof ${e.f.l.js}==='function'?${e.f.l.js}:R.callable(${e.f.l.js},${label(e.f)}))(${args(e.args)})`;
      const f = one(e.f), t = temp();
      done(t);
      return `${s}(typeof(${t}=${f})==='function'?${t}:R.callable(${t},${label(e.f)}))(${args(e.args)})`;
    }

    function one(e) {                                                  // exactly one value
      const s = at(e.line);
      switch (e.k) {
        case 'nil': return s + 'undefined';
        case 'true': case 'false': return s + e.k;
        case 'number': return s + (e.v < 0 || Object.is(e.v, -0) ? `(${e.v === -Infinity ? '-Infinity' : Object.is(e.v, -0) ? '-0' : e.v})` : String(e.v));
        case 'string': return s + text(e.v);
        case 'local': return s + e.l.js;
        case 'global': return `${s}(E.h${field(e.name)}??R.index(E,${text(e.name)}))`;
        case 'paren': return s + one(e.e);
        case 'vararg': return s + 'va[0]';
        case 'call': case 'method': { const c = multi(e), t = temp(); done(t); return `${s}(Array.isArray(${t}=${c})?${t}[0]:${t})`; }
        case 'index': return s + index(e.o, e.i);
        case 'function': return s + func(e);
        case 'table': return s + table(e);
        case 'unary': {
          if (e.op === 'not') return `${s}!${truth(e.a)}`;
          if (e.op === '-') {
            if (number(e.a)) return `${s}(-${one(e.a)})`;
            const [a, b, t] = twice(e.a);
            if (t) done(t);
            return `${s}(typeof ${a}==='number'?-${b}:R.arith('unm',${b},${b}))`;
          }
          const [a, b, t] = twice(e.a);
          if (t) done(t);
          return `${s}(typeof ${a}==='string'?(${b}).length:R.len(${b}))`;
        }
        case 'binary': return s + binary(e);
      }
      throw new Error('one: ' + e.k);
    }

    const OP = { '+': 'add', '-': 'sub', '*': 'mul', '/': 'div', '%': 'mod', '^': 'pow' };
    function binary(e) {
      const { op, a: ea, b: eb } = e;
      if (op === 'and' || op === 'or') {
        if (boolean(ea) && boolean(eb)) return `(${truth(ea)}${op === 'and' ? '&&' : '||'}${truth(eb)})`;
        if (boolean(ea)) return op === 'and' ? `(${truth(ea)}?${one(eb)}:false)` : `(${truth(ea)}?true:${one(eb)})`;
        if (op === 'or' && ea.k === 'binary' && ea.op === 'and' && (number(ea.b) || string(ea.b) || ea.b.k === 'table' || ea.b.k === 'function'))
          return `(${truth(ea.a)}?${one(ea.b)}:${one(eb)})`;           // c and x or y with an x that is true
        const v = one(ea), t = temp();
        // the temporary holds the result until the second half is worked out, then nobody needs it
        done(t);
        return op === 'and' ? `((${t}=${v})===undefined||${t}===false?${t}:${one(eb)})` : `((${t}=${v})!==undefined&&${t}!==false?${t}:${one(eb)})`;
      }
      if (op === '==' || op === '~=') {
        const no = op === '~=' ? '!' : '=';
        return `(${one(ea)}${no}==${one(eb)})`;                         // no __eq: R.setmetatable refuses it
      }
      if (op === '..') {
        const parts = [];
        let r = e;
        while (r.k === 'binary' && r.op === '..') { parts.push(r.a); r = r.b; }
        parts.push(r);
        return `(${parts.map(x => string(x) ? one(x) : `R.str(${one(x)})`).join('+')})`;
      }
      const na = number(ea), nb = number(eb);
      const calc = (a, b) => op === '%' ? `(${a}-Math.floor(${a}/${b})*${b})` : op === '^' ? `Math.pow(${a},${b})` : `${a}${op}${b}`;
      if (na && nb) {
        if (op === '%') { const [pre, a, b, free] = pair(ea, eb); free(); return `(${pre}${calc(a, b)})`; }
        const a = one(ea);
        return `(${calc(a, one(eb))})`;
      }
      const [pre, a, b, free] = pair(ea, eb);
      free();
      const test = [na ? '' : `typeof ${a}==='number'`, nb ? '' : `typeof ${b}==='number'`].filter(x => x).join('&&');
      if (OP[op]) return `(${pre}${test}?${calc(a, b)}:R.arith('${OP[op]}',${a},${b}))`;
      return `(${pre}${test}?${a}${op}${b}:R.compare('${op}',${a},${b}))`;
    }

    function table(e) {
      const names = [], fields = [], other = [];
      if (e.named.every(([k]) => k.k === 'string') && new Set(e.named.map(x => x[0].v)).size === e.named.length) {
        for (const [k, v] of e.named) { names.push(k.v); fields.push(one(v)); }
      } else for (const [k, v] of e.named) other.push(`[${one(k)},${one(v)}]`);
      let h = 'new R.H()';
      if (names.length) {
        const key = names.join('\0');
        if (!shapes.has(key)) shapes.set(key, [`K${shapes.size}`, names]);
        h = `new ${shapes.get(key)[0]}(${fields.join(',')})`;
      }
      if (!e.list.length && !other.length) return `new R.Table(${h},R.NONE)`;
      const last = e.list[e.list.length - 1];
      const holes = e.list.some(x => !number(x) && !string(x) && x.k !== 'table' && x.k !== 'function' && x.k !== 'true' && x.k !== 'false');
      const list = e.list.length ? `[${args(e.list)}]` : 'R.NONE';
      const t = `new R.Table(${h},${holes ? `R.list(${list})` : list})`;
      return other.length ? `R.fill(${t},[${other.join(',')}])` : t;
    }

    function func(f) {
      const before = fn;
      fn = f;
      f.temps = 0; f.free = [];
      const params = f.params.map(l => l.js).concat(f.vararg ? ['...va'] : []).join(',');
      const code = stats(f.body) + at(f.end);
      const lets = f.temps ? `let ${Array.from({ length: f.temps }, (_, i) => '_' + (i + 1)).join(',')};` : '';
      fn = before;
      return f.gen ? `R.gen(function*(${params}){${lets}${code}})` : `function(${params}){${lets}${code}}`;
    }

    function set(t, v) {                                               // t.k: 'local', 'global', 'index' with parts worked out; v: text
      if (t.k === 'local') return `${t.l.js}=${v};`;
      if (t.k === 'global') return `R.set(E,${text(t.name)},${v});`;
    }
    function setIndex(o, i, isNum, v) {                                // o, i, v: texts that may be repeated; i: node or text
      if (i.k === 'string') return `if(${o}?.ni===false)${o}.h${field(i.v)}=${v};else R.set(${o},${text(i.v)},${v});`;
      if (isNum) return `if(${o}?.ni===false&&(${i.js}|0)===${i.js}&&${i.js}>0&&${i.js}<=${o}.a.length&&${v}!==undefined)${o}.a[${i.js}-1]=${v};else R.set(${o},${i.js},${v});`;
      return `R.set(${o},${i.js},${v});`;
    }

    const stats = list => list.map(stat).join('');
    const block = list => `{${stats(list)}`;                            // the caller closes it
    const free = () => { fn.free = Array.from({ length: fn.temps }, (_, i) => '_' + (fn.temps - i)); };

    function stat(s) {
      free();
      const start = at(s.line);
      switch (s.k) {
        case 'callstat': return `${start};${multi(s.e)};`;
        case 'local': return `${start}let ${s.v[0].js};${s.v[0].js}=${one(s.e[0])};`;
        case 'locals': {
          const { v, e } = s;
          if (!e.length) return `${start}let ${v.map(l => l.js).join(',')};`;
          if (many(e[e.length - 1]) && v.length > e.length) {
            const head = e.slice(0, -1).map((x, i) => `${v[i].js}=${one(x)}`);
            const r = multi(e[e.length - 1]), t = `r$${v[0].js}`;
            const rest = v.slice(e.length - 1).map((l, i) => i ? `${l.js}=Array.isArray(${t})?${t}[${i}]:undefined` : `${l.js}=Array.isArray(${t})?${t}[0]:${t}`);
            return `${start}let ${[...head, `${t}=${r}`, ...rest].join(',')};`;
          }
          const parts = v.map((l, i) => e[i] ? `${l.js}=${one(e[i])}` : l.js);
          const more = e.slice(v.length).map(x => `${one(x)};`);
          return `${start}let ${parts.join(',')};${more.join('')}`;
        }
        case 'assign': return start + assign(s);
        case 'do': return `${start}${block(s.b)}${at(s.end)}}`;
        case 'while': { const c = truth(s.c); return `${start}while(${c})${block(s.b)}${at(s.end)}}`; }
        case 'repeat': { const b = block(s.b); return `${start}do${b}if(${truth(s.c)})break;}while(true);`; }
        case 'if': {
          let out = start;
          s.tests.forEach(([c, b], i) => { free(); out += `${i ? '}else ' : ''}if(${truth(c)})${block(b)}`; });
          if (s.other) out += `}else${block(s.other)}`;
          return `${out}${at(s.end)}}`;
        }
        case 'for': {
          const v = s.v, i = v.changed ? `i$${v.js}` : v.js;
          const num = e => number(e) ? one(e) : `R.num(${one(e)})`;
          const from = num(s.from), to = num(s.to), stop = `to$${v.js}`, step = `by$${v.js}`;
          const constant = !s.step || s.step.k === 'number';
          const by = s.step ? num(s.step) : '1';
          const test = constant ? (by.startsWith('(-') ? `${i}>=${stop}` : `${i}<=${stop}`) : `(${step}>0?${i}<=${stop}:${i}>=${stop})`;
          const b = block(s.b).slice(1);
          return `${start}for(let ${i}=${from},${stop}=${to}${constant ? '' : `,${step}=${by}`};${test};${i}${by === '1' ? '++' : `+=${constant ? by : step}`}){` +
            `${v.changed ? `let ${v.js}=${i};` : ''}${b}${at(s.end)}}`;
        }
        case 'forin': return start + forin(s);
        case 'return': {
          if (!s.e.length) return `${start}return R.VOID;`;
          if (s.e.length === 1) return `${start}return(${many(s.e[0]) ? multi(s.e[0]) : one(s.e[0])});`;
          return `${start}return [${args(s.e)}];`;
        }
        case 'break': return `${start}break;`;
      }
      throw new Error('stat: ' + s.k);
    }

    function assign({ to, from }) {
      if (to.length === 1 && from.length === 1) {
        const t = to[0];
        if (t.k === 'local') return `${t.l.js}=${one(from[0])};`;
        if (t.k === 'global') return set(t, one(from[0]));
        const line0 = target(t);
        const v = from[0].k === 'number' || from[0].k === 'local' ? [one(from[0]), ''] : (() => { const s = one(from[0]), x = temp(); return [x, `${x}=${s};`]; })();
        return `${line0.pre}${v[1]}${setIndex(line0.o, line0.i, line0.num, v[0])}`;
      }
      const spots = to.map(t => t.k === 'index' ? target(t, true) : null);
      let out = spots.map(x => x ? x.pre : '').join('');
      const vs = [];
      if (to.length > from.length && many(from[from.length - 1])) {
        from.slice(0, -1).forEach(e => { const s = one(e), x = temp(); vs.push(x); out += `${x}=${s};`; });
        const s = values([from[from.length - 1]]), x = temp();
        out += `${x}=${s};`;
        for (let i = from.length - 1; i < to.length; i++) vs.push(`${x}[${i - from.length + 1}]`);
      } else from.forEach(e => { const s = one(e), x = temp(); vs.push(x); out += `${x}=${s};`; });
      to.forEach((t, i) => { const v = vs[i] ?? 'undefined'; out += t.k === 'index' ? setIndex(spots[i].o, spots[i].i, spots[i].num, v) : set(t, v); });
      return out;
    }
    // Works out table and key of an assignment before the value
    function target(t, safe) {
      let pre = '', o, i = t.i;
      if (t.o.k === 'local' && !safe) o = one(t.o); else { const s = one(t.o); o = temp(); pre += `${o}=${s};`; }
      if (i.k !== 'string') {
        const num = number(i);
        if (i.k === 'number') i = { js: one(i) }; else { const s = one(i), x = temp(); pre += `${x}=${s};`; i = { js: x }; }
        return { pre, o, i, num };
      }
      return { pre, o, i };
    }

    function forin(s) {
      const [k, v] = s.v, id = k.js, e = s.e[0];
      // pairs(t) and ipairs(t) without a function call per step
      if (s.e.length === 1 && e.k === 'call' && e.args.length === 1 && e.f.k === 'global' && (e.f.name === 'pairs' || e.f.name === 'ipairs') && s.v.length <= 2) {
        const t = one(e.args[0]);
        if (e.f.name === 'ipairs') {
          const b = block(s.b).slice(1);
          return `for(let t$${id}=R.table(${t}),i$${id}=1,v$${id};(v$${id}=t$${id}.a[i$${id}-1]??R.index(t$${id},i$${id}))!==undefined;i$${id}++)` +
            `{let ${id}=i$${id}${v ? `,${v.js}=v$${id}` : ''};${b}${at(s.end)}}`;
        }
        const b = block(s.b).slice(1);
        return `for(let w$${id}=R.walk(${t});w$${id}.step();){let ${id}=w$${id}.k${v ? `,${v.js}=w$${id}.v` : ''};${b}${at(s.end)}}`;
      }
      const start = values(s.e), lazy = fn.gen && e.k === 'call' && Y.may(e.f);
      const names = s.v.map((l, i) => `${l.js}=r$${id}[${i}]`).join(',');
      const step = lazy ? `yield* R.lazy(f$${id},s$${id},c$${id})` : `f$${id}(s$${id},c$${id})`;
      const b = block(s.b).slice(1);
      return `for(let [f$${id},s$${id},c$${id}]=${start},r$${id};;){r$${id}=R.all(${step});let ${names};if(${id}===undefined)break;c$${id}=${id};${b}${at(s.end)}}`;
    }

    const code = func(main);
    const make = [...shapes.values()].map(([n, keys]) => `${n}=R.shape(${text(keys.join('\0'))})`).join(',');
    // E: the globals of this chunk, setfenv changes them
    return `let E=R.G;${make ? `const ${make};` : ''}return R.chunk(${code},e=>{E=e});`;
  }

  root.compileLua = compile;
  if (typeof module === 'object') module.exports = { compile, parse };
})(globalThis);
