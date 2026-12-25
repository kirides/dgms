#!/bin/sh
# Builds the C++ of the game (tools/vita/) as a library for this computer:  sh tests/native.sh <library> [folder of LÖVE's source]
# FLAGS=-DTHREADS_SDL: with the threads of SDL 2, as on the Vita.
# With the folder it takes LZ4 from there, as the engine does, else that of the system. For tests/test_native.lua and test_mixer.lua;
# tools/native/library.sh builds those of the packages.
set -eu
here=$(cd "$(dirname "$0")/../tools/vita" && pwd)
if [ $# -gt 1 ]; then
  lz4="-I$2/src $2/src/libraries/lz4/lz4.c"
else
  stub=$(mktemp -d)
  trap 'rm -r "$stub"' EXIT
  mkdir -p "$stub/libraries/lz4"
  echo '#include <lz4.h>' > "$stub/libraries/lz4/lz4.h"
  lz4="-I$stub -llz4"
fi
"${CXX:-c++}" -O2 -std=c++11 -Wall -Wextra ${FLAGS:-} -shared -fPIC -o "$1" "$here/pictures.cpp" "$here/convert.cpp" "$here/mixer.cpp" "$here/synth.cpp" $lz4 \
  $(pkg-config --cflags luajit) -pthread $(case "${FLAGS:-}" in *THREADS_SDL*) pkg-config --cflags --libs sdl2 ;; esac)
