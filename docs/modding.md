# Writing mods

A mod can add items, equipment, Digimon, skills, traits, digivolutions, wild encounters, people, quests and field bosses, bring its own
battle effects (burning, frozen, shielded, skills over several turns) and take the place of rules such as the damage formula. It works
for World DS, Dawn, Dusk and Lost Evolution, is written in Lua, and never changes a ROM. Super Xros Wars has no mods yet.

[`examples`](../examples/README.md) has a small mod for each thing on this page, and a whole side story that opens as the story of World DS goes on.

- [Files](#files), [mod.lua](#modlua), [names and numbers](#names-and-numbers)
- [Things to add](#things-to-add), [the world](#the-world), [the story](#the-story), [pictures](#pictures), [resource packs](#resource-packs), [battle effects](#battle-effects)
- [Rules: override](#rules-override), [events](#events), [while the game runs](#while-the-game-runs)
- [Several mods](#several-mods), [checks](#checks), [saves](#saves), [limits](#limits)

## Files

A mod is a folder, or a `.zip` of it, with at least two files ([resource packs](#resource-packs) have `resources.lua` instead of `main.lua`):

    my_mod/
      mod.lua     what it is: only values, never run as a program
      main.lua    what it does
      slime.png   any pictures and more Lua files

Players import the `.zip` under a game in the launcher ("Mods", "Import a mod") or drop it on the launcher, and switch it on there. While you
write one, put the folder into `mods/` of the save folder (Windows: `%APPDATA%\LOVE\dwds-engine\mods\my_mod`) and start the
engine again after a change.

A `.zip` stays packed: the game keeps it as one file in `mods/` and reads from it what it needs, so a pack of hundreds of pictures is opened once. That matters where
opening files is slow, above all on the PS Vita. `python tools/packmod.py my_mod` packs a folder that way: `.png` and `.glb`, which are compressed already, are stored as they
are. With `--models lowest` (or `low`, `medium`, `high`) only that level of the 3D models goes in, for devices with little room, and with `--medium` all levels up to the medium one. Any other `.zip` works too. You can also copy the `.zip` into `mods/` yourself, under any name. When there is a folder and a `.zip` with the same `id`, the folder counts.

## mod.lua

```lua
return {
  id = "my_mod",            -- a to z and _, at most 40 letters, your own; it is the name of the folder
  api = 1,                  -- version of this interface
  version = "1.0",
  title = "My Mod",
  author = "Me",
  description = { en = "What it does.", de = "Was er tut." },
  game = { "dawn", "dusk" },          -- dwds, dawn, dusk, lostevo; all of them without this line
  uses = { "dwds" },                  -- games it borrows pictures from; the player must have imported all of them
  requires = { other_mod = "1.2", "third_mod" }, -- have to be on, and before this one; the version is the lowest that will do
  after = { "big_mod" }, before = { "small_mod" }, -- order, if they are there
  conflicts = { "enemy_mod" },
  options = {
    { id = "wild", on = true, title = "New Digimon live in the wild" },
    { id = "level", title = "Strength", choices = { { id = "usual", title = "Usual" }, { id = "hard", title = "Hard" } } },
  },
}
```

An option without `choices` is a switch, and `on = true` has it on at first. `description` says more about an option.

Every text a player sees may be one text, or one for each language: `{ en = "...", de = "..." }`.

## Names and numbers

`main.lua` begins with `local mod = ...`. Each thing has an `id` of its own from `a-z`, `0-9` and `_`. The engine puts the id of the mod in
front: `slime` of `my_mod` is `my_mod:slime`. Wherever something is named you can write

- `"slime"`: a thing of this mod, also one that comes further down,
- `"other_mod:slime"`: one of another mod that is on and comes before; the built-in ones have such names too: `"repel:repel"`,
  `"dawndusk:177"` for number 177 of Dawn and Dusk,
- `"Agumon"`: the English name in the game (the first one with that name),
- `12`: the number in the game.

`luajit tools/modlists.lua ROM FOLDER` writes a list of all numbers and names of a game, and pictures of all its map sprites with their
numbers. What it writes belongs to the game, so keep it for yourself.

## Things to add

`like` takes over everything from another thing that you don't say yourself. Amounts can be a number or a share, `"20%"`.

```lua
mod.skill { id = "acid", name = "Acid", text = "It burns.", element = "Water", power = 40, mp = 6,
  reach = 3, gives = { { "burning", chance = 30 } }, look = "Pepper Breath" }
```

| Skill | |
|---|---|
| `kind` | `"attack"` (usual), `"support"`, `"heal"` |
| `power`, `mp`, `accuracy`, `critical`, `hits`, `turns`, `stagger` | `turns`: how long changed values last |
| `target`, `reach` | `"enemies"`, `"team"`, `"self"`; 1, 2, 3, 5 places side by side or `"all"` |
| `effects` | list of `{ "poison", chance = 30 }`, `{ "attack", value = "20%" }` and so on: `damage`, `drain_hp`, `drain_mp`, `attack`, `defense`, `spirit`, `speed`, `resistance`, `hp`, `mp`, `revive`, `counter`, `ko`, `confusion`, `poison`, `paralysis`, `sleep`, `cure_poison`, `cure` |
| `gives`, `cures` | [effects of mods](#battle-effects) |
| `rounds` | over several turns: `{ charge = 1, times = 3, rest = 1, grows = 25 }` gets ready for one turn, strikes in three, each 25 % stronger, and rests for one |
| `look` | the skill whose animation and sounds it shows |

```lua
mod.item { id = "tea", name = "Hot Tea", text = "Warms.", effect = "hp", value = 80, price = 150, icon = "tea.png" }
mod.sell { item = "tea" }                       -- in all shops for such things, or shops = { 0, 4 }
mod.drop { digimon = "Agumon", item = "tea", percent = 5 }
```

| Item | |
|---|---|
| `effect` | `hp`, `mp`, `full`, `revive`, `cure`, `poison`, `paralysis`, `confusion`, `sleep`, `stress`, `exp`, `none` |
| `value`, `reach`, `price`, `sell`, `gives`, `cures` | |
| `kind = "key"` | cannot be used or sold |
| `use = { ask, can, go }` | used from the bag on nobody in particular: `ask` is the question, `can(state)` says whether, `go(state)` does it and returns what to say |

```lua
mod.equipment { id = "ring", slot = "ring", name = "Ice Ring", level = 10, race = "Dragon", stats = { attack = 5 },
  resist = { Fire = 50 }, protects = { poison = 30 }, guards = { burning = true }, skill = "acid" }
mod.trait { id = "calm", name = "Calm", text = "...", stats = { defense = 10 }, immune = { "sleep" }, less_damage = { Fire = 20 } }
```

`slot`: `weapon`, `armor` or `ring` (nobody wears one in Lost Evolution). `stats`: `attack`, `defense`, `spirit`, `speed`, `accuracy`, `evasion`, `critical`, `run`, `damage`, `money`, `exp`.
`protects`: percent against the ailments of the games. `guards`: percent, or `true`, against effects of mods.

```lua
mod.digimon { id = "slime", name = "Slimemon", like = "Agumon", text = "...", stage = "rookie", race = "Dragon",
  stats = { hp = 140, mp = 60, attack = 50, defense = 40, spirit = 30, speed = 45 }, level = 5, aptitude = 30,
  resist = { Fire = 700 },                       -- 500 is usual, less is weak
  skills = { { "acid", level = 1 }, { "Pepper Breath", level = 12 } }, traits = { "calm" },
  wild = { level = 8, exp = 60, money = 40, stats = { hp = 300 }, drops = { { "tea", percent = 10 } } },
  picture = "slime.png" }
mod.evolution { from = "Koromon", to = "slime", level = 11, needs = { { attack = 80 }, { friendship = 60 } } }
```

`like` is needed: it fills in all that a Digimon has besides. `wild` are its values as an enemy; left out, they come from `like`, and with
`wild = false` it is never an enemy. Digivolving needs: `level`, `exp` (with `race = "Dragon"`), `attack`, `defense`, `spirit`, `speed`, `hp`, `mp`, `aptitude`,
`stress`, `friendship`, `item`, `owned`, `known`, or `{ test = function(state, digimon) ... end, text = "..." }`. `most = true` turns "at least" into "at most".

`mod.change("item", "HP Chip S", { price = 50 })` changes some values of what is there: a `digimon`, `skill`, `item` or `equipment`.
With `picture`, `walker`, `face` or `tint` a Digimon of the game gets other pictures.

## The world

```lua
mod.encounter { digimon = "slime", with = "Agumon", percent = 10, count = 2 }
```

One battle in ten becomes one with two slimes, wherever Agumon lives; or `areas = { 3 }` (World DS) or `groups = { 12, 13 }`. In Dawn and Dusk the
percentage is its chance to be among the enemies drawn, and `count` does nothing there and in Lost Evolution. In Lost Evolution the wild ones
are Digimon with numbers of their own (`tools/modlists.lua` marks them); by its name you mean both, the wild one and the one a player has, and groups have the
numbers of the places.

```lua
mod.npc { place = 2, x = 260, y = 230, facing = "left", name = "Traveller", look = 100, words = { "Hello!", "Nice weather." },
  needs = { { quest = "hunt" } } }

mod.quest { id = "hunt", title = "Slime Hunt", text = "...", needs = { { level = 10 } },
  giver = { place = 2, x = 260, y = 230, look = "watcher.png", name = "Watcher" },
  goals = { { defeat = "slime", count = 5 }, { bring = "tea", count = 2 } },
  reward = { money = 500, points = 10, items = { "ring", { "tea", count = 3 } }, digimon = { "slime", level = 5 } },
  words = { ask = "...", accept = "...", busy = "...", done = "...", thanks = "..." } }

mod.boss { id = "king", digimon = "slime", place = 2, x = 300, y = 230, level = 30, strength = 3,
  needs = { { quest = "hunt" } }, reward = { money = 2000 }, returns = false, words = { hello = "...", won = "..." } }
```

The performance display (F3, all numbers) shows the place and where the player stands. `look` is a sprite file, the number of a figure of the game, a Digimon, or
[something borrowed](#sprites-that-are-there-already); `face` is the portrait beside the words, and `distance` how many px further away than usual one can speak to somebody.
A person stands there as long as `needs` holds: `level`, `rank`, `item`, `have` (a Digimon), `defeat`, `quest` (done), `accepted` (a quest that is running or done), `boss`, `flag` ([of the story](#the-story)) or `test = function(state)`.
`is = false` turns any of them round: `{ quest = "hunt", is = false }`. Somebody who says something else later is a second `mod.npc` at the same spot with other `needs`,
or has `talk = function(state) ... end`: the text or list of texts it returns is said in place of `words`.
Goals are the same, and `bring` is an item that is taken. A quest of a mod is on the quest page of the menu once it is accepted.
A boss can have company, with `members` in place of `digimon`: `members = { { "slime", level = 20, place = 2 }, { "slime", strength = 3, place = 3 } }`. It also takes `music` and `background`,
numbers of the game, and with `returns = true` it can be fought again and again.

## The story

`mod.flags` has a name for everything that happens in the story of the game that runs, so that people, quests and bosses can come and go with it:

```lua
mod.npc { place = 5, x = 214, y = 196, look = 31, words = "You are a Silver Tamer!",
  needs = { { flag = mod.flags.RANK_SILVER }, { flag = mod.flags.STORY_DONE, is = false } } }
```

| Game | All names | Good to know |
|---|---|---|
| World DS | [`data/games/dwds/flags.lua`](../data/games/dwds/flags.lua) | places that are done (`LAVA_RIVER_DONE`) or were visited (`SKY_PALACE_VISITED`), favours (`QUEST_GHOST_DONE`) |
| Dawn, Dusk | [`data/games/dawn/flags.lua`](../data/games/dawn/flags.lua) | the same names in both, but for the beginning (`TOURNAMENT_…` in Dawn, `TRAINING_…` in Dusk): one mod can be for both |
| Lost Evolution | [`data/games/lostevo/flags.lua`](../data/games/lostevo/flags.lua) | of `CHAPTER_1` to `CHAPTER_5` only the one that runs is there; take what happened last (`HOLE_FOUND`) for "from then on" |

They stand in the order of the story. All games have `RANK_BRONZE`, `RANK_SILVER`, `RANK_GOLD`, `RANK_PLATINUM` and `STORY_DONE`.
In functions it is `state.flags[mod.flags.RANK_SILVER]`. Only read them: a flag set by a mod can leave the story of the game stuck. A name that does not exist is an error.

## More than one game

Without `game` in `mod.lua` a mod is for these four, and `mod.game` says which one runs: `"dwds"`, `"dawn"`, `"dusk"` or `"lostevo"`. Names of items, places, elements and flags
differ, so put them into a table at the top, as the [examples](../examples/README.md) do:

```lua
local here = ({
  dwds = { place = 5, x = 214, y = 196, after = "LAVA_RIVER_DONE" },
  lostevo = { place = 2020, x = 610, y = 220, after = "HOLE_FOUND" },
})[mod.game]
mod.npc { place = here.place, x = here.x, y = here.y, look = "Agumon", words = "Hello!", needs = { { flag = mod.flags[here.after] } } }
```

`mod.games[mod.game]` is the game that runs, to borrow pictures from. Lost Evolution has the elements `Light`, `Dark`, `Grappler`, `Flame`, `Water` and `Electric`,
and neither rings nor spirit.

## Pictures

Pictures are `.png` with a transparent background, up to 2048 px a side. Their colours come out with 5 bits per channel as on the console, and a px is there or not.
A sheet has pictures of the same size beside each other, `width` x `height` each, at most 256 px a side, counted from 1 line by line.

| Where | Field | Sheet without `animations` |
|---|---|---|
| Map: `mod.digimon` | `walker` | 1, 4 (down, left, up, right) or 8 lines (down, down left, left, up left, up, up right, right, down right), and a 9th for cheering if you like; the first picture of a line stands, the line is the walk. With `stand = 4` the first four stand, and the rest is the walk |
| Map: `mod.npc`, `mod.boss`, `giver` | `look` | the same |
| Battle: `mod.digimon` | `picture` | up to 4 lines: stand, attack, hurt, special |
| Portrait | `face` | one picture |
| Items, equipment | `icon`, and `picture` for the large one | all pictures in turn |

```lua
walker = { file = "slime.png", width = 32, height = 32, ticks = 8,          -- sixtieths of a second for each picture
  feet = { 16, 30 }, body = { 20, 12 },                                     -- where it stands, and how much room it takes
  animations = { stand_down = { 1 }, walk_down = { 1, 2, 3, 2, ticks = 6 }, walk_left = { 5, 6 }, walk_right = { 5, 6, flip = true },
    walk_up = { 9, 10 }, cheer = { 13, 14 } } }
picture = { file = "slime_battle.png", width = 96, height = 80,
  animations = { stand = { 1, 2, 3, 2, ticks = 12 }, attack = { 4, { 5, ticks = 20 } }, hurt = { 6 } } }
```

`ticks` can also be a time for each animation: `ticks = { stand = 20, walk = 5, cheer = 9 }` on the map, `{ stand = 12, attack = 7, hurt = 5, special = 12 }` in battle.
`special` is shown for the move a Digimon is known for: in Dawn and Dusk the one it always knows, in Digimon World DS the same where it can learn it, else the attack that the fewest can learn.
It may last longer than a second, the battle waits for it. Without it `attack` is shown.

A boss is a Digimon, so give its `mod.digimon` both: `walker` for the map and `picture` for the battle. Without files a Digimon looks like
`like`, and `tint = { hue = 120, light = 0.9, red = 1, green = 1, blue = 1.2 }` gives it other colours.

### Sprites that are there already

Simple mods need no pictures of their own. `mod.games.dwds`, `.dawn`, `.dusk` and `.lostevo` hand out those of a game, whichever game is played:

```lua
local dusk = mod.games.dusk                       -- mod.lua: uses = { "dusk" }, so the player needs Dusk imported
mod.npc { place = 2, x = 260, y = 230, look = dusk.npc_sprite(12), face = dusk.portrait("Lunamon"), words = "I am from Dusk." }
mod.digimon { id = "moon", name = "Moonchild", like = "Agumon", look = dusk.digimon("Lunamon") }
mod.item { id = "tea", name = "Tea", effect = "hp", value = 80, icon = dusk.item_icon("Digiar150S") }
```

| Function | For |
|---|---|
| `npc_sprite(n)` | `look`, `walker`: any map sprite by its number |
| `digimon_sprite(which)` | `look`, `walker`: a Digimon on the map |
| `battle_sprite(which)` | `picture` of a Digimon, with its animations |
| `portrait(which)`, `npc_portrait(n)` | `face` |
| `item_icon(which)` | `icon` |
| `digimon(which)` | `look` of a Digimon, NPC or boss: map, battle and portrait at once |

Each takes a `tint` as a second value. The game that runs needs no line in `uses`. If one of the games is missing, the mod waits and the launcher says which to import.

## Resource packs

A mod that only gives the game other pictures or models needs no `main.lua`. It has a `resources.lua` in its place, which is read like `mod.lua` and never run:

    my_pack/
      mod.lua
      resources.lua
      agumon_map.png, agumon_battle.png, agumon.glb, ...

```lua
return {
  digimon = {
    Agumon = {                                      -- by its English name, for all Digimon of that name
      walker = { file = "agumon_map.png", width = 75, height = 79, scale = 2, feet = { 37, 65 }, animations = { ... } },
      picture = { file = "agumon_battle.png", width = 99, height = 121, feet = { 66, 109 }, body = { 58, 66 }, animations = { ... } },
      face = "agumon_face.png",
      model = { file = "agumon.glb", medium = "agumon_medium.glb", low = "agumon_low.glb", lowest = "agumon_lowest.glb",
        scale = 41.4, turn = -40, tilt = 10, animations = { stand = "idle", attack = "bite", hurt = "ouch", special = "fire" } },
    },
  },
  people = { dwds = { [31] = { file = "tamer.png", width = 32, height = 32 },        -- map sprites by their number in a game
    [30] = { model = { file = "doctor.glb", scale = 16, animations = { ... } } } } },  -- or a 3D model, for areas in 3D
  portraits = { dwds = { [12] = "tamer_face.png" } },                              -- portraits by their number in a game
  items = { ["HP Chip S"] = { icon = "chip.png", picture = "chip_large.png" } },
  areas = { dwds = { { file = "mountains/area.lua" } } },                          -- landscapes in 3D for the places of a game
}
```

All of it is optional. The sheets are those of [Pictures](#pictures). What the game that runs does not have is passed over, so one pack can be for all four.
`tools/modlists.lua` lists the numbers. A mod with a `main.lua` can do the same with `mod.resources { ... }`.
[`example_resources`](../examples/mods/example_resources) is a small pack to copy.

- `scale` of a `walker`, 1 to 4: so many px of the sheet are one px of the map, for finer sprites than those of the DS. `feet` count in px of the sheet, `body` in px of the map.
- `feet` and `body` of a `picture`: where it stands, and how large it is while it stands. It is fitted into its place by this size; the rest of a picture is room for its movements.

### 3D models

A `model` takes the place of the `picture` in battles. The `picture` is needed all the same: it is shown in menus, with "Resource sprites", and where a model cannot be drawn.

- glTF 2.0 in one file (`.glb`) with its textures in it, as Blender exports it: triangles with normals, one skeleton, at most 80 bones (64 are safe on phones) and 60000 vertices.
  Position, rotation and scale of bones can move, shapes (morph targets) cannot. The model looks along +Z and stands at 0, 0, 0, with +Y up.
- `scale`: how many px of the battle sheet one unit of the model is high. `turn` and `tilt`: from where it is seen, in degrees. The team is seen from behind by itself.
- `animations`: the names in the file for `stand`, `attack`, `hurt` and, if there is one, `special`; without it the first three have just these names. Each takes as long as the same one of the `picture`, however long the animation is: `special` needs both.
  In [areas in 3D](#areas-in-3d) the models also stand in for the map sprites of Digimon. There `walk` (or run) and `cheer` count, too, each at its own speed; without them it stands.
- `medium`, `low` and `lowest`: the same model with fewer triangles and smaller textures, for weaker devices. A missing one is replaced by another one, also when only its file is missing. As a rule of thumb: up to 8000, 3000, 1000 and
  500 triangles, and textures of 1024, 512, 256 and 128 px. Players choose with "Battle sprites" in the settings: off (the figures of the game), resource sprites (the `picture`), or 3D low, medium or high. At first it is high, and low on phones, in the browser and on the PS Vita, where low is the `lowest` level. Smooth edges are a setting of their own, "Smooth edges in 3D (MSAA)". The game draws a dark outline around all 3D models by itself (setting "Outline of 3D figures": off, low, or high with shading as in anime), so a model needs none of its own.

### Areas in 3D

An area is a landscape that is shown instead of the pictures of several neighbouring places. One goes from place to place through the exits as ever, and sees what lies beyond them.
With the mod "Seamless World" one walks through the whole area without loading.
For the game all stays the same: walls, exits, scripts and saves still belong to the places.
Digimon, the player and people are shown as 3D models where a resource pack has one for them, as high as their sprites, and as sprites where not. "Figures there in 3D" in the settings turns that off. What people do only in scenes is still shown with their sprites.
G switches between 3D and the pictures of the game at any time, also in the middle of a talk.
Players choose "Places in 3D" (off, low, medium, high) and "View in 3D" (free camera, behind the player, with perspective, or as in the original) in the settings. When something is wrong with an area, its pictures are shown.

[`tools/places3d/people.py`](../tools/places3d/people.py) makes a pack of people out of simple figures in a Blender file: it gives them bones and lets them stand, run and cheer.
[`tools/places3d/export.py`](../tools/places3d/export.py) makes the files out of a Blender file. Sun, shadows and light from the sky are painted onto the textures there, the game has no light of its own:

    python tools/places3d/batch.py --blender blender.exe --blends BLENDER_FILES --configs CONFIGS --out OUT mountains

It makes several parts at a time, and next time only those that have changed. `--draft` is quick, for a first look: only the level `high`, with less light.

- In Blender the area is seen as in the pictures of the game: from the south, 30 degrees from above, without perspective, 16 px for one unit. There is a collection "<Area> 1", "<Area> 2", ... for each part, and "Water".
  `area.json` says where the picture of each place lies in the picture of the whole area; the top of the script describes it.
- It writes `area.lua`, `heights.bin` and for each level and part a mesh and a texture. Of `high`, `medium`, `low` and `lowest` one is enough; a missing one is replaced by another. As they come out of the script, a part has up to about 36000, 16000 or
  8000 triangles and a texture of 2048, 1024 or 512 px; in `lowest` it is about 3000 and 256 px.
- Only the parts near the player are as fine as the setting says, those further away are simpler, down to `lowest`. They are loaded while one walks. So give an area all levels below the finest one, and rather many small parts than
  a few large ones. A pack for small devices needs only the files of `low` and `lowest`; `area.lua` can stay as it is.
- For `low` and `lowest` it also writes compressed textures (`.dds`, an eighth of the memory), which phones and the PS Vita take if they can; `compressed` in `area.lua` names them. The `.jpg` is for all others. Many phones cannot read `.dds`: `python tools/places3d/etc1.py PACK/area...` makes them `.ktx` for a pack of its own.
- `plain` and `plainer` are for the weakest devices ("3D very low"): each triangle has one colour, in its vertices, and there are no textures. `python tools/places3d/plain.py PACK/area...` makes them from `low` and `lowest`; run `pieces.py` after it. Their parts say `plain = true`.
- `finest = { high, medium, low, far }`: levels that all have the light of `high`, so that nobody sees a change when what is far away gets simpler. They take the place of the others. `python tools/places3d/lods.py PACK` makes them for all areas of a finished pack, in place, as the last step; it needs no Blender, but [meshoptimizer](https://github.com/zeux/meshoptimizer) as a library (`MESHOPT`, see `simplify.py`).
  `medium` and `low` have a smaller texture, and `far` has colours at the corners instead of one. `lowest`, `plain` and `plainer` stay as they are, and so does the old `low`: for the PS Vita, for "3D very low", and for versions of the game that do not know `finest`.
- In each part of `finest`, `lods = { errors = { 0, 0.6, 1.5, 4, 10 }, pieces = { x, y, z, radius, count 1, count 2, ... } }` says how many corners each piece has with fewer and fewer triangles, and how many px these may be off; 0 means as before. The game chooses for each piece what its distance allows.
- `format = 2` stands in an area with `finest`. The game refuses an area with a higher number than it knows and says so; its pictures are shown then.
- `sight = { [place] = { file = "sight_86.bin", ... } }`: which pieces can be seen from where, so that the game does not draw what walls hide when the camera is behind the player. `python tools/places3d/sight.py ROM PACK [area or place...]` makes it after `lods.py`, by playing the game hidden with LÖVE 12. It pays where many walls are near; in the open there is little to gain.
- `python tools/places3d/package.py PACK pc|phone|vita OUT.zip` packs only what such a device needs, for phones with ETC1 textures.
- `farms = { [0] = { x, y } }` instead of `places`: the picture with that number of a farm, for the farm screen and the small view of the farm. It is always seen as in the original, from the same side and without perspective.
- What lies outside the places shows the colour that the game has behind its picture there. So leave the sky out.
- `sky = "sky"`: the sky of the area, for the free camera and the one behind the player. The files are `sky_high.jpg`, `sky_medium.jpg`, `sky_low.jpg` and `sky_lowest.jpg` beside the meshes, for example 4096, 2048, 1024 and 512 px wide and a quarter as high; one of them is enough. `skies = { [74] = "night" }`: another one for these places.
  Across, the picture goes once around, with the north in the middle and the east to the right. From top to bottom `s` goes from 1 to -1, and shows what is `90 (0.45 s + 0.55 s³)` degrees above the horizon.
- `behind = true` of a part: only the camera behind the player sees it, like mountains at the horizon or the roof of a cave, which the others would see from above. The key `behind` of `area.json` names their collections. With `behind_all` they are shown in every place of the area, even if the name says which map one belongs to.
- `heights`: `step` multiplies the bytes, for ground that is higher than one byte says. `cover = "cover.bin"`, as large, says with 1 where another room hides the ground: a hole opens around the player there.
- `space` of a part is the room it takes up: what cannot be seen is not drawn. With `pieces` even parts of it are left out: for groups of corners that follow each other five numbers each, how many corners and a ball around them (`x`, `2 y`, `1.1547 height`, radius). `tools/places3d/pieces.py` sorts the triangles and writes them. `tools/places3d/mend.py` goes over finished areas and gives walls that stayed black on the simpler levels the colour they have on the finest one. `tools/places3d/atlas.py` then joins the textures of the simplest level into a few large ones, which spares small devices many texture changes in a frame. `tools/places3d/walls.py` comes last: it writes `walls.bin`, what keeps the camera behind the player out, sorted by location (`walls = "walls.bin"`). Without it the game reads the simplest meshes for that, which takes long on old phones. A part with `only = { [152] = true }` is shown while the player is in one of these places, with `except` while he is not.
- What stands about many times, like trees and boxes, can share one mesh: call it "lib tree high" in Blender, and give it simpler versions "lib tree medium", "lib tree low" and "lib tree lowest". These are taken as they are. All such things of an area
  have one texture for each level, without light. Each copy has its own light and shadow, at its corners. Such a part has `lit = true` in `area.lua`: where other parts have the normal, there are half of the light and a 0.
- Things that are there only at times, like a rock in the way, belong into the collection "Story", as "sprite 357 21": the number of the map sprite and the place. In `area.lua` each is a part with `sprite = 357` and `at = { x, y }`, the spot of the sprite in px of the area. The game shows it instead of that sprite, as long as that is there.
- `ways`: `{ { 111, 112 } }`, places with a longer way between them than their pictures show, like a bridge. With "Seamless World" one walks over it.
- `backs`: `{ [37] = { 0.64, 0, 0.77 } }`, the colour behind everything while the player is in that place. Without it, it is that of the game.
- `fluids`: water and lava that move. Each has a `file` like the parts, `colour`, `bright` for its waves, and `fall = true` when it runs down; the texture coordinates of a fall are 1/1024 px across it and from its top down. The key `fluids` of `area.json` says which materials they are made of.
- Water and lava look better with the levels `medium` and `high` on graphics chips with OpenGL ES 3.1 or more (`src/ui/fluids.lua`): foam, waves, the sky in the water, crust and bubbles on lava. Everything else has a simple version. What is red and hardly blue is lava, `kind = "lava"` or `kind = "water"` says it for certain.
- `shores = { file = "shores.png", cell = 4, reach = 64 }`: where the shores and the feet of falls are and which way it flows, for this better water. `tools/places3d/shores.py` works it out from the finished area, run it last. Without it there is no foam.
- `under = true` is for an area under water: haze swallows what is far away, a net of light wanders over the ground and over everyone, bubbles rise and light falls in. `under = { haze = { r, g, b } }` gives the haze another colour. How much of it is seen says the setting "Light effects in 3D places" (`src/ui/undersea.lua`).
- `kind = "stream"` together with `fall = true` is thin water that falls freely, as from a fountain: one sees through it, and it splashes at its foot. Make each stream a closed tube, since only the side one looks at is drawn. Simple water draws it opaque.
- `kind = "glass"` makes panes of glass of one of the `fluids`, `colour` is that of the glass and `bright` of the light on it. It needs the normals of its faces, and what is behind the panes has to be part of the land. Players choose with "Glass in 3D places": simple (opaque), translucent or refractions (`src/ui/glass.lua`); graphics chips below OpenGL ES 3.1 always have the simple one.
- `kind = "glow"` is for things that shine, in the colour `bright`. With `bulbs = 9` it is a cable with so many bulbs, and light walks from its foot to its top: the texture coordinates go from 0 at the foot to 1 at the top, and bulb k (from 0) is around (k + 0.5) / 9. Without `bulbs` each connected piece is a crystal that gets brighter and darker. Players choose with "Light effects in 3D places": off (plain colours), low (halos), medium (also sparks) or high (also bloom), see `src/ui/glow.lua`; graphics chips below OpenGL ES 3.1 always have "off".
- `films`: like `fluids`, but thin and see-through, for water that is painted on the land. Only the better water has them. `over` is how much of the water's own colour lies over what is painted (0 to 1), `net` how strong the net of light in it is, `foam = 0` leaves the foam out, and `bed = true` is for the ground of the sea, which mirrors no sky. With `over = 1` only the shadows stay of what is painted, so its lines do not stand still under those that move. `round = { x, y, radius }` is for a round basin with a spring in the middle.
  `shores.py --films FILE` makes them: FILE names the height and the colours of that water for each area.

In `resources.lua`, besides `file`:

- `built = { 432, 433 }`: map sprites, by number, that are part of the landscape already, like crates and ladders. They are not drawn, but still do what they did.
- `flat = { 457, 459 }`: map sprites, by number, that lie on the ground, like arrows and teleporters. Seen from another side they turn with it.
- `arrows = { 459 }`: map sprites that are arrows at the exits. They are gone where the way goes on without loading.

### Things in 3D

Other sprites of the map, like chests, get a model of their own with `things`. It is shown in the areas in 3D instead of the sprite, wherever that is, and wins over `flat` and over parts of the area with `sprite`:

    things = { dwds = { [461] = {
      model = { file = "chest.glb", low = "chest_low.glb", scale = 1, animations = { stand = "stand", open = "open" } },
      at = { 0, -7 }, turns = { [0] = 315, [3] = 45 }, open = { 11, 14 } } } }

- `model`: as in [3D models](#3d-models), with an animation `open` more. `scale`: px of the map for a unit.
- `turns`: where it looks for each direction of the sprite, in degrees to the left of the south.
- `open`: the directions in which it is open, or broken. When it changes to one of them, `open` is played once and it stays as at the end of it; who comes later finds it so. `wait = { [7] = 2 }`: so many seconds after it changed to direction 7. `shuts = { 103 }`: when it changes to one of these, `open` is played backwards.
- In these three, 100 and up are the poses a script gives the sprite, as in Lost Evolution.
- `at`: px on the map from the spot of the sprite to the middle of the model. `up = 40`: it stands on something that high (or in a hollow so deep, below 0); its place in the picture stays. `up = { [1007] = 40 }`: only in place 1007. `bare = true`: without a round shadow, for a door. `free = true`: it has no wall behind it, so none of it is brought forward.
- `lies = true`: it lies on the ground, around the middle of its sprite, and seen from another side it follows a slope.
- `glows = true`: without light, shadow and outline. `flow = 1.4` moves the texture down once in so many seconds: let its columns be colours and its rows the time, and light wanders over the model. `across = 0.25` moves it to the side for each direction. Alpha says how much of the model is there.
- Parts of the model with a material that emits light (`emissiveFactor`) have no shadow and no outline, and move along their texture with `flow`; where its alpha is below a half there is nothing. Parts whose material has the alpha mode `BLEND` are of glass: one sees through them as far as the alpha of the texture says.

## Battle effects

```lua
mod.status { id = "burning", name = "Burning", turns = 3, stacks = 2, each_turn = { hp = "-5%" }, stats = { attack = "-20%" } }
```

| Field | |
|---|---|
| `kind` | `"status"` (usual; what cures everything takes it away), `"buff"`, `"debuff"` |
| `turns` | of the one who has it; the whole battle without it |
| `stats`, `resist` | `attack`, `defense`, `spirit`, `speed`; elements or `all` |
| `deals`, `takes` | percent more damage given or taken |
| `stops` | percent of turns that are lost, like sleep (100) or paralysis; `message = "{1} is frozen!"` is said then |
| `wakes` | percent: being hit ends it |
| `each_turn` | `hp`, `mp`; `kills = false` leaves 1 HP |
| `stacks` | how often it adds up |
| `on_start(unit, one)`, `on_turn(unit, one)`, `on_hit(unit, one, damage, attacker)`, `on_end(unit, one)` | functions of yours; `one.turns` and `one.n` are what is left and how often |

Skills and items bring them with `gives = { "burning", { "frozen", chance = 20, turns = 2, to_self = true } }` and end them with `cures = { "burning" }`.

## Rules: override

```lua
mod.override("damage", function(original, attacker, target, skill, power, rng, landed)
  local damage, critical = original(attacker, target, skill, power, rng, landed)
  if damage and target.level > 50 then damage = math.floor(damage * 0.8) end
  return damage, critical
end)
```

`original` is the function of the mod before, in the end that of the engine. Call it with what you got, or don't call it to replace the rule. `rng(n)` gives 1 to n:
use it instead of `math.random`. A fighter has `level`, `hp`, `sp` (MP), `stats`, `resist`, `enemy`, `place`, `id`.

| Name | Gets | Returns |
|---|---|---|
| `damage` | attacker, target, skill, power, rng, landed | damage or nil for a miss, critical |
| `heal` | effect, most | HP |
| `stat` | fighter, `"atk"`, `"def"`, `"spirit"` or `"spd"` | the value now |
| `resistance` | fighter, element | what is added to its resistance |
| `stats` | species, level, growth | `hp, sp, atk, def, spirit, spd` of a Digimon of the player |
| `wild_stats`, `wild_speed` | species; speed, rng | the same for enemies |
| `level_gain` | species, growth, rng | what a level adds |
| `exp_needed`, `exp_reward` | level, species, growth; enemy, species | EXP |
| `cost` | fighter, skill | MP |
| `use_skill` | user, skill, targets, rng, ... | list of `{ who, damage, miss, ... }` |
| `choose` | enemy, own side, other side, basic skill, rng, ... | skill and target of an enemy |
| `next_turn`, `begin_turn`, `end_turn` | fighters; fighter, rng | who is next; what keeps it from acting; damage |
| `can_run` | fighter, enemies, rng | true or false |
| `bonus`, `can_wear` | content, Digimon, item | what equipment and traits add; true or false |
| `loot`, `formation` | list, rare, rng; group, area, flags, rng | Dawn, Dusk, Lost Evolution |
| `scan_gain`, `evolutions` | state, content, species, bonus; state, content, Digimon | scan percent; list of digivolutions |

`content` is the game itself: read it, never change it.

## Events

| `mod.on(name, f)` | f gets | when |
|---|---|---|
| `battle` | state, wild, enemies, rng | a battle begins |
| `used` | state, user, skill, results | a skill was used |
| `defeated` | state, enemy | an enemy is down |
| `day` | state | a day on the farm has passed |
| `place` | state, field | the player can walk in a place |
| `step` | state, field | each step, 60 a second; `return true` means no encounter comes of it |

## While the game runs

| Function | |
|---|---|
| `mod.data(state)` | a table for what your mod wants to keep in the save: texts, numbers, true and false, tables |
| `mod.give(state, item, n)`, `mod.take(...)`, `mod.has(state, item)` | how many went in or out, how many there are |
| `mod.quest_state(state, quest)` | `"accepted"`, `"done"` or nil |
| `mod.afflict(unit, status, turns)`, `mod.afflicted(unit, status)`, `mod.cure(unit, status)` | effects of mods |
| `mod.say(text)` | a line on the map |
| `mod.option(id)` | what the player chose in the launcher |
| `mod.get(kind, which)`, `mod.find(kind, name)` | a copy of a record to look at; whether there is one |
| `mod.number(kind, which)`, `mod.name(number)`, `mod.element(name)` | to compare with ids that events and overrides get. Never keep such a number: it can be another one next time |
| `mod.include("more.lua")`, `mod.file("data.txt")` | another file of the mod, run or read |
| `mod.log(...)`, `print(...)` | a line in the log |
| `mod.game`, `mod.id`, `mod.version`, `mod.api` | the id of the game that runs (`"dwds"`), and those of `mod.lua` |

Kinds are `digimon`, `skill`, `item`, `equipment`, `trait` and `status`.

## Several mods

Mods are applied from top to bottom in the list of the launcher. The player can move them, or have them sorted by `requires`, `after` and `before`. When two change the
same value, the later one has the last word; when two override the same function, the later one is called first and gets the other as `original`. Both are noted at the mod.

Resource packs do not mix: a later pack replaces a Digimon as a whole, also the parts it does not have. With only a `picture` in it, the map sprite, portrait and model of the
earlier pack are gone, and those of the game are seen. The same goes for each of `people` and `items`. What only the earlier pack has stays.

## Checks

The launcher marks a mod that has a problem with (!) and says what it is.

- Before it runs: files, id, version of this interface, games, and other mods it needs, clashes with or stands wrongly to.
- While it is read: kinds of values, names that don't exist, pictures that can't be divided. An error leaves out the whole mod, never half of it, and the game runs
  without it. Numbers out of range are cut to what is possible, and unknown fields are noted.
- In a resource pack that is a folder, the first 40 pictures and models are looked at, and in a packed one only whether the files are there: to read them all would make each start slow.
  A file that turns out to be no good later is noted in the log, and the game's own picture is shown. So try a pack out as a folder first.
- During the game: a function that raises an error, or an override that returns nonsense, is switched off and noted; the original rule goes on.

## Saves

Saves hold names (`my_mod:slime`), not numbers. When a mod is off, deleted or broken, its Digimon, items, equipment and skills wait in the save and come back with it. The
launcher says before the game begins what is missing and which mod it is from. A team that would be empty gets a stand-in of the player's game, who stays.
A `.sav` for the original game leaves out everything that mods brought; what is left out is listed.

Never rename the `id` of a mod or a thing after you have published it: for a save it would be another one.

## Limits

- `main.lua` runs in a box: no files, no network, no `require`, only `string`, `table`, `math` and the basic functions. That stops accidents and simple mischief, but it
  is no guarantee against somebody who wants out, and an endless loop hangs the game. Install only mods of people you trust.
- New animations of skills, new sounds and music, new places and changed scripts of the story are not possible yet. Use `look`, `music` and places of the game.
- Don't put pictures, models, texts or sounds of the games, these or others, into a mod you share. Borrow them with `mod.games`.
