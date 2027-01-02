---
name: measure-speed
description: Measure how fast the game is and compare two versions - work for a picture, pauses at new places, memory and garbage - on this PC, on an Android phone over adb, or on a PS Vita. Use when something stutters or is slow, before and after any change meant to make the game faster, when a feature draws or computes in every picture, and before claiming a number about speed.
---

# Measuring speed

A PC draws a picture of this game in less than a millisecond, so "it runs fine here" says nothing. What counts are the weak devices: an old phone with 32 bits, the slow cores of a new one, the Vita. `docs/performance.md` says what has been found out already, and what was tried and rejected. Read it before having an idea.

## Compare two versions

    git worktree add ../old origin/main
    python tests/speed.py ../old . --places 12
    python tests/speed.py ../old . --game dwds --library FOLDER --native FOLDER --places 12

It shows the same screens in each: map, walking, menu pages, battle, and new places with `--places`. The versions take turns. It runs hidden and muted, with a save folder of its own, and without the Lua compiler, as on phones.

- **work** is the time the processor works on a picture, in ms, **p95** and **worst** are the slow ones among them. A change that lowers the mean and raises the worst is no gain.
- **+-** is how far two rounds of the same version are apart. A difference that is not clearly larger means nothing: take more `--rounds`. Never report it as a gain.
- **KB** is garbage per picture, **calls** are draw calls. Both hardly change from run to run, so they tell more about a small change than the time does.
- The demo hides costs. Measure a real game as well, and with the C++ (`--native`: the artifact `engine-native` of the workflow "Packages", or `tests/native.py --out`).
- `--set key=value` compares settings: run it twice.
- Numbers of a PC are for comparing only. Do not turn them into milliseconds of a phone.

Nothing else may run meanwhile: no other tests, builds or games, on the phone neither. Ask when somebody else uses the computer or the device.

**Where does the time go?** `python tests/garbage.py` names the lines that make garbage and call LÖVE most. `python tests/memory.py` shows whether memory grows. The overlay (F3, `perf.txt`) and the lines `pause` in `log.txt` are what players can send.

## On an Android phone

Once, from the APK of a release, with an engine package for `apksigner.jar` (`tools/android/engine.sh`, or the artifact `engine-android` of "Packages") and Java:

    python tests/speed.py --make-app digital-world.apk ../test.apk --engine engine.zip
    adb install ../test.apk

The app "Digital Speed" lies beside the real one and has its own saves. Never test in the app the player uses, and ask before installing anything on a device that is not yours. Then

    python tests/speed.py ../old . --android SERIAL --native FOLDER
    python tests/speed.py ../old . --android SERIAL --native FOLDER --cores slow

- Screen on and unlocked, the phone charged and cool, no other app in front.
- **Compare Mcycles**, not ms: a phone that has little to do lowers its clock, and the same work then takes longer. The column "change" does. MHz is the mean clock of the core; where a phone does not tell it, both are 0 and "change" is about time. A slowdown put in on purpose once looked 3 % faster in ms on one page, and 16 % slower in cycles.
- Without `--full` the phone shows 60 pictures a second, as in play. `--full` shows how much room is left, but heats it up.
- `fps` below 60 with little work means that the graphics chip is the limit: fewer px help there (resolution of the 3D places), less Lua does not.
- `--cores slow` keeps the game on the slow cores. 60 pictures per second there is the goal. On phones whose cores are all alike it changes nothing.
- Every run begins without the pictures that the game keeps on the disk, as on a first visit, so new places are at their slowest.
- Without `--native` the phone does in Lua what players have in C++.
- At the end: `adb uninstall io.github.kirides.digitalspeed`.

## On the PS Vita

Only the console itself counts, the emulator says nothing about speed. Switch on the overlay (right stick to the left, or the setting), play the same minutes with both versions, and compare `perf.txt`. `docs/vita.md` explains its columns. Turn the Lua compiler and the clock settings to the same in both.

## Before believing a number

- Did it measure what you think? Put something slow in on purpose (a loop in `love.draw`) and see it in the table.
- Look at a picture of the same screen: a version that draws nothing is fast.
- Is it the same scene? Same seed, same team, same language, same size.
- Do not measure while taking pictures or with the debugger.

Write into the pull request: device, game, screen, before and after, how often, and what was **not** measured. Put lasting findings into `docs/performance.md`, also ideas that did not work, with their numbers. A gain that nobody can measure is no reason for code that is harder to read.
