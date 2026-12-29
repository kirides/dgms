# Syncthing client

`tools/syncthing` is a small [Syncthing](https://syncthing.net) device in C++, for systems Syncthing does not run on, such as the PS Vita.
On the Vita it is part of the engine and used for [cross-save](crosssave.md) (`tools/vita/sync.cpp`, `src/syncvita.lua`).

Syncthing itself is written in Go, which has no version for the Vita. The client is therefore written anew from the
[description of the protocol](https://docs.syncthing.net/specs/bep-v1) and checked against the real Syncthing. It knows nothing of the game or of LÖVE, so that
another homebrew app can use it too. It needs OpenSSL 1.1.1 and BSD sockets.

## What it does

- Finds devices with Syncthing in the same network, and has a key and a device ID of its own like any other device.
- Keeps one folder the same in both directions: new, changed and deleted files, while it is connected.
- When a file was changed on both sides, the later one stays and the other becomes a `.sync-conflict-` copy, as in Syncthing.
- Checks each block before a file is replaced. An interrupted transfer changes nothing.
- With `once`, it ends when both sides are the same, or as "stuck" when nothing has moved for 30 seconds.
- Stops when the folder is not the one of last time (`.stfolder` is missing), so that a missing memory card deletes nothing elsewhere.

What it leaves out: folders inside the folder, several folders at once, other networks (global discovery and relays), encrypted folders, and being called by others.

## Trying it

    g++ -std=c++11 -O2 tools/syncthing/*.cpp -lssl -lcrypto -o dgms-sync
    ./dgms-sync HOME look                                        # devices in the network
    ./dgms-sync HOME run ID HOST:22000 dgms-saves FOLDER once

The first `run` ends with "stranger": Syncthing on the other side now shows the new device. Add it there, share the folder with the ID `dgms-saves` with it, and run it again.

## Tests

`python tests/syncthing.py SYNCTHING` runs it against the real Syncthing on the same computer, about a minute. With `vita` behind it, only what the launcher of the Vita does with it, a few seconds.
