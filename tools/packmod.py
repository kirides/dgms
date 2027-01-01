#!/usr/bin/env python3
"""Packs the folder of a mod or resource pack into one .zip, which the game reads without unpacking it (docs/modding.md).

    python tools/packmod.py my_pack                  my_pack.zip beside the folder
    python tools/packmod.py my_pack --to X:\\mods     into another folder, or a name that ends with .zip
    python tools/packmod.py my_pack --models low     my_pack_low.zip with only the smallest 3D models, where there is little room
    python tools/packmod.py my_pack --medium         my_pack_up_to_medium.zip with all 3D models but the largest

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
FILES, LARGEST, ALL = 10000, 32 << 20, 2 << 30  # as in src/modding/packs.lua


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


LEVELS = {
    "lowest": ["lowest", "low", "medium", "file"],
    "low": ["low", "lowest", "medium", "file"],
    "medium": ["medium", "file", "low", "lowest"],
    "high": ["file", "medium", "low", "lowest"],
}


def left_out(folder, names, levels):
    """The .glb files of all but these levels of detail. A model that has none of them keeps the nearest, as in the game."""
    keep, drop = set(), set()
    for name in names:
        if not name.endswith(".lua"):
            continue
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            text = re.sub(r"--[^\n]*", "", f.read())
        for m in re.finditer(r"\bmodel\s*=\s*\{", text):
            end, depth = m.end(), 1
            while depth and end < len(text):
                depth += {"{": 1, "}": -1}.get(text[end], 0)
                end += 1
            files = {k: v for k, _, v in re.findall(r"\b(file|medium|lowest|low)\s*=\s*([\"'])(.+?)\2", text[m.end() : end]) if v in names}
            wanted = [files[LEVELS[k][0]] for k in levels if LEVELS[k][0] in files]
            keep.update(wanted or [files[k] for k in LEVELS[levels[0]] if k in files][:1])
            drop.update(files.values())
    return drop - keep


def pack(folder, target, levels=()):
    names = collect(folder)
    if levels:
        out = left_out(folder, names, levels)
        names = [f for f in names if f not in out]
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
                small = not name.endswith(".png") and len(zlib.compress(data, 1)) <= len(data) * KEEP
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
    some = ap.add_mutually_exclusive_group()
    some.add_argument("--models", choices=list(LEVELS), help="only this level of detail of the 3D models")
    some.add_argument("--medium", action="store_true", help="all levels of the 3D models up to medium: without high")
    a = ap.parse_args()
    levels = ["medium", "low", "lowest"] if a.medium else [a.models] if a.models else []
    folder = os.path.abspath(a.folder)
    if not os.path.isdir(folder):
        sys.exit("%s is no folder" % a.folder)
    target = a.to or os.path.dirname(folder)
    if not target.lower().endswith(".zip"):
        os.makedirs(target, exist_ok=True)
        target = os.path.join(target, os.path.basename(folder) + ("_up_to_medium" if a.medium else "_" + a.models if a.models else "") + ".zip")
    pack(folder, target, levels)
