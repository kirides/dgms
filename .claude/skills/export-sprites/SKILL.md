---
name: export-sprites
description: Get sprites and pictures out of an original ROM as PNG files, for World DS, Dawn, Dusk, Lost Evolution and Super Xros Wars Blue/Red - battle sprites, portraits, walking sprites, menu sprites, icons, battle backgrounds, screens and places - or find out which number a picture has and how it is animated. Use whenever a picture of the original games is needed for comparing, modelling, finding a number for the code, or looking at what a ROM has.
---

# Exporting sprites

`tools/sprites.lua` reads a ROM with the readers of the engine, so what it writes is what the game shows. It needs LuaJIT, no LÖVE, no import and no window, and it changes nothing outside its folder.

    luajit tools/sprites.lua ROM FOLDER [KIND[=NUMBERS] ...]
    luajit tools/sprites.lua game.nds out battle=12-20,45 portraits

Run it in the root of the repository. It recognizes the game by the ROM. Without a kind it writes everything: 3,500 to 6,300 files, 90 to 210 MB and one to three minutes for a game. With numbers it takes a few seconds. Kinds can run side by side, each in a process of its own.

**The pictures belong to the games.** `FOLDER` lies outside the repository, and nothing of it goes into commits, pull requests, resource packs, mods or releases. ROMs are only read; work on a copy when a tool writes.

## What comes out

`FOLDER/<game>/<kind>/<number>-<name>.png`, and `index.tsv` in each folder with one line for each file: file, number, name, width and height of **one** picture, how many pictures, how many beside each other, notes.

A sprite with several pictures is one sheet: boxes of the same size, from left to right, then down. Picture `n` (from 0) is at column `n % across`, row `floor(n / across)`. The notes have the animations as `picture*ticks`, a tick is 1/60 s, and `m` means mirrored.

| Kind | Number | Notes |
|---|---|---|
| `battle` | species, `content.species` | `stand`, `attack`, `hurt`, and the point of the box that stands on the ground |
| `portraits` | species | the number of its menu sprite |
| `field` | `content.fieldSprite` | animations 0 to 7 stand, 8 to 15 walk, one for each direction (`M.DIRS` in `src/rom/fieldsprites.lua`) |
| `menu` | `content.menuSprite` | what is known by name is in `data/games/<id>/sprites.lua` |
| `items` | the first item that has the picture | the games have one for each sort of item, not for each item |
| `behind` | `content.battlefield` | `-front` is what stands in front of the enemies |
| `screens` | World DS, Dawn, Dusk: only a count, the name is that of the file. Others: number of the table | whole pictures of a screen |
| `places` | the **picture** of a place; the notes name the first place that shows it | one file for each layer, back to front |

To find the number of something you have seen: export the kind, join the files to one overview picture, look at it, then export that number alone.

## By game

| Game | Battle sprites and portraits | Walking sprites | Menu sprites | Readers |
|---|---|---|---|---|
| World DS, `dwds` | 339 and 391, of species 0 to 425 | 1102 | 1099 | `src/rom/dwds.lua`, `maps.lua` |
| Dawn and Dusk, `dawn`, `dusk` | 706 and 778, of 0 to 777 | 909, up to 932 | 1627 | `dwpak.lua`, `dwmaps.lua` |
| Lost Evolution, `lostevo` | 904 each, of 54 to 957 | 720, up to 1011 | 3025 | `lostevo.lua`, `lemaps.lua` |
| Super Xros Wars, `xrosblue`, `xrosred` | 1057 each | 600, up to 903 | 2647 | `superxros.lua`, and those of Lost Evolution |

Numbers mean something else in each game: always export from the ROM of the game that the code is for.

**World DS.** Every sprite has files of its own: `dat/BTCHR/<n>.a .c .p .l` (battle), `dat/MCHR/` (walking), `dat/spr/` (menus), `dat/BTMAP/` (behind battles), `dat/bg/` (screens), `dat/MAP/` (places). Tables in the program say which files make a sprite (`arm9` in `data/games/dwds/game.lua`), so the number of a sprite is not that of its file.

**Dawn and Dusk.** The same formats, but battle, walking and menu sprites are packed: `dat/BTCHR.PAK`, `dat/MCHR_*.PAK`, `dat/SPR_*.PAK`. Japanese ROMs have single battle files. All pictures are the same in both but for some menu sprites: those are there twice, golden and purple, and each ROM gives its own under the same number. Species with `content.species[n].boss` are enemies of the story.

**Lost Evolution.** One archive for everything that moves: `SPR_NCGR`, `SPR_NCLR`, `SPR_NCER` and `SPR_NANR.PAK` hold tiles, colours, cells and animations under the same number. So `menu` has every sprite there is, and `field` only those of Digimon and people, with names. Screens are in `BG_*.PAK`, places in `MAP_*.PAK`. Names come from `lang/en`. Pictures with words are Japanese; for English ones use a ROM with the fan translation. There are no pictures of items.

**Super Xros Wars Blue and Red.** The program of Lost Evolution with other tables, see the head of `src/rom/superxros.lua`. Both ROMs have the same pictures, so one export is enough. Species 0 to 396 are Digimon, the rest enemies. There are no pictures of items.

## What is not in it

- **Effects of skills**: `content.skillFx`, `src/rom/skillfx.lua` and `leeffects.lua`. Many are menu sprites, those are in `menu`.
- **Films**: `src/rom/film.lua`. **Letters**: `src/rom/font.lua`.
- **What moves in pictures of places and behind battles**: colours that go round (`map.cycles`) and tiles that change (`changes`). The files show the first state.
- **Blending**: a layer that the game draws half see-through is written as it is stored.

When one of these is needed, add a kind to `tools/sprites.lua` with the reader that is there, instead of a script of your own.

## When something is wrong

- An error names kind and number, and the others go on. Where a table has no length, `all()` stops at the first numbers without a picture; a picture of noise at the end of a kind lies behind the table.
- `not enough memory`: LuaJIT with 32 bits has 2 GB. Export kind by kind.
- After a change to a reader compare before and after with `tests/check_content.lua`, and raise `VERSION` in `src/diskcache.lua`.
- For all walking sprites with their numbers on a few pages, and lists of species, skills, items and places, there is also `luajit tools/modlists.lua ROM FOLDER`.
