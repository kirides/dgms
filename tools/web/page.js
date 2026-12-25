// The page around the game: starts love.js, keeps the save folder in the browser, chooses, drops and downloads files.
// How the game asks for things is described in src/web.lua. love.js itself is changed in two places by build.py: it hands out its file
// system (Module.webReady) and leaves storing to this page.
'use strict';
(() => {
  const SAVES = '/home/web_user/love', FILES = '/web/files', OUT = '/web/out', EVENTS = '/web/events';
  const WASM = true;                                                // build.py --js turns it off: then love.js is not the one of Emscripten
  const $ = id => document.getElementById(id);
  const canvas = $('canvas');
  const german = (navigator.language || '').toLowerCase().startsWith('de');
  const say = (en, de) => german ? de : en;
  const TEXT = {
    loading: say('Loading ...', 'Lädt ...'),
    newer: say('A new version is ready.', 'Eine neue Version ist da.'),
    update: say('Update', 'Aktualisieren'),
    later: say('Later', 'Später'),
    other: say('The game is open in another tab or window. It starts here as soon as that one is closed.',
      'Das Spiel ist in einem anderen Tab oder Fenster offen. Sobald das geschlossen ist, startet es hier.'),
    failed: say('The game could not be started.', 'Das Spiel konnte nicht gestartet werden.'),
    again: say('Try again', 'Noch einmal'),
    stopped: say('The browser has stopped the graphics of the game. Your saves are kept.', 'Der Browser hat die Grafik des Spiels beendet. Deine Spielstände bleiben erhalten.'),
    noStore: say('This browser does not allow storing anything here (a private window?). ROMs and saves are gone when you close the page.',
      'Dieser Browser erlaubt hier kein Speichern (privates Fenster?). ROMs und Spielstände sind weg, wenn du die Seite schließt.'),
    full: say('The browser could not store the last change. Is its storage full? Export your save to be safe.',
      'Der Browser konnte die letzte Änderung nicht speichern. Ist sein Speicher voll? Exportiere zur Sicherheit deinen Spielstand.'),
  };

  function cover(text, button) {
    $('cover').hidden = false;
    $('text').textContent = text;
    $('bar').hidden = !!button || text !== TEXT.loading;
    $('again').hidden = !button;
    $('again').textContent = TEXT.again;
  }
  $('again').onclick = () => location.reload();
  function note(text) { $('note').textContent = text; $('note').hidden = false; }
  $('note').onclick = () => { $('note').hidden = true; };
  let failed = false;
  function fail(why) {
    if (failed) return;
    failed = true;
    console.error(why);
    cover(TEXT.failed + '\n' + (why && why.message || why), true);
  }

  // What needs a click or a key of the player: at once if there was one just now, else with the next.
  const waiting = new Map();
  function onGesture(name, act) {
    if (navigator.userActivation && navigator.userActivation.isActive) act();
    else waiting.set(name, act);
  }
  const sounds = new Set();
  function gesture() {
    for (const s of sounds) if (s.state === 'suspended' || s.state === 'interrupted') s.resume().catch(() => {});
    const all = [...waiting.values()];
    waiting.clear();
    for (const act of all) act();
  }
  for (const e of ['pointerup', 'keydown', 'touchend']) window.addEventListener(e, gesture, true);
  for (const name of ['AudioContext', 'webkitAudioContext']) {
    const Real = window[name];
    if (Real) window[name] = class extends Real { constructor(...a) { super(...a); sounds.add(this); } };
  }

  // LÖVE only draws into canvases with 8 bits a colour when this extension is there, else with 4. WebGL can always do it but has no such name.
  if (window.WebGLRenderingContext) {
    const known = WebGLRenderingContext.prototype.getSupportedExtensions;
    WebGLRenderingContext.prototype.getSupportedExtensions = function () {
      const list = known.call(this);
      return list && [...list, 'OES_rgb8_rgba8'];
    };
  }

  // Controllers. love.js (its SDL) looks at one only when its time stamp has changed, and stays deaf where a browser does not move it on: it gets
  // copies with a time of their own. The address ending in ?--pad shows what the browser knows of controllers, for when one does not work.
  if (navigator.getGamepads) {
    const real = navigator.getGamepads.bind(navigator);
    let refused = '';
    navigator.getGamepads = () => {
      let pads = [];
      try { pads = [...real()]; } catch (e) { refused = String(e.message || e); }          // a header of the web server can forbid it
      return pads.map(p => p && { id: p.id, index: p.index, connected: p.connected, mapping: p.mapping, timestamp: performance.now(),
        axes: [...p.axes], buttons: [...p.buttons].map(b => ({ pressed: b.pressed, touched: b.touched, value: b.value })) });
    };
    if (location.search.includes('--pad')) setInterval(() => {
      const pads = navigator.getGamepads().filter(p => p);
      note(refused || pads.map(p => `${p.index}: ${p.id}, ${p.mapping || say('no mapping', 'keine Zuordnung')}, ${p.buttons.length}/${p.axes.length}, ` +
        `[${p.buttons.map((b, i) => b.pressed ? i : -1).filter(i => i >= 0)}] [${p.axes.map(a => a.toFixed(1))}]`).join(' | ') ||
        say('The browser reports no controller. Press a button on it.', 'Der Browser meldet keinen Controller. Drück eine Taste darauf.'));
    }, 100);
  }

  // Storing: the save folder lies in memory, and what has changed goes to IndexedDB shortly after.
  let FS, store = false, timer, busy = null, dirty = false;
  function changed() {
    if (!store) return;
    dirty = true;
    clearTimeout(timer);
    timer = setTimeout(flush, 300);
  }
  function flush() {
    clearTimeout(timer);
    if (busy || !dirty) return;
    dirty = false;
    busy = new Promise(done => FS.syncfs(false, done)).then(err => {
      busy = null;
      if (err) { console.error('storing failed', err); note(TEXT.full); } else $('note').hidden = true;
      if (dirty) changed();
    });
  }
  function watch() {
    const write = FS.write;
    FS.write = function (stream, ...rest) {
      const n = write.call(this, stream, ...rest);
      if (stream.node && stream.node.mount.mountpoint === SAVES) changed();
      return n;
    };
    for (const name of ['unlink', 'rename', 'mkdir', 'rmdir', 'truncate', 'ftruncate']) {
      const real = FS[name];
      FS[name] = function (...a) { const r = real.apply(this, a); changed(); return r; };
    }
    document.addEventListener('visibilitychange', () => { if (document.hidden) flush(); });
    window.addEventListener('pagehide', flush);
  }

  // On a phone the game fills the screen from the first tap on: then sliding over an edge does not leave it at once. Whoever turns that off in the
  // game keeps it off. "Back" goes to the game instead of closing it: there is always one more step in the history of the page.
  const touch = matchMedia('(pointer: coarse)').matches;
  function phone() {
    if (!touch) return;
    if (!localStorage.getItem('window')) onGesture('full', () => fullscreen(true));
    const step = () => { if (!history.state) history.pushState('game', ''); };
    step();
    window.addEventListener('pointerup', step, true);         // Chrome only counts steps made after a touch
    window.addEventListener('popstate', () => { if (FS) tell('back', ''); step(); });
  }
  function fullscreen(on) {
    const now = !!document.fullscreenElement, root = document.documentElement;
    if (on === now) return;
    const done = now ? document.exitFullscreen() : root.requestFullscreen && root.requestFullscreen({ navigationUI: 'hide' });
    if (done) done.catch(() => tell('full', document.fullscreenElement ? '1' : '0')); else tell('full', '0');
  }

  // Files from the player to the game
  let count = 0;
  function tell(word, what) {
    const f = FS.open(EVENTS, 'a');
    const line = new TextEncoder().encode(word + '\t' + what + '\n');
    FS.write(f, line, 0, line.length);
    FS.close(f);
  }
  function clearFiles() {
    for (const dir of FS.readdir(FILES)) {
      if (dir[0] === '.') continue;
      for (const f of FS.readdir(FILES + '/' + dir)) if (f[0] !== '.' || f.length > 2) FS.unlink(FILES + '/' + dir + '/' + f);
      FS.rmdir(FILES + '/' + dir);
    }
  }
  async function give(word, file) {
    let bytes;
    try { bytes = new Uint8Array(await file.arrayBuffer()); } catch (e) { return note(String(e.message || e)); }
    clearFiles();
    const dir = FILES + '/' + ++count;
    FS.mkdir(dir);
    const path = dir + '/' + (file.name.replace(/[\/\\\t\r\n]/g, '_') || 'file');
    FS.writeFile(path, bytes, { canOwn: true });
    tell(word, path);
    if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
  }
  $('file').onchange = () => { const f = $('file').files[0]; if (f) give('picked', f); };
  window.addEventListener('dragover', e => e.preventDefault());
  window.addEventListener('drop', e => {
    e.preventDefault();
    if (FS && e.dataTransfer.files[0]) give('dropped', e.dataTransfer.files[0]);
  });

  function download(blob, name) {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 60000);
  }
  // Browsers share text files, but no .zip.
  function text(path) {
    const file = new File([FS.readFile(path)], path.split('/').pop(), { type: 'text/plain' });
    FS.unlink(path);
    return file;
  }
  function shares() {
    try { return !!navigator.canShare && navigator.canShare({ files: [new File(['x'], 'x.txt', { type: 'text/plain' })] }); } catch (e) { return false; }
  }

  // What the game asks for
  const asked = {
    ready() { phone(); if (shares()) tell('share', '1'); $('cover').hidden = true; canvas.style.visibility = 'visible'; canvas.focus(); },
    open(accept) {
      onGesture('open', () => {
        const input = $('file');
        input.value = '';
        // phones do not know these endings and would show them as files that can't be chosen
        if (matchMedia('(pointer: coarse)').matches) input.removeAttribute('accept'); else input.accept = accept;
        input.click();
      });
    },
    save(path) {
      download(new Blob([FS.readFile(path)], { type: 'application/octet-stream' }), path.split('/').pop());
      FS.unlink(path);
    },
    copy(path) {
      const file = text(path);
      const instead = () => download(file, file.name);                // without https there is no clipboard
      onGesture('copy', async () => {
        try { await navigator.clipboard.writeText(await file.text()); } catch (e) { instead(); }
      });
    },
    share(path) {
      const file = text(path);
      onGesture('share', async () => {
        try { await navigator.share({ files: [file], title: file.name }); } catch (e) { if (e.name !== 'AbortError') download(file, file.name); }
      });
    },
    async reload() { flush(); await busy; location.reload(); },
    full(on) {
      if (on === '1') localStorage.removeItem('window'); else localStorage.setItem('window', '1');
      onGesture('full', () => fullscreen(on === '1'));
    },
  };
  document.addEventListener('fullscreenchange', () => { if (FS) tell('full', document.fullscreenElement ? '1' : '0'); });

  function print(line) {
    if (!line.startsWith('@web\t')) return console.log(line);
    const [, word, ...rest] = line.split('\t');
    if (asked[word]) asked[word](...rest);
  }

  async function load(url) {
    const r = await fetch(url);
    if (!r.ok) throw new Error(url + ': ' + r.status);
    return new Uint8Array(await r.arrayBuffer());
  }

  // Two pages at once would overwrite each other's saves: the second waits until the first is closed.
  function alone() {
    if (!navigator.locks) return Promise.resolve();
    return new Promise(go => {
      const late = setTimeout(() => cover(TEXT.other), 1500);
      navigator.locks.request('digital-world' + new URL('.', location.href).pathname, () => {
        clearTimeout(late);
        go();
        return new Promise(() => {});
      });
    });
  }

  // New versions. The service worker (sw.js) gives out the files it has stored, so that the game starts without a connection. Once at every start,
  // when the game has all its files, the server is asked for a newer sw.js; the browser does that past its cache, so the web server needs no
  // settings. The new version is fetched in the background and offered when it is complete. It takes over when the player wants it now, or
  // else when the game has been closed.
  async function newest() {
    const workers = navigator.serviceWorker;
    if (!workers) return;
    const r = await workers.register('sw.js');
    if (!workers.controller) return;                                // the page has just come from the server
    if (navigator.onLine && !r.waiting) await r.update().catch(() => {});
    const next = r.waiting || r.installing;
    if (!next) return;
    const look = () => { if (next.state === 'installed') offer(next); };
    next.addEventListener('statechange', look);
    look();
  }
  function offer(next) {
    const hide = () => { $('new').hidden = true; };
    $('newText').textContent = TEXT.newer;
    $('update').textContent = TEXT.update;
    $('later').textContent = TEXT.later;
    $('later').onclick = hide;
    $('update').onclick = async () => {
      hide();
      flush();
      await busy;
      navigator.serviceWorker.addEventListener('controllerchange', () => location.reload());
      next.postMessage('now');
    };
    $('new').hidden = false;
    setTimeout(hide, 30000);                                        // it must not stay in the way of the game
  }

  async function start() {
    cover(TEXT.loading);
    await alone();
    cover(TEXT.loading);
    const [game, wasm] = await Promise.all([load('game.love'), WASM ? load('love.wasm') : null]);
    // ?--demo&--fight=1,2 : the switches for tests, see docs/development.md
    const args = location.search.slice(1).split('&').map(decodeURIComponent).filter(a => a.startsWith('--'));
    if (touch) args.push('--touch');
    let most = 0;
    const Module = {
      canvas, arguments: ['./game.love', ...args], wasmBinary: wasm && wasm.buffer, INITIAL_MEMORY: 134217728,
      print, printErr: line => console.warn(line),
      onAbort: why => fail(why || 'abort'),
      setStatus() {},
      monitorRunDependencies(left) {
        most = Math.max(most, left);
        $('bar').firstChild.style.width = 100 * (1 - left / most) + '%';
      },
      preRun: [() => {
        Module.FS_createPath('/', 'web/files', true, true);
        Module.FS_createPath('/', 'web/out', true, true);
        Module.FS_createDataFile('/', 'game.love', game, true, true, true);
      }],
      // from love.js, when the stored save folder has been read
      webReady(fs, err) {
        FS = fs;
        store = !err;
        if (err) { console.error(err); note(TEXT.noStore); }
        watch();
      },
    };
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); cover(TEXT.stopped, true); });
    canvas.addEventListener('contextmenu', e => e.preventDefault());
    window.addEventListener('error', e => { if (e.error) fail(e.error); });
    window.addEventListener('unhandledrejection', e => { if (e.reason instanceof WebAssembly.RuntimeError) fail(e.reason); });
    await new Promise((ok, no) => {
      const s = document.createElement('script');
      s.src = 'love.js'; s.onload = ok; s.onerror = () => no(new Error('love.js'));
      document.head.append(s);
    });
    window.Love(Module);
    newest().catch(e => console.warn('no offline start or update:', e.message));
  }

  start().catch(fail);
})();
