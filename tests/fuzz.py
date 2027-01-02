#!/usr/bin/env python3
"""Lets players without any sense loose on the game and tells what broke.

    python tests/fuzz.py [--runs N] [--events N] [--jobs N] [--seed N] [--love LOVE] [--games dwds,dawn --library FOLDER]

Each run is a game of its own with another seed (tests/fuzz.lua): another theme, language, window, with fingers or without, started in the
launcher, on the map or in a battle. Without --library it plays the demo; that is a LÖVE save folder with library/ and perhaps saves in it.
Faults are told once with the seeds that lead there; --seed N --runs 1 plays one of them again and prints its last steps.
Every run has a copy of the game with a save folder of its own, dwds-shots-..., as in tests/shots.py, and both are deleted. On Linux
without a screen it needs xvfb-run. The files the game reads are fuzzed by tests/fuzz_files.lua.
"""
import argparse, glob, os, random, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
import shots

SIZES = ["960x540", "640x480", "720x720", "857x362", "480x270"]


def case(options, seed):
    """settings, switches and options of the player"""
    r = random.Random(seed)
    settings = {
        "theme": r.choice(shots.THEMES), "font": r.choice(["modern", "classic"]),
        "battle": r.choice(["modern", "classic", "horizontal"]), "language": r.choice(["en", "de"]),
        "names": r.choice(["language", "official"]), "farm": r.random() < 0.7, "partyCards": r.random() < 0.3, "grouped": r.random() < 0.7,
        "transparent": r.random() < 0.5, "direct": r.random() < 0.3,
    }
    game = r.choice(options.games.split(",")) if options.games else None
    args = [f"--size={r.choice(SIZES)}"] + r.choice([[], ["--touch"]])
    if game:
        args += [f"--game={game}"] + ([] if options.broken else r.choice([[], ["--fresh"], ["--fresh", "--quick"], ["--fresh", "--quick"]]))
    else:
        args += r.choice([[], ["--demo"], ["--demo", "--battle"], ["--demo", "--quick"]])
    how = f"seed={seed},events={options.events}" + (",jump=1" if r.random() < 0.7 else "") + (",rest=1" if r.random() < 0.3 else "") + (",broken=1" if options.broken else "")
    return settings, args, how


def play(options, seed, what=None):
    """The lines of fuzz.txt, and what was printed"""
    settings, args, how = what or case(options, seed)
    home = tempfile.mkdtemp(prefix="fuzz-")
    code, save = shots.own_copy(options.folder, home)
    os.makedirs(save)                                                    # fails when it is there already
    try:
        open(os.path.join(save, "throwaway"), "w").close()                # without it tests/fuzz.lua does not play
        with open(os.path.join(save, "settings.lua"), "w") as f:
            f.write("return { %s }\n" % ", ".join(f"{k} = {shots.lua(v)}" for k, v in settings.items()))
        if options.library:
            def place(a, b):
                try:
                    os.link(a, b)                                         # a ROM for each run would fill the disk
                except OSError:
                    shutil.copy(a, b)
            shutil.copytree(os.path.join(options.library, "library"), os.path.join(save, "library"), copy_function=place)
            for f in glob.glob(os.path.join(options.library, "save-*.lua")):
                shutil.copy(f, save)
        env = dict(os.environ, LP_NUM_THREADS="1", ALSOFT_DRIVERS="null", SDL_AUDIODRIVER="dummy", XDG_DATA_HOME=home)
        command = [options.love, code, f"--fuzz={how}"] + args
        if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
            command = ["xvfb-run", "-a", "-s", "-screen 0 1400x1000x24"] + command
        said, late = "", False
        try:
            done = subprocess.run(command, env=env, capture_output=True, text=True, errors="replace", timeout=options.limit)
            said = done.stdout + done.stderr
        except subprocess.TimeoutExpired:
            late = True
        path = os.path.join(save, "fuzz.txt")
        lines = open(path, encoding="utf-8", errors="replace").read().split("\n")[:-1] if os.path.exists(path) else []
        if late:
            lines.append(f"error hangs or is far too slow: {options.limit} s | after {len(lines)} steps")
        elif not lines or not (lines[-1].startswith("done") or any(l.startswith("error") for l in lines)):
            lines.append("error ended without a word | " + said[-800:].replace("\n", " | "))
        log = os.path.join(save, "log.txt")
        said = open(log, encoding="utf-8", errors="replace").read() if os.path.exists(log) else ""
        warned = [l for l in said.split("\n") if " WARN " in l]
        seen = {m.split(" > ")[-1] for m in re.findall(r"info scene: (.*)", said)} | {"place " + m for m in re.findall(r"info place: (\d+)", said)}
        return args, lines, warned, seen
    finally:
        shots.forget(home, save)


def name_of(error):
    """The same fault has the same name: the message, and the first places in the game"""
    parts = [p.strip() for p in error.split(" | ")]
    places = [m.group(1) for p in parts[1:] for m in [re.match(r"((?:src|data|main)[^ ]*:\d+):", p)] if m]
    text = re.sub(r"0x[0-9a-f]+", "0x", parts[0])
    return text + "  <- " + " <- ".join(places[1:4])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--folder", default=os.path.dirname(shots.HERE))
    p.add_argument("--love", default="love")
    p.add_argument("--runs", type=int, default=20)
    p.add_argument("--events", type=int, default=1500)
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--jobs", type=int, default=2)
    p.add_argument("--games", default="")
    p.add_argument("--library")
    p.add_argument("--broken", action="store_true", help="begin with broken copies of the saves in --library")
    p.add_argument("--limit", type=int, default=600, help="seconds after which a run counts as hanging")
    p.add_argument("--warnings", action="store_true", help="also tell what the game wrote into its log as a warning")
    p.add_argument("--minutes", type=float, default=0, help="begin no new run after this time")
    options = p.parse_args()
    end = time.monotonic() + options.minutes * 60 if options.minutes else float("inf")
    if (options.games or options.broken) and not options.library:
        sys.exit("--games and --broken need --library")
    found, warnings, steps, most, runs, scenes = {}, {}, 0, 0, 0, {}
    seeds = range(options.seed, options.seed + options.runs)
    with ThreadPoolExecutor(options.jobs) as pool:
        for seed, (args, lines, warned, seen) in zip(seeds, pool.map(lambda s: play(options, s) if time.monotonic() < end else ([], [], [], set()), seeds)):
            runs += bool(lines)
            for x in seen:
                scenes[x] = scenes.get(x, 0) + 1
            steps += len(lines)
            for l in lines:
                if l.startswith("error"):
                    if name_of(l) not in found:
                        print(f"seed {seed}: {name_of(l)}", flush=True)
                    found.setdefault(name_of(l), []).append((seed, args, l, lines))
                if l.startswith("done"):
                    most = max(most, int(l.split()[1]))
            for w in warned:
                warnings.setdefault(w.split(" WARN ", 1)[1][:200], []).append(seed)
    for name, all_ in sorted(found.items(), key=lambda f: -len(f[1])):
        seed, args, error, lines = all_[0]
        print(f"\n{len(all_)}x {name}\n   seeds {[a[0] for a in all_][:12]}  {' '.join(args)}")
        for part in error.split(" | ")[1:12]:
            print("      " + part)
        if options.runs == 1 or "without a word" in error:
            print("   last steps:\n      " + "\n      ".join(lines[-30:]))
    if options.warnings:
        for w, s in sorted(warnings.items(), key=lambda x: -len(x[1])):
            print(f"warning in {len(s)} runs, first seed {s[0]}: {w}")
    places = [x for x in scenes if x.startswith("place ")]
    print("\nruns that came to: " + ", ".join(f"{x} {n}" for x, n in sorted(scenes.items(), key=lambda x: -x[1]) if x not in places)
          + f"; {len(places)} places")
    print(f"{runs} runs, {steps} steps, {len(found)} different faults, at most {most} MB of Lua memory")
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()
