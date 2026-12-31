#!/usr/bin/env python3
"""What a long session costs: the same player fights and walks at normal speed and at 20 times as fast. See efficiency.lua for what it says.

    python native/tests/efficiency.py PROGRAM [--love LOVE] [--hidden SCRIPT] [--game dawn --library FOLDER] [--with="--no-graphics"] [--measure "long=40000"]

--with: more switches for the native engine, or "love" for LÖVE. --no-graphics leaves out the driver, so that only the engine and Lua count.
On a device without Python: put efficiency.lua behind main.lua as speed.py does, and set EFFICIENCY.
"""
import argparse, os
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
p.add_argument("--with", dest="switches", default="")
p.add_argument("--measure", default="", help="options for efficiency.lua, such as frames=1500,jit=off")
o = p.parse_args()
o.seed = o.presses = 1
os.environ["EFFICIENCY"] = o.measure
print("\n".join(run(o, None if o.switches == "love" else o.switches.split(), "efficiency", list)))
