# Built-in mods

This page is about the mods that come with the engine. Mods of others, which players import, are written against a stable
interface instead: [docs/modding.md](../../docs/modding.md).

A mod adds to a game without changing it: neither the ROM nor the tables in `data/games/`. It changes the tables of the
loaded game, every change is written down, and when the settings change all of it is taken back and applied anew.
Players switch mods on in the launcher under the saves of a game ("Mods"); the options are also on the page System.

| File | What |
|---|---|
| `data/mods/init.lua` | The mods there are, in the order they are applied |
| `data/mods/<id>/mod.lua` | What a mod is and its tables: ids and numbers only, no texts or pictures of a game |
| `src/mods/<id>.lua` | What it does with them, a function that gets `add` |
| `src/mods.lua` | The mod layer: applying, taking back, guests, saves |
| `lang/<code>/ui.txt` | Its words: `mod.<id>`, `mod.<id>.text`, for each option `mod.<id>.<option>` and `.text` |

`mod.lua` returns `id`, `game` (which game it is for, or a list of games), `from` (one of these has to be imported; leave it out for a mod that needs
no other game), `run` (the module) and `options`: `{ id, on }` for on and off, or `{ id, choices = { "a", "b" } }` for one of
several, the first one at first. A choice has its word in `mod.<id>.<option>.<choice>`, and `add.option` returns it. The rest
is up to the mod.

## Rules, so that mods can be combined

- Change the content only through `add`. `add.set(t, key, value)` changes one entry; never change a table that is there in
  place, set a new one.
- Add, don't replace. `add.evolution` keeps the lines there are and adds one more. What replaces belongs behind an option
  that is off at first.
- A Digimon or skill that a mod brings has a number from 10000 on, and the number belongs to the Digimon, not to the mod.
  `add.thing` returns the one that is there if another mod has brought it. Never give a number a new meaning: saves hold it.
  10000 to 10999 are the numbers of Dawn and Dusk plus 10000, for species and for skills. A mod with Digimon from another
  game uses those for what Dawn has too, and a new range for the rest (Lost Evolution: 11000 on).
- An item that a mod brings (`add.item`) has a number from 10000 on, too: 10000 is Repel. No game has one of its own there.
- Pictures, effects and texts stay in the guest, the game a mod takes from. `add.guest()` returns its content and its bank;
  a number of there plus the bank is the number here (`from`, `walker`, `sprite`).
- Don't rely on another mod being on. One that comes later in `init.lua` finds what the earlier ones brought.

## Taking part in the game

`add.hook(name, f)` has `f` called at a point of the game; the points are listed at `add.hook` in `src/mods.lua`. Several mods can
use the same one, each finds what those before it did.

Two things are there for all mods: `src/seed.lua` makes choices by chance that stay the same for a whole playthrough, and
`src/grown.lua` turns an enemy into a later form of its line or puts it on a higher level; what it gives then follows the rules of
the game in `data/scale.lua`.

## Saves

A Digimon whose mod is off (or whose game is not imported) waits in the save and comes back when the mod is on again; so do
forms that another Digimon had earlier. An item of a mod that is off stays in the bag unseen until the mod is on again.
A .sav for the original game leaves out everything that mods brought, and the player is told what.
`owns = { species = { first, last }, skills, items }` in `mod.lua` names the numbers of a mod, so that the game can say which
mod something missing is from. The player chooses the order in which mods are applied; `init.lua` has the one at first.

## dawndusk

The Digimon, digivolutions and skills of Dawn and Dusk that World DS does not have. `species.lua` and `skills.lua` say which
ones both games have (number there = number here), `balance.lua` how strength, skills and conditions are converted.
`tests/check_mods.lua` checks it with real ROMs (`DWDS_ROM`, `DAWN_ROM`; `MODS_LIST=1` lists all lines),
`tests/test_mods.lua` the mod layer without one.

## restoration

"Disk Restoration" for Lost Evolution: Bug Plates are repaired with ten times the time, or with one press, and with an
option also from the bag. It only changes `content.restoration` (`times`, `instant`, `bag`), which `src/repair.lua` and
`src/scenes/restore.lua` read.

## growth

"Natural Growth" for all games: in random encounters one of the enemies can have digivolved. The tamer rank says how often
and up to which stage, the seed of the playthrough into which form. It is at most 5 levels below the mean of the team, which
lifts it up to level 60 or to what its form asks for. EXP, bits and food rise with it. Numbers: `mod.lua`.
`tests/test_growth.lua` checks it.

## repel

"Repel" for all games: an item that stops random encounters for a while. Every shop with things to use sells it. `state.repel` in the
save counts the steps that are left; only walking uses them up. Battles that a script starts by itself still come.
`tests/test_repel.lua` checks it without a ROM.

## rematch

"Boss Rematch" for World DS, Dawn and Dusk. With each day on the farm a beaten boss comes back to its old place, up to three at
a time, each in another area whose gate is open; the travel gate shows a banner there (`area.boss`, `src/ui/bossmark.lua`).

- `dwds.lua`, `dawn.lua`, `dusk.lua`: the bosses, their places and the flags of the victories, written by `tools/bosses.lua`
  out of a ROM. Only those that stand on a map have a place; the last battles of the stories are left out.
- Never where the story goes on: `src/ghost.lua` runs the script of the place on a copy of the game that nobody sees. A
  scene, a battle, a quest in the area or the boss itself being there means another boss gets the turn. This is looked at
  again when the gate opens and when the player comes to the place.
- Each rematch raises the boss by three levels; stats, EXP and bits rise with the level as in the game (`Grown.level`). All of
  them get another 15 % on top of the last rematch. After every second victory the boss goes one step further in
  its digivolutions, if it has any. The seed decides which way.
- The save keeps it in `state.rematch`; without the mod it stays there untouched.

`tests/test_rematch.lua` checks it without a ROM.
