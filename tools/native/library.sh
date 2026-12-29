#!/bin/sh
# Builds the C++ of the game for LÖVE, 64 bit, for Android also 32 bit: pictures (tools/vita/pictures.cpp) and sound (tools/vita/mixer.cpp) in one library for each of
# Windows, Linux and Android. release.py puts them into the zip of the game, so an update brings them; without them the Lua code does the same work.
# Runs on Linux in a few seconds. On Debian and Ubuntu it needs g++, g++-mingw-w64-x86-64-win32 and libluajit-5.1-dev (only the headers),
# for Android also NDK 27 in ANDROID_NDK or in ANDROID_HOME/ndk.
#
#   tools/native/library.sh [windows] [linux] [android]      -> build/native/dgms.dll, dgms.so, dgms-android.so and build.txt
#   for Android also dgms-draw-android.so, and both once more for 32-bit ARM: dgms-android-arm.so, dgms-draw-android-arm.so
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
NDK=
case " $* " in *" android "*)
  NDK=${ANDROID_NDK:-$(ls -d "${ANDROID_HOME:?or ANDROID_NDK is needed for Android}"/ndk/27.* | sort -V | tail -1)}
esac
ARCHS=${ARCH:-aarch64 armv7a}                              # of Android; ARCH=x86_64 for the emulator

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
  build $T-gcc-win32 $T-g++-win32 ""
  $T-g++-win32 -shared -static -s -Wl,--no-insert-timestamp -o "$OUT/dgms.dll" "$WORK"/o/*.o "$WORK/dgms.def" "$WORK/liblua51.a"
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

android() {
  BIN=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
  # The headers of LÖVE itself, for draw.cpp
  curl -sSfL --retry 3 "https://github.com/love2d/love/archive/$LOVE.tar.gz" | tar xz -C "$WORK" --strip-components=1 --wildcards '*/src/*.h' '*/src/*.hpp'
  for a in $ARCHS; do
    case $a in armv7a) android_for armv7a-linux-androideabi24 android-arm ;; *) android_for "$a-linux-android24" android ;; esac
  done
}

android_for() {                                            # target of the compiler, end of the file names
  T=$1
  # The app has Lua as libluajit.so. This one only has the names the headers know, for the linker
  grep -ohE '\((lua|luaL)_[a-zA-Z]+\)' "$WORK"/lua/lua.h "$WORK"/lua/lauxlib.h | tr -d '()' | sort -u | sed 's/.*/void &(void) {}/' > "$WORK/luajit.c"
  "$BIN/$T-clang" -shared -fPIC -w -fno-builtin -nostdlib -Wl,-soname,libluajit.so -o "$WORK/libluajit.so" "$WORK/luajit.c"
  { echo "{ global:"; printf '%s;\n' $OPEN; echo "local: *; };"; } > "$WORK/dgms.map"
  build "$BIN/$T-clang" "$BIN/$T-clang++" "-fPIC"
  # 16384: the size of a page on newer phones. libc++_shared.so is in the app as well
  "$BIN/$T-clang++" -shared -s -Wl,-z,nodelete -Wl,-z,now -Wl,-z,max-page-size=16384 -Wl,--no-undefined -Wl,--build-id=none \
    -Wl,--version-script="$WORK/dgms.map" -o "$OUT/dgms-$2.so" "$WORK"/o/*.o "$WORK/libluajit.so" -lc++_shared
  # Text, sprites and boxes (tools/vita/draw.cpp) with the classes of LÖVE 12 itself, which the app has as libliblove.so: a library of its own, so
  # that the rest works with any LÖVE. What it takes from there is only looked up when it is loaded; without it all is drawn by Lua
  "$BIN/$T-clang" -shared -fPIC -nostdlib -Wl,-soname,libliblove.so -o "$WORK/libliblove.so" -xc /dev/null
  "$BIN/$T-clang++" -O2 -fPIC -std=c++17 -DDGMS_LOVE12 -I"$WORK/lua" -I"$WORK/src" -I"$WORK/src/modules" -I"$WORK/src/libraries" \
    -ffile-prefix-map="$WORK"=lib -ffile-prefix-map="$VITA"=vita -c -o "$WORK/draw.o" "$VITA/draw.cpp"
  "$BIN/$T-clang++" -shared -s -Wl,-z,nodelete -Wl,-z,now -Wl,-z,max-page-size=16384 -Wl,--build-id=none -Wl,--no-as-needed \
    -Wl,--unresolved-symbols=ignore-all -o "$OUT/dgms-draw-$2.so" "$WORK/draw.o" "$WORK/libliblove.so" "$WORK/libluajit.so" -lc++_shared
}

for os in ${*:-windows linux}; do $os; done
{ echo "love2d/love $LOVE (lz4)"; g++ --version | head -1; x86_64-w64-mingw32-g++-win32 --version 2>/dev/null | head -1
  if [ -n "$NDK" ]; then echo "Android NDK $(sed -n 's/^Pkg.Revision *= *//p' "$NDK/source.properties")"; fi; } > "$OUT/build.txt"
cat "$OUT/build.txt"
cd "$OUT" && ls -l && sha256sum dgms*
