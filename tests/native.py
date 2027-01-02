#!/usr/bin/env python3
"""Builds the C++ of the game (tools/vita/) for this computer and compares it with the Lua code that does the same, also on Windows.

    python tests/native.py [--time] [--out FILE]

It runs test_native.lua, test_fill.lua and test_mixer.lua with the library, and tests/native_simd.cpp with and without SIMD. It needs zig, which
brings a compiler for every system (https://ziglang.org), LÖVE on Windows, whose Lua the library has to fit, elsewhere luajit. The headers of LuaJIT and LZ4 are
fetched once from their repositories into build/headers. --time: what SIMD saves here. --out keeps the library, to play with: as dgms.dll or dgms.so beside main.lua.
The libraries that are handed out are made by tools/native/library.sh. Other processors, ARM for instance: tests/native_simd.sh on Linux.
"""
import argparse, hashlib, os, pathlib, re, shutil, subprocess, sys, tempfile, urllib.request
from concurrent.futures import ThreadPoolExecutor
import play

ROOT = pathlib.Path(__file__).resolve().parent.parent
VITA, KEPT = ROOT / "tools" / "vita", ROOT / "build" / "headers"
WINDOWS = os.name == "nt"
LUAJIT = "https://raw.githubusercontent.com/LuaJIT/LuaJIT/871db2c84ecefd70a850e03a6c340214a81739f0/src/"  # 2.1
HEADERS = ["lua.h", "lauxlib.h", "lualib.h", "luaconf.h"]
# A program that runs Lua with the lua51.dll of LÖVE
HOST = r"""
#include <stdio.h>
#include <lua.hpp>
int main(int n, char **arg)
{
	lua_State *L = luaL_newstate();
	luaL_openlibs(L);
	lua_newtable(L);
	for (int i = 1; i < n; i++) { lua_pushstring(L, arg[i]); lua_rawseti(L, -2, i - 1); }
	lua_setglobal(L, "arg");
	setvbuf(stdout, 0, _IONBF, 0);
	if (luaL_dostring(L, "return xpcall(dofile, debug.traceback, arg[0])") || !lua_toboolean(L, 1)) { fprintf(stderr, "%s\n", lua_tostring(L, -1)); return 1; }
	return 0;
}
"""


def run(*command, **more):
    done = subprocess.run([str(c) for c in command], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                          encoding="utf-8", errors="replace", **more)
    return done.returncode, done.stdout.strip()


def must(*command, **more):
    code, said = run(*command, **more)
    if code:
        sys.exit(f"{' '.join(map(str, command))}\n{said}")
    return said


def headers():
    """LZ4 as in tools/native/library.sh, with its checksums, and the headers of LuaJIT"""
    script = (ROOT / "tools" / "native" / "library.sh").read_text("utf-8")
    love, c, h = (re.search(rf"^{name}=(\w+)", script, re.M)[1] for name in ("LOVE", "LZ4_C", "LZ4_H"))
    lz4 = f"https://raw.githubusercontent.com/love2d/love/{love}/src/libraries/lz4/"
    wanted = [("libraries/lz4/lz4.c", lz4 + "lz4.c", c), ("libraries/lz4/lz4.h", lz4 + "lz4.h", h)]
    wanted += [("lua/" + name, LUAJIT + name, None) for name in HEADERS]
    for name, url, sum_ in wanted:
        path = KEPT / name
        if not path.exists():
            data = urllib.request.urlopen(url, timeout=30).read()
            if sum_ and hashlib.sha256(data).hexdigest() != sum_:
                sys.exit(f"{url} is not the file it should be")
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    (KEPT / "lua" / "lua.hpp").write_text('extern "C" {\n#include "lua.h"\n#include "lauxlib.h"\n#include "lualib.h"\n}\n')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--time", action="store_true")
    p.add_argument("--out", type=pathlib.Path)
    p.add_argument("--zig", default="zig")
    p.add_argument("--love", default=play.love(), help="Windows: lovec.exe, for the lua51.dll beside it")
    p.add_argument("--luajit", default="luajit", help="not on Windows")
    o = p.parse_args()
    if not shutil.which(o.zig):
        sys.exit("zig is missing: https://ziglang.org")
    headers()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
        t = pathlib.Path(t)
        flags = ["-O2", "-ffp-contract=off", "-Wall", "-Wextra", f"-I{KEPT}", f"-I{KEPT / 'lua'}", f"-I{VITA}"]
        cpp = [o.zig, "c++", "-std=c++11", *flags]
        library = t / ("dgms.dll" if WINDOWS else "dgms.so")
        lua = []
        if WINDOWS:
            dll = pathlib.Path(o.love).parent / "lua51.dll"
            if not dll.exists():
                sys.exit(f"no lua51.dll beside {o.love}: name lovec.exe with --love")
            shutil.copy(dll, t)
            names = {n for h in HEADERS[:3] for n in re.findall(r"\b(luaL?_\w+)\)? *\(", (KEPT / "lua" / h).read_text("utf-8"))}
            (t / "lua.def").write_text("LIBRARY lua51.dll\nEXPORTS\n" + "\n".join(sorted(names)) + "\n")
            must(o.zig, "dlltool", "-m", "i386:x86-64", "-d", t / "lua.def", "-l", t / "lua51.lib")
            lua = [t / "lua51.lib"]
            (t / "dgms.def").write_text("LIBRARY dgms.dll\nEXPORTS\nluaopen_dgms_pictures\nluaopen_dgms_synth\n")
            (t / "host.cpp").write_text(HOST)
            must(*cpp, "-o", t / "lua.exe", t / "host.cpp", *lua)
        sources = [VITA / f for f in ("pictures.cpp", "convert.cpp", "mixer.cpp", "synth.cpp")] + [ROOT / "tools" / "native" / "library.cpp"]
        must(o.zig, "cc", *flags, "-c", "-fPIC" if not WINDOWS else "-O2", "-o", t / "lz4.o", KEPT / "libraries" / "lz4" / "lz4.c")
        must(*cpp, "-shared", *([] if WINDOWS else ["-fPIC", "-pthread"]), "-o", library, *sources, t / "lz4.o", *lua, *([t / "dgms.def"] if WINDOWS else []))
        host = t / "lua.exe" if WINDOWS else o.luajit
        simd = [ROOT / "tests" / "native_simd.cpp", VITA / "convert.cpp", VITA / "synth.cpp"]

        def compare(test):
            return test, *run(host, f"tests/test_{test}.lua", library, cwd=ROOT)

        def build(name, *more):
            must(*cpp, *more, "-o", t / name, *simd)
            return must(t / name)

        with ThreadPoolExecutor(5) as pool:
            tests = [pool.submit(compare, test) for test in ("native", "fill", "mixer")]
            plain, here = pool.submit(build, "plain.exe", "-DNO_SIMD"), pool.submit(build, "simd.exe")
            failed = 0
            for test in tests:
                name, code, said = test.result()
                failed += code != 0
                print(f"{'FAILED' if code else 'ok'}  test_{name}.lua: {said if code else said.splitlines()[-1]}")
            a, b = ([l for l in x.result().splitlines() if not l.startswith("SIMD:")] for x in (plain, here))
        differ = [f"  {x}  |  {y}" for x, y in zip(a, b) if x != y]
        failed += a != b
        print(f"{'FAILED' if a != b else 'ok'}  with and without SIMD, {len(a)} checksums" + "".join("\n" + d for d in differ))
        if o.time:  # alone, after everything else
            print("without SIMD:\n" + must(t / "plain.exe", "time") + "\nwith:\n" + must(t / "simd.exe", "time"))
        if o.out:
            shutil.copy(library, o.out)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
