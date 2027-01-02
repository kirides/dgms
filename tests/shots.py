#!/usr/bin/env python3
"""Shows whether two versions of the code draw the same pictures.

    python tests/shots.py OLD NEW [--love LOVE] [--jobs N] [--only WORD] [--known FILE] [--game dawn --library FOLDER] [--out FOLDER]

OLD and NEW are two folders with the game (git worktree add ../old main). In each, a player that presses buttons at random (tests/steady.lua)
plays the demo in every theme, window shape, language and battle screen. Where a picture differs, both versions of it are written to --out.
--game plays an imported game instead of the demo; --library is then a LÖVE save folder that holds its library/.
Every run plays a copy of the game with a save folder of its own, dwds-shots-..., and deletes both. On Linux without a screen it needs xvfb-run.
"""
import argparse, json, os, re, shutil, subprocess, sys, tempfile, uuid
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
SAVES = "dwds-shots-"  # how the save folders of these runs begin
SIZES = {"wide": "960x540", "4to3": "640x480", "square": "720x720"}
THEMES = ["classic", "cyber", "stranger"]


def cases():
    """name -> (settings, switches)"""
    out, seed = {}, 0
    for theme in THEMES:
        for shape, size in SIZES.items():
            for touch in (False, True):
                for start in ([], ["--battle"], ["--quick"]):
                    seed += 1
                    settings = {
                        "theme": theme,
                        "font": ["modern", "modern", "classic"][seed % 3],
                        "battle": ["modern", "classic", "horizontal"][seed % 3] if theme == "classic" else "modern",
                        "language": ["en", "de", "en", "fr"][seed % 4],
                        "farm": seed % 2 == 0,
                        "partyCards": seed % 5 == 0,
                    }
                    kind = start[0][2:] if start else "launcher"
                    name = "-".join([theme, shape, kind] + (["touch"] if touch else []))
                    args = [f"--size={size}"] + start + (["--touch"] if touch else [])
                    out[name] = (settings, args, seed)
    return out


def lua(value):
    return {True: "true", False: "false"}.get(value) if isinstance(value, bool) else f'"{value}"'


def own_copy(folder, home):
    """The game in `folder` with a save folder of its own, so that nothing can reach the saves of the player. Returns the copy and that folder."""
    code = os.path.join(home, "game")
    shutil.copytree(folder, code, ignore=shutil.ignore_patterns(".git", "build", "shots", "__pycache__"))
    shutil.copy(os.path.join(HERE, "steady.lua"), os.path.join(code, "tests"))  # it checks the folder; older versions do not
    name = f"{SAVES}{uuid.uuid4().hex}"
    conf = os.path.join(code, "conf.lua")
    with open(conf, encoding="utf-8") as f:
        text, count = re.subn(r't\.identity = "[^"]*"', f't.identity = "{name}"', f.read())
    if count != 1:
        sys.exit(f"{folder}: conf.lua does not set the save folder in the usual way, so nothing is played")
    with open(conf, "w", encoding="utf-8") as f:
        f.write(text)
    if os.name == "nt":
        return code, os.path.join(os.environ["APPDATA"], "LOVE", name)  # LÖVE 12 does not look at a changed APPDATA
    return code, os.path.join(home, "love", name)


def forget(home, save):
    if os.path.basename(save).startswith(SAVES):
        shutil.rmtree(save, ignore_errors=True)
    shutil.rmtree(home, ignore_errors=True)


def play(options, folder, name, keep=()):
    """Runs one case and returns its temporary folder, its save folder and the noted lines."""
    settings, args, seed = cases()[name]
    home = tempfile.mkdtemp(prefix="shots-")
    code, save = own_copy(folder, home)
    env = dict(os.environ, ALSOFT_DRIVERS="null", SDL_AUDIODRIVER="dummy", XDG_DATA_HOME=home)
    os.makedirs(save)  # fails when it is there already
    open(os.path.join(save, "throwaway"), "w").close()  # without it tests/steady.lua does not play
    with open(os.path.join(save, "settings.lua"), "w") as f:
        f.write("return { %s }\n" % ", ".join(f"{k} = {lua(v)}" for k, v in settings.items()))
    if options.game:
        shutil.copytree(os.path.join(options.library, "library"), os.path.join(save, "library"))
    steady = f"--steady=seed={seed},presses={options.presses},every=2,keep={';'.join(map(str, keep)) or 0}"
    command = [options.love, code, f"--game={options.game}" if options.game else "--demo", steady] + args
    if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
        command = ["xvfb-run", "-a", "-s", "-screen 0 1400x1000x24"] + command
    try:
        done = subprocess.run(command, env=env, capture_output=True, text=True, timeout=options.limit)
        said = done.stdout + done.stderr
    except subprocess.TimeoutExpired:
        said = f"still running after {options.limit} s"
    log = os.path.join(save, "steady.txt")
    if not os.path.exists(log):
        return home, save, ["no pictures: " + said[-1500:]]
    with open(log) as f:
        return home, save, f.read().split("\n")[:-1]


def lines_of(options, folder, name):
    home, save, lines = play(options, folder, name)
    forget(home, save)
    return lines


def compare(options, name):
    if name not in options.known:
        options.known[name] = lines_of(options, options.old, name)
    old, new = options.known[name], lines_of(options, options.new, name)
    failed = [f"{side}: {lines[0]}" for side, lines in (("old", old), ("new", new)) if lines[0].startswith("no pictures")]
    if failed:
        return name, 0, failed
    if old == new and len(old) > 1:
        return name, len(old), [f"the same error in both: {old[-1]}"] if old[-1].startswith("error") else []
    differ = [i + 1 for i in range(max(len(old), len(new))) if i >= len(old) or i >= len(new) or old[i] != new[i]]
    for side, folder in (("old", options.old), ("new", options.new)):
        home, save, lines = play(options, folder, name, differ[:3])
        for i in differ[:3]:
            shot = os.path.join(save, f"shot-{i}.png")
            if os.path.exists(shot):
                shutil.copy(shot, os.path.join(options.out, f"{name}-{i}-{side}.png"))
        forget(home, save)
    where = [new[i - 1] if i <= len(new) else "missing" for i in differ[:3]]
    return name, len(old), [f"{len(differ)} differ, first: {'; '.join(where)}"]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("old")
    p.add_argument("new")
    p.add_argument("--love", default="love")
    p.add_argument("--jobs", type=int, default=2)
    p.add_argument("--only", default="")
    p.add_argument("--presses", type=int, default=240)
    p.add_argument("--limit", type=int, default=600, help="seconds after which a run counts as stuck")
    p.add_argument("--game")
    p.add_argument("--library")
    p.add_argument("--known", dest="file", help="keeps the checksums of OLD in this file, so that it is played only once")
    p.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "shots"))
    options = p.parse_args()
    os.makedirs(options.out, exist_ok=True)
    options.known = {}
    if options.file and os.path.exists(options.file):
        with open(options.file) as f:
            options.known = json.load(f)
    names = [n for n in cases() if options.only in n]
    bad = pictures = 0
    with ThreadPoolExecutor(options.jobs) as pool:
        for name, count, faults in pool.map(lambda n: compare(options, n), names):
            pictures += count
            bad += bool(faults)
            for fault in faults:
                print(f"{name}: {fault}", flush=True)
    if options.file:
        with open(options.file, "w") as f:
            json.dump(options.known, f)
    print(f"{len(names)} runs, {pictures} pictures, {bad} runs with differences" + (f", see {options.out}" if bad else ""))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
