#!/usr/bin/env python3
"""Shows how far the pictures of the native engine are from those of LÖVE.

    python native/tests/pictures.py PROGRAM [--love LOVE] [--gles] [--only WORD] [--presses N] [--jobs N] [--hidden SCRIPT] [--known FOLDER] [--out FOLDER]

The same player as in tests/shots.py presses the same buttons in both. A picture counts as equal when no px is further off than --near (of 255)
in more than --few px of ten thousand: letters and the soft edges of lines are rounded in other places. Needs numpy and Pillow.
--hidden: a script that runs a program out of sight, called as SCRIPT LOG PROGRAM ... --known keeps the pictures of LÖVE, which are then drawn once.
"""
import argparse, os, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tests"))
import shots


def play(o, name, native):
    """The noted lines, and a folder with the pictures"""
    settings, args, seed = shots.cases()[name]
    home = tempfile.mkdtemp(prefix="pictures-")
    code, save = shots.own_copy(ROOT, home)
    if native:
        save = os.path.join(home, "save")
    env = dict(os.environ, ALSOFT_DRIVERS="null", SDL_AUDIODRIVER="dummy", SDL_AUDIO_DRIVER="dummy", XDG_DATA_HOME=home)
    os.makedirs(save)
    open(os.path.join(save, "throwaway"), "w").close()
    with open(os.path.join(save, "settings.lua"), "w") as f:
        f.write("return { %s }\n" % (", ".join(f"{k} = {shots.lua(v)}" for k, v in settings.items()) + (", " + o.set if o.set else "")))
    if o.game:
        shutil.copytree(os.path.join(o.library, "library"), os.path.join(save, "library"))
    if o.mods:
        shutil.copytree(o.mods, os.path.join(save, "mods"))
    keep = ";".join(map(str, range(1, o.presses + 1)))
    log = os.path.join(home, "log.txt")
    command = ([o.program, f"--game-folder={code}", f"--save-folder={save}", "--no-libraries"] + (["--gles"] if o.gles else [])) if native else [o.love, code]
    command += [f"--game={o.game}" if o.game else "--demo", f"--steady=seed={seed},presses={o.presses},every=2,keep={keep}"] + args
    if o.hidden:
        command = [sys.executable, o.hidden, log] + command
    said = ""
    try:
        done = subprocess.run(command, env=env, capture_output=True, text=True, timeout=o.limit)
        said = done.stdout + done.stderr
    except subprocess.TimeoutExpired:
        said = f"still running after {o.limit} s"
    if os.path.exists(log):
        said += open(log, encoding="utf-8", errors="replace").read()
    to = os.path.join(o.out if native else o.known, name)
    shutil.rmtree(to, ignore_errors=True)
    os.makedirs(to)
    for f in os.listdir(save):
        if f == "steady.txt" or f.startswith("shot-"):
            shutil.move(os.path.join(save, f), to)
    if not os.path.exists(os.path.join(to, "steady.txt")):
        with open(os.path.join(to, "steady.txt"), "w", encoding="utf-8") as f:
            f.write("no pictures: " + said[-1500:].replace("\n", " | ") + "\n")
    if not native:
        shots.forget(home, save)
    shutil.rmtree(home, ignore_errors=True)


def lines_of(folder):
    with open(os.path.join(folder, "steady.txt"), encoding="utf-8", errors="replace") as f:
        return f.read().split("\n")[:-1]


def compare(o, name):
    ours, theirs = os.path.join(o.out, name), os.path.join(o.known, name)
    with ThreadPoolExecutor(2) as pool:
        if not os.path.exists(os.path.join(theirs, "steady.txt")):
            pool.submit(play, o, name, False)
        pool.submit(play, o, name, True)
    a, b = lines_of(theirs), lines_of(ours)
    equal, close, far = 0, 0, []
    for i in range(max(len(a), len(b))):
        x, y = a[i].split(" ") if i < len(a) else ["-"], b[i].split(" ") if i < len(b) else ["-"]
        if x[0][:1] not in "0123456789" or y[0][:1] not in "0123456789" or x[-1] != y[-1]:
            far.append((1e4, i + 1, f"LÖVE: {' '.join(x)[:300]} / here: {' '.join(y)[:600]}"))
            break
        if x == y:
            equal += 1
            continue
        p, q = (np.asarray(Image.open(os.path.join(d, f"shot-{i + 1}.png")).convert("RGB")).astype(int) for d in (theirs, ours))
        off = 1e4 if p.shape != q.shape else (np.abs(p - q).max(axis=2) > o.near).mean() * 1e4
        if off <= o.few:
            close += 1
        else:
            far.append((off, i + 1, y[-1]))
    return name, equal, close, far


sys.stdout.reconfigure(encoding="utf-8")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("program")
    p.add_argument("--love", default="love")
    p.add_argument("--gles", action="store_true")
    p.add_argument("--hidden")
    p.add_argument("--only", default="")
    p.add_argument("--presses", type=int, default=60)
    p.add_argument("--jobs", type=int, default=3)
    p.add_argument("--limit", type=int, default=100)
    p.add_argument("--near", type=int, default=24)
    p.add_argument("--few", type=float, default=5)
    p.add_argument("--game")
    p.add_argument("--library")
    p.add_argument("--mods", help="a folder with mods, for example the areas in 3D")
    p.add_argument("--set", help='more settings, as Lua: lands = "medium", mods = { world_ds = true }')
    p.add_argument("--known", default=os.path.join(tempfile.gettempdir(), "pictures-love"))
    p.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "pictures-native"))
    o = p.parse_args()
    equal = close = bad = 0
    names = [n for n in shots.cases() if o.only in n]
    with ThreadPoolExecutor(o.jobs) as pool:
        for name, e, c, far in pool.map(lambda n: compare(o, n), names):
            equal, close, bad = equal + e, close + c, bad + len(far)
            if far:
                worst = max(far)
                print(f"{name}: {e} the same, {c} close, {len(far)} not; first {far[0][1]} {far[0][2]} ({far[0][0]:.0f})" + (f", worst {worst[1]} {worst[2]} ({worst[0]:.0f} of 10000 px)" if worst != far[0] else ""), flush=True)
    print(f"{len(names)} runs: {equal} pictures the same to the last bit, {close} close, {bad} not")
    sys.exit(bool(bad))


if __name__ == "__main__":
    main()
