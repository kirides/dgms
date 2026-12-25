#!/usr/bin/env python3
"""Builds the zip for Windows: "Digital World.exe", which is LÖVE with the game in it, and the libraries of LÖVE. Nothing has to be installed.

    python tools/windows/package.py                      -> build/windows/digital-world-windows-x64.zip
    python tools/windows/package.py --server https://my.server/game      another update channel than the releases on GitHub

Like the apps it starts with the loader (tools/android/loader), which fetches newer versions from the update channel. Needs only Python, and
build/windows/engine.zip, which tools/windows/engine.sh makes. With build/native/dgms.dll (tools/native/library.sh) pictures and sound are made
in C++, otherwise in Lua.
"""
import argparse, pathlib, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from release import clock, loader, native, pack_game, write_zip

OUT = ROOT / "build" / "windows"
FOLDER = "Digital World"                                     # in the zip
README = """Digital World for Windows (64 bit)

1. Unpack the whole zip into a folder of its own.
2. Start "Digital World.exe".
3. Import your own ROM in the launcher. This package contains no ROM.

Saves and imported games are in %APPDATA%\\LOVE\\dwds-engine, not in this folder.
At each start the game looks for a newer version in its update channel.
Click the version at the top right of the launcher to change the channel.

The game runs on LÖVE 12 (https://love2d.org), see license-love.txt.
"""


def build(engine, target, server):
    if not engine.exists():
        raise SystemExit(f"{engine} is missing: make it with tools/windows/engine.sh")
    game = _, _, name = pack_game(clock())
    with zipfile.ZipFile(engine) as z:
        files = {n: z.read(n) for n in z.namelist()}
    files["Digital World.exe"] = files.pop("love.exe") + loader(server, game)     # how LÖVE finds a game in itself ("fused")
    files.update(native("dgms.dll"))                         # require() looks beside the program (src/cpp.lua)
    files["README.txt"] = README.replace("\n", "\r\n").encode("utf-8-sig")
    target.parent.mkdir(parents=True, exist_ok=True)
    write_zip(target, [(f"{FOLDER}/{path}", files[path]) for path in sorted(files)])
    return name


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--engine", type=pathlib.Path, default=OUT / "engine.zip")
    p.add_argument("--to", type=pathlib.Path, default=OUT / "digital-world-windows-x64.zip")
    p.add_argument("--server", help="another update channel, the folder that tools/release.py fills")
    a = p.parse_args()
    print(f"{a.to}: version {build(a.engine, a.to, a.server)}, {a.to.stat().st_size / 1e6:.1f} MB, asks " + (a.server or "the releases on GitHub"))


if __name__ == "__main__":
    main()
