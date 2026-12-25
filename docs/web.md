# Browser

    python tools/web/build.py --serve

builds the browser version into `build/web` and shows it at http://localhost:8000.

## Hosting

`build/web` is a folder of plain files. Any web server can host it, also in a subfolder and without special headers.

    python tools/web/build.py --to X:\www\dgms

builds it and copies what has changed into the folder of the web server. The folder is remembered, so later `--to` alone is enough. Other files there stay as they are.

Over `https` or on localhost it can be installed as an app and then starts without a connection.
At each start it looks for a newer version on its server and offers it at the top of the screen.

## Using it

- ROM and saves are kept in the browser's storage, the ROM compressed to 26 to 30 MB. Clearing the site's data deletes both, so export saves that matter.
- Only one tab can run the game at a time.
- Controllers appear after the first button press. `?--pad` at the end of the address shows what the browser reports of them.
- On a phone the game goes full screen at the first tap, and the phone's "back" goes one step back in the game.
- [Command line switches](development.md#command-line-switches) go into the address: `http://localhost:8000/?--demo&--battle`.

## How it runs

It uses [love.js](https://github.com/Davidobot/love.js), which is LÖVE 11.5 with plain Lua and no LuaJIT.
`--js` builds it without love.js, as an experiment: the Lua code becomes JavaScript and draws with WebGL 2, see [tools/web/native](../tools/web/native/README.md).
