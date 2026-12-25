#!/bin/sh
# Checks that the C++ of the game gives the same bytes on every processor, with and without SIMD (tests/native_simd.cpp, tools/vita/simd.h):
#   sh tests/native_simd.sh [time]
# For this computer, and for 64-bit ARM and the processor of the Vita where their compilers and QEMU are. On Debian and Ubuntu:
#   g++ g++-aarch64-linux-gnu g++-arm-linux-gnueabihf qemu-user
# time: how long each function takes here with and without. In QEMU that says nothing, so not for the others.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
build() {                                                  # name, compiler, more flags
  name=$1 compiler=$2
  shift 2
  "$compiler" -O2 -std=c++11 -ffp-contract=off -Wall -Wextra "$@" -I"$here/../tools/vita" -o "$work/$name" \
    "$here/native_simd.cpp" "$here/../tools/vita/convert.cpp" "$here/../tools/vita/synth.cpp"
}
there() { command -v "$1" >/dev/null; }
finish() { for one in $jobs; do wait "$one"; done; jobs=; }  # and stop if one of them failed
jobs=

build plain "${CXX:-c++}" -DNO_SIMD & jobs="$jobs $!"
build here "${CXX:-c++}" & jobs="$jobs $!"
if [ "${1:-}" = time ]; then
  finish
  "$work/plain" time
  "$work/here" time
  exit
fi
names=here
if there aarch64-linux-gnu-g++ && there qemu-aarch64; then
  names="$names arm64"
  build arm64 aarch64-linux-gnu-g++ -static & jobs="$jobs $!"
fi
if there arm-linux-gnueabihf-g++ && there qemu-arm; then
  names="$names vita"
  build vita arm-linux-gnueabihf-g++ -static -mcpu=cortex-a9 -mfpu=neon & jobs="$jobs $!"
fi
finish

for name in plain $names; do
  case $name in arm64) with=qemu-aarch64 ;; vita) with="qemu-arm -cpu cortex-a9" ;; *) with= ;; esac
  $with "$work/$name" > "$work/$name.txt" & jobs="$jobs $!"
done
finish
cat "$work/plain.txt"
for name in $names; do
  diff "$work/plain.txt" "$work/$name.txt"
  echo "ok  $name"
done
