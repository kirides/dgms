#!/usr/bin/env python3
"""The native engine as an app for the PS Vita, beside the usual one: it has another title id and another folder (ux0:data/dgms-native) and never
touches the app or the saves of that one.

    python native/vita/package.py --engine BUILD/eboot.bin --out native.vpk

--engine: what the CMake build for the Vita makes, see docs/native.md. The game of this checkout comes along, only files that git knows. Install the
.vpk with VitaShell; the console has to run homebrew.
"""
import argparse, pathlib, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "tools" / "vita")]
import package as usual
from release import GAME, clock, version, write_zip

TITLE_ID, NAME = "DGNT00001", "DigitalNative"


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--engine", type=pathlib.Path, required=True)
    p.add_argument("--out", type=pathlib.Path, required=True)
    p.add_argument("--id", default=TITLE_ID)
    p.add_argument("--name", default=NAME)
    a = p.parse_args()
    code, name = version(clock())
    usual.TITLE_ID, usual.NAME = a.id, a.name
    files = {"sce_sys/param.sfo": usual.param(code), "eboot.bin": a.engine.read_bytes(), "game/version.txt": name.encode()}
    known = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", *GAME], capture_output=True, check=True).stdout.decode().split("\0")
    for f in filter(None, known):
        if f.lower().endswith((".nds", ".sav", ".dsv")):
            raise SystemExit(f"{f} is a game file and must not go into the app")
        files["game/" + f] = (ROOT / f).read_bytes()
    for f in sorted((usual.HERE / "sce_sys").rglob("*")):
        if f.is_file():
            files[f.relative_to(usual.HERE).as_posix()] = f.read_bytes()
    write_zip(a.out, files.items())
    print(a.out, a.out.stat().st_size, a.id, name)


if __name__ == "__main__":
    main()
