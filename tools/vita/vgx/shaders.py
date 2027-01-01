#!/usr/bin/env python3
"""Packs the compiled shaders of LÖVE and the game for the engine with VitaGX: shaders.bin, which compiled.cpp reads.

    python tools/vita/vgx/shaders.py FOLDER

FOLDER is shader_cache/DGWD00001-vgx of Vita3K (portable/fs/ux0/data), emptied before, after an engine without shaders.bin has drawn with every
shader, with and without a scissor that does not fit the tiles of 32 px, and with a resource pack the places and figures in 3D with each choice of their
settings. To be done again when a shader of the game, LÖVE's part of it, shader.cpp or translate.cpp changes (until then the console compiles it), or when
engine.sh takes another VitaGX (it says so).
"""
import pathlib, re, struct, sys

HERE = pathlib.Path(__file__).resolve().parent
commit = re.search(r"^VITAGX=(\w{40})", (HERE.parent / "engine.sh").read_text("utf-8"), re.M)[1]
files = sorted((int(p.name, 16), p.read_bytes()) for p in pathlib.Path(sys.argv[1]).iterdir())
assert files, "no shaders there"
at, table, data = 48 + 16 * len(files), b"", b""
for name, raw in files:
    table += struct.pack("<QII", name, at + len(data), len(raw))
    data += raw + bytes(-len(raw) % 8)
(HERE / "shaders.bin").write_bytes(commit.encode() + struct.pack("<II", len(files), 0) + table + data)
print(f"{sum(len(raw) > 0 for _, raw in files)} shaders, {sum(not raw for _, raw in files)} checked vertex shaders, {at + len(data)} bytes")
