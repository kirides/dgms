# Android

The app is LÖVE 12 with a loader that fetches the game, so a new version of the game needs no new APK. Android arm64 only.

## Building

1. Build the engine package on Linux, with the Android SDK, the NDK and JDK 17 or later:

       ANDROID_HOME=/path/to/sdk tools/android/engine.sh

   This makes `build/android/engine.zip`.

2. Make a signing key and the APK. This needs Python and Java:

       python tools/android/wrapper.py --new-key --apk digital-world.apk

   Leave out `--new-key` from then on.

**Keep a copy of the key** in `~/.digital-world-android`. Android updates the app only with the same key; otherwise it has to be uninstalled, and its saves go with it.

Both steps are needed again only when LÖVE, the C++ for the pictures, the loader or the icon change.

For other processors than 64-bit ARM, name them: `tools/android/engine.sh -Pabis=arm64-v8a,armeabi-v7a,x86_64`.
`x86` is possible, too. Each adds about 7 MB; one alone gives an APK for that one.

| Option | What |
|---|---|
| `--server URL` | another [update channel](updates.md) to begin with |
| `--repo FOLDER --url URL` | adds the APK to an F-Droid repository, a folder of plain files, instead of writing it with `--apk` |
| `--key FOLDER` | another folder for the key |

## Using it

- Tap while the app searches for updates to open its settings: update channel, list of versions, search again.
- Games and saves are in the app's own storage. They survive updates, but not uninstalling, so export saves that matter.
- If Android closes the app in the background, the next start goes on from there, or from before the talk or battle that was running.

## Notes for developers

- Pictures are converted in C++, with the same source as on the [PS Vita](vita.md) (`tools/vita/pictures.cpp`, built by `tools/android/pictures/`).
  Apps without it do the same in Lua, only slower.
- When the game needs something new from the app, raise `WRAPPER` in `tools/android/loader/loader/versions.lua` and `NEEDS` in `tools/release.py`.
  Older apps then keep their last version and say that they are too old.
- The app uses the loader's `conf.lua`, not that of the game.
- The loader counts in px (`usedpiscale = false`), so the game draws straight into the window (`V.direct` in `src/core/view.lua`).
  Apps from before 2026-12-24 count in larger units and draw through a canvas.
- It targets SDK 36 on purpose. From 37 on, Android 17 blocks servers in the home network until the player allows it, and LÖVE does not ask.
- It draws with OpenGL, because LÖVE's Vulkan does not survive losing the window to another app or the file dialog.
