# Digital World

A single-screen, widescreen engine for four Nintendo DS games, written in Lua on [LÖVE](https://love2d.org).
It contains no ROMs: you import your own.

| Game | ROM |
|---|---|
| Digimon World DS | US |
| Digimon World Dawn, Digimon World Dusk | US |
| Digimon Story: Lost Evolution | Japanese, or with the English fan translation "Operation Decoded" |

This is a prototype. [What works](docs/status.md), [open questions](OPEN_QUESTIONS.md).

## Features

- Both DS screens on one, from 4:3 to 21:9
- Keyboard, mouse, controller and touch
- English and German
- Imports `.sav` files of the original games and exports them again
- Any number of save slots, with backups
- Fast forward up to 10x, several UI themes, [mods](data/mods/README.md)
- Updates itself from GitHub, a web server or a folder

## Running it

| Platform | How | Needs |
|---|---|---|
| Windows | Download `digital-world.love` from the [releases](https://github.com/kirides/dgms/releases) and open it with `love.exe` | LÖVE 12 |
| Android (arm64) | [Build the APK](docs/android.md) and install it | |
| PS Vita | [Build the VPK](docs/vita.md) and install it with VitaShell | homebrew, `libshacccg.suprx` |
| Browser | `python tools/web/build.py --serve`, then open http://localhost:8000 ([hosting it](docs/web.md)) | Python |
| From source | `love .` in this folder, or `love . --demo` to try it without a ROM | LÖVE 12 |

LÖVE 12 has no stable release yet. Take a build from [LÖVE's GitHub Actions](https://github.com/love2d/love/actions), which needs a GitHub login.
Linux and macOS should work like Windows, but are not tested regularly.

On the first start, choose your `.nds` file in the launcher or drop it on the window. It is needed only once.

## Documentation

- [Playing](docs/playing.md): importing, saves, controls, bug reports
- [Updates](docs/updates.md): update channel, publishing a release
- Platforms: [Android](docs/android.md), [PS Vita](docs/vita.md), [browser](docs/web.md)
- [Development](docs/development.md): code layout, command line switches, tests
- [Performance](docs/performance.md): the overlay and what its numbers mean
- [Languages](lang/README.md), [mods](data/mods/README.md), [UI themes](src/ui/look/README.md)
