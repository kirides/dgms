# Building a release again

The same source gives the same files, byte for byte, so anyone can check that a download was made from the source in this repository.

## What makes sure of it

- LÖVE and its libraries are pinned by commit, ccache by checksum. VitaSDK is pinned to a release, whose packages can still get fixes.
- The linker writes no time, and the programs hold no folder of the machine that built them.
- LÖVE for Android and its libraries are pinned by commit, Gradle, the NDK and the libraries from Maven by the versions that LÖVE names.
- The C++ libraries are built on Ubuntu 24.04 with its compilers, the one for Android with NDK 27 (`build.txt` names the exact one); LZ4 is pinned by checksum.
- The zips have a fixed order and fixed dates. The version, which is the date and time of the release, is the only thing that depends on the clock.
- The root certificates of the Vita app are in the repository (`tools/vita/roots.pem`, from certifi).
- When an engine changes, the workflow "Packages" builds it twice, the second time from nothing and in another folder, and fails when the two differ.

`build.txt` in the packages (`assets/build.txt` in the APK) names the sources and tools an engine was built with. GitHub's machines get newer compilers from time to time, and another compiler gives
another engine, so compare `build.txt` first.

## Checking a release

1. Check out the commit of the release's tag.
2. Build the engines as in `.github/workflows/engines.yml`: `tools/windows/engine.sh` on Windows, `tools/vita/engine.sh`,
   `tools/android/engine.sh` and `tools/native/library.sh windows linux android` on Linux.
3. Pack them on Linux with the date and time of the version, here 2026.12.25-1223:

       export TZ=Europe/Berlin
       export SOURCE_DATE_EPOCH=$(date -d '2026-12-25 12:23' +%s)
       python3 tools/release.py --github kirides/dgms --index index.json --to build/release
       python3 tools/windows/package.py
       python3 tools/vita/package.py
       python3 tools/android/wrapper.py --new-key --key build/key --game --apk build/digital-world.apk

4. Compare the SHA-256 checksums with those GitHub shows beside each file of the release. Python with another zlib packs the same files a little differently;
   then compare what is inside. The APK always differs in its signature, because the key is not public, so compare its files, too.

Releases up to 2026.12.25-1223 were made before this and can't be compared.
