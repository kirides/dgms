#!/usr/bin/env python3
"""Packs the folder of a mod or resource pack into one .zip, which the game reads without unpacking it (docs/modding.md).

    python tools/packmod.py my_pack                  my_pack.zip beside the folder
    python tools/packmod.py my_pack --to X:\\mods     into another folder, or a name that ends with .zip

One file is opened once, where a folder of hundreds is slow to open one by one, above all on the PS Vita. What is packed already
(.png, .glb) is stored as it is, so that it is read in one go; only a file that becomes much smaller is compressed.
"""
import argparse
import os
import re
import sys
import zipfile
import zlib

FIRST = ["mod.lua", "main.lua", "resources.lua"]
KEEP = 0.75  # compressed only when no more than this share of it is left
FILES, LARGEST, ALL = 10000, 32 << 20, 1 << 30  # as in src/modding/packs.lua


def allowed(path):
    """The names that the game takes: P.safe in src/modding/packs.lua"""
    if len(path.encode()) > 200 or re.search(r'[\x00-\x1f\x7f\\:*?"<>|]', path):
        return False
    return all(p and not p.startswith(".") and p[-1] not in ". " for p in path.split("/"))


def collect(folder):
    out = []
    for at, folders, files in os.walk(folder):
        folders[:] = sorted(f for f in folders if not f.startswith("."))
        for f in files:
            if not f.startswith(".") and f.lower() not in ("thumbs.db", "desktop.ini"):
                out.append(os.path.relpath(os.path.join(at, f), folder).replace(os.sep, "/"))
    return sorted(out, key=lambda f: (FIRST.index(f) if f in FIRST else len(FIRST), f))


def pack(folder, target):
    names = collect(folder)
    if "mod.lua" not in names:
        sys.exit("%s has no mod.lua" % folder)
    if "main.lua" not in names and "resources.lua" not in names:
        sys.exit("%s has neither main.lua nor resources.lua" % folder)
    bad = [f for f in names if not allowed(f)]
    if bad:
        sys.exit("The game does not take these names:\n  " + "\n  ".join(bad))
    if len(names) > FILES:
        sys.exit("%d files, %d is the most" % (len(names), FILES))
    total, half = 0, target + ".part"
    try:
        with zipfile.ZipFile(half, "w", allowZip64=False) as z:
            for name in names:
                with open(os.path.join(folder, name), "rb") as f:
                    data = f.read()
                if len(data) > LARGEST:
                    sys.exit("%s is larger than %d MB" % (name, LARGEST >> 20))
                total += len(data)
                small = len(zlib.compress(data, 9)) <= len(data) * KEEP
                info = zipfile.ZipInfo(name)  # without the time, so that the same folder gives the same file
                info.external_attr = 0o644 << 16
                z.writestr(info, data, zipfile.ZIP_DEFLATED if small else zipfile.ZIP_STORED, 9)
        if total > ALL:
            sys.exit("More than %d MB in all" % (ALL >> 20))
        os.replace(half, target)
    finally:
        if os.path.exists(half):
            os.remove(half)
    print("%s: %d files, %.1f MB" % (target, len(names), os.path.getsize(target) / 1e6))


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--to", metavar="PATH", help="a folder, or the name of the .zip")
    a = ap.parse_args()
    folder = os.path.abspath(a.folder)
    if not os.path.isdir(folder):
        sys.exit("%s is no folder" % a.folder)
    target = a.to or os.path.dirname(folder)
    if not target.lower().endswith(".zip"):
        os.makedirs(target, exist_ok=True)
        target = os.path.join(target, os.path.basename(folder) + ".zip")
    pack(folder, target)
