#!/usr/bin/env python3
"""Builds the browser version into build/web, a folder of plain files for any web server.

    python tools/web/build.py             build
    python tools/web/build.py --serve     build and show it at http://localhost:8000

love.js (LÖVE 11.5 for browsers, https://github.com/Davidobot/love.js, MIT) is fetched once, at a fixed version, into build/lovejs.
"""
import argparse, functools, hashlib, http.server, json, pathlib, shutil, urllib.request, zipfile

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OUT, KEPT = ROOT / "build" / "web", ROOT / "build" / "lovejs"
COMMIT = "c4f04e185033a7c9fbefa9be3bec88c41a90421b"
URL = f"https://raw.githubusercontent.com/Davidobot/love.js/{COMMIT}/"
# The build without threads: it needs no special headers from the web server.
LOVE = {
    "src/compat/love.js": "86a993add89e4b62af875995ad954f39a23725f3f48553a1618b520738b228a0",
    "src/compat/love.wasm": "8e955d3ca1db20c2c3509313c0093cf81826fc391f509194f85562ac57c601fa",
    "LICENSE": None,
}
GAME = ["main.lua", "conf.lua", "src", "data", "lang", "assets"]
# page.js stores the save folder itself, right after a change. love.js only did it when the page closes, too late for a whole ROM.
PATCH = (
    'FS.syncfs(true,function(err){if(err){Module["printErr"](err)}else{Module.removeRunDependency("IDBFS_sync")}});'
    'window.addEventListener("beforeunload",function(event){FS.syncfs(false,function(err){if(err){Module["printErr"](err)}})})',
    'FS.syncfs(true,function(err){Module["webReady"](FS,err);Module.removeRunDependency("IDBFS_sync")})',
)


def love(name):
    path, digest = KEPT / COMMIT[:8] / pathlib.Path(name).name, LOVE[name]
    if not path.exists():
        print("fetching", URL + name)
        with urllib.request.urlopen(URL + name) as r:
            data = r.read()
        if digest and hashlib.sha256(data).hexdigest() != digest:
            raise SystemExit(f"{name} is not the expected file")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    return path.read_bytes()


def pack_game(target):
    files = []
    for name in GAME:
        p = ROOT / name
        files += [p] if p.is_file() else [f for f in p.rglob("*") if f.is_file()]
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(files, key=lambda f: f.relative_to(ROOT).as_posix()):
            info = zipfile.ZipInfo(f.relative_to(ROOT).as_posix(), (2000, 1, 1, 0, 0, 0))     # the same input gives the same file
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, f.read_bytes())


def build():
    script = love("src/compat/love.js").decode()
    if script.count(PATCH[0]) != 1:
        raise SystemExit("love.js has changed: PATCH does not fit any more")
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / "icons").mkdir(parents=True)
    (OUT / "love.js").write_text(script.replace(*PATCH), encoding="utf-8", newline="\n")
    (OUT / "love.wasm").write_bytes(love("src/compat/love.wasm"))
    (OUT / "love.js-LICENSE.txt").write_bytes(love("LICENSE"))
    pack_game(OUT / "game.love")
    for name in ["index.html", "page.js", "manifest.webmanifest"]:
        shutil.copyfile(HERE / name, OUT / name)
    for f in (HERE / "icons").glob("*.png"):
        shutil.copyfile(f, OUT / "icons" / f.name)
    files = sorted(f for f in OUT.rglob("*") if f.is_file())
    worker = (HERE / "sw.js").read_text(encoding="utf-8")
    digest = hashlib.sha256(worker.encode())
    for f in files:
        digest.update(f.relative_to(OUT).as_posix().encode() + b"\0" + f.read_bytes())
    names = ["./"] + [f.relative_to(OUT).as_posix() for f in files if f.name not in ("index.html", "love.js-LICENSE.txt")]
    worker = worker.replace("@VERSION@", digest.hexdigest()[:12]).replace("/*FILES*/", ", ".join(map(json.dumps, names)))
    (OUT / "sw.js").write_text(worker, encoding="utf-8", newline="\n")
    print(f"{OUT}: {sum(f.stat().st_size for f in OUT.rglob('*') if f.is_file()) / 2**20:.1f} MB")


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".wasm": "application/wasm",
                      ".webmanifest": "application/manifest+json"}

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--serve", nargs="?", const=8000, type=int, metavar="PORT")
    args = ap.parse_args()
    build()
    if args.serve is not None:
        with http.server.ThreadingHTTPServer(("127.0.0.1", args.serve), functools.partial(Handler, directory=OUT)) as server:
            print(f"http://localhost:{server.server_port}  (Ctrl+C ends it)", flush=True)
            try:
                server.serve_forever()
            except KeyboardInterrupt:
                pass
