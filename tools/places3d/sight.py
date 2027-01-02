# sight.py ROM PACK [WHAT...]: works out which pieces of an area can be seen from where, so that the game leaves out what walls hide
#   python tools/places3d/sight.py world.nds world_ds junk-factory chrome-mine    WHAT: areas or numbers of places, otherwise all of them
# In place, after lods.py and before package.py: sight_<place>.bin in the folder of the area, and sight = { ... } in its area.lua
# (see Land.open). It pays where many walls are near, as in Junk Factory; in the open little is hidden, and there is nothing to gain.
# It runs the game itself, hidden and without sound, several at once (--jobs), and keeps the graphics chip busy for that time. Needs LÖVE 12.
#   --count     only says how many points there are to look from
#   --middles   looks from twice as many points
import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
REPOSITORY = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPOSITORY, "tests"))
import hidden
import play


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def areas(pack):
    """name of the folder -> its places"""
    found = {}
    for path in sorted(glob.glob(os.path.join(pack, "*", "area.lua"))):
        text = read(path)
        places = re.search(r"\n  places = \{(.*?)\n  \},", text, re.S)
        if places and "\n  finest = {" in text:
            found[os.path.basename(os.path.dirname(path))] = [int(n) for n in re.findall(r"\n    \[(\d+)\] = ", places[1])]
    return found


def put(folder, made):
    """made: place -> its entry. What area.lua says about other places stays."""
    path = os.path.join(folder, "area.lua")
    text = read(path)
    old = re.search(r"\n  sight = \{\n(.*?)\n  \},", text, re.S)
    entries = {int(n): entry for n, entry in re.findall(r"    \[(\d+)\] = (\{.*\}),", old[1])} if old else {}
    entries.update(made)
    lines = "".join(f"    [{n}] = {entry},\n" for n, entry in sorted(entries.items()))
    if old:
        text = text[: old.start()] + text[old.end() :]
    text = text.replace("\n  walls = ", f"\n  sight = {{\n{lines}  }},\n  walls = ", 1)
    assert "\n  sight = {" in text, path
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("rom")
    p.add_argument("pack")
    p.add_argument("what", nargs="*")
    p.add_argument("--jobs", type=int, default=4)
    p.add_argument("--count", action="store_true")
    p.add_argument("--middles", action="store_true")
    p.add_argument("--love", default=play.love())
    o = p.parse_args()
    pack, known = os.path.abspath(o.pack), areas(o.pack)
    home = {n: a for a, places in known.items() for n in places}
    places = []
    for w in o.what or known:
        if w not in known and not (w.isdigit() and int(w) in home):
            sys.exit(f"{w}: no area or place of this pack with levels of detail (lods.py)")
        places += known.get(w) or [int(w)]
    start, switches = time.time(), ["middles"] * o.middles + ["count"] * o.count

    def run(place):
        name = f"dgms-sight-{uuid.uuid4().hex[:8]}"
        saves = os.path.join(os.environ["APPDATA"], "LOVE", name) if os.name == "nt" else os.path.join(temp, name)
        env = dict(os.environ, SIGHT_SAVES=name, XDG_DATA_HOME=temp)
        command = [o.love, os.path.join(HERE, "sight"), REPOSITORY, os.path.abspath(o.rom), pack, temp, str(place)] + switches
        try:
            done = hidden.run(command, env, 600)
            said, fine = (done.stdout or "") + (done.stderr or ""), done.returncode == 0
        except subprocess.TimeoutExpired:
            said, fine = f"place {place}: not done after ten minutes", False
        finally:
            shutil.rmtree(saves, ignore_errors=True)
        print(said.strip(), flush=True)
        return fine

    with tempfile.TemporaryDirectory() as temp:
        with ThreadPoolExecutor(o.jobs) as pool:
            fine = list(pool.map(run, places))
        made = {}
        for n in places:
            entry = os.path.join(temp, f"sight_{n}.lua")
            if os.path.exists(entry):
                made.setdefault(home[n], {})[n] = read(entry)
                shutil.copy(os.path.join(temp, f"sight_{n}.bin"), os.path.join(pack, home[n]))
        for area, entries in made.items():
            put(os.path.join(pack, area), entries)
    print(f"{sum(fine)} of {len(places)} places in {time.time() - start:.0f} s")
    sys.exit(not all(fine))


if __name__ == "__main__":
    main()
