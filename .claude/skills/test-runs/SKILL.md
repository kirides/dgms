---
name: test-runs
description: Run the game to see or measure something - screenshots, scripted input, a story played by itself, random players, two versions compared - hidden, without sound and out of reach of the player's saves. Use before every start of LÖVE with this game, also for "just a quick look", and when choosing which tests a change needs.
---

# Test runs

Whoever works on this PC may be playing, listening or saving at the same time. So every run of the game:

1. **has a save folder of its own.** The usual one is that of the player. Saves and settings are written there at once, and a run has overwritten real saves before. A changed `APPDATA` does not help: LÖVE 12 on Windows ignores it. Only another `t.identity` in `conf.lua` does, in a copy of the game.
2. **makes no sound.** A hidden window is still heard.
3. **shows no window** and takes no focus.
4. **ends by itself** and deletes its copy and its save folder, which may hold ROMs of 64 MB each.

`tests/play.py` does all four. Do not start `love .` for a test.

## A look at the game

    python tests/play.py --out ../look -- --demo --quick --auto=wait1.5,menu --shot=menu.png@4 --quit=5
    python tests/play.py --out ../look --library FOLDER --set language=de -- --game=dawn --fresh --quick --shot=field.png@8 --quit=9

Behind `--` stand the switches of the game, see `docs/development.md`. Pictures, `log.txt`, saves and what was printed (`said.txt`) are in `--out` afterwards. It fails after an error, when the game does not end in time, and when a picture is missing. Then **look at the pictures**: "fine" only says that it ran.

- `--library` is a LÖVE save folder with imported games. It is only read, so the player's own may be named. `--save FILE` copies a save in.
- `--set key=value` is a setting of `src/settings.lua`, for themes, languages and battle screens.
- `--folder` plays another checkout or an unpacked release.
- `--auto` begins after 0.8 s and is slower than it reads: pages slide in. Take a second picture later rather than guess, such as `--shot=a.png@4 --shot=b.png@7`. In PowerShell put the whole switch in quotes, otherwise the commas split it.
- Use `--size=640x360` and `--touch` for what a phone shows, and both languages for new texts.
- A picture takes 0.1 to 0.2 s itself. Never measure time in a run that takes pictures.

For a program of your own in Python, take `hidden.run` from `tests/hidden.py`, and `own_copy` and `forget` from `tests/shots.py`.

## Which test for which change

| Change | Test |
|---|---|
| Any | the unit tests, below |
| What is drawn, on purpose | `tests/play.py`, and look |
| What must look the same as before | `python tests/shots.py OLD NEW` |
| Input, menus, anything that could crash | `python tests/fuzz.py --runs 20`, with `--games` and `--library` for real games |
| Saves, `src/heal.lua` | the same with `--broken` |
| Readers, `src/rom/` | `tests/check_content.lua` before and after, `tests/check_locate.lua` |
| Story scripts | `--story`, options in `tests/story.lua` |
| What runs in every picture | `python tests/speed.py OLD NEW`, `python tests/garbage.py`, `python tests/memory.py`: the skill `measure-speed` |
| C++ of the pictures and the sound | `python tests/native.py`: the skill `native-pairs` |
| How menus look | the skill `ui-themes` |
| Texts | `tests/test_lang.lua`: the skill `translations` |
| Rules and pictures of the originals | the skill `compare-originals` |
| A setting | the skill `game-settings` |

On Windows the Python tests need `--love` with the path of `lovec.exe` when LÖVE is not in `PATH`; `play.py` finds the usual folder by itself. `OLD` for `shots.py` is a second checkout, `git worktree add ../old origin/main`.

**All unit tests** need only LuaJIT, no LÖVE and no ROM:

    python tests/all.py
    python tests/all.py farm --luajit PATH

It shows what failing tests say. Run those once on `origin/main`, too, to see whether the mistake is yours. A loop over the files in Git Bash may hang on Windows.

A new test is worth something only when it fails for the mistake: put the mistake in, see it fail, take it out.

## Rules for longer runs

- Split them into parts that run at the same time, but leave cores free, and do not measure speed meanwhile.
- End only programs you started, by their process. Never by name: the other `love` may be that of the player.
- ROMs and pictures of the games stay out of the repository, pull requests and comments. Pictures of `--demo` are fine.
- Say in the pull request what was run and what was not.
