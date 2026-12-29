# Updates

The apps are LÖVE with a small loader (`tools/android/loader`) that fetches the game from an **update channel**. A checkout of this repository does not update itself.

## Update channel

Click the version at the top right of the launcher, then "Update channel". It can be:

- **A GitHub repository**, `https://github.com/<owner>/<name>`. It has to be public. The default is this one.
- **A web server**, `https://...` or `http://...`: the folder with `index.json`, or that file itself. A login can be part of the address
  (`https://name:password@server/folder`), which also works for WebDAV.
- **A folder**, `C:\folder`, `\\server\share`, `/folder` or `file://...`.

Whoever controls the channel decides what runs on the device. Use `https` and only sources you trust.

## Publishing on GitHub

Run the workflow "Release" from the Actions tab (`.github/workflows/release.yml`). It packs `main`, creates the release and writes `index.json` to the branch
`update-info`, which is what the apps read. Releases published by hand are added as well, deleted ones are removed, and pre-releases are ignored.

The page of the release shows the line typed as "What is new", the table of downloads, the notes of the first entry of the version history
(`lang/en/history/`, see `data/versions.lua`), the commits since the last release that came without a pull request,
the merged pull requests and a link to all changes. Their titles appear as they are, so write them for players. The text can be edited afterwards on the Releases page; that starts no workflow and changes nothing for the apps.

Each release holds the Windows zip, the APK, the VPK, `digital-world.love`, and what installed apps fetch: the zip of the game and the program of the Vita app. The APK needs the
signing key in the [secrets of the repository](android.md#the-key-on-github); without it there is no release.
`.github/workflows/engines.yml` builds the engines for Windows, Android and the Vita, once when something they are made of changes on `main`. They are kept between releases
(GitHub drops them after a week without use); when they have to be built again, a release takes some minutes longer. Anyone can build a release again and compare,
see [reproducible.md](reproducible.md).

## Publishing to a web server or folder

    python tools/release.py --to X:\www\digitalworld

packs this checkout, with the C++ in `build/native` and the Vita's program in `build/vita` if they were built, and adds it to `index.json` in that folder. The folder is remembered, so later `python tools/release.py` is enough.
The last 15 versions are kept (`KEEP` in `tools/release.py`). `index.json` may name files on other servers by their full address.

## How the apps update

- At each start the app looks for a newer version, checks its checksum and starts it. Without a connection it starts the version it has.
- A version that stops with an error in its first 5 seconds is dropped, and the one before starts again.
- In the settings of the app the player can stay on one version, also an older one.
- The PC app (the Windows zip and `digital-world.love`) uses the same save folder as a checkout, so both share games and saves.

### The C++ of the game

- **Windows, Linux, Android:** the zip of the game brings it, so it always belongs to the version that runs, also when an older one is chosen.
- **PS Vita:** it is part of the app's program. `index.json` names the program made for a version, and when the installed one is another, the app fetches it (7 MB)
  while the launcher is open. The next start tries it, and it replaces the old one after running for 10 seconds. If it does not get that far three times,
  the old one goes on. Apps up to 2026.12.25-1223 can't try it first and replace their program at once. If the app does not start any more, install the VPK
  again; games and saves stay.

LÖVE and the loader on Windows and Android, and the loader on the Vita, still need a new package.

The browser version updates from its own web server, see [web.md](web.md).

Code: `src/cpp.lua` finds the C++, `src/engine.lua` replaces the program on the Vita, `src/channel.lua` reads the address, `src/ui/channelpage.lua` is the page, `src/textedit.lua` its text field.
