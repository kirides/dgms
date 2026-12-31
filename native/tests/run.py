#!/usr/bin/env python3
"""Runs every Lua test of the game (tests/test_*.lua, unchanged) in the native engine and says how much of the engine each one uses.

    python native/tests/run.py PROGRAM [--list] [--jobs N]

  rules   it calls rules that are in C++ (which ones: --list)
  state   it calls none, but what it works with has moved into the state in C++
  hosted  the engine only runs its Lua. That it passes says nothing about the C++
Fails when a test fails. No test is left out, and none is changed for this.
"""
import argparse, collections, glob, os, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("program")
p.add_argument("--list", action="store_true")
p.add_argument("--jobs", type=int, default=10)
o = p.parse_args()
o.program = os.path.abspath(o.program)


def run(test):
    with tempfile.TemporaryDirectory(prefix="dgms-test-") as d:
        counts = os.path.join(d, "counts")
        try:
            done = subprocess.run([o.program, f"--counts={counts}", test], capture_output=True, stdin=subprocess.DEVNULL, timeout=170)
            code, said = done.returncode, (done.stdout + done.stderr).decode("utf-8", "replace")
        except subprocess.TimeoutExpired:
            code, said = -1, "still running after 170 s"
        n = {}
        if os.path.exists(counts):
            with open(counts) as f:
                n = {k: int(v) for k, v in (line.split() for line in f)}
        return test, code, said, n


sys.stdout.reconfigure(encoding="utf-8")
began = time.time()
tests = sorted(x.replace("\\", "/") for x in glob.glob("tests/test_*.lua")) + ["native/tests/store.lua"]
kinds, failed = collections.defaultdict(list), []
with ThreadPoolExecutor(o.jobs) as pool:
    for test, code, said, n in pool.map(run, tests):
        if code:
            failed.append(test)
            print(f"FAILED {test}: {said[-1500:]}")
        used = collections.Counter()
        for k, v in n.items():
            if "." in k:
                used[k.rsplit(".", 1)[0]] += v
        kind = "rules" if used else "state" if n.get("adopted") else "hosted"
        kinds[kind].append((test, ", ".join(f"{k} {v}" for k, v in used.most_common())))
print(f"{len(tests)} tests, {len(failed)} failed, {time.time() - began:.1f} s: " + ", ".join(f"{len(kinds[k])} {k}" for k in ("rules", "state", "hosted")))
if o.list:
    for k in ("rules", "state", "hosted"):
        print(f"\n{k}")
        for test, used in kinds[k]:
            print(f"  {os.path.basename(test):30} {used}")
sys.exit(bool(failed))
