#!/bin/sh
# Builds the engine for the PS Vita: LÖVE 11.5 (love-vita) with vitaGL, without the game. Only needed when LÖVE, the patches or the libraries
# change; package.py puts the game in. Needs git, cmake, ninja and VitaSDK (release 2026.08) in VITASDK, on Linux or in Git Bash, with
#   vdpm install luajit sdl2_vitagl vitaGL openal-soft freetype libmodplug mpg123 libvorbis libogg libtheora zlib libpng bzip2 curl
#
#   VITASDK=/path/to/sdk WORK=/path/outside/the/repository tools/vita/engine.sh      -> build/vita/eboot.bin
#
# Shaders are compiled by vcg of VitaGX. SHADERS=sony: by Sony's libshacccg.suprx, which then has to be on the console, to compare.
#
# GRAPHICS=vgx: LÖVE draws with VitaGX (vgx/) and not with vitaGL. The result is build/vita/vgx/eboot.bin.
set -eu
COMMIT=cc946c6d2d212d504e5e14942128d06c7dc9293e            # of https://github.com/L0Wigh/love-vita (LÖVE 11.5)
VITAGL=a226645aa83088ec6824b3e2c695c9bdf5b51217            # of https://github.com/Rinnegatamante/vitaGL, as in VitaSDK's package
VITAGX=44a10c847cbc2d04a3c518852f4972e636547d25            # of https://github.com/Code-Grub/VitaGX
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$HERE/../../build/vita
: "${VITASDK:?is not set}"
WORK=${WORK:-$OUT/work}
GRAPHICS=${GRAPHICS:-vitagl}
BUILD=$WORK/build
if [ "$GRAPHICS" = vgx ]; then OUT=$OUT/vgx BUILD=$WORK/build-vgx; fi
SRC=$WORK/love-vita
GL=$WORK/vitaGL
GX=$WORK/VitaGX
if command -v cygpath >/dev/null; then VITASDK=$(cygpath -m "$VITASDK") HERE=$(cygpath -m "$HERE") SRC=$(cygpath -m "$SRC") GL=$(cygpath -m "$GL") GX=$(cygpath -m "$GX"); fi
export VITASDK
mkdir -p "$OUT" "$WORK"
if [ ! -d "$SRC" ]; then
  git init -q "$SRC"
  git -C "$SRC" fetch -q --depth 1 https://github.com/L0Wigh/love-vita "$COMMIT"
  git -C "$SRC" checkout -q FETCH_HEAD
  git -C "$SRC" apply "$HERE/love.patch"
fi
[ "$(git -C "$SRC" rev-parse HEAD)" = "$COMMIT" ] || { echo "$SRC is not at $COMMIT" >&2; exit 1; }
git -C "$SRC" apply --check -R "$HERE/love.patch" 2>/dev/null || { echo "$SRC was made with another love.patch: delete that folder, it is fetched anew" >&2; exit 1; }
case "${SHADERS:=vcg}" in vcg|sony) ;; *) echo "SHADERS is vcg or sony" >&2; exit 1;; esac
if [ "$GRAPHICS" = vgx ] || [ "$SHADERS" = vcg ]; then
  if [ ! -d "$GX" ]; then
    git init -q "$GX"
    git -C "$GX" fetch -q --depth 1 https://github.com/Code-Grub/VitaGX "$VITAGX"
    git -C "$GX" checkout -q FETCH_HEAD
  fi
  [ "$(git -C "$GX" rev-parse HEAD)" = "$VITAGX" ] || { echo "$GX is not at $VITAGX" >&2; exit 1; }
fi
VCG= VGX=
if [ "$GRAPHICS" = vgx ]; then
  GL= VGX='vgx/*'
  if [ -f "$HERE/vgx/shaders.bin" ] && [ "$(head -c 40 "$HERE/vgx/shaders.bin")" != "$VITAGX" ]; then
    echo "vgx/shaders.bin was made with another VitaGX: delete it, build, and make it anew, see vgx/shaders.py" >&2; exit 1
  fi
else
  if [ ! -d "$GL" ]; then
    git init -q "$GL"
    git -C "$GL" fetch -q --depth 1 https://github.com/Rinnegatamante/vitaGL "$VITAGL"
    git -C "$GL" checkout -q FETCH_HEAD
    git -C "$GL" apply "$HERE/gl.patch"
  fi
  [ "$(git -C "$GL" rev-parse HEAD)" = "$VITAGL" ] || { echo "$GL is not at $VITAGL" >&2; exit 1; }
  git -C "$GL" apply --check -R "$HERE/gl.patch" 2>/dev/null || { echo "$GL was made with another gl.patch: delete that folder, it is fetched anew" >&2; exit 1; }
  if [ "$SHADERS" = vcg ]; then
    VCG=$GX/tools
    # Compiled shaders fit only what they were made with
    if [ -f "$HERE/shaders.bin" ] && [ "$(head -c 23 "$HERE/shaders.bin")" != "$(echo "$VITAGL" | cut -c1-11) $(echo "$VITAGX" | cut -c1-11)" ]; then
      echo "shaders.bin was made with another vitaGL or VitaGX: delete it, build, and make it anew, see shaders.py" >&2; exit 1
    fi
  fi
  GX=
fi
# With ccache only what has changed is compiled again
CACHE=
if [ -z "${CCACHE_DISABLE:-}" ] && command -v ccache >/dev/null; then CACHE="-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache"; fi
{ echo "L0Wigh/love-vita $COMMIT"; if [ -n "$GL" ]; then echo "Rinnegatamante/vitaGL $VITAGL"; else echo "Code-Grub/VitaGX $VITAGX"; fi
  if [ -n "$VCG" ]; then echo "Code-Grub/VitaGX $VITAGX (vcg)"; fi
  find "$VITASDK" -path '*/local/*/desc' | sed 's|/desc$||; s|.*/||' | LC_ALL=C sort; } > "$OUT/build.txt"     # the packages of VitaSDK
# Which engine this is: made of all it is built from. The app fetches the one that the index of the update channel names (src/engine.lua)
ID=$({ cat "$OUT/build.txt"; cd "$HERE" && for f in $(ls engine.sh CMakeLists.txt *.patch *.cpp *.h *.bin ../syncthing/client.* ../syncthing/wire.* $VGX | LC_ALL=C sort); do echo "$f"; tr -d '\r' < "$f"; done; } | sha256sum | cut -c1-16)
echo "engine $ID" >> "$OUT/build.txt"
cmake -G Ninja -S "$HERE" -B "$BUILD" -DCMAKE_TOOLCHAIN_FILE="$VITASDK/share/vita.toolchain.cmake" -DLOVE_DIR="$SRC" -DVITAGL_DIR="$GL" -DVCG_DIR="$VCG" -DVGX_DIR="$GX" -DVITAGX_COMMIT="$VITAGX" -DENGINE_ID="$ID" -DCMAKE_BUILD_TYPE=Release $CACHE
cmake --build "$BUILD"
cp "$BUILD/eboot.bin" "$OUT/eboot.bin"
cat "$OUT/build.txt"
sha256sum "$OUT/eboot.bin"
