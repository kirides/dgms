// The browser version without love.js: window.Love(Module) starts the game with the Lua compiler (compile.js, runtime.js), WebGL 2 (graphics.js),
// Web Audio and a file system in memory that lies in the same IndexedDB as that of love.js, so ROMs and saves stay. page.js can't tell the two apart.
'use strict';
(root => {
  const SAVES = '/home/web_user/love';

  // Files in memory, with the names and the errors of Emscripten's FS as far as page.js and the game use it
  function makeFS() {
    const nodes = new Map([['/', null]]);                              // path -> Uint8Array, null: a folder
    const times = new Map(), dirty = new Set();
    const norm = p => { const out = []; for (const s of p.split('/')) if (s === '..') out.pop(); else if (s && s !== '.') out.push(s); return '/' + out.join('/'); };
    const parent = p => p.slice(0, p.lastIndexOf('/')) || '/';
    const touch = p => { times.set(p, new Date()); if (p.startsWith(SAVES + '/')) dirty.add(p); };
    const bad = (what, p) => { throw Object.assign(new Error(`${what}: ${p}`), { errno: 44 }); };
    const FS = {
      norm, has: p => nodes.has(norm(p)), isFile: p => nodes.get(norm(p)) instanceof Uint8Array, isDir: p => nodes.get(norm(p)) === null, time: p => times.get(norm(p)),
      get: p => nodes.get(norm(p)),
      mkdir(p) { p = norm(p); if (nodes.has(p)) bad('File exists', p); if (nodes.get(parent(p)) !== null) bad('No such folder', p); nodes.set(p, null); touch(p); },
      mkdirTree(p) { p = norm(p); if (nodes.get(p) === null) return; if (p !== '/') { FS.mkdirTree(parent(p)); FS.mkdir(p); } },
      writeFile(p, data) { p = norm(p); if (nodes.get(parent(p)) !== null) bad('No such folder', p); nodes.set(p, typeof data === 'string' ? new TextEncoder().encode(data) : data); touch(p); },
      readFile(p) { const d = nodes.get(norm(p)); return d || bad('No such file', p); },
      unlink(p) { p = norm(p); if (!nodes.get(p)) bad('No such file', p); nodes.delete(p); touch(p); },
      rmdir(p) { p = norm(p); if (FS.readdir(p).length > 2) bad('Not empty', p); nodes.delete(p); touch(p); },
      rename(a, b) { FS.writeFile(b, FS.readFile(a)); FS.unlink(a); },
      truncate(p, n) { const d = FS.readFile(p), e = new Uint8Array(n); e.set(d.subarray(0, n)); FS.writeFile(p, e); },
      ftruncate(f, n) { FS.truncate(f.path, n); },
      readdir(p) {
        p = norm(p);
        if (nodes.get(p) !== null) bad('No such folder', p);
        const out = ['.', '..'], head = p === '/' ? '/' : p + '/';
        for (const k of nodes.keys()) if (k !== '/' && k.startsWith(head) && !k.includes('/', head.length)) out.push(k.slice(head.length));
        return out;
      },
      // A stream; what is written is put together when it is closed or read
      open(p, mode = 'r') {
        p = norm(p);
        if (mode[0] === 'r' && !nodes.get(p)) bad('No such file', p);
        if (mode[0] === 'w' || !nodes.get(p)) FS.writeFile(p, new Uint8Array(0));
        return { path: p, position: 0, mode: mode[0], node: { mount: { mountpoint: p.startsWith(SAVES + '/') ? SAVES : '/' } } };
      },
      write(f, data, from = 0, n = data.length) {
        const old = FS.readFile(f.path), at = f.mode === 'a' ? old.length : f.position, d = new Uint8Array(Math.max(old.length, at + n));
        d.set(old); d.set(data.subarray(from, from + n), at);
        nodes.set(f.path, d); touch(f.path);
        f.position = at + n;
        return n;
      },
      close() {},
      // The form of Emscripten's IDBFS
      syncfs(load, done) {
        let db;
        const open = indexedDB.open(SAVES, 21);
        open.onupgradeneeded = () => {
          const t = open.transaction, s = open.result.objectStoreNames.contains('FILE_DATA') ? t.objectStore('FILE_DATA') : open.result.createObjectStore('FILE_DATA');
          if (!s.indexNames.contains('timestamp')) s.createIndex('timestamp', 'timestamp', { unique: false });
        };
        open.onerror = e => { e.preventDefault(); done(open.error); };
        open.onsuccess = () => {
          db = open.result;
          const t = db.transaction('FILE_DATA', load ? 'readonly' : 'readwrite'), s = t.objectStore('FILE_DATA'), sent = [...dirty];
          let failed = null;
          t.onerror = t.onabort = e => { e.preventDefault(); if (!failed) { failed = t.error || e.target.error || new Error('storage'); for (const p of sent) dirty.add(p); db.close(); done(failed); } };
          t.oncomplete = () => { db.close(); if (!failed) done(null); };
          if (load) {
            s.openCursor().onsuccess = e => {
              const c = e.target.result;
              if (!c) return;
              const v = c.value, p = c.key;
              FS.mkdirTree(parent(p));
              if ((v.mode & 0o170000) === 0o040000) { if (!nodes.has(p)) nodes.set(p, null); } else nodes.set(p, v.contents instanceof Uint8Array ? v.contents : new Uint8Array(v.contents));
              times.set(p, v.timestamp);
              c.continue();
            };
            t.addEventListener('complete', () => dirty.clear());
          } else {
            dirty.clear();
            for (const p of sent) {
              if (!nodes.has(p)) { s.delete(p); continue; }
              const d = nodes.get(p), timestamp = times.get(p);
              s.put(d ? { timestamp, mode: 0o100666, contents: d } : { timestamp, mode: 0o040777 }, p);
            }
          }
        };
      },
    };
    FS.mkdirTree(SAVES);
    return FS;
  }

  // Keys: the name of the place on the keyboard as LÖVE calls it, from KeyboardEvent.code
  const PLACES = {
    ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'return', NumpadEnter: 'kpenter', Escape: 'escape', Space: 'space', Backspace: 'backspace',
    Tab: 'tab', ShiftLeft: 'lshift', ShiftRight: 'rshift', ControlLeft: 'lctrl', ControlRight: 'rctrl', AltLeft: 'lalt', AltRight: 'ralt', MetaLeft: 'lgui', MetaRight: 'rgui',
    Delete: 'delete', Insert: 'insert', Home: 'home', End: 'end', PageUp: 'pageup', PageDown: 'pagedown', CapsLock: 'capslock', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']',
    Backslash: '\\', IntlBackslash: 'nonusbackslash', Semicolon: ';', Quote: "'", Backquote: '`', Comma: ',', Period: '.', Slash: '/', Pause: 'pause', ScrollLock: 'scrolllock', PrintScreen: 'printscreen',
    NumpadAdd: 'kp+', NumpadSubtract: 'kp-', NumpadMultiply: 'kp*', NumpadDivide: 'kp/', NumpadDecimal: 'kp.', ContextMenu: 'application',
  };
  const placeOf = c => PLACES[c] || (/^Key[A-Z]$/.test(c) ? c[3].toLowerCase() : /^Digit\d$/.test(c) ? c[5] : /^Numpad\d$/.test(c) ? 'kp' + c[6] : /^F\d+$/.test(c) ? c.toLowerCase() : null);
  const BUTTONS = ['a', 'b', 'x', 'y', 'leftshoulder', 'rightshoulder', null, null, 'back', 'start', 'leftstick', 'rightstick', 'dpup', 'dpdown', 'dpleft', 'dpright', 'guide'];
  const AXES = ['leftx', 'lefty', 'rightx', 'righty'];

  root.Love = async Module => {
    const { canvas } = Module, FS = makeFS(), Z = root.fflate, R = root.makeLua(), { G } = R;
    const table = R.newTable, lib = R.lib, VOID = R.VOID, now = () => performance.now() / 1000;
    Object.assign(Module, {
      FS, FS_createPath: (at, p) => FS.mkdirTree(at + '/' + p), FS_createDataFile: (at, name, data) => FS.writeFile(at + '/' + name, data),
    });
    R.print = s => Module.print(R.show(s));
    for (const f of Module.preRun || []) f();
    await new Promise(done => FS.syncfs(true, err => { Module.webReady(FS, err); done(); }));

    // The game: a .love file, that is a .zip
    const game = Z.unzipSync(FS.readFile('/game.love')), texts = root.LUA || {};
    const folders = new Set();
    for (const p in game) for (let i = p.indexOf('/'); i > 0; i = p.indexOf('/', i + 1)) folders.add(p.slice(0, i));
    let identity = 'game';
    const inSaves = p => `${SAVES}/${identity}/${p}`;
    const clean = p => R.S(p, 'filesystem').replace(/^\/+|\/+$/g, '');
    const bytesOf = p => FS.isFile(inSaves(p)) ? FS.get(inSaves(p)) : game[p];

    const Data = class { };
    Data.prototype.kind = 'Data';
    Data.prototype.h = Object.assign(Object.create(null), { getString: d => R.fromBytes(d.data), getSize: d => d.data.length, release: () => true, type: () => 'Data' });
    const data = s => { const d = new Data(); d.data = typeof s === 'string' ? R.toBytes(s) : s; return d; };
    const FileData = class extends Data { };                           // knows the name of its file: newFont finds the letters by it
    FileData.prototype.kind = 'FileData';
    FileData.prototype.h = Object.assign(Object.create(null), Data.prototype.h, {
      type: () => 'FileData', getFilename: d => d.name, getExtension: d => /\.([^./]*)$/.exec(d.name)?.[1] ?? '',
    });
    const bytes = v => typeof v === 'string' ? R.toBytes(v) : v && v.data ? v.data : R.fail('bytes expected');

    // Files of LÖVE and of Lua alike; get, put: how its bytes are read and written
    function file(name, read, write, mode, style, begin) {
      let at = 0, all = null, out = [], sent = 0;
      const send = () => { if (out.length > sent) { out = [joined(out)]; sent = 1; write(out[0]); } };
      const need = () => { if (!all) all = read(); return all; };
      const part = n => { const d = need(), s = d.subarray(at, at + n); at += s.length; return R.fromBytes(s); };
      const f = { kind: 'File', style };
      const ok = v => style === 'lua' ? f : v;
      f.h = Object.assign(Object.create(null), {
        open(_, m) { mode = m; begin?.(m); return true; }, isOpen: () => mode !== null, getFilename: () => name, getSize: () => need().length, type: () => 'File', release: () => true,
        read(_, n) {
          if (style === 'lua') {
            if (typeof n === 'number') return at < need().length || n === 0 ? part(n) : undefined;
            if (n !== undefined && n.startsWith('*a')) return part(Infinity);
            const d = need();
            if (at >= d.length) return undefined;
            let e = d.indexOf(10, at);
            if (e < 0) e = d.length;
            const s = part(e - at);
            at++;
            return s;
          }
          const s = part(n === undefined ? Infinity : n);
          return [s, s.length];
        },
        write(_, ...l) { for (const v of l) out.push(typeof v === 'object' ? v.data.slice() : R.toBytes(R.S(v, 'write'))); return ok(true); },
        seek(_, a, b = 0) { if (typeof a === 'number') { at = a; return true; } at = a === 'set' ? b : a === 'end' ? need().length + b : at + b; return at; },
        tell: () => at, isEOF: () => at >= need().length, flush() { send(); return ok(true); }, setvbuf: () => true,
        lines: () => () => f.h.read(f, style === 'lua' ? '*l' : undefined),
        close() { send(); out = []; sent = 0; mode = null; all = null; return true; },
      });
      return f;
    }
    const joined = l => { const d = new Uint8Array(l.reduce((n, x) => n + x.length, 0)); let i = 0; for (const x of l) { d.set(x, i); i += x.length; } return d; };
    const none = p => [undefined, `Could not open file ${p}. Does not exist.`];
    const write = (p, d) => {                                          // through FS.open and FS.write, where page.js listens
      const path = inSaves(p);
      FS.mkdirTree(path.slice(0, path.lastIndexOf('/')));
      const f = FS.open(path, 'w');
      FS.write(f, d);
      FS.close(f);
    };
    const load = (text, name) => R.load(text, name);
    const fs = {
      getIdentity: () => identity, setIdentity(n) { identity = n; }, getSaveDirectory: () => `${SAVES}/${identity}`, getSource: () => '/game.love', isFused: () => false,
      getInfo(p, what) {
        p = clean(p);
        const d = bytesOf(p), kind = d ? 'file' : p === '' || folders.has(p) || FS.isDir(inSaves(p)) ? 'directory' : null;
        if (!kind || typeof what === 'string' && what !== kind) return undefined;
        const t = FS.time(inSaves(p));
        return lib({ type: kind, size: d ? d.length : 0, modtime: t ? Math.floor(t / 1000) : 0 });
      },
      read(p, n) { let q = p; if (p === 'string' && typeof n === 'string') { q = n; n = undefined; } const d = bytesOf(clean(q)); if (!d) return none(q); const s = R.fromBytes(n === undefined ? d : d.subarray(0, n)); return [s, s.length]; },
      newFileData(v, name) {                                            // the name of a file, or what is in it and a name
        const d = new FileData();
        d.name = name === undefined ? clean(v) : R.S(name, 'newFileData');
        d.data = name === undefined ? bytesOf(d.name) : bytes(v);
        return d.data ? d : none(d.name);
      },
      write(p, v, n) { const d = bytes(v); write(clean(p), n === undefined ? d : d.slice(0, n)); return true; },
      append(p, v, n) { p = clean(p); write(p, joined([bytesOf(p) || new Uint8Array(0), bytes(v).subarray(0, n)])); return true; },
      remove(p) { const q = inSaves(clean(p)); try { if (FS.isDir(q)) FS.rmdir(q); else FS.unlink(q); return true; } catch (e) { return false; } },
      createDirectory(p) { try { FS.mkdirTree(inSaves(clean(p))); return true; } catch (e) { return false; } },
      getDirectoryItems(p) {
        p = clean(p);
        const out = new Set(), head = p ? p + '/' : '';
        for (const k of [...Object.keys(game), ...folders]) if (k.startsWith(head) && k.length > head.length) out.add(k.slice(head.length).split('/')[0]);
        if (FS.isDir(inSaves(p))) for (const k of FS.readdir(inSaves(p))) if (k !== '.' && k !== '..') out.add(k);
        return table([...out].sort());
      },
      load(p) { p = clean(p); const d = bytesOf(p); if (!d) return none(p); try { return load(R.fromBytes(d), p); } catch (e) { return [undefined, e.message]; } },
      newFile(p, mode) {
        const q = clean(p);
        if (mode === 'r' && !bytesOf(q)) return none(p);
        let old;
        const begin = m => { old = m === 'a' && bytesOf(q) || new Uint8Array(0); if (m === 'w') write(q, old); };
        begin(mode);
        return file(p, () => bytesOf(q), d => write(q, joined([old, d])), mode ?? null, 'love', begin);
      },
      lines(p) { const d = bytesOf(clean(p)); if (!d) R.fail(none(p)[1]); const l = R.fromBytes(d).split(/\r?\n/); if (l[l.length - 1] === '') l.pop(); let i = 0; return () => l[i++]; },
    };
    fs.openFile = fs.newFile;

    const io = {
      open(p, mode = 'r') {
        p = FS.norm(p);
        if (mode[0] === 'r') return FS.isFile(p) ? file(p, () => FS.get(p), null, 'r', 'lua') : [undefined, `${p}: No such file or directory`, 2];
        const old = mode[0] === 'a' && FS.isFile(p) ? FS.get(p) : new Uint8Array(0);
        try { FS.close(FS.open(p, mode[0])); } catch (e) { return [undefined, `${p}: No such file or directory`, 2]; }
        return file(p, () => FS.get(p), d => FS.writeFile(p, joined([old, d])), 'w', 'lua');
      },
      type: f => f && f.style === 'lua' ? 'file' : undefined,
      write: (...l) => { Module.print(l.map(R.tostring).join('')); return VOID; },
      lines: p => { const f = io.open(p); if (Array.isArray(f)) R.fail(f[1]); return f.h.lines(f); },
    };
    // What is printed goes to the console line by line
    const out = lib({
      write: (self, ...l) => { Module.print(l.map(R.tostring).join('')); return self; },
      flush: () => true,
      setvbuf: () => true,
    });
    G.h.io = lib(io);
    G.h.io.h.stdout = G.h.io.h.stderr = out;
    G.h.os.h.remove = p => { try { FS.unlink(p); return true; } catch (e) { return [undefined, e.message]; } };
    G.h.os.h.exit = () => { ended = true; return VOID; };

    // Letters: the fonts of the game become fonts of the page, before it starts
    const fonts = {};
    await Promise.all(Object.keys(game).filter(p => p.endsWith('.ttf')).map(async (p, i) => {
      const f = new FontFace(fonts[p] = 'game' + i, game[p]);
      document.fonts.add(await f.load());
    }));
    const usual = 'assets/fonts/NotoSans-Regular.ttf';
    const files = { read: p => bytesOf(p), write: (p, s) => write(clean(p), R.toBytes(s)), data, fonts, usual, inflate: b => Z.unzlibSync(b) };

    const fit = () => {
      const k = root.devicePixelRatio || 1, w = Math.max(1, Math.round(canvas.clientWidth * k)), h = Math.max(1, Math.round(canvas.clientHeight * k));
      if (canvas.width === w && canvas.height === h) return false;
      canvas.width = w; canvas.height = h;
      return true;
    };
    fit();
    const gfx = root.makeGraphics(R, canvas, files);

    // Sound ------------------------------------------------------------------------------------
    let context = null, volume = 1;
    const playing = new Set();
    const sound = () => {
      if (!context) { context = new (root.AudioContext || root.webkitAudioContext)(); context.master = context.createGain(); context.master.connect(context.destination); }
      return context;
    };
    const SoundData = class { };
    SoundData.prototype.kind = 'SoundData';
    SoundData.prototype.h = Object.assign(Object.create(null), {
      setSample(d, i, c, v) { if (v === undefined) { v = c; c = 0; i = Math.floor(i); d.data[i] = v; return; } if (!(i >= 0 && i < d.n)) R.fail('Attempt to set out-of-range sample!'); d.data[i * d.channels + c - 1] = v > 1 ? 1 : v < -1 ? -1 : v; },
      getSample: (d, i, c) => d.data[c === undefined ? i : i * d.channels + c - 1], getSampleCount: d => d.n, getSampleRate: d => d.rate, getChannelCount: d => d.channels, getBitDepth: () => 16,
      getDuration: d => d.n / d.rate, release: () => true, type: () => 'SoundData', typeOf: (_, n) => ['SoundData', 'Data', 'Object'].includes(n),
    });
    const newSoundData = (n, rate = 44100, bits = 16, channels = 2) => { if (typeof n !== 'number') R.fail('Sounds in files are not supported in the browser'); const d = new SoundData(); d.n = n; d.rate = rate; d.channels = channels; d.data = new Float32Array(n * channels); return d; };
    const pressed = d => {                                             // SoundData as a buffer of the browser
      const b = sound().createBuffer(d.channels, Math.max(1, d.n), d.rate);
      for (let c = 0; c < d.channels; c++) { const to = b.getChannelData(c); for (let i = 0, k = c; i < d.n; i++, k += d.channels) to[i] = d.data[k]; }
      return b;
    };
    const Source = class { constructor() { this.volume = 1; this.pitch = 1; this.loop = false; this.on = false; this.gain = null; } };
    Source.prototype.kind = 'Source';
    const nodes = s => { if (!s.gain) { s.gain = sound().createGain(); s.gain.gain.value = s.volume; s.gain.connect(sound().master); } return s.gain; };
    const node = (s, buffer, when) => { const n = sound().createBufferSource(); n.buffer = buffer; n.playbackRate.value = s.pitch; n.connect(nodes(s)); n.start(when); return n; };
    // Sheets of a queue that are over leave; those that came late go on right away
    const tidy = s => { const t = sound().currentTime; while (s.queue.length && s.queue[0].until !== null && s.queue[0].until <= t) s.queue.shift(); if (s.on && !s.queue.length) { s.on = false; playing.delete(s); } };
    const schedule = s => { const t = sound().currentTime; for (const q of s.queue) if (!q.node) { const at = Math.max(t + 0.005, s.next || 0); q.node = node(s, q.buffer, at); q.until = s.next = at + q.buffer.duration / s.pitch; } };
    const halt = s => { for (const n of s.queue ? s.queue.map(q => q.node) : [s.node]) if (n) { n.onended = null; try { n.stop(); } catch (e) { } n.disconnect(); } if (s.queue) { s.queue = []; s.next = 0; } s.node = null; s.on = false; playing.delete(s); };
    Source.prototype.h = Object.assign(Object.create(null), {
      play(s) {
        if (s.on) return true;
        s.on = true; playing.add(s);
        if (s.queue) { s.next = 0; schedule(s); return true; }
        const n = s.node = node(s, s.buffer, 0);
        n.loop = s.loop;
        n.onended = () => { if (s.node === n) { s.on = false; s.node = null; playing.delete(s); } };
        return true;
      },
      stop: halt, pause: halt, isPlaying(s) { if (s.queue && s.on) tidy(s); return s.on; },
      setVolume(s, v) { if (s.volume !== v) { s.volume = v; if (s.gain) s.gain.gain.value = v; } }, getVolume: s => s.volume, setLooping(s, v) { s.loop = v; if (s.node) s.node.loop = v; }, isLooping: s => s.loop,
      setPitch(s, v) { s.pitch = v; if (s.node) s.node.playbackRate.value = v; }, getPitch: s => s.pitch, getDuration: s => s.buffer ? s.buffer.duration : -1,
      getFreeBufferCount(s) { tidy(s); return s.most - s.queue.length; },
      queue(s, d) { tidy(s); if (s.queue.length >= s.most) return false; s.queue.push({ buffer: pressed(d), node: null, until: null }); if (s.on) schedule(s); return true; },
      clone: s => { const c = new Source(); c.buffer = s.buffer; c.volume = s.volume; c.loop = s.loop; return c; }, release(s) { halt(s); return true; }, seek: () => VOID, tell: () => 0, type: () => 'Source',
    });

    // Events ---------------------------------------------------------------------------------------
    const queue = [], down = new Set(), pads = new Map(), touches = new Map();
    const emit = (name, ...a) => { queue.push([name, ...a]); };
    const at = e => { const r = canvas.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
    const nameOf = e => e.key.length === 1 ? R.read(e.key.toLowerCase()) : placeOf(e.code) || 'unknown';
    root.addEventListener('keydown', e => {
      const place = placeOf(e.code);
      if (!place || e.target.tagName === 'INPUT') return;
      if (!(e.ctrlKey || e.metaKey) && !/^F(5|11|12)$/.test(e.key)) e.preventDefault();
      down.add(place);
      emit('keypressed', nameOf(e), place, e.repeat);
      if (e.key.length === 1 && !e.ctrlKey && !e.metaKey) emit('textinput', R.read(e.key));
    });
    root.addEventListener('keyup', e => { const place = placeOf(e.code); if (place) { down.delete(place); emit('keyreleased', nameOf(e), place); } });
    let mouse = [0, 0], held = new Set();
    canvas.addEventListener('pointerdown', e => {
      const [x, y] = at(e);
      canvas.focus({ preventScroll: true });
      canvas.setPointerCapture(e.pointerId);
      if (e.pointerType === 'mouse') { mouse = [x, y]; const b = [1, 3, 2][e.button] || e.button + 1; held.add(b); emit('mousepressed', x, y, b, false, 1); return; }
      const id = { kind: 'touch' };
      touches.set(e.pointerId, { id, x, y });
      emit('touchpressed', id, x, y, 0, 0, 1);
      if (touches.size === 1) emit('mousepressed', x, y, 1, true, 1);
    });
    canvas.addEventListener('pointermove', e => {
      const [x, y] = at(e);
      if (e.pointerType === 'mouse') { emit('mousemoved', x, y, x - mouse[0], y - mouse[1], false); mouse = [x, y]; return; }
      const t = touches.get(e.pointerId);
      if (t) { emit('touchmoved', t.id, x, y, x - t.x, y - t.y, 1); t.x = x; t.y = y; }
    });
    for (const name of ['pointerup', 'pointercancel']) canvas.addEventListener(name, e => {
      const [x, y] = at(e);
      if (e.pointerType === 'mouse') { const b = [1, 3, 2][e.button] || e.button + 1; held.delete(b); emit('mousereleased', x, y, b, false, 1); return; }
      const t = touches.get(e.pointerId);
      if (!t) return;
      touches.delete(e.pointerId);
      emit('touchreleased', t.id, x, y, 0, 0, 1);
      if (!touches.size) emit('mousereleased', x, y, 1, true, 1);
    });
    canvas.addEventListener('wheel', e => { e.preventDefault(); emit('wheelmoved', -Math.sign(e.deltaX), -Math.sign(e.deltaY)); }, { passive: false });
    root.addEventListener('blur', () => { emit('focus', false); down.clear(); held.clear(); });
    root.addEventListener('focus', () => emit('focus', true));
    document.addEventListener('visibilitychange', () => { emit('visible', !document.hidden); if (document.hidden) turn(true); });

    const Joystick = class { };
    Joystick.prototype.kind = 'Joystick';
    Joystick.prototype.h = Object.assign(Object.create(null), {
      getID: j => [j.n + 1, j.n + 1], getName: j => R.read(j.name), isGamepad: j => j.standard, isConnected: j => pads.has(j.n), getGUID: j => R.read(j.name), getGamepadAxis: (j, a) => j.axes[a] || 0,
      isGamepadDown: (j, ...l) => l.some(b => j.held[b]), isVibrationSupported: () => false, setVibration: () => false, getButtonCount: j => Object.keys(j.held).length, getAxisCount: () => 6,
    });
    const listPads = () => { try { return navigator.getGamepads ? navigator.getGamepads() : []; } catch (e) { return []; } };
    function readPads() {
      const there = new Set();
      for (const p of listPads()) {
        if (!p || !p.connected) continue;
        there.add(p.index);
        let j = pads.get(p.index);
        if (!j) { j = Object.assign(new Joystick(), { n: p.index, name: p.id, standard: true, held: {}, axes: {} }); pads.set(p.index, j); emit('joystickadded', j); }
        p.buttons.forEach((b, i) => {
          if (i === 6 || i === 7) { const a = i === 6 ? 'triggerleft' : 'triggerright', v = b.value; if ((j.axes[a] || 0) !== v) { j.axes[a] = v; emit('gamepadaxis', j, a, v); } return; }
          const name = BUTTONS[i];
          if (!name || !!j.held[name] === b.pressed) return;
          j.held[name] = b.pressed;
          emit(b.pressed ? 'gamepadpressed' : 'gamepadreleased', j, name);
        });
        p.axes.forEach((v, i) => { const a = AXES[i]; if (a && (j.axes[a] || 0) !== v) { j.axes[a] = v; emit('gamepadaxis', j, a, v); } });
      }
      for (const [n, j] of pads) if (!there.has(n)) { pads.delete(n); emit('joystickremoved', j); }
    }
    const pump = () => { readPads(); if (fit()) { gfx.resize(); emit('resize', canvas.width / (root.devicePixelRatio || 1), canvas.height / (root.devicePixelRatio || 1)); } };

    // The rest of LÖVE ---------------------------------------------------------------------------------
    let last = now(), delta = 0, rest = 0, fps = 0;
    const inflate = (format, d) => format === 'zlib' ? Z.unzlibSync(d) : format === 'gzip' ? Z.gunzipSync(d) : format === 'deflate' ? Z.inflateSync(d) : R.fail(`Compression format ${format} is not supported in the browser`);
    const deflate = (format, d, level = -1) => { const o = { level: level < 0 ? 6 : level }; return format === 'zlib' ? Z.zlibSync(d, o) : format === 'gzip' ? Z.gzipSync(d, o) : format === 'deflate' ? Z.deflateSync(d, o) : R.fail(`Compression format ${format} is not supported in the browser`); };
    const as = (how, d) => how === 'string' ? R.fromBytes(d) : data(d);
    // The random numbers of LÖVE (xorshift64*), so that a seed gives the same everywhere
    const U64 = v => BigInt.asUintN(64, v);
    function mixed(k) {                                                // Wang's hash: seeds close to each other shall not begin alike
      k = U64(~k + (k << 21n)); k ^= k >> 24n; k = U64(k + (k << 3n) + (k << 8n)); k ^= k >> 14n; k = U64(k + (k << 2n) + (k << 4n)); k ^= k >> 28n;
      return U64(k + (k << 31n));
    }
    const pair = (n, high) => { if (!Number.isFinite(n)) R.fail('invalid random seed'); return high === undefined ? U64(BigInt(Math.trunc(n))) : BigInt(high >>> 0) << 32n | BigInt(n >>> 0); };
    let seed, state, spare;
    const setSeed = (n, high) => { seed = pair(n, high); state = seed; do state = mixed(state); while (!state); spare = null; };
    setSeed(Math.random() * 2 ** 32 >>> 0, Math.random() * 2 ** 32 >>> 0);
    const random = (a, b) => {
      state ^= state >> 12n; state = U64(state ^ state << 25n); state ^= state >> 27n;
      const r = Number(U64(state * 2685821657736338717n) >> 12n) / 2 ** 52;
      if (a === undefined) return r;
      if (b === undefined) { b = a; a = 1; }
      return Math.floor(r * (b - a + 1)) + a;
    };
    const randomNormal = (d = 1, m = 0) => {
      if (spare !== null) { const v = spare; spare = null; return v * d + m; }
      const r = Math.sqrt(-2 * Math.log(1 - random())), p = 2 * Math.PI * (1 - random());
      spare = r * Math.cos(p);
      return r * Math.sin(p) * d + m;
    };
    function md5(d) {                                                  // the browser has only sha, and that answers later
      const n = d.length, all = new Uint8Array((n + 72 >> 6) << 6), v = new DataView(all.buffer), h = [0x67452301, 0xefcdab89 | 0, 0x98badcfe | 0, 0x10325476];
      const TURN = [7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21], K = Array.from({ length: 64 }, (_, i) => Math.floor(Math.abs(Math.sin(i + 1)) * 2 ** 32) | 0);
      all.set(d); all[n] = 128;
      v.setUint32(all.length - 8, n * 8, true); v.setUint32(all.length - 4, Math.floor(n / 2 ** 29), true);
      for (let at = 0; at < all.length; at += 64) {
        let [a, b, c, e] = h;
        for (let i = 0; i < 64; i++) {
          const r = i >> 4, f = r === 0 ? b & c | ~b & e : r === 1 ? e & b | ~e & c : r === 2 ? b ^ c ^ e : c ^ (b | ~e), g = [i, 5 * i + 1, 3 * i + 5, 7 * i][r] & 15;
          const x = a + f + K[i] + v.getInt32(at + g * 4, true) | 0, t = TURN[r * 4 + (i & 3)];
          a = e; e = c; c = b; b = b + (x << t | x >>> 32 - t) | 0;
        }
        h[0] = h[0] + a | 0; h[1] = h[1] + b | 0; h[2] = h[2] + c | 0; h[3] = h[3] + e | 0;
      }
      const out = new Uint8Array(16), w = new DataView(out.buffer);
      h.forEach((x, i) => w.setInt32(i * 4, x, true));
      return out;
    }
    let ended = false, screen = false, grabbed = false, copied = '';
    const love = {
      _version_major: 11, _version_minor: 5, _version_revision: 0, _version: '11.5', _version_codename: 'Web', _os: 'Web', getVersion: () => [11, 5, 0, 'Web'], isVersionCompatible: () => true,
      graphics: gfx.graphics, image: gfx.image, font: gfx.font, filesystem: lib(fs),
      timer: lib({
        getTime: now, getDelta: () => delta, getFPS: () => Math.round(fps), getAverageDelta: () => delta, step: () => { const t = now(); delta = t - last; last = t; return delta; },
        sleep(s) { rest = Math.max(rest, now() + s); },                 // a browser must not wait: the next pictures are left out instead
      }),
      window: lib({
        getMode: () => [canvas.width, canvas.height, lib({ fullscreen: screen })], setMode: () => true, updateMode: () => true, getFullscreen: () => screen, setFullscreen: v => { screen = v; return true; }, isOpen: () => true,
        getDPIScale: () => root.devicePixelRatio || 1, setTitle: s => { document.title = R.show(R.S(s, 'setTitle')); }, getTitle: () => document.title, hasFocus: () => document.hasFocus(), isVisible: () => !document.hidden, isMinimized: () => document.hidden,
        getDesktopDimensions: () => [root.screen.width, root.screen.height], getSafeArea: () => [0, 0, canvas.clientWidth, canvas.clientHeight], setIcon: () => true, requestAttention: () => VOID, showMessageBox: () => true,
        toPixels: x => x * (root.devicePixelRatio || 1), fromPixels: x => x / (root.devicePixelRatio || 1), setVSync: () => VOID, getVSync: () => 1,
      }),
      system: lib({ getOS: () => 'Web', openURL: u => { root.open(u); return true; }, setClipboardText: s => { copied = s; navigator.clipboard?.writeText(R.show(s)).catch(() => {}); }, getClipboardText: () => copied,   // what others have copied is only told later
        getProcessorCount: () => navigator.hardwareConcurrency || 1, getPowerInfo: () => 'unknown' }),
      keyboard: lib({ isDown: (...l) => l.some(k => down.has(k)), isScancodeDown: (...l) => l.some(k => down.has(k)), getKeyFromScancode: k => k, getScancodeFromKey: k => k, setTextInput: () => VOID, hasTextInput: () => true, setKeyRepeat: () => VOID, hasKeyRepeat: () => true }),
      mouse: lib({ getPosition: () => mouse.slice(), getX: () => mouse[0], getY: () => mouse[1], isDown: (...l) => l.some(b => held.has(b)), setVisible: v => { canvas.style.cursor = v ? '' : 'none'; }, isVisible: () => canvas.style.cursor !== 'none', setGrabbed: v => { grabbed = v; }, isGrabbed: () => grabbed, setCursor: () => VOID, setRelativeMode: () => VOID }),
      touch: lib({ getTouches: () => table([...touches.values()].map(t => t.id)), getPosition: id => { for (const t of touches.values()) if (t.id === id) return [t.x, t.y]; return [0, 0]; }, getPressure: () => 1 }),
      joystick: lib({ getJoysticks: () => table([...pads.values()]), getJoystickCount: () => pads.size, setGamepadMapping: () => true, loadGamepadMappings: () => true }),
      event: lib({ pump, poll: () => () => queue.shift(), push: (...l) => { queue.push(l); return true; }, clear: () => { queue.length = 0; }, quit: c => { queue.push(['quit', c]); return true; } }),
      audio: lib({
        newSource: d => { if (!(d instanceof SoundData)) R.fail('Sounds in files are not supported in the browser'); const s = new Source(); s.buffer = pressed(d); return s; }, newQueueableSource: (rate, bits, channels, n = 8) => { const s = new Source(); s.queue = []; s.most = n; s.next = 0; return s; },
        play: (...l) => { l.forEach(s => s.h.play(s)); return true; }, stop: (...l) => { (l.length ? l : [...playing]).forEach(halt); }, pause: (...l) => { (l.length ? l : [...playing]).forEach(halt); return table(); },
        setVolume: v => { volume = v; if (context) context.master.gain.value = v; }, getVolume: () => volume, getActiveSourceCount: () => playing.size,
      }),
      sound: lib({ newSoundData }),
      math: lib({ random, randomNormal, setRandomSeed: setSeed, getRandomSeed: () => [Number(seed & 0xffffffffn), Number(seed >> 32n)], triangulate, isConvex, newTransform: gfx.newTransform }),
      data: lib({
        compress: (how, format, d, level) => as(how, deflate(format, bytes(d), level)), decompress: (how, format, d) => { try { return as(how, inflate(format, bytes(d))); } catch (e) { return R.fail('Could not decompress data: ' + e.message); } },
        encode(how, format, d) { const s = typeof d === 'string' ? d : R.fromBytes(bytes(d)); const t = format === 'hex' ? [...s].map(c => c.charCodeAt(0).toString(16).padStart(2, '0')).join('') : btoa(s); return how === 'string' ? t : data(t); },
        decode(how, format, d) { const s = typeof d === 'string' ? d : R.fromBytes(bytes(d)); const t = format === 'hex' ? s.replace(/../g, h => String.fromCharCode(parseInt(h, 16))) : atob(s); return how === 'string' ? t : data(t); },
        hash(a, b, c) { const [how, d] = c === undefined ? [a, b] : [b, c]; return R.fromBytes(how === 'md5' ? md5(bytes(d)) : R.fail(`Hash function ${how} is not supported in the browser`)); },
        newByteData: v => data(typeof v === 'number' ? new Uint8Array(v) : bytes(v).slice()),
      }),
    };
    function points(l) { return l.length === 1 && l[0] instanceof R.Table ? l[0].a.slice() : l; }
    function isConvex(...l) {
      const p = points(l), n = p.length / 2;
      let sign = 0;
      for (let i = 0; i < n; i++) { const [a, b, c] = [i, (i + 1) % n, (i + 2) % n], k = (p[2 * b] - p[2 * a]) * (p[2 * c + 1] - p[2 * b + 1]) - (p[2 * b + 1] - p[2 * a + 1]) * (p[2 * c] - p[2 * b]); if (k * sign < 0) return false; if (k) sign = k; }
      return true;
    }
    function triangulate(...l) {                                        // cuts off one ear after the other
      const p = points(l), out = [];
      let ring = Array.from({ length: p.length / 2 }, (_, i) => i);
      const X = i => p[2 * i], Y = i => p[2 * i + 1], side = (a, b, c) => (X(b) - X(a)) * (Y(c) - Y(a)) - (Y(b) - Y(a)) * (X(c) - X(a));
      if (ring.length < 3) R.fail('Not a polygon');
      if (ring.reduce((s, i, k) => { const j = ring[(k + 1) % ring.length]; return s + X(i) * Y(j) - X(j) * Y(i); }, 0) < 0) ring.reverse();
      const add = (a, b, c) => out.push(table([X(a), Y(a), X(b), Y(b), X(c), Y(c)]));
      for (let tries = 0; ring.length > 3; tries++) {
        const n = ring.length;
        if (tries > n) R.fail('Cannot triangulate polygon.');
        for (let k = 0; k < n; k++) {
          const a = ring[(k + n - 1) % n], b = ring[k], c = ring[(k + 1) % n];
          if (side(a, b, c) < 0 || ring.some(q => q !== a && q !== b && q !== c && side(a, b, q) >= 0 && side(b, c, q) >= 0 && side(c, a, q) >= 0)) continue;
          add(a, b, c);
          ring.splice(k, 1);
          tries = -1;
          break;
        }
      }
      add(...ring);
      return table(out);
    }
    for (const k in love) if (love[k] instanceof R.Table) love[k].isModule = true;
    const L = G.h.love = lib(love);
    // love.event hands each event to the function of that name
    const handlers = L.h.handlers = table();
    for (const n of ['keypressed', 'keyreleased', 'textinput', 'mousepressed', 'mousereleased', 'mousemoved', 'wheelmoved', 'touchpressed', 'touchreleased', 'touchmoved', 'gamepadpressed', 'gamepadreleased', 'gamepadaxis',
      'joystickadded', 'joystickremoved', 'focus', 'visible', 'resize', 'filedropped', 'lowmemory', 'displayrotated']) handlers.h[n] = (...a) => { const f = L.h[n]; return f ? f(...a) : undefined; };

    // Modules --------------------------------------------------------------------------------------------
    const loaded = table(), preload = table();
    G.h.package = lib({ loaded, preload, path: '?.lua;?/init.lua', cpath: '' });
    for (const n of ['string', 'table', 'math', 'os', 'io', 'coroutine', 'debug']) loaded.h[n] = G.h[n];
    loaded.h.utf8 = R.utf8; loaded.h.love = L; G.h.bit = loaded.h.bit = R.bit; loaded.h._G = G;
    const file_ = p => R.fromBytes(game[p]);
    const require_ = name => {
      name = R.S(name, 'require');
      let v = R.raw(loaded, name);
      if (v !== undefined) return v;
      const made = R.raw(preload, name), path = name.replace(/\./g, '/');
      if (made) v = R.first(made(name));
      else {
        const p = game[path + '.lua'] ? path + '.lua' : game[path + '/init.lua'] ? path + '/init.lua' : R.fail(`module '${name}' not found:\n\tno file '${path}.lua' in the game`);
        v = R.first((texts[p] ? texts[p](R) : load(file_(p), p))(name));
      }
      if (v === undefined) v = R.raw(loaded, name) ?? true;
      R.put(loaded, name, v);
      return v;
    };
    G.h.require = require_;
    const args = table((Module.arguments || []).slice(1).map(R.read));
    G.h.arg = args;
    L.h.arg = lib({ parseGameArguments: a => a });

    // The loop, as love.run of LÖVE 11 does it --------------------------------------------------------------
    const call = (name, ...a) => { const f = L.h[name]; return f ? f(...a) : undefined; };
    L.h.run = () => {
      call('load', args, args);
      L.h.timer.h.step();
      return () => {
        L.h.event.h.pump();
        for (let q; (q = queue.shift());) {
          const [name, ...a] = q;
          if (name === 'quit') { if (!R.first(call('quit') ?? false)) return a[0] ?? 0; continue; }
          const h = R.raw(handlers, name);
          if (h) h(...a);
        }
        call('update', L.h.timer.h.step());
        gfx.graphics.h.origin();
        gfx.graphics.h.clear();
        call('draw');
        gfx.graphics.h.present();
        return undefined;
      };
    };
    let loop = null, broken = false;
    function failed(e) {
      console.error(e);
      if (broken) { Module.onAbort(e instanceof Error ? e.message : e); loop = null; ended = true; return; }
      broken = true;
      R.failing = e;
      const h = L.h.errorhandler || L.h.errhand;
      try {
        queue.length = 0;
        loop = h ? R.first(h(R.caught(e))) : null;
        if (typeof loop !== 'function') Module.onAbort(R.tostring(R.caught(e)));
      } catch (x) { failed(x); }
      R.failing = null;
    }
    function turn(hidden) {                                             // one picture
      if (!loop || ended) return;
      const t = now();
      if (!hidden && t < rest - 0.001) return;
      if (t - last > 0) fps += (1 / (t - last) - fps) * 0.05;
      try {
        const r = R.first(loop());
        if (r !== undefined) { ended = true; Module.onExit?.(r); }
      } catch (e) { failed(e); }
    }
    const tick = () => { if (ended) return; requestAnimationFrame(tick); turn(false); };
    try {
      if (game['conf.lua']) {
        require_('conf');
        const conf = lib({ window: table(), modules: table(), audio: table(), screen: table() });
        call('conf', conf);
        identity = R.index(conf, 'identity') || identity;
      }
      FS.mkdirTree(`${SAVES}/${identity}`);
      require_('main');
      loop = R.first(L.h.run());
    } catch (e) { failed(e); }
    requestAnimationFrame(tick);
    Module.lua = R;
  };
})(globalThis);
