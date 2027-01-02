# Digital World

A single-screen, widescreen engine for six Nintendo DS games, written in Lua on [LÖVE](https://love2d.org).
It contains no ROMs: you import your own.

| Game | ROM |
|---|---|
| Digimon World DS | US, or the Japanese Digimon Story |
| Digimon World Dawn, Digimon World Dusk | US, or the Japanese Digimon Story Sunburst and Moonlight |
| Digimon Story: Lost Evolution | Japanese, or with the English fan translation "Operation Decoded" |
| Digimon Story: Super Xros Wars Blue, Super Xros Wars Red | Japanese. Their texts stay Japanese, only the menus of the engine are in your language |

This is a prototype. [What works](docs/status.md), [open questions](OPEN_QUESTIONS.md).

## Features

- Both DS screens on one, from 4:3 to 21:9
- Keyboard, mouse, controller and touch
- English and German
- Imports `.sav` files of the original games and exports them again
- Any number of save slots, with backups, and [cross-save](#cross-save) between your devices
- Fast forward up to 20x, several UI themes, [mods](docs/modding.md), your own or those of others
- Updates itself from GitHub, a web server or a folder

## Running it

| Platform | How | Needs |
|---|---|---|
| Windows (64 bit) | Download [digital-world-windows-x64.zip](https://github.com/kirides/dgms/releases/latest/download/digital-world-windows-x64.zip), unpack it and start `Digital World.exe` | |
| Android (64-bit and 32-bit ARM) | Download [digital-world.apk](https://github.com/kirides/dgms/releases/latest/download/digital-world.apk) and open it on the device ([details](docs/android.md)) | |
| PS Vita | Download [digital-world.vpk](https://github.com/kirides/dgms/releases/latest/download/digital-world.vpk) and install it with VitaShell ([details](docs/vita.md)) | homebrew |
| Linux, macOS | Download [digital-world.love](https://github.com/kirides/dgms/releases/latest/download/digital-world.love) and open it with LÖVE; not tested regularly | LÖVE 12 |
| Browser | `python tools/web/build.py --serve`, then open http://localhost:8000 ([hosting it](docs/web.md)) | Python |
| From source | `love .` in this folder, or `love . --demo` to try it without a ROM | LÖVE 12 |

The Windows zip, the APK and the VPK bring LÖVE along. Elsewhere, LÖVE 12 has no stable release yet: take a build from [LÖVE's GitHub Actions](https://github.com/love2d/love/actions), which needs a GitHub login.

On the first start, choose your `.nds` file in the launcher or drop it on the window. It is needed only once.

## Cross-save

Play on one device and go on with the same save on another. [Syncthing](https://syncthing.net) carries the saves, without a server or an account.
"Cross-save" in the launcher sets it up once. After that, press "Sync now" before and after you play.

<details>
<summary><b>Windows, Linux</b></summary>

1. In Syncthing, share an empty folder with your other devices. Give it the folder ID `dgms-saves`.
2. "Cross-save", "Choose a folder": take that folder.
3. "Sync now".

<img src="docs/images/cross-save/pc-folder.png" width="49%" alt="Choosing the folder"> <img src="docs/images/cross-save/pc-sync.png" width="49%" alt="Sync now">

</details>

<details>
<summary><b>Android</b></summary>

1. "Cross-save", "Use this folder".
2. In your Syncthing app, share the same folder, with the folder ID `dgms-saves`.
3. "Sync now".

Not tried on a real phone yet.

<img src="docs/images/cross-save/android-folder.png" width="49%" alt="The proposed folder"> <img src="docs/images/cross-save/android-sync.png" width="49%" alt="Sync now">

</details>

<details>
<summary><b>PS Vita</b></summary>

The game talks to Syncthing on your computer or phone by itself. Both have to be in the same network.

1. "Cross-save", "Use this folder".
2. "Choose the computer": pick the one with Syncthing.
3. "Sync now". In Syncthing there, accept the new device and share the folder `dgms-saves` with it.
4. "Sync now" again.

<img src="docs/images/cross-save/vita-folder.png" width="49%" alt="The proposed folder"> <img src="docs/images/cross-save/vita-computer.png" width="49%" alt="Choosing the computer"> <img src="docs/images/cross-save/vita-sync.png" width="49%" alt="Sync now">

</details>

Played on two devices in between? You choose which save goes on, and the other one is kept. [More about cross-save](docs/crosssave.md)

## Documentation

- [Playing](docs/playing.md): importing, saves, controls, bug reports
- [Cross-save](docs/crosssave.md): the same saves on several devices
- [Updates](docs/updates.md): update channel, publishing a release
- [Reproducible builds](docs/reproducible.md): build a release again and compare it with the download
- Platforms: [Android](docs/android.md), [PS Vita](docs/vita.md), [browser](docs/web.md)
- [Development](docs/development.md): code layout, command line switches, tests
- [Performance](docs/performance.md): the overlay and what its numbers mean
- [Languages](lang/README.md), [writing mods](docs/modding.md) with [examples](examples/README.md), [built-in mods](data/mods/README.md), [UI themes](src/ui/look/README.md)
