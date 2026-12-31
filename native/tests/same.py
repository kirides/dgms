# same.py DGMS FOLDER [ROUNDS]: plays native/tests/same.lua with every ROM in a folder, with the rules in C++ and with those in Lua, and says
# whether both wrote the same. Needs ROMs, so it is not part of the normal tests.
import concurrent.futures, glob, os, subprocess, sys

exe, folder, rounds = sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else '100'
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
here = 'native/tests/same.lua'


def play(job):
    rom, rules = job
    p = subprocess.run([exe] + rules + [here, rom, rounds], capture_output=True, stdin=subprocess.DEVNULL)
    return p.returncode, (p.stdout + p.stderr).splitlines()


roms = sorted(glob.glob(os.path.join(folder, '*.nds')))
jobs = [(r, x) for r in roms for x in ([], ['--lua-rules'])]
bad = 0
with concurrent.futures.ThreadPoolExecutor(8) as pool:
    done = list(pool.map(play, jobs))
for i, rom in enumerate(roms):
    (ca, a), (cb, b) = done[2 * i], done[2 * i + 1]
    name = os.path.basename(rom)
    at = next((n for n, (x, y) in enumerate(zip(a, b)) if x != y), None)
    if ca or cb or at is not None or len(a) != len(b):
        bad += 1
        print(f'{name}: DIFFERENT, exit {ca} {cb}, {len(a)} and {len(b)} lines')
        if at is None:
            at = min(len(a), len(b))
        for n in range(max(0, at - 2), at + 1):
            print('  C++', a[n].decode('utf8', 'replace')[:600] if n < len(a) else '-')
            print('  Lua', b[n].decode('utf8', 'replace')[:600] if n < len(b) else '-')
    else:
        print(f'{name}: the same, {len(a)} lines, {a[-1].decode()}')
sys.exit(bad > 0)
