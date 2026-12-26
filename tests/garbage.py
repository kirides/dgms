#!/usr/bin/env python3
"""Shows how much garbage Lua makes for a picture of some screens, and which lines make it (tests/garbage.lua).

    python tests/garbage.py [--library FOLDER --games dwds,dawn] [--themes classic,cyber] [--love LOVE] [--short]

Without --library it plays the demo; that is a LÖVE save folder with library/. The lines are bytes for a picture. The JIT
compiler is off, as on phones and the Vita. Each game runs in a copy with a save folder of its own, as in tests/fuzz.py.
"""
import argparse, os
from concurrent.futures import ThreadPoolExecutor
import fuzz, shots


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--folder", default=os.path.dirname(shots.HERE))
    p.add_argument("--love", default="love")
    p.add_argument("--library")
    p.add_argument("--games", default="dwds,dawn,dusk,lostevo")
    p.add_argument("--themes", default="classic")
    p.add_argument("--battle", default="modern")
    p.add_argument("--size", default="960x540", help="of the window")
    p.add_argument("--short", action="store_true", help="only the sum of each screen")
    p.add_argument("--limit", type=int, default=900)
    options = p.parse_args()

    def run(job):
        game, theme = job
        settings = {"theme": theme, "battle": options.battle, "language": "en", "farm": True}
        start = [f"--game={game}", "--fresh", "--quick"] if options.library else ["--demo", "--quick"]
        return fuzz.play(options, 1, (settings, start + [f"--size={options.size}"], "seed=1,garbage=1"))[1]

    games = options.games.split(",") if options.library else ["demo"]
    jobs = [(game, theme) for game in games for theme in options.themes.split(",")]
    with ThreadPoolExecutor(4) as pool:
        for (game, theme), lines in zip(jobs, pool.map(run, jobs)):
            print(f"\n{game}, {theme}")
            for l in lines:
                if l.startswith("error") or l.startswith("garbage") and not (options.short and l.startswith("garbage  ")):
                    print("  " + l.replace("garbage ", ""))


if __name__ == "__main__":
    main()
