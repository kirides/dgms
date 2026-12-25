#!/bin/sh
# Builds the engine for Windows (64 bit): LÖVE 12 with the game's name and icon, and the libraries it needs. Only needed when LÖVE or the icon
# change; package.py puts the game in. Runs in Git Bash and needs Python and Visual Studio with C++, which brings cmake and ninja.
#
#   WORK=/path/outside/the/repository tools/windows/engine.sh      -> build/windows/engine.zip
set -eu
LOVE=ef388d4371f5932491fbdcdd65ac7240e11c31a8              # of https://github.com/love2d/love, the same as in tools/android/engine.sh
MEGA=14937cda16712142223af85301d261153a35719b              # of https://github.com/love2d/megasource, the libraries of LÖVE
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$HERE/../../build/windows
WORK=${WORK:-$OUT/work}
PYTHON=$(command -v python || command -v python3)
mkdir -p "$OUT" "$WORK"

fetch() {                                                  # address, commit, folder
  if [ ! -d "$3/.git" ]; then
    git init -q "$3"
    git -C "$3" config core.autocrlf false                # the sources as they are, whatever git is set to here
    git -C "$3" fetch -q --depth 1 "$1" "$2"
    git -C "$3" checkout -q FETCH_HEAD
  fi
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || { echo "$3 is not at $2" >&2; exit 1; }
}
fetch https://github.com/love2d/megasource "$MEGA" "$WORK/mega"
fetch https://github.com/love2d/love "$LOVE" "$WORK/mega/libs/love"

# The game's icon, as an icon file may hold a PNG as it is, and its name where Windows shows what the program is
"$PYTHON" - "$HERE/../web/icons/icon-192.png" "$WORK/mega/libs/love/extra/windows" <<'PY'
import pathlib, struct, sys
png, windows = pathlib.Path(sys.argv[1]).read_bytes(), pathlib.Path(sys.argv[2])
size, = struct.unpack(">I", png[16:20])
(windows / "love.ico").write_bytes(struct.pack("<HHHBBBBHHII", 0, 1, 1, size, size, 0, 0, 1, 32, len(png), 22) + png)
rc = (windows / "love.rc").read_bytes().decode("utf-16")
if "Digital World" not in rc:
    old = '#define FILE_DESC "L\u00d6VE"'
    if rc.count(old) != 1:
        raise SystemExit("love.rc has changed: no place for the name")
    (windows / "love.rc").write_bytes(b"\xff\xfe" + rc.replace(old, '#define FILE_DESC "Digital World, L\u00d6VE"').encode("utf-16-le"))
PY

rm -rf "$WORK/install" "$WORK/engine"
# Ninja keeps all cores busy; Visual Studio's own build waits for one library after the other. It needs Visual Studio's variables, so it runs
# from a batch file. No precompiled headers: ccache can't keep what uses them, and with them SDL3.dll comes out differently.
VS=$("$(cygpath -u 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe')" -latest -products '*' \
  -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
# The same source gives the same bytes (docs/reproducible.md): no time in what the linker writes, no folders of this machine in the program
export LINK='-Brepro -PDBALTPATH:%_PDB%'
export CFLAGS="-d1trimfile:$(cygpath -w "$WORK")" CXXFLAGS="-d1trimfile:$(cygpath -w "$WORK")"
CACHE=
if [ -z "${CCACHE_DISABLE:-}" ] && command -v ccache >/dev/null; then       # compile only what has changed
  CACHE="-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache"
fi
cat > "$WORK/build.bat" <<BAT
@call "$VS\VC\Auxiliary\Build\vcvars64.bat" || exit /b 1
cmake -G Ninja -S "$(cygpath -m "$WORK/mega")" -B "$(cygpath -m "$WORK/ninja")" -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl ^
  -DCMAKE_INSTALL_PREFIX="$(cygpath -m "$WORK/install")" -DHB_BUILD_SUBSET=OFF -DSDL_TEST_LIBRARY=OFF ^
  -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON $CACHE || exit /b 1
cmake --build "$(cygpath -m "$WORK/ninja")" --target install || exit /b 1
@set VCToolsVersion > "$(cygpath -w "$WORK/tools.txt")"
@set WindowsSDKVersion >> "$(cygpath -w "$WORK/tools.txt")"
BAT
cmd //c "$(cygpath -w "$WORK/build.bat")"
mkdir "$WORK/engine"
cp "$WORK/install/love.exe" "$WORK"/install/*.dll "$WORK/engine/"
cp "$WORK/mega/libs/love/license.txt" "$WORK/engine/license-love.txt"
{ echo "love2d/love $LOVE"; echo "love2d/megasource $MEGA"; tr -d '\r' < "$WORK/tools.txt"; } > "$WORK/engine/build.txt"
cat "$WORK/engine/build.txt"

rm -f "$OUT/engine.zip"
"$PYTHON" - "$WORK/engine" "$OUT/engine.zip" "$HERE/.." <<'PY'
import hashlib, pathlib, sys
sys.path.insert(0, sys.argv[3])
from release import write_zip
files = {f.name: f.read_bytes() for f in pathlib.Path(sys.argv[1]).iterdir()}
write_zip(sys.argv[2], sorted(files.items()))
for name, data in sorted(files.items()):
    print(name, len(data), hashlib.sha256(data).hexdigest())
PY
