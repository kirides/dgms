#!/bin/sh
# Builds what the Vita's engine converts pictures with as a library for this computer:  sh tests/native.sh <library> [folder of LÖVE's source]
# With the folder it takes LZ4 from there, as the engine does, else that of the system. For tests/test_native.lua.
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
"${CXX:-c++}" -O2 -std=c++11 -Wall -Wextra ${FLAGS:-} -shared -fPIC -o "$1" "$here/pictures.cpp" "$here/convert.cpp" $lz4 \
  $(pkg-config --cflags luajit) $(pkg-config --cflags --libs sdl2)
