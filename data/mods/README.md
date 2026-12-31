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
- Whatever a mod brings has a name, `<id of the mod>:<name>`, just like in mods of others. `add.thing(kind, name, make)` and
  `add.item(name, ...)` add it, `add.number(kind, name)` is its number. Numbers are given anew in every run of the game: never
  write one down. Saves hold the name, so never change the id of a mod or the name of a thing.
- Two mods that bring the same Digimon bring two: each has its own.
- Pictures, effects and texts stay in the guest, the game a mod takes from. `add.guest()` returns its content and its bank;
  a number of there plus the bank is the number here (`from`, `walker`, `sprite`).
- The same goes for what a mod keeps in `add.data` or gives to `src/seed.lua`: `Numbers.key(n)` is what to write there, `Numbers.number(kind, key)`
  the way back (`src/modding/numbers.lua`).
- Don't rely on another mod being on. One that comes later in `init.lua` finds what the earlier ones brought.

## Taking part in the game

`add.hook(name, f)` has `f` called at a point of the game; the points are listed at `add.hook` in `src/mods.lua`. Several mods can
use the same one, each finds what those before it did.

Two things are there for all mods: `src/seed.lua` makes choices by chance that stay the same for a whole playthrough, and
`src/grown.lua` turns an enemy into a later form of its line or puts it on a higher level; what it gives then follows the rules of
the game in `data/scale.lua`.

## Saves

What a mod itself wants to keep goes into `add.data(state)`, a table of its own in the save. It may be damaged, so check it.

A Digimon whose mod is off (or whose game is not imported) waits in the save and comes back when the mod is on again; so do
forms that another Digimon had earlier. An item of a mod that is off stays in the bag unseen until the mod is on again.
A .sav for the original game leaves out everything that mods brought, and the player is told what.
The player chooses the order in which mods are applied; `init.lua` has the one at first.

## dawndusk

The Digimon, digivolutions and skills of Dawn and Dusk that World DS does not have. `species.lua` and `skills.lua` say which
ones both games have (number there = number here), `balance.lua` how strength, skills and conditions are converted.
A new one is called after its number there: `dawndusk:177`.
`tests/check_mods.lua` checks it with real ROMs (`DWDS_ROM`, `DAWN_ROM`; `MODS_LIST=1` lists all lines),
`tests/test_mods.lua` the mod layer without one.

## timestranger

"Time Stranger Evolutions" for all games: Digimon digivolve as in Digimon Story: Time Stranger. `lines.lua` says what becomes what there,
by names of our own, `species.lua` which numbers these are in each game; changes of mode are left out. It comes after `dawndusk`
and changes the guests of that mod, too.

- This one replaces lines, as that is what it is for. Only lines between two Digimon that are in both tables are touched, and a
  line of the game stays where all that Time Stranger has instead is missing here. So nothing gets out of reach.
- A new line asks for what the game asks for the same form elsewhere, with level and conditions. What only two together become
  there (`joined` in `mod.lua`) asks to have the other one, too; in Dawn and Dusk that stays a matter of the DigiLab, whose
  recipes are not changed. In Lost Evolution a new line needs no DigiPlates on the way, and the trees of the DigiLab show the old ones.

`tests/check_timestranger.lua` checks it with a real ROM (`DWDS_ROM`, for World DS with guests `DAWN_ROM`; `MODS_LIST=1` lists all
lines), `tests/test_timestranger.lua` without one.

## restoration

"Disk Restoration" for Lost Evolution: Bug Plates are repaired with ten times the time, or with one press, and with an
option also from the bag. It only changes `content.restoration` (`times`, `instant`, `bag`), which `src/repair.lua` and
`src/scenes/restore.lua` read.

## growth

"Natural Growth" for all games: in random encounters one of the enemies can have digivolved. The tamer rank says how often
and up to which stage, but never one that is still rare in the wild at its level (`common`). The seed of the playthrough
says into which form. It is at most 5 levels below the mean of the team, which
lifts it up to level 60 or to what its form asks for. EXP, bits and food rise with it. Numbers: `mod.lua`.
`tests/test_growth.lua` checks it.

## repel

"Repel" for all games: an item that stops random encounters for a while. Every shop with things to use sells it. `left` in
its data counts the steps that are left; only walking uses them up. Battles that a script starts by itself still come.
`tests/test_repel.lua` checks it without a ROM.

## roaming

"Wild Digimon on the Map" for all games: the wild ones walk about where one can meet them, and touching one begins the
battle. No encounter comes by chance any more. Battles that a script starts still come. Numbers: `mod.lua`.

- Each stands for one group of the place, picked as the game would. The option `shown` says who of it is seen: the
  strongest, the weakest or anyone. The battle is against exactly this group.
- They see the player only in a cone in front of them, and not through walls. Then they show a "!" and follow for five
  seconds, a little slower than the player.
- Who is touched from behind is taken by surprise: the other side acts first in the first round (`wild.first`). This goes
  both ways; from the second round on speed counts again.
- With `repel` at work, or while a `step` hook says that no encounter comes, they keep away from the player.
- What another mod does to the enemies has to happen in `drawn`, before they are seen, as `growth` does it.
- They are not in the save: the place fills anew. With `seamless` those near a join stay when the player crosses it.

`tests/test_roaming.lua` checks it without a ROM.

## rematch

"Boss Rematch" for World DS, Dawn and Dusk. With each day on the farm a beaten boss comes back to its old place, up to three at
a time, each in another area whose gate is open; the travel gate shows a banner there (`area.boss`, `src/ui/bossmark.lua`).

- `dwds.lua`, `dawn.lua`, `dusk.lua`: the bosses, their places and the flags of the victories, written by `tools/bosses.lua`
  out of a ROM. Only those that stand on a map have a place; the last battles of the stories are left out.
- Never where the story goes on: `src/ghost.lua` runs the script of the place on a copy of the game that nobody sees. A
  scene, a battle, a quest in the area or the boss itself being there means another boss gets the turn. This is looked at
  again when the gate opens and when the player comes to the place.
- Each rematch raises the boss by one level; stats, EXP and bits rise with the level as in the game (`Grown.level`). All of
  them get another 15 % on top of the last rematch.
- After four victories the boss goes one step further in its digivolutions, if it has any, and again after four more. The
  seed decides which way. It waits until the story is that far: some beaten bosses must be on the stage of the new form
  or above, and as many on the level it needs: two for an Ultimate, five for a Mega (`common`). Then it has at least that level.
- The save keeps it in the data of the mod; without the mod it stays there untouched. A form that another mod brought waits
  while that one is off; the boss is as at first until then.
- With `dawndusk` giants such as SkullGreymon and Kimeramon can digivolve, too: that mod says which of its species they
  are (`bosses`).

`tests/check_together.lua` checks it and `growth` with a real ROM, with and without `dawndusk` and `timestranger`.

`tests/test_rematch.lua` checks it without a ROM.

## seamless

"Seamless World" for World DS, a proof of concept: neighbouring places are one landscape. One walks from one to the next
without a black screen, sees across the border, and people and things of the other places stand there. So far these are
eleven areas: Data Forest, Packet Swamp (two groups), Hard Mountains, Lava River, Ancient Canyon, Sky Palace, Sheer Valley,
Mangrove Woods, Tropical Isles, Undersea Drive (two groups) and Destroyed Belt (three groups; 165 to 168 are left out, their
pictures do not overlap).

- `plan.lua` says which places belong together. `<game>.lua` is made from that and a ROM, and holds only numbers: where each
  place lies, which cells of its picture are seen, and which ground is opened at the joins. No picture is stored.
- The pictures of neighbouring places show the same landscape at their exits, so `tools/seamless.lua` finds by itself how they
  fit. Everything beside the ways is put together from pieces of the same pictures, so that only tiles stand side by side
  that do so in the original, too: no tree and no cliff is cut through. What nothing in the pictures ends, like a river, can
  run on as a strip (`runs` in `plan.lua`).
- Places that lie in a ring do not always close in the originals. Then `at` in `plan.lua` makes some ways a little longer.
  The same helps where two places that no exit joins would lie on each other, like the last two of Sky Palace: one could walk
  over to a boss that only a teleporter leads to. `tests/check_seamless.lua` finds such shortcuts.
- Waterfalls are named in `plan.lua` (`falls`): they keep their width and go on down until something lies before them. What a
  picture shows of a neighbour that lies elsewhere now is left out with `without`.
- Exits have a strip of light, which goes at a join. Its colour is found where it is nowhere else, `light` names it where it
  is. `over` is for bridges: what the picture shows behind the light stays.
- To the game the player is in one place as ever, with its script, enemies and saves (`src/seamless.lua`). At a join the
  scripts of both places run, but nothing goes dark. When a script has something to say there, or does not let the player
  through, it is as without the mod.
- A save made with the mod is good without it: who stands where the place alone has a wall is put to its entrance.

Another area, or another game: add it to `plan.lua`, and the game to `mod.lua`, then

    luajit tools/seamless.lua ROM > data/mods/seamless/<game>.lua

This only works where the pictures overlap. Most outdoor areas of World DS do; many indoor places do not.
`tests/test_seamless.lua` checks it without a ROM, `tests/check_seamless.lua` walks through all of it with a real one
(`DWDS_ROM`).
