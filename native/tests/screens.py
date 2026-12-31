#!/usr/bin/env python3
"""How long a frame of each screen takes in LÖVE and in the native engine, how often it reads the state in C++, and which lines read most.

    python native/tests/screens.py PROGRAM [--love LOVE] [--hidden SCRIPT] [--game dawn --library FOLDER] [--lines] [--only native]

The team and the farms are full. Times are the middle one of 400 frames, for screens that stand still.
"""
import argparse
from speed import run

p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("program")
p.add_argument("--love", default="love")
p.add_argument("--hidden")
p.add_argument("--game")
p.add_argument("--library")
p.add_argument("--mods")
p.add_argument("--set")
p.add_argument("--theme", default="classic")
p.add_argument("--size", default="1280x720")
p.add_argument("--lines", action="store_true", help="which lines read the state how often in a frame")
p.add_argument("--only", help="love, native or lua: only that one")
o = p.parse_args()
o.seed = o.presses = 1
print("ms of a frame: update / draw / present = all, reads of the state, KB of garbage")
for name, switches in (("love", None), ("native", []), ("lua", ["--lua-rules"])):
    if o.only and o.only != name:
        continue
    print({"love": "LÖVE", "lua": "native, state and rules in Lua"}.get(name, name))
    for line in run(o, switches, "screens", list):
        kind, _, rest = line.partition(" ")
        if kind == "screen":
            s, u, d, pr, reads, kb = rest.split()
            print(f"  {s:8} {u} / {d} / {pr} = {float(u) + float(d) + float(pr):6.3f}  {reads:>6} {kb:>7}")
        elif kind == "line":
            if o.lines:
                print("      " + rest.split(" ", 1)[1])
        else:
            print("  " + line)
