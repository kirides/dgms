#!/bin/sh
# Builds the C++ of the game for LÖVE on a PC, 64 bit: pictures (tools/vita/pictures.cpp) and sound (tools/vita/mixer.cpp) in one library for
# Windows and one for Linux. package.py and release.py put them into the packages; without them the Lua code does the same work.
# Runs on Linux in a few seconds. On Debian and Ubuntu it needs g++, g++-mingw-w64-x86-64-posix and libluajit-5.1-dev (only the headers).
#
#   tools/native/library.sh [windows|linux]      -> build/native/dgms.dll, build/native/dgms.so and build.txt
#
# To use it in a checkout, copy it beside main.lua and start LÖVE in that folder.
set -eu
LOVE=ef388d4371f5932491fbdcdd65ac7240e11c31a8              # of https://github.com/love2d/love, as in tools/windows/engine.sh: LZ4 comes from it
LZ4_C=4138bb9a819ece27dd2843de07121ab70324e27e310d3b5df92b2d70e3e961ed
LZ4_H=a1831f0700c53e1fe98eff0033e74817960ccb80b164508e8c2754e4b6f1e823
# The newest that dgms.so may ask for of a Linux: what Ubuntu 22.04, Debian 12 and SteamOS 3 have
NEWEST="GLIBC_2.34 GLIBCXX_3.4.30 CXXABI_1.3.13 GCC_12.0.0"
HERE=$(cd "$(dirname "$0")" && pwd)
VITA=$HERE/../vita
OUT=${OUT:-$HERE/../../build/native}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
WORK=$(mktemp -d)
trap 'rm -r "$WORK"' EXIT
LUA=$(pkg-config --variable=includedir luajit)

mkdir -p "$WORK/libraries/lz4"
fetch() {                                                  # file, checksum
  curl -sSfL --retry 3 -o "$WORK/libraries/lz4/$1" "https://raw.githubusercontent.com/love2d/love/$LOVE/src/libraries/lz4/$1"
  echo "$2  $WORK/libraries/lz4/$1" | sha256sum -c --quiet
}
fetch lz4.c "$LZ4_C"
fetch lz4.h "$LZ4_H"
mkdir "$WORK/lua"
cp "$LUA"/*.h "$LUA"/*.hpp "$WORK/lua/"                      # apart from the other headers of this system, which are not those of Windows

# The same source gives the same bytes, in whatever folder it is (docs/reproducible.md)
FLAGS="-O2 -ffp-contract=off -Wall -Wextra -I$WORK -I$WORK/lua -ffile-prefix-map=$WORK=lib -ffile-prefix-map=$VITA=vita -ffile-prefix-map=$HERE=native"
OPEN="luaopen_dgms_pictures luaopen_dgms_synth"

build() {                                                  # compiler for C, for C++, more flags; the objects go to $WORK/o
  rm -rf "$WORK/o"
  mkdir "$WORK/o"
  "$1" $FLAGS $3 -c -o "$WORK/o/lz4.o" "$WORK/libraries/lz4/lz4.c"
  for f in "$VITA/pictures.cpp" "$VITA/convert.cpp" "$VITA/mixer.cpp" "$VITA/synth.cpp" "$HERE/library.cpp"; do
    "$2" $FLAGS $3 -std=c++11 -c -o "$WORK/o/$(basename "$f" .cpp).o" "$f" &
  done
  wait
}

windows() {
  T=x86_64-w64-mingw32
  # LÖVE brings Lua as lua51.dll. What is taken from it is all that the headers name
  { echo "LIBRARY lua51.dll"; echo EXPORTS; grep -ohE '\((lua|luaL)_[a-zA-Z]+\)' "$WORK"/lua/lua.h "$WORK"/lua/lauxlib.h | tr -d '()' | sort -u; } > "$WORK/lua.def"
  $T-dlltool -d "$WORK/lua.def" -l "$WORK/liblua51.a"
  { echo "LIBRARY dgms.dll"; echo EXPORTS; printf '%s\n' $OPEN; } > "$WORK/dgms.def"
  build $T-gcc-posix $T-g++-posix ""
  $T-g++-posix -shared -static -s -Wl,--no-insert-timestamp -o "$OUT/dgms.dll" "$WORK"/o/*.o "$WORK/dgms.def" "$WORK/liblua51.a"
  $T-objdump -p "$OUT/dgms.dll" | sed -n 's/.*DLL Name: //p' | sort > "$WORK/needs"
  if grep -vixE 'kernel32\.dll|msvcrt\.dll|lua51\.dll|api-ms-win-crt-.*' "$WORK/needs"; then echo "dgms.dll needs more than Windows and LÖVE have" >&2; exit 1; fi
}

linux() {
  { echo "{ global:"; printf '%s;\n' $OPEN; echo "local: *; };"; } > "$WORK/dgms.map"
  build gcc g++ "-fPIC -pthread"
  # nodelete: see library.cpp. Lua and the libraries of C++ come from the program that loads it
  g++ -shared -s -pthread -Wl,-z,nodelete -Wl,-z,now -Wl,--version-script="$WORK/dgms.map" -o "$OUT/dgms.so" "$WORK"/o/*.o
  for most in $NEWEST; do
    newest=$(objdump -T "$OUT/dgms.so" | grep -oE "\(${most%%_*}_[0-9.]+\)" | tr -d '()' | sort -Vu | tail -1)
    if [ "$(printf '%s\n' "$newest" "$most" | sort -V | tail -1)" != "$most" ]; then echo "dgms.so asks for $newest, newer than $most" >&2; exit 1; fi
  done
}

for os in ${1:-windows linux}; do $os; done
{ echo "love2d/love $LOVE (lz4)"; g++ --version | head -1; x86_64-w64-mingw32-g++-posix --version 2>/dev/null | head -1; } > "$OUT/build.txt"
cat "$OUT/build.txt"
cd "$OUT" && ls -l && sha256sum dgms.*
