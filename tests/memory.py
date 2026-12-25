#!/usr/bin/env python3
"""Shows whether the memory grows while the game does the same things again and again (tests/memory.lua).

    python tests/memory.py --library FOLDER [--games dwds,dawn] [--love LOVE] [--theme classic]

FOLDER is a LÖVE save folder with library/. Prints MB of Lua (before collecting), of textures (at most) and of the whole program.
Each game runs in a copy with a save folder of its own, as in tests/fuzz.py.
"""
import argparse, os
from concurrent.futures import ThreadPoolExecutor
import fuzz, shots


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--folder", default=os.path.dirname(shots.HERE))
    p.add_argument("--love", default="love")
    p.add_argument("--library", required=True)
    p.add_argument("--games", default="dwds,dawn,dusk,lostevo")
    p.add_argument("--theme", default="classic", choices=shots.THEMES)
    p.add_argument("--battle", default="modern")
    p.add_argument("--parts", default="1,2,3", help="1: the same again and again, 2: everything once, then the game again, 3: the UI in every theme")
    p.add_argument("--size", default="960x540", help="of the window")
    p.add_argument("--limit", type=int, default=900)
    options = p.parse_args()

    def tour(job):
        game, part = job
        settings = {"theme": options.theme, "battle": options.battle, "language": "en"}
        return fuzz.play(options, 1, (settings, [f"--game={game}", "--fresh", "--quick", f"--size={options.size}"], f"seed=1,tour={part}"))[1]

    jobs = [(game, part) for game in options.games.split(",") for part in options.parts.split(",")]
    with ThreadPoolExecutor(4) as pool:
        for (game, part), lines in zip(jobs, pool.map(tour, jobs)):
            print(f"\n{game}, " + {"1": "the same again and again", "2": "everything once", "3": "the UI in every theme"}[part])
            for l in lines:
                if l.startswith(("memory", "error")):
                    print("  " + l.replace("memory ", "").replace(" | ", "\n    "))


if __name__ == "__main__":
    main()
