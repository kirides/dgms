#!/usr/bin/env python3
"""Builds the browser version into build/web, a folder of plain files for any web server.

    python tools/web/build.py             build
    python tools/web/build.py --serve     build and show it at http://localhost:8000
    python tools/web/build.py --to X:\\www\\dgms     build and copy it into that folder of a web server
    python tools/web/build.py --to        the same again, the folder is remembered
    python tools/web/build.py --js        without love.js: the game's Lua as JavaScript, drawn with WebGL 2 (tools/web/native/README.md)

love.js (LÖVE 11.5 for browsers, https://github.com/Davidobot/love.js, MIT) is fetched once, at a fixed version, into build/lovejs.
"""
import argparse, datetime, functools, hashlib, http.server, io, json, pathlib, re, shutil, sys, tarfile, urllib.request

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from release import pack_game, write
OUT, KEPT = ROOT / "build" / "web", ROOT / "build" / "lovejs"
TARGET = ROOT / "build" / "web.json"                        # the folder of the last --to
COMMIT = "c4f04e185033a7c9fbefa9be3bec88c41a90421b"
URL = f"https://raw.githubusercontent.com/Davidobot/love.js/{COMMIT}/"
# The build without threads: it needs no special headers from the web server.
LOVE = {
    "src/compat/love.js": "86a993add89e4b62af875995ad954f39a23725f3f48553a1618b520738b228a0",
    "src/compat/love.wasm": "8e955d3ca1db20c2c3509313c0093cf81826fc391f509194f85562ac57c601fa",
    "LICENSE": None,
}
# page.js stores the save folder itself, right after a change. love.js only did it when the page closes, too late for a whole ROM.
PATCH = (
    'FS.syncfs(true,function(err){if(err){Module["printErr"](err)}else{Module.removeRunDependency("IDBFS_sync")}});'
    'window.addEventListener("beforeunload",function(event){FS.syncfs(false,function(err){if(err){Module["printErr"](err)}})})',
    'FS.syncfs(true,function(err){Module["webReady"](FS,err);Module.removeRunDependency("IDBFS_sync")})',
)
# What --js takes instead of love.js: its own scripts in this order, behind fflate (zip and zlib, MIT) from npm
NATIVE = ["compile.js", "runtime.js", "graphics.js", "host.js"]
# What the game asks for before it uses it, or only on other systems
SPARED = {"love.graphics.getTextureFormats", "love.graphics.readbackTexture", "love.image.newCompressedData", "love.window.showFileDialog",
          ":getFFIPointer", ":getGamepadType", ":getPointer",
          "love.graphics.setDepthMode", ":setVertexMap"}   # 3D models: without them src/model.lua leaves it at the sheets
FFLATE = "https://registry.npmjs.org/fflate/-/fflate-0.8.4.tgz"
FFLATE_SHA = "fb742a2bbbd6a68afe814a60ae109e18433e2fee4a6a4980f3dec0141306c952"


def fflate():
    """The script and the license of fflate."""
    path = KEPT / FFLATE.rsplit("/", 1)[1]
    if not path.exists():
        print("fetching", FFLATE)
        with urllib.request.urlopen(FFLATE) as r:
            data = r.read()
        if hashlib.sha256(data).hexdigest() != FFLATE_SHA:
            raise SystemExit(f"{path.name} is not the expected file")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    with tarfile.open(fileobj=io.BytesIO(path.read_bytes())) as t:
        return [t.extractfile(f"package/{n}").read().decode() for n in ("umd/index.js", "LICENSE")]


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


def lovejs():
    """The files of love.js, by name."""
    script = love("src/compat/love.js").decode()
    if script.count(PATCH[0]) != 1:
        raise SystemExit("love.js has changed: PATCH does not fit any more")
    return {"love.js": script.replace(*PATCH).encode(), "love.wasm": love("src/compat/love.wasm"), "love.js-LICENSE.txt": love("LICENSE")}


def missing(scripts):
    """Functions of LÖVE that the game calls and --js does not know. It goes by the names alone, so it finds what is new to the game, not what is wrong."""
    known = set(re.findall(r"(?<![\w$.])([A-Za-z_]\w*)(?=\s*[(:,}=])", scripts))
    files = [ROOT / "main.lua", ROOT / "conf.lua", *(ROOT / "src").rglob("*.lua"), *(ROOT / "data").rglob("*.lua")]
    texts = {f: re.sub(r"--[^\n]*", "", f.read_text(encoding="utf-8")) for f in files}
    own = set(re.findall(r"[.:]?(\w+)\s*=(?!=)|function\s+(?:[\w.]+[.:])?(\w+)", "\n".join(texts.values())))
    own = {n for pair in own for n in pair}
    out = {}
    for f, text in texts.items():
        calls = [(f"love.{m}.{n}", n) for m, n in re.findall(r"\blove\.([a-z]+)\.(\w+)", text)]
        for short, module in {"lg": "graphics", "fs": "filesystem"}.items():
            calls += [(f"love.{module}.{n}", n) for n in re.findall(rf"(?<![\w.]){short}\.(\w+)", text) if f"love.{module}" in text]
        calls += [(f":{n}", n) for n in re.findall(r":(\w+)\(", text) if n not in own]
        for call, name in calls:
            if name not in known and call not in SPARED:
                out.setdefault(call, f.relative_to(ROOT).as_posix())
    return out


def native():
    """The same without love.js. Its script has the same name, so that page.js finds it."""
    zipped, license = fflate()
    own = [(HERE / "native" / n).read_text(encoding="utf-8") for n in NATIVE]
    gaps = missing("\n".join(own))
    if gaps:
        raise SystemExit("The version without love.js lacks what the game uses. Add it in tools/web/native, or to SPARED in this file if the game can do without:\n"
                         + "\n".join(f"  {call} ({file})" for call, file in sorted(gaps.items())))
    parts = [zipped] + own
    return {"love.js": "\n;\n".join(parts).encode(), "love.js-LICENSE.txt": license.encode()}


def build(js=False):
    game, _, version = pack_game(datetime.datetime.now(datetime.timezone.utc), libraries=False)
    engine = native() if js else lovejs()
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / "icons").mkdir(parents=True)
    for name, data in engine.items():
        (OUT / name).write_bytes(data)
    (OUT / "game.love").write_bytes(game)
    for name in ["index.html", "page.js", "manifest.webmanifest"]:
        shutil.copyfile(HERE / name, OUT / name)
    if js:
        page = (HERE / "page.js").read_text(encoding="utf-8")
        if page.count("const WASM = true;") != 1:
            raise SystemExit("page.js has changed: WASM is missing")
        (OUT / "page.js").write_text(page.replace("const WASM = true;", "const WASM = false;"), encoding="utf-8", newline="\n")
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
    print(f"{OUT}: version {version}, {sum(f.stat().st_size for f in OUT.rglob('*') if f.is_file()) / 2**20:.1f} MB")


def target(to):
    """The folder that --to means; "" is the last one."""
    if not to and not TARGET.exists():
        raise SystemExit("The first time, --to needs a folder")
    folder = pathlib.Path(to or json.loads(TARGET.read_text("utf-8"))["to"]).absolute()
    if OUT.resolve() in [folder.resolve(), *folder.resolve().parents]:
        raise SystemExit(f"--to needs another folder than {OUT}, where it is built")
    return folder


def copy(folder):
    """Copies what has changed. Other files in the folder stay. sw.js comes last: it is what the app asks for, and then the rest is there."""
    changed = 0
    for f in sorted((f for f in OUT.rglob("*") if f.is_file()), key=lambda f: (f.name == "sw.js", f)):
        there, data = folder / f.relative_to(OUT), f.read_bytes()
        if there.exists() and there.read_bytes() == data:
            continue
        there.parent.mkdir(parents=True, exist_ok=True)
        write(there, data)
        changed += 1
    TARGET.write_text(json.dumps({"to": str(folder)}), "utf-8")
    print(f"{folder}: " + (f"{changed} files copied" if changed else "nothing has changed"))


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
    ap.add_argument("--to", nargs="?", const="", metavar="FOLDER", help="folder that the web server shows")
    ap.add_argument("--js", action="store_true", help="without love.js (experimental)")
    args = ap.parse_args()
    folder = target(args.to) if args.to is not None else None          # before the build, so that a mistake shows at once
    build(args.js)
    if folder:
        copy(folder)
    if args.serve is not None:
        with http.server.ThreadingHTTPServer(("127.0.0.1", args.serve), functools.partial(Handler, directory=OUT)) as server:
            print(f"http://localhost:{server.server_port}  (Ctrl+C ends it)", flush=True)
            try:
                server.serve_forever()
            except KeyboardInterrupt:
                pass
