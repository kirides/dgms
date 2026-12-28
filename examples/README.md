# Example mods

Mods to try, take apart and copy from, for Digimon World DS, Dawn, Dusk and Lost Evolution. Everything they use is explained in [docs/modding.md](../docs/modding.md).

To play one, put its folder from `mods/` into `mods/` of the save folder (Windows: `%APPDATA%\LOVE\dwds-engine\mods`), or pack it as a `.zip` and drop
it on the launcher. Then switch it on under "Mods" of the game.

To start your own, copy the one that is closest to what you want, give it a new `id` in `mod.lua`, and name the folder like it.

## One thing at a time

These run in all four games. Where a name or a place differs from game to game, a table at the top of `main.lua` says so; for a mod for one game you need no such table.

| Mod | Shows |
|---|---|
| [`example_item`](mods/example_item) | items for the team, one with a function of its own, shops, drops |
| [`example_equipment`](mods/example_equipment) | weapon, armor, ring (no rings in Lost Evolution) |
| [`example_skill`](mods/example_skill) | attack, heal, support, an attack over several turns, and who learns them |
| [`example_status`](mods/example_status) | effects in battle: damage each turn, a shield, one that counts down |
| [`example_trait`](mods/example_trait) | traits |
| [`example_digimon`](mods/example_digimon) | a new Digimon in other colours, wild and from digivolving |
| [`example_evolution`](mods/example_evolution) | new digivolutions and what they can ask for |
| [`example_encounter`](mods/example_encounter) | wild Digimon in other places |
| [`example_npc`](mods/example_npc) | people, and what they say as the story goes on |
| [`example_quest`](mods/example_quest) | two quests, the second after the first |
| [`example_boss`](mods/example_boss) | a boss, and a pair that can be fought again and again |
| [`example_sprites`](mods/example_sprites) | pictures of your own for the map, battles, menus and items |
| [`example_resources`](mods/example_resources) | a resource pack: other pictures and a 3D model for a Digimon of the game, without a program |
| [`example_borrowed`](mods/example_borrowed) | pictures of another game the player has (from Dawn, for the other three; needs Dawn imported) |
| [`example_change`](mods/example_change) | other values and colours for what is there already |
| [`example_override`](mods/example_override) | other rules: damage, EXP, running away |
| [`example_events`](mods/example_events) | steps, days, battles, and values kept in the save |
| [`example_options`](mods/example_options) | options in the launcher, a mod of several files |
| [`example_addon`](mods/example_addon) | a mod that builds on another one (needs `example_item`, which has to come first: "sort automatically") |

## All of it together

- [`frost_pack`](mods/frost_pack) (World DS): a tour in one file, a bit of nearly everything.
- Three side stories that open bit by bit as the story of the game goes on. How each is put together stands at the top of its `main.lua`.

### The Lost Signal (World DS)

[`lost_signal`](mods/lost_signal), in five chapters and an epilogue. Three Digimon and a person with pictures of their own, seven quests, five bosses.

| Chapter | Opens | Where |
|---|---|---|
| 1 Static | when Gabumon is found | Digi-Central (Nera stands next to a radio), Data Forest |
| 2 A Small Voice | as Bronze Tamer | Training Peak |
| 3 Borrowed Voices | as Silver Tamer | Steamy Jungle |
| 4 The Jammer | when the Bad Tamers are gone from Junk Factory | Junk Factory |
| 5 The Silence | as Platinum Tamer | Sky Palace |
| On Air | after the end of the story | Digi-Central |

### The Last Letter (Dawn and Dusk)

[`last_letter`](mods/last_letter), in four chapters and an epilogue. One mod for both games: whoever is at home in one of the two cities has written to somebody in the other,
and the letter came back empty.

| Chapter | Opens | Where |
|---|---|---|
| 1 Return to Sender | after the first mission | the plaza of your city (Ida in Dawn, Juno in Dusk), Chip Forest |
| 2 The Courier | when Limit Valley is done | Limit Valley |
| 3 Three Readers | after the attack on the union | Resistor Jungle |
| 4 The Blank Page | when Thriller Ruins is done | Thriller Ruins |
| Delivered | after the end of the story | the plaza of the other city |

### Flotsam (Lost Evolution)

[`flotsam`](mods/flotsam), in four chapters and an epilogue. Parts of a place that is on no map drift ashore, and somebody is wiping away the rest.

| Chapter | Opens | Where |
|---|---|---|
| 1 Washed Ashore | with the first quests | Packet Coast (Finn, at the large square) |
| 2 The Stranded One | when the hole to Chip Forest is found | Chip Forest |
| 3 What Is Left | when Register Jungle is done | Register Jungle |
| 4 No Entry Found | when BanchoLeomon is beaten | Access Glacier |
| The First Ferry | after the end of the story | Packet Coast |

`DWDS_ROM=game.nds luajit tests/check_examples.lua` loads all that are for a game with a real ROM and plays its side story once; `DAWN_ROM`, `DUSK_ROM` and `LOSTEVO_ROM`
do the same for the others.
