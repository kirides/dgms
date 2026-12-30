# The 3D files of several areas, and only of the parts that have changed:
#   python batch.py --blender blender.exe --blends FOLDER --configs FOLDER --out FOLDER [--draft] [--jobs 5] [area ...]
# Every config FOLDER/<area>.json says with "file" which Blender file it is for. For each area one run looks at the whole of
# it (export.py --plan). Then the parts whose fingerprint is another one than last time are made, the largest first, several
# in one run, and as many runs at a time as there is memory for. What broke off is tried again, then part for part.
# --draft: only the level high, with less light: to look at it. --only low,lowest: after a change that only matters to these.
import argparse
import ctypes
import json
import os
import subprocess
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LEVELS = ("high", "medium", "low", "lowest")
p = argparse.ArgumentParser()
p.add_argument("--blender", default="blender"); p.add_argument("--blends", required=True); p.add_argument("--configs", required=True)
p.add_argument("--out", required=True); p.add_argument("--draft", action="store_true"); p.add_argument("--jobs", type=int, default=5)
p.add_argument("--only", help="low,lowest: the others stay as they are in --out"); p.add_argument("--samples", type=int); p.add_argument("--dry", action="store_true", help="only say what would be made"); p.add_argument("areas", nargs="*")
a = p.parse_args()
levels = LEVELS[:1] if a.draft else tuple(a.only.split(",")) if a.only else LEVELS
samples = a.samples or (8 if a.draft else 24)
began = time.time()
lock = threading.Lock()


def say(text):
    with lock: print(f"{time.time() - began:5.0f} s  {text}", flush=True)


def spare():  # GB that can still be reserved: where this ends, Blender breaks off in the middle
    if os.name != "nt": return os.sysconf("SC_AVPHYS_PAGES") * os.sysconf("SC_PAGE_SIZE") / 2 ** 30
    class M(ctypes.Structure): _fields_ = [("n", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(k, ctypes.c_ulonglong) for k in ("pt", "pa", "ct", "ca", "vt", "va", "x")]
    m = M(); m.n = ctypes.sizeof(m); ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m)); return m.ca / 2 ** 30


def config(area): return os.path.join(a.configs, area + ".json")
def folder(area): return os.path.join(a.out, area)
def read(path):
    try: return json.load(open(path))
    except (OSError, ValueError): return None


# A run says that it has got its memory once it has worked for a while: until then it is counted as if it had none yet
held, HOLD = {}, 45
def room(need):
    while True:
        with lock:
            now = time.time(); taken = sum(n for n, t in held.values() if now - t < HOLD)
            if spare() - taken > need + 3 or not held and spare() > need: held[threading.get_ident()] = need, now; return
        time.sleep(2)


def run(area, name, more, need):
    os.makedirs(folder(area), exist_ok=True); log = os.path.join(folder(area), f"log_{name}.txt"); blend = os.path.join(a.blends, read(config(area))["file"] + ".blend")
    room(need); at = time.time()
    try:
        flags = dict(creationflags=0x4000) if os.name == "nt" else {}  # not in the way of who works at the PC
        with open(log, "w") as f:
            subprocess.run([a.blender, "-b", blend, "-P", os.path.join(HERE, "export.py"), "--", config(area), folder(area), "--times", *more], stdout=f, stderr=subprocess.STDOUT, **flags)
    finally:
        with lock: held.pop(threading.get_ident(), None)
    text = open(log, errors="replace").read(); ok = "\nDONE" in text
    why = "" if ok else " BROKE OFF: " + ([l for l in text.splitlines() if "Error" in l or "returns null" in l or "corners, 65535" in l] or ["?"])[-1][:150]
    say(f"{area} {name}: {time.time() - at:.0f} s{why}"); return ok


def stamp(area):  # what a plan is made from
    f = os.path.join(a.blends, read(config(area))["file"] + ".blend"); s = os.stat(f)
    return [s.st_size, s.st_mtime_ns, open(config(area)).read(), open(os.path.join(HERE, "export.py")).read()]


def all_at_once(work, things, n):
    things = list(things); bad = []
    def next_():
        while True:
            with lock:
                if not things: return
                t = things.pop(0)
            if not work(t):
                with lock: bad.append(t)
    threads = [threading.Thread(target=next_) for _ in range(min(n, len(things)))]
    for t in threads: t.start()
    for t in threads: t.join()
    return bad


def planned(area):
    now, path = stamp(area), os.path.join(folder(area), "stamp.json")
    if read(path) == now and read(os.path.join(folder(area), "plan.json")): return True
    if not (run(area, "plan", ["--plan"], 5) or run(area, "plan", ["--plan"], 8)): return False
    json.dump(now, open(path, "w")); return True


def shared(area):  # the texture of what shares a mesh
    key = read(os.path.join(folder(area), "plan.json"))["shared_key"]; only = ",".join(levels)
    if not key or read(os.path.join(folder(area), "shared.json")) == [key, only]: return True
    more = ["--shared", "--only", only] + (["--draft"] if a.draft else [])
    return run(area, "shared", more, 5) or run(area, "shared", more, 8)


def left(area):
    out = []
    for i, part in enumerate(read(os.path.join(folder(area), "plan.json"))["parts"], 1):
        have = read(os.path.join(folder(area), f"part_{i}.json")) or {}
        there = all(have.get(l) == [part["key"], a.draft, samples] and os.path.exists(os.path.join(folder(area), f"{l}_{i}.bin")) for l in levels)
        if not there: out.append((i, part))
    return out


def cost(part):
    if part["kind"] == "shared": return 16 + part["near"] / 40000
    return (12 if part["faces"] < 1000 else 45) + part["faces"] / 3000 + part["near"] / 40000  # seconds, about
def chunks(area, parts):
    out = []
    for i, part in sorted(parts, key=lambda x: -cost(x[1])):
        c = cost(part)
        fits = next((o for o in out if o[1] + c < 130 and o[4] == part["kind"]), None)
        if fits: fits[1] += c; fits[2].append(i); fits[3] = max(fits[3], part["near"])
        else: out.append([area, c, [i], part["near"], part["kind"]])
    return out


def make(job):
    area, _, parts, near, _ = job; more = ["--samples", str(samples), "--only", ",".join(levels)] + (["--draft"] if a.draft else [])
    need = 4.5 + near / 400000; name = "parts_" + "_".join(map(str, parts[:6])) + ("_and_more" if len(parts) > 6 else "")
    if run(area, name, ["--parts", ",".join(map(str, parts))] + more, need): return True
    rest = {i for i, _ in left(area)}
    return all([run(area, f"parts_{i}", ["--parts", str(i)] + more, need + 3) for i in parts if i in rest])


def finished(area):  # area.lua
    head = os.path.join(folder(area), "head.txt"); n = len(read(os.path.join(folder(area), "plan.json"))["parts"]); text = "return {\n" + open(head).read()
    for l in levels if a.draft else LEVELS:
        rows = [open(os.path.join(folder(area), f"{l}_{i + 1}.txt")).read() for i in range(n)]
        text += f"  {l} = {{\n" + "".join(f"    {r},\n" for r in rows) + "  },\n"
    open(os.path.join(folder(area), "area.lua"), "w").write(text + "}\n")


areas = a.areas or sorted(f[:-5] for f in os.listdir(a.configs) if f.endswith(".json"))
size = {x: os.path.getsize(os.path.join(a.blends, read(config(x))["file"] + ".blend")) for x in areas}
bad = set(all_at_once(planned, sorted(areas, key=lambda x: -size[x]), a.jobs)); areas = [x for x in areas if x not in bad]
work = {x: left(x) for x in areas}; jobs = sorted((c for x in areas for c in chunks(x, work[x])), key=lambda c: -c[1])
say(f"{sum(map(len, work.values()))} of {sum(len(read(os.path.join(folder(x), 'plan.json'))['parts']) for x in areas)} parts to make, in {len(jobs)} runs, the longest about {jobs[0][1] if jobs else 0:.0f} s")
if not a.dry:
    bad |= set(all_at_once(shared, [x for x in areas if work[x]], a.jobs))
    all_at_once(make, [j for j in jobs if j[0] not in bad], a.jobs)
    for x in areas:
        rest = left(x)
        if rest: bad.add(x); say(f"{x}: missing {[i for i, _ in rest]}")
        else: finished(x)
say(f"done, {len(areas) - len(bad & set(areas))} areas complete" + (f", NOT: {sorted(bad)}" if bad else ""))
