#!/usr/bin/env python3
"""How long the frames of the same game take in LÖVE and in the native engine, and how much memory each needs.

    python native/tests/speed.py PROGRAM [--love LOVE] [--hidden SCRIPT] [--game dawn --library FOLDER] [--seed N] [--presses N] [--size WxH]

One run after the other, never two at once. The player of tests/steady.lua presses the same buttons in all, so all show the same scenes.
"""
import argparse, collections, os, shutil, subprocess, sys, tempfile
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tests"))
import shots


def run(o, switches, script="speed", read=None):
    home = tempfile.mkdtemp(prefix="speed-")
    code, save = shots.own_copy(ROOT, home)
    native = switches is not None
    if native:
        save = os.path.join(home, "save")
    shutil.copy(os.path.join(ROOT, "native", "tests", script + ".lua"), code)
    with open(os.path.join(code, "main.lua"), encoding="utf-8") as f:
        text = f.read()
    with open(os.path.join(code, "main.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("SPEED_CLOCK = love.timer.getTime\n" + text + f'\nrequire("{script}")\n')
    os.makedirs(save)
    open(os.path.join(save, "throwaway"), "w").close()
    with open(os.path.join(save, "settings.lua"), "w") as f:
        f.write('return { theme = "%s", language = "en", battle = "modern"%s }\n' % (o.theme, ", " + o.set if o.set else ""))
    if o.game:
        shutil.copytree(os.path.join(o.library, "library"), os.path.join(save, "library"))
    if o.mods:
        shutil.copytree(o.mods, os.path.join(save, "mods"))
    log = os.path.join(home, "log.txt")
    command = [o.program, f"--game-folder={code}", f"--save-folder={save}", "--no-libraries"] + switches if native else [o.love, code]
    command += [f"--game={o.game}" if o.game else "--demo", f"--steady=seed={o.seed},presses={o.presses},every=100000", "--quick", f"--size={o.size}"]
    if script != "speed":
        command = [c for c in command if not c.startswith("--steady")]
    if o.hidden:
        command = [sys.executable, o.hidden, log] + command
    env = dict(os.environ, ALSOFT_DRIVERS="null", SDL_AUDIODRIVER="dummy", SDL_AUDIO_DRIVER="dummy", XDG_DATA_HOME=home)
    said = subprocess.run(command, env=env, capture_output=True, text=True, timeout=170)
    try:
        with open(os.path.join(save, script + ".txt")) as f:
            lines = f.read().split("\n")
    except OSError:
        sys.exit("no times: " + (said.stdout + said.stderr)[-800:] + (open(log, errors="replace").read()[-800:] if os.path.exists(log) else ""))
    if not native:
        shots.forget(home, save)
    shutil.rmtree(home, ignore_errors=True)
    if read:
        return read(lines)
    scenes = collections.defaultdict(list)
    for l in lines[1:]:
        name, *t = l.split(" ")
        scenes[name].append([float(x) for x in t])
    return [float(x) for x in lines[0].split(" ")[1:]], {k: np.array(v) for k, v in scenes.items()}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("program")
    p.add_argument("--love", default="love")
    p.add_argument("--hidden")
    p.add_argument("--game")
    p.add_argument("--library")
    p.add_argument("--mods", help="as for pictures.py")
    p.add_argument("--set", help="as for pictures.py")
    p.add_argument("--theme", default="classic")
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--presses", type=int, default=400)
    p.add_argument("--size", default="1280x720")
    p.add_argument("--also", action="store_true", help="the native engine with the rules in Lua and with OpenGL ES, too")
    o = p.parse_args()
    kinds = [("LÖVE", None), ("native", [])] + ([("native, rules in Lua", ["--lua-rules"]), ("native, OpenGL ES", ["--gles"])] if o.also else [])
    print("ms of a frame: update / draw / present, then all three: mean, median, 99 of 100, longest")
    for name, switches in kinds:
        memory, scenes = run(o, switches)
        print(f"{name}: Lua {memory[0]:.1f} MB, state in C++ {memory[1]:.1f} MB, program {memory[2]:.0f} MB (private {memory[3]:.0f})")
        scenes["all"] = np.concatenate(list(scenes.values()))
        for s, t in sorted(scenes.items(), key=lambda x: -len(x[1])):
            whole = t.sum(axis=1)
            if len(t) >= 100:
                print(f"  {s:10} {len(t):5} frames  {t[:, 0].mean():.3f} / {t[:, 1].mean():.3f} / {t[:, 2].mean():.3f}   {whole.mean():.3f}  {np.median(whole):.3f}  {np.percentile(whole, 99):.2f}  {whole.max():.1f}")


sys.stdout.reconfigure(encoding="utf-8")
if __name__ == "__main__":
    main()
