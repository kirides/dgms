#!/bin/sh
# Builds the engine package: LÖVE 12 for Android with the game's name and icon, but without the loader and not signed.
# Only needed when LÖVE itself, the files in overlay/ or the C++ of the game (tools/vita, see native/) change; wrapper.py puts the
# loader in. Needs Linux, git, a JDK (17 or later) and the Android SDK in ANDROID_HOME with the NDK and platform that LÖVE's app/build.gradle names.
#
#   ANDROID_HOME=/path/to/sdk tools/android/engine.sh      -> build/android/engine.zip
#                                        for arm64-v8a and armeabi-v7a, which wrapper.py puts into one APK
#   tools/android/engine.sh -Pabis=all    also for x86_64, or name them with commas: each is compiled once, and wrapper.py makes the APK for
#                                        each of them, and one for all, from the same package
set -eu
COMMIT=1c89bb0b2e35ac497e6b8f3f159c73df32cd5cb4            # of https://github.com/love2d/love-android, main (LÖVE 12)
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$HERE/../../build/android
SRC=${LOVE_ANDROID:-$OUT/love-android}
mkdir -p "$OUT"
if [ ! -d "$SRC" ]; then
  git init -q "$SRC"
  git -C "$SRC" fetch -q --depth 1 https://github.com/love2d/love-android "$COMMIT"
  git -C "$SRC" checkout -q FETCH_HEAD
  git -C "$SRC" submodule update -q --init --recursive --depth 1
fi
[ "$(git -C "$SRC" rev-parse HEAD)" = "$COMMIT" ] || { echo "$SRC is not at $COMMIT" >&2; exit 1; }
cp -R "$HERE/overlay/." "$SRC/app/src/embed/"
NATIVE=$SRC/app/src/main/cpp/lua-modules/dgms
mkdir -p "$NATIVE"
cp "$HERE/native/CMakeLists.txt" "$NATIVE/"
for f in pictures.cpp convert.cpp convert.h mixer.cpp synth.cpp synth.h threads.h simd.h; do cp "$HERE/../vita/$f" "$NATIVE/"; done
cp "$HERE/wrapper.gradle" "$SRC/app/"
grep -q wrapper.gradle "$SRC/app/build.gradle" || echo 'apply from: "wrapper.gradle"' >> "$SRC/app/build.gradle"
# LÖVE's https has no time limits: a server that does not answer would be waited for without end
HTTPS=$SRC/app/src/main/cpp/love/src/libraries/luahttps/src/android/java/org/love2d/luahttps/LuaHTTPS.java
grep -q setConnectTimeout "$HTTPS" || sed -i 's/^\( *\)connection = (HttpURLConnection) url.openConnection();/&\n\1connection.setConnectTimeout(10000);\n\1connection.setReadTimeout(30000);/' "$HTTPS"
grep -q setConnectTimeout "$HTTPS" || { echo "LuaHTTPS.java has changed: no time limits set" >&2; exit 1; }
# wrapper.py writes the real version over this one, so its name has to have the same length
cd "$SRC"
./gradlew --console=plain assembleEmbedNoRecordRelease \
  -Papp.name="Digital World" -Papp.application_id=io.github.kirides.digitalworld -Papp.orientation=sensorLandscape \
  -Papp.version_code=1 -Papp.version_name=0000.00.00-0000 "$@"
cd - >/dev/null
TOOLS=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
rm -f "$OUT/engine.zip"
# What it was built with; the APK has it as assets/build.txt (docs/reproducible.md)
{
  echo "love2d/love-android $COMMIT"
  echo "Android NDK $(sed -n "s/^ *ndkVersion '\(.*\)'.*/\1/p" "$SRC/app/build.gradle")"
  echo "Android build tools ${TOOLS##*/}"
  "${JAVA_HOME:+$JAVA_HOME/bin/}javac" -version 2>/dev/null
} > "$OUT/build.txt"
cat "$OUT/build.txt"
python3 - "$SRC/app/build/outputs/apk/embedNoRecord/release/app-embed-noRecord-release-unsigned.apk" "$TOOLS/lib/apksigner.jar" "$OUT/build.txt" "$OUT/engine.zip" "$HERE/.." <<'PY'
import hashlib, pathlib, sys
sys.path.insert(0, sys.argv[5])
from release import write_zip
files = [(name, pathlib.Path(file).read_bytes()) for name, file in zip(("engine.apk", "apksigner.jar", "build.txt"), sys.argv[1:4])]
write_zip(sys.argv[4], files)
for name, data in files:
    print(name, len(data), hashlib.sha256(data).hexdigest())
PY
ls -l "$OUT/engine.zip"
