#!/usr/bin/env python3
"""Runs all unit tests, tests/test_*.lua, several at once, and shows the end of what each failing one says.

    python tests/all.py [WORD] [--luajit LUAJIT]          WORD: only tests with it in their name

They need LuaJIT, no LÖVE and no ROM, and take some seconds. Exit code 1 when one fails.
"""
import argparse, glob, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("word", nargs="?", default="")
    p.add_argument("--luajit", default="luajit")
    p.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) // 2))
    p.add_argument("--limit", type=int, default=120, help="seconds after which a test counts as stuck")
    o = p.parse_args()
    tests = [t for t in sorted(glob.glob("tests/test_*.lua", root_dir=ROOT)) if o.word in t]

    def run(test):
        try:
            done = subprocess.run([o.luajit, test.replace("\\", "/")], cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=o.limit)
            return done.returncode, done.stdout
        except subprocess.TimeoutExpired:
            return 1, f"still running after {o.limit} s"

    failed = 0
    with ThreadPoolExecutor(o.jobs) as pool:
        for test, (code, said) in zip(tests, pool.map(run, tests)):
            if code:
                failed += 1
                print(f"{test}:\n  " + "\n  ".join(said.strip().split("\n")[-12:]), flush=True)
    print(f"{len(tests)} tests, {failed} failed")
    sys.exit(1 if failed or not tests else 0)


if __name__ == "__main__":
    main()
