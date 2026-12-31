#!/usr/bin/env python3
"""Packs the compiled programs of the graphics chip for the engine: shaders.bin, which tools/vita/shaders.cpp reads.

    python native/vita/shaders.py FOLDER

FOLDER is ux0:data/dgms-native/shaders/v5 of Vita3K after an engine without shaders.bin has drawn with every one of the game. To be done again when one
of the game changes (until then the console compiles it once and keeps it) or with another vitaGL or VitaGX, which are named here.
"""
import pathlib, struct, sys

MADE = "a226645aa83 44a10c847cb"                             # vitaGL, VitaGX (0.6.0)
files = sorted((int(p.stem, 16), p.read_bytes()) for p in pathlib.Path(sys.argv[1]).rglob("*.gxp"))
assert files, "none there"
at, table, data = 32 + 16 * len(files), b"", b""
for name, raw in files:
    table += struct.pack("<QII", name, at + len(data), len(raw))
    data += raw + bytes(-len(raw) % 8)
out = MADE.encode().ljust(24, b"\0") + struct.pack("<II", len(files), 0) + table + data
pathlib.Path(__file__).with_name("shaders.bin").write_bytes(out)
print(f"{len(files)} programs, {len(out)} bytes")
