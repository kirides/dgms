# Playing

## Importing a game

Choose the `.nds` file in the launcher or drop it on the window. It may be packed as `.zip`, `.7z`, `.gz` or `.tar.gz`, also with several games in one file.

The import is stored in `library/<game>/` in the save folder, and the ROM is not needed after that. When a newer version of the engine needs more data,
it reads the ROM again by itself if the file is still in its old place; otherwise the launcher asks for it.

The save folder on Windows is `%APPDATA%\LOVE\dwds-engine`.

## Saves

Each game has any number of slots. A slot can be exported, copied, deleted and restored from its last ten backups. Saving from the menu backs up what was in the slot.

| Format | For |
|---|---|
| `.dwsave` | this engine, holds everything |
| `.sav` | the original game, on flash cards and in emulators such as melonDS. Give it the name of the ROM file and put it next to it |
| `.zip` | both; importing it takes the `.dwsave` |

`.sav` and `.dsv` files of the original games can be imported.

To go on with a game on another device, see [cross-save](crosssave.md).

## Controls

| Action | Keyboard | Controller |
|---|---|---|
| Move | WASD, arrows | left stick, D-pad |
| Confirm | Enter, Space, Z | A |
| Back | Esc, X, Backspace | B |
| Menu | Tab, C | Start, Y |
| Previous / next tab | Q / E | LB / RB |
| Minimap, farm, swipe | V | Back |
| Fast forward on / off | F | right stick click |
| Faster / slower | + / - | RT / LT |
| Performance overlay | F3 | |
| Fullscreen | F11 | |
| Switch 2D and 3D | G | |

Click or tap a spot to walk there. Touch screens also get a stick and buttons; `>>` turns fast forward on and off, also in battle.
With the setting "Minimap: swipe", drag the place with a finger or the mouse to look around, as on the DS; let go and the view returns.

In [areas in 3D](modding.md#areas-in-3d) the camera is free: turn it with Q and E (LB and RB), the right stick, or by dragging with the mouse or a finger, and bring it nearer with the mouse wheel or two fingers.
Q and E together bring back the usual view. "View in 3D" in the settings holds it still, or puts the camera close behind the player: there up is always away from the camera.
G switches between 3D and the pictures of the game at any time, to compare them.
With a controller, battles show the button for it at the top.

Controls can be changed in the settings. They are kept in `bindings.lua` in the save folder; the defaults are in `data/input.lua`.
Button prompts follow the device used last: Xbox, PlayStation 3 to 5, Vita, Switch, Steam Deck, keyboard or touch.

## Reporting a bug

Choose "Report a bug" in the launcher, on the System page of the menu or on the error screen. The report holds the last four logs, the kind of device,
your settings and where you are in the game. It holds no ROM and no save, and nothing is sent by itself.

- Windows: saved as a `.zip` where you choose.
- Android: shared, or saved to Downloads.
- Browser: downloaded as a `.zip`, or shared as text.

It can also be copied as text. The current log is `log.txt` in the save folder, older ones are in `logs/`.

## Mods

Under a game in the launcher, "Mods" lists the built-in ones and those you have imported. All are off at first. "Import a mod" takes a `.zip`; you can also drop it on the
launcher. Mods are applied from top to bottom, and "Sort automatically" puts them into the order they ask for. (!) marks one with a problem; open it to read what is wrong.

When a mod is off or gone, your save still works. The launcher says what is missing and which mod it is from; Digimon and items wait in the save and come back with the mod.
A `.sav` for the original game leaves out everything from mods.

[Writing mods](modding.md)
