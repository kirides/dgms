# Android

Each [release](https://github.com/kirides/dgms/releases/latest) has the APK, `digital-world.apk`. Open it on the device and allow the installation.

The app is LÖVE 12 with a loader that fetches the game, so a new version of the game needs no new APK. It is made for 64-bit ARM; [other processors](#other-processors-and-the-universal-apk) are possible.

## Building

The workflow "Release" does this for each release, see [the key on GitHub](#the-key-on-github). At home:

1. Build the engine package on Linux, with the Android SDK, the NDK and JDK 17 or later:

       ANDROID_HOME=/path/to/sdk tools/android/engine.sh

   This makes `build/android/engine.zip`.

2. Make a signing key and the APK. This needs Python and Java:

       python tools/android/wrapper.py --new-key --apk digital-world.apk

   Leave out `--new-key` from then on.

**Keep a copy of the key** in `~/.digital-world-android`. Android updates the app only with the same key; otherwise it has to be uninstalled, and its saves go with it.

Both steps are needed again only when LÖVE, the loader or the icon change.

### The key on GitHub

The workflow signs with the key in two secrets of the repository:

| Secret | What |
|---|---|
| `ANDROID_KEY_P12_BASE64` | `key.p12` in Base64 |
| `ANDROID_KEY_PASSWORD` | what is in `password.txt` |

Only the step that signs gets them. Before it signs, it compares the certificate with `SIGNER` in `.github/workflows/release.yml`; without the secrets, or with another
key, the release stops before anything is published. A fork needs its own key and its own `SIGNER`; `wrapper.py --signer x` prints the right value.
The APK that a pull request offers for trying has a key made on the spot, so it can't be installed over the real app.

### Other processors

The APK is for 64-bit and 32-bit ARM. It can be made for others, too:

    tools/android/engine.sh -Pabis=all
    python tools/android/wrapper.py --apks FOLDER

The first compiles LÖVE once each for `arm64-v8a`, `armeabi-v7a` (32-bit ARM) and `x86_64`, without the option only for the first two; single ones can be named with commas between them, 32-bit `x86` too.
The second makes an APK for each and `digital-world-universal.apk`, which holds all of them. It only packs, so the universal APK takes seconds.
What is already compiled in `build/android/love-android` is not compiled again.

| Option | What |
|---|---|
| `--server URL` | another [update channel](updates.md) to begin with |
| `--repo FOLDER --url URL` | adds the APK to an F-Droid repository, a folder of plain files, instead of writing it with `--apk` |
| `--abi all` | which processors the APK of `--apk` or `--repo` is for, by default `arm64-v8a,armeabi-v7a` |
| `--engine FILE` | another engine package; named several times, it joins packages built apart, for example on several machines |
| `--game` | puts the game of this checkout into the APK, as in a release, so that the first start needs no connection |
| `--signer SHA256` | stops when the certificate of the key is not this one |
| `--key FOLDER` | another folder for the key |

## Using it

- Tap while the app searches for updates to open its settings: update channel, list of versions, search again.
- Games and saves are in the app's own storage. They survive updates, but not uninstalling, so export saves that matter.
- If Android closes the app in the background, the next start goes on from there, or from before the talk or battle that was running.

## Notes for developers

- Pictures and sound are made in C++, with the same source as on the [PS Vita](vita.md) (`tools/vita/`, built by `tools/android/native/`).
  The zip of the game brings its own for both kinds of ARM (`tools/native/library.sh`), which goes first, so new C++ needs no new APK.
- Text, the sprites of the field, and boxes and panels are drawn in C++, too, with the same source as on the PS Vita (`tools/vita/draw.cpp`). It uses
  LÖVE's own classes, so it is a library of its own (`draw.so` in the zip) that only fits the LÖVE it was made for. `LOVE` in `src/cpp.lua` counts the
  versions of that, and `tests/test_cpp.lua` checks that the app and the library name the same one. Anywhere else, Lua draws.
- When the game needs something new from the app, raise `WRAPPER` in `tools/android/loader/loader/versions.lua` and `NEEDS` in `tools/release.py`.
  Older apps then keep their last version and say that they are too old.
- The app uses the loader's `conf.lua`, not that of the game.
- The loader counts in px (`usedpiscale = false`), so the game draws straight into the window (`V.direct` in `src/core/view.lua`).
  Apps from before 2026-12-24 count in larger units and draw through a canvas.
- It targets SDK 36 on purpose. From 37 on, Android 17 blocks servers in the home network until the player allows it, and LÖVE does not ask.
- It draws with OpenGL, because LÖVE's Vulkan does not survive losing the window to another app or the file dialog.
