#!/bin/sh
# Builds the engine for Windows (64 bit): LÖVE 12 and the small program that starts the game with it. Only needed when LÖVE, launcher.cs or the
# icon change; package.py puts the game in. Runs in Git Bash and needs cmake, Python and Visual Studio with C++.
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
    git -C "$3" fetch -q --depth 1 "$1" "$2"
    git -C "$3" checkout -q FETCH_HEAD
  fi
  [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || { echo "$3 is not at $2" >&2; exit 1; }
}
fetch https://github.com/love2d/megasource "$MEGA" "$WORK/mega"
fetch https://github.com/love2d/love "$LOVE" "$WORK/mega/libs/love"

rm -rf "$WORK/install" "$WORK/engine"
cmake -S "$WORK/mega" -B "$WORK/build" -A x64 -DCMAKE_INSTALL_PREFIX="$(cygpath -m "$WORK/install")"
cmake --build "$WORK/build" --config Release --target install --parallel
mkdir "$WORK/engine"
cp "$WORK/install/love.exe" "$WORK"/install/*.dll "$WORK/engine/"
cp "$WORK/mega/libs/love/license.txt" "$WORK/engine/license-love.txt"

# An icon file may hold a PNG as it is
"$PYTHON" - "$HERE/../web/icons/icon-192.png" "$WORK/icon.ico" <<'PY'
import pathlib, struct, sys
png = pathlib.Path(sys.argv[1]).read_bytes()
size, = struct.unpack(">I", png[16:20])
pathlib.Path(sys.argv[2]).write_bytes(struct.pack("<HHHBBBBHHII", 0, 1, 1, size, size, 0, 0, 1, 32, len(png), 22) + png)
PY
# The compiler that is part of every Windows
MSYS2_ARG_CONV_EXCL='*' "$(cygpath "$SYSTEMROOT")/Microsoft.NET/Framework64/v4.0.30319/csc.exe" /nologo /target:winexe /platform:x64 /codepage:65001 \
  "/win32icon:$(cygpath -w "$WORK/icon.ico")" "/out:$(cygpath -w "$WORK/engine/Digital World.exe")" "$(cygpath -w "$HERE/launcher.cs")"

rm -f "$OUT/engine.zip"
"$PYTHON" - "$WORK/engine" "$OUT/engine.zip" <<'PY'
import pathlib, sys, zipfile
with zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(pathlib.Path(sys.argv[1]).iterdir()):
        z.write(f, f.name)
        print(f.name, f.stat().st_size)
PY
