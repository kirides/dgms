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

Each release holds the Windows zip, the VPK, `digital-world.love` and the zip that installed apps fetch. The APK is missing, because it needs the signing key.
`.github/workflows/engines.yml` builds the engines for Windows and the Vita, once when something they are made of changes on `main`. They are kept between releases
(GitHub drops them after a week without use); when they have to be built again, a release takes some minutes longer. Anyone can build a release again and compare,
see [reproducible.md](reproducible.md).

## Publishing to a web server or folder

    python tools/release.py --to X:\www\digitalworld

packs this checkout and adds it to `index.json` in that folder. The folder is remembered, so later `python tools/release.py` is enough.
The last 15 versions are kept (`KEEP` in `tools/release.py`). `index.json` may name files on other servers by their full address.

## How the apps update

- At each start the app looks for a newer version, checks its checksum and starts it. Without a connection it starts the version it has.
- A version that stops with an error in its first 5 seconds is dropped, and the one before starts again.
- In the settings of the app the player can stay on one version, also an older one.
- The PC app (the Windows zip and `digital-world.love`) uses the same save folder as a checkout, so both share games and saves.

The browser version updates from its own web server, see [web.md](web.md).

Code: `src/channel.lua` reads the address, `src/ui/channelpage.lua` is the page, `src/textedit.lua` its text field.
