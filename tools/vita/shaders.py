#!/usr/bin/env python3
"""Packs the compiled shaders of LÖVE and the game for the engine: shaders.bin, which shaders.cpp reads.

    python tools/vita/shaders.py FOLDER

FOLDER is shader_cache/DGWD00001-vcg/v5 of Vita3K (portable/fs/ux0/data) after an engine without shaders.bin, built with SHADERS=vcg, has drawn
with every shader: G.filled, G.shape with a part, G.lifted, G.darker, a map with numbers and one with water and its reflections. To be done again
when a shader of the game changes (until then the console compiles it) or when engine.sh takes another vitaGL or VitaGX (it says so).
"""
import pathlib, re, struct, sys

HERE = pathlib.Path(__file__).resolve().parent
made = re.findall(r"^(?:VITAGL|VITAGX)=(\w{11})", (HERE / "engine.sh").read_text("utf-8"), re.M)
assert len(made) == 2
files = sorted((int(p.stem, 16), p.read_bytes()) for p in pathlib.Path(sys.argv[1]).rglob("*.gxp"))
assert files, "no shaders there"
at, table, data = 32 + 16 * len(files), b"", b""
for name, raw in files:
    table += struct.pack("<QII", name, at + len(data), len(raw))
    data += raw + bytes(-len(raw) % 8)
(HERE / "shaders.bin").write_bytes(" ".join(made).encode().ljust(24, b"\0") + struct.pack("<II", len(files), 0) + table + data)
print(f"{len(files)} shaders, {at + len(data)} bytes")
