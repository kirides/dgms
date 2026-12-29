# Cross-save

Go on with the same game on another device: Windows, Linux, Android and PS Vita. The saves travel through a folder that [Syncthing](https://syncthing.net) keeps
the same on all devices. Any other program that does this works as well. There is no server and no account.

It has been tried on a real PS Vita. Android and Windows have not been tried yet.

## Setting it up

**Windows, Linux.** Make a folder for the saves and share it in Syncthing. For a PS Vita it needs the folder ID `dgms-saves`. In the launcher choose
"Cross-save", "Choose a folder", and take that folder. Not the save folder of the game itself.

**Android.** "Cross-save" proposes the folder `Android/media/io.github.kirides.digitalworld`, which other apps can reach. Use it, and add the same folder in
Syncthing. Another folder only works if Android lets the game write there.

**PS Vita.** Syncthing does not run there, so the game speaks its language itself:

1. Choose "Cross-save" and use the proposed folder `ux0:data/dgms-sync`, or "Choose a folder" for another one. It must hold nothing but the saves, since
   everything in it goes to the other devices.
2. "Choose the computer" lists the devices with Syncthing in the same network. Pick one.
3. "Sync now". The computer does not know the Vita yet, and the launcher says so. In Syncthing on the computer, accept the new device and share the folder
   `dgms-saves` with it.
4. "Sync now" again.

**Browser.** A page cannot open a folder. Export the save there and import it elsewhere, or the other way round.

## Using it

Press "Sync now" when you stop playing on one device and before you go on with another. Nothing is exchanged by itself, and the game opens the folder only for
that moment. Syncthing needs a while to pass the files on; if a save is not there yet, the launcher says so.

- A newer save takes the place of the old one, which goes to the backups. A playthrough that is not there yet gets a free slot.
- If you played on two devices without syncing in between, you choose which save goes on. The other one gets a slot of its own.
- Deleting a save asks whether to delete it on this device or on all. A deleted save goes to the backups. One that was played on elsewhere since then stays.
- A copy in another slot is a playthrough of its own.
- Settings, mods and imported games are not exchanged. If a mod is missing, the launcher says what it takes with it, as always.

![What came of it: a newer save and a new one](images/cross-save/result.png)

![Played on two devices: which save goes on?](images/cross-save/conflict.png)

## In the folder

Each file is written by one device only, so two devices never change the same one. `<device>.dwsync` lists what a device has, and
`<device>-<playthrough>-<number>.dwsave` is a save as "Export" writes it. A missing file deletes nothing. Files of others are read as data and never run.

Which of two saves is newer is counted, not taken from the clock: each device counts how often it has saved a playthrough (`src/playthrough.lua`).
The rules are in `src/sync.lua`, checked by `luajit tests/test_sync.lua`.
