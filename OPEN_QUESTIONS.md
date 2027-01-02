# Open questions

Points that analysis has not settled, each with what the engine assumes until the owner decides or checks.
Add new ones at the top of their section. Move settled ones to the end with the answer.

Count after round 25: 4 entries are for the owner, as before. Settled by measuring in melonDS were the open points of the DigiLab: Bug Plates,
Warp plates, plates of Digimon from scan data and degenerating with equipment on.

Count after round 24: 4 entries are for the owner. Settled by measuring in melonDS were music and effects, the view while walking and in battle, the
second scene of Dawn and Dusk, the DigiDex, the world map and the saves for the originals. Left is what is
marked "Changed on purpose" or "Ours" below.

## For the owner to decide or try

- **Translation of Super Xros Wars.** The English and the German are machine translations, checked for placeholders, names and terms, but nobody
  who knows the game has read them. Whether somebody is he, she or it was often a guess, as the Japanese rarely says it. Words in pictures and
  films are still Japanese.
- **Zones of Lost Evolution that need the button.** 387 zones in its scripts are of the kind that in Super Xros Wars waits for the A button. The
  engine starts none of them in Lost Evolution. *Assumed:* nothing is changed there until somebody looked at some of them in the original.
- **Mod "Digimon of Dawn and Dusk"** (World DS, `data/mods/dawndusk/`). World DS gives no answer to these points. *Assumed:*
  DNA digivolution becomes a usual one that needs the other Digimon among one's own. The DigiEggs of Love and Honesty can't be had in World DS, so
  Light and Friendship stand for them. The 15 new Digimon that nothing digivolves into live in the wild, 3 to 4 % of the battles of areas that fit
  their level (an option, on at first). Strength, skill power, MP and conditions are converted by the medians of what both games share.
  Nobody has played through a story with it yet.
- **Battle screen "classic"** shows both screens of the original above each other at whole scales, so a window 720 or 800 pixels high
  shows them at their real size (1x), 1080 at 2x with room around. *Assumed:* sharp pixels matter more than filling the window.
- **Battle screen "classic, wide"** is our own arrangement of the original parts. *Assumed:* the order of turns on the left as high as
  the window, the whole battle picture beside it, INFORMATION below, no small view of the battlefield (the large one shows it all).
- **Comparing with the originals.** A round of comparisons in melonDS is done, see "Compared with the running originals" under Settled.
  Most scenes and Dusk's battles on the screen were not part of it. Sound: after the fix for lost notes the owner said it is ok; that was about the music in general,
  no tune or effect was checked by itself. That was done in round 20 by measuring, see "Music and sounds" under Settled.

## Digimon Story: Lost Evolution (2026-12-24, first version)

An automatic player has gone from the start of free play to the ending and on into the time after it. Its team was level 60 and its enemies
had 1 HP, it jumped to doors and people instead of walking, and it was given the tamer points for the last examinations. So the order of the
story is proven, how hard it is is not. That every door can be walked to was worked out for all maps separately.

The first battles were compared with the original in melonDS, 18 there and 24 here at Heritage Cape with the Agumon one has at the start of
free play: damage, EXP, MP, level-ups and the number of enemies agree. The original won all 15 that were followed to their end, the rebuild
23 of 24. Later fights: all 582 wild Digimon and bosses were put into a fight there, their values are the same as ours.

Different on purpose, or assumed:

- **Title screen.** The launcher stands for those of all four games: a new game, the saves and the import are there, the pictures of the originals
  are not shown.
- **Layers of maps.** Which of two layers lies above people is read from the map's header. Compared with melonDS on twelve places of all four
  kinds and right on each; the other two-layer maps (182 pictures) follow the same two numbers.
- **Legend Tamer.** The examination asks for 127,500 tamer points, all 48 quests give about 95,000, the rest came from link battles. The fix
  "Legend Tamer without wireless" (on at first) lets one with 48 finished quests take it.
- **Page of the forms** (settled): one step back and one on, forms that lack a plate or a thing on the way are green shapes without a name
  and out of reach, going back has conditions as well. Read from the code (0x0210C354, 0x020F4DD0), agrees with pictures from melonDS.
- **DigiLab of Lost Evolution.** All six parts are as in the original (`src/scenes/digilab.lua` opens them), and so are the gallery and the pages of a species. All
  names count as equal in the lists there, as the comparison at 0x020CB308 does it with English letters, so "Sort by Name" changes nothing.
- **Setting DigiPlates** (`src/scenes/plateset.lua`, `src/ui/treeground.lua`, `src/scenes/treelist.lua`), read from the code (0x02106F00 to
  0x0210C284) and measured in melonDS (2026-12-27). Only a plate that is set counts for digivolving, techniques and scripts (`state.vars.set`). A
  Digimon from scan data needs its plates set before and brings none along; one that digivolves or goes back brings them with one percent and
  set (0x020AD7C8). Ours: in a save from before this, all plates it owns are set; with keys or a controller "yes" takes the plate and lets it go,
  and the view goes from place to place under it. Laid over the original's and corrected, also with a Warp plate: nothing differs before,
  while and after it is set but the moment the colours of the ground change. Mistakes of the original kept: each screen has the background of
  the other, and frames lie 1 px lower or further right where the view begins before the ground (0x0210B2D0, 0x020A9970).
- **Typed names of Lost Evolution** (`src/typed.lua`), measured in melonDS (2026-12-27). The keyboard stores wide letters (Shift-JIS), what is left of
  the suggested name stays narrow, and every page prints them like that: the lists of the DigiLab, DigiLoad, battles and what people say to
  the player. Names there are equal to the original's in every pixel. The pages of the forms and the film show the species instead. The
  keyboard holds "Shuu" for a boy and "Kizuna" for a girl from the beginning. A letter shows only as many columns as its font says.
  A name has room for 16 bytes (the player's 10), of which a typed letter takes two and one of the suggestion a single one. Long species have
  their short name there ("MKabuterimonR"). The keyboard fills cells of two bytes: after a suggestion with an odd
  number of letters, typed ones stand behind the end of the name, unseen, and "DEL" removes two letters of a suggestion at once. "Letters after
  the suggested name" under Fixes (on at first) puts both right; off, every step was the same as in melonDS.
  A letter typed into a full name takes the place of the last one, in World DS and Dawn, too. The islands: the keyboard suggests "Farm 1" to "Farm 4"
  by their number, a name has room for 16 bytes (8 typed letters), and the Digivice shows typed letters wide, `204 - floor(width / 2)` px from the left;
  eleven names were the same in every px. Every second line of that picture is mixed with a colour, 5/16 to 10/16. The gallery was the same in every px;
  the credits (place 6500) are drawn pictures without typed names. Ours: "no" to the question about the player's name goes
  back to boy or girl, in the original to the title, and that question begins on "no" there.
- **Repairing Bug Plates** (`src/restore.lua`, `src/scenes/restore.lua`, `src/scenes/platelist.lua`). Rules, tools, plates, times and pictures are
  read from the code (overlay 0, 0x02256xxx to 0x02260xxx) and from BPDATA, BPLAYER and P2D_DATA; the order of the pages, positions, movements and
  effects were measured in melonDS (2026-12-27). With the same strokes 227 sounds of the six tools come within a sixtieth of a second of the
  original's, and 384 random actions with laser, pick and hammer in 16 runs leave the same in every cell of the crystals and the plate. (One
  cell with 136 instead of 137 had been a blow that went through an old hole; it goes around it, 0x02257C10.) Terriermon's sentences 56,
  59, 60, 65 and 99 are said by no place that was found in the program. "Auto Repairing" tells more missed cracks than there are, as the
  original does (0x0225B168). Ours: with a controller a cross moves over the plate and trembles by itself with file and cleaner; both screens
  stand beside each other, or one above the other in a tall window.
- **Degenerating with equipment on** (settled, 2026-12-27): the values are those without it, a second question warns, it is taken off and stays
  among the things one has. The same in ours.
- **English texts** of Ether and Medicine name other amounts than the ROM's numbers. The numbers count.

## Digimon Story: Super Xros Wars Blue and Red (2027-01-01, first version)

An automatic player has gone through the story of both, over the last battles to the ending and the staff roll, and on into the time after it.
As with Lost Evolution it jumped to doors and people, and its team was far too strong, so the order of the story is proven, how hard it is is not.
All 43 quests of each game were run through by the scripts alone, three of them open only after the ending.

6000 random attacks were given to the routine of the original (0x021F5BFC) in melonDS and to `src/sxcombat.lua`: hits, criticals and damage are the
same in all. States, poison, healing and melodies were read from the code and not compared like that.

Different from the original:

- **The team.** Three Digimon in front and three behind fight. The original keeps three more at hand, here they are on the farm.
- **Order of commands.** The original asks for the commands of all at the beginning of a round, here each is asked when its turn comes. Guarding
  lasts until the next turn of the one who guards.
- **Not there:** link play, "Reload Challenge" of the title menu and with it the tickets that call Digimon, the title of a city at the first visit, the
  logo, the fireworks behind the credits, pictures and sounds of single skills, more than one waiting skill in the lab, mods.
- **Guessed:** the tunes of battles and the lab, the picture behind a battle in some places, how often wild Digimon come, sounds of menus.
- **Battle screen "classic"** was made for three against the enemies and was not fitted to the three behind.

## Not found in the ROM yet

- **Start of a battle.** Order and times come from two recordings of the first game (`opening` in `data/ui/battle.lua`): flash, words, one scan
  after the other. How long each part of the scan takes was measured in melonDS by its sounds with one to five enemies: 193 sixtieths of a second for each in
  World DS, 138 in Dawn and Dusk, however many there are; ours does the same. *Changed on purpose:* on one screen the scan waits for the words,
  and it can be skipped.
  The scan frame is drawn by the engine. Heard in melonDS (World DS, one wild enemy): effects 35 flash, 39 frame open, 41 while the number rolls,
  42 it stands; the old tune fades out from 0.3 s, that of the battle begins when the white is gone. In the code Dawn and Dusk use the same numbers
  at the same steps. Scan data are added when the number stands, not after the victory; seen in World DS (+25 at that moment, kept after running
  away, nothing more on winning). Battles that are not wild give none (code). Seen in melonDS (Dawn): a wild battle, and one of the story with two
  enemies: "WARNING!", then each is scanned by itself for 2.3 s, the frame ends at "???" and NG, as ours does. The same in World DS with two enemies
  (the fight of place 80, started in melonDS with the game's own script commands).
- **How hard fights are (DS).** A team of Lv 51 to 59 that digivolved at the first chance loses some wild fights from place 88 on. With 8
  levels more in each form it lost none of 48 there and kept 99 % of its HP, so the numbers look right and the way of raising decides.
  All wild Digimon and bosses of World DS (406), Dawn and Dusk (761 each) were put into fights in melonDS: HP, MP, attack, defense, spirit,
  skills and resistances are the same as ours. *Put right:* their speed is rolled up to 10 % more or less (4 % from 100 on), ours was only more.

## Settled

- **The view of the places** (round 20). It does not keep the player in the middle but runs ahead of him, a pixel a step as long as he walks: up to 30 to the
  sides and 15 up, never down; it stays there when he stops and begins anew in each place and after a battle. The same in all four games (World DS 0x021FCB90,
  Dawn 0x02201BA0, Dusk 0x02201DC0, Lost Evolution 0x020A6344). When a script sends the view to somebody (World DS 0x49 with a speed), what is left of the
  way shrinks by the same amount each step (0x020C2440); 0x4B ends the following, and the view stays where it is. With that the opening of World DS ends at
  the same spot as in melonDS (210, 153), which was open for a long time.
- **The second scene behind the start of Dawn and Dusk** (script 0 from 0x20E0; round 20) is the tournament on the upper screen while Pulsa scolds the
  player: the script of the first place shows it (command 0x8A at 0x371F2). Seen in a new game of Dawn in melonDS; ours plays it, too.
- **Music and sounds, measured (round 20).** Instead of listening, everything the original writes into the registers of the 16 sound channels
  was recorded in melonDS and compared with ours at each step of the driver (192 a second): key, loudness, side, length and which channel.
  All 35 tunes of World DS, 46 of Dawn, 61 of Lost Evolution and 8 samples of Dusk (25 s each) are the same, and so are 610 of 613 effects.
  The three others (127, 138 and 255 of Lost Evolution) are long tunes on all 16 channels; which notes give way there depends on what
  was heard just before. That took these rules, now in `src/synth.lua` and `tools/vita/synth.cpp`: the volume of a tune counts once, all
  others twice; the 7 bits and the shift of the volume registers; timers from a table of 16 bits; notes that fade away no longer follow their
  track; the end of a track lets go of its notes; the importance of a note is that of the tune plus that of the track; a sample that is over
  keeps its channel for two more steps. One tune fades out for 16 pictures before the next begins (not in Lost Evolution), and each effect
  belongs to a player that can do one to four at once.
- **Music and sounds, how they are made.** The sound archive is Nintendo's usual format; tunes and effects are synthesized from the ROM's own notes, instruments
  and samples (`src/synth.lua`). `lovec tools sound_report <ROM>` lists per tune which instrument tracks sound and what gets lost. Changed on purpose:
  effects do not take channels from the music, and very loud places are pressed together instead of cut off. Read from the code: the tune of each place, 16 for wild battles, 34 after a battle of the story and 30 after a wild one (0x0222E578),
  25 in the main menu (seen in melonDS, too), 21 on the farm; shops have none. The tune of the place then starts from its beginning. Tune 29 is that of the credits. The new game screens play tune 28 (seen
  in melonDS; ours played 21 until then). Effect 1 goes with the A button, 3 with B and 0 with the directional pad all over the menus' code. A change of form plays tune 27 (32 when it goes
  back or joins another, 31 in Dawn and Dusk) and effect 9, read from the code.
- **Sound in Dawn and Dusk:** the same archive format as in the first game; all 46 tunes and 183 effects can be played. The tunes of places,
  battles, victory and farm islands and the sounds of the words in battle and of the menus are read from the ROM. The title tune (29) and
  the one of the main menu (28) were seen in melonDS (Dawn); shops play 28, too (read from the code). A tune number with a minus means silence (0x0204BECC: the old one fades out,
  the new one does not exist). A falling Digimon
  sounds like in the first game (39, 0x0223F480). Shops have no sounds of their own; menus have 4 for what is
  not possible and 13 for another page (World DS also 10 for paying), read from the code. Tune 35 is the map of the gate, 30 the credits.
  Nobody has compared it by ear with the originals.
- **Lost Evolution, round 19** (all settled, read from the code; what was seen in melonDS is marked):
  - *Battle rules.* Damage ends a sleep (0x0225C8F0). One on several places is hurt at each place a skill covers, but a change of stats or a status
    happens to it once (0x0225A324, 0x0225A6B8). The damage (0x02251478) takes the attack as skills changed it, but the defence one came with
    (+0x94, not +0x88), so skills that change the defence do nothing there. That looks like a mistake: the fix "Skills change the defence" (on at first)
    lets them count. There is no effect 20: the battle (0x02258C14) knows 0 to 16, and no skill has another.
  - *Sounds of skills.* Operation 6 of the effect scripts (0x0208ED34) gives a place in a table of 85 sounds (0x0213F800), not the sound itself; ours
    played wrong ones until then. Operation 10 does not shake anything: a sine wave runs through the picture that fills the screen, 120 lines long and 4 px wide.
  - *Evolution Trees.* 35 trees (0x0215AB08) can be looked at in the DigiLab, with tune 43. A line shines when what lies at both its ends is there, by the rule at
    0x0210AD3C; a frame shines when a shining line touches it. Colours and places agree with melonDS.
  - *Badges.* Race k is animation k of sprite 55, a stage 24 + k (tables 0x02143FAC, 0x02143F2C). Exactly the ones ours had.
  - *Shadows.* No creator of people and no script command sets the bit, so everybody has one.
  - *DigiEggs.* No script of the story makes one (command 143 with a species below 54 does not occur), and the program makes them only in a match of two consoles.
    So the gallery of eggs stays at none, as in the original for one who plays alone.
  - *Owned Digimon.* The page behind Tamer Info (seen in melonDS) lists all Digimon by group and sorts them by group, level, species (the family) or name; equal ones
    stay as they were. The lists of our page DigiFarm do the same now, and Digimon can be moved there as well.
- **View size** (settled, round 18): the owner finds the maps right as they are now, at least 288 x 216 map pixels with a size from 50 to 200 %.
- **Items without effect in a battle** (settled, round 18): the owner keeps ours. Such an item is dimmed and refused, no turn is lost. In World DS it
  shows MISS and the turn is gone, in Dawn the turn is gone and the item stays in the bag (both seen in melonDS).
- **Farm of Lost Evolution** (settled, round 18, read from the code; the clock measured in melonDS). A day has eight periods of 4500 ticks, ten minutes
  in real time, which run in menus, talks and battles as well. They stand still on the farm, while the Digivice shows a deed (2020 frames, 0x02111E98) and from the end of
  a day until the question about the report is answered (measured in melonDS). Only a deed on the island the Digivice shows is seen, the others are in the report; that island is drawn
  among those with Digimon (0x02113C5C). *Assumed:* every deed takes as long as the one measured. Whose turn it is and what comes of it (0x02112094,
  0x021122A0) depends on the number of goods on the island (table 0x0215C0AC); finds bring 100, 500 or 1000 of money. The original forgets islands
  that come after an empty one, ours only with the fix "islands" off. A training takes one of 5 strength and gives 2 friendship unless it fails; the DigiMeal, once a day
  (0x02249524), gives 1, 3 or 5 strength; friendship grows by 5 a day (0x02112AA4). The terrain boards ask the dearer list of prices (0x020CBB74).
- **DigiPorts of Lost Evolution** (settled, round 18): the two maps of the world with their 26 places, seen in melonDS (`data/games/lostevo/ports.lua`).
  Since round 20 the page before it, "Where will you go?" with a picture for each part of the world (0x020B7744, `src/ui/partmap.lua`), also seen there.
- **Scene of a digivolution in Lost Evolution** (settled, round 18). The film behind it is an archive, `NCG_MOVIE/MV0002.bin`. Both scenes that play it
  (a change of form 0x020F6430, a DigiEgg that hatches 0x020ED670) take this one, `MV0001.bin` is never shown. Steps and words come from the code, the times
  were measured in melonDS on a digivolution. Hatching was only read: one who plays alone never gets a DigiEgg there. In ours the words stand on bands over the film, and one can skip to the burst.
- **Lost Evolution next to melonDS** (round 17, played from the start of free play; other places by turning an exit there):
  - *Steps between wild battles* are no steps: a counter of 50,000 goes down in each moving frame by a number between the two of the group, rolled
    again every 100 frames (0x020AA4CC). About 5 seconds of walking at Heritage Cape. Ours had battles far too often.
  - *"Change"* costs the turn, as assumed. Anybody in front may leave, a fallen one too, and one may go on changing until "Back".
  - *Tunes* (which ones are loaded): 4 on the page of a victory, 0 in the item shop and in the main menu, 3 while a Digimon digivolves or goes back.
  - *Shadows*: everybody on a map has one, under water too. Its size stands with each walking sprite, its picture is sprite 194. Ours had none.
  - *Places under water*: the console mixes in sixteenths, rounded down, so they are a little darker than ours were.
  - *Colour behind a map* where no layer shows anything: the first colour of its palette. Ours was black.

- **Small view of the battlefield.** The original has a picture of its own for each Digimon, shadow included, among the menu sprites
  (its number stands in the table of species: +6 of 16 bytes in World DS, +10 in Dawn and Dusk, the fifth word of a look in Lost Evolution).
  Places in World DS, from the left edge of the upper screen: 139, 155, 175, 195, 211, down 167, the second and the fourth 175. The view is now the
  same to the pixel as in melonDS (World DS with five enemies, Dawn with one). Lost Evolution: 141, 159, 175, 193 and 211, all at 167 (table 0x0225F270). INFORMATION and its lines stood a pixel off and are right now.
- **Patterns behind INFORMATION and NEXT DIGIMON** wander. Measured in melonDS (World DS, Dawn): 15 px a second up and 60 to the left; Lost Evolution, in the
  recording: 30 and 60. Dusk is like Dawn (measured).
- **Leviamon (World DS)** has two shadows in the original as well (melonDS, a battle started with the game's own script commands).
- **Words of a status.** The pictures spell them out ("POISON", "CONFUSION", "PARALYSIS", "SLEEP", "ATTACK UP!!"), so the ones we show are right. The dark card of
  a beaten enemy is seen in World DS and Dawn.
- **Without wireless** (decided 2026-12-23): all three games can be completed alone. What the offline mods of the Digital World Patcher do is here a fix per change, each on by
  default and with a switch of its own (decided 2026-12-24): "wild" (all three games), "routes" (World DS), "gates" (Dawn and Dusk), see `src/offline.lua` and
  `data/games/<id>/offline.lua`; off = as in the ROM. `tests/check_offline.lua` works out from a ROM what can be had, with
  and without it. It takes levels, stats and story flags as reachable; nobody has raised each Digimon in play.
  - *World DS* lacks 16 without it: the Veemon line with Chibomon, SnowAgumon, Flamedramon, Magnamon and all Imperialdramon, Numemon, Digitamamon, Omnimon, Gallantmon Crimson
    Mode, ChaosGallantmon. With it Chibomon (Data Forest, 15 %) and Veemon (Sheer Valley, 12 %) are wild, and six digivolutions are new or ask for something else. Never to be
    had are 43, 44, 45, 83 (Koemon, Bokomon, Neemon, Tortomon, only people of the story) and 321, a second record of Beelzemon. Groups 197 to 328 of `dat/ec` are named by no script.
    *Differs from the mod:* Veemon also lives in groups 54 and 55, where a ROM has no room for one more formation.
  - *Dawn and Dusk* lack 27 and 24 without it and without eggs of two of one's own (see DigiEggs). With it twelve wild Digimon of one game also live at the same depth
    in the other, and no form asks to have befriended itself. *Differs from the mod:* these twelve have no conditions here. In the mod Tsumemon, SkullGreymon and Piedmon keep
    "flag 0x64 off", which Dawn sets in its first place, so there they never appear.
  - *Armor digivolution* needs nothing: the DigiEggs that forms ask for lie in chests or are rewards. Dawn and Dusk: Miracle place 86, Purity 110, Honesty 130, Light 94, Kindness 102,
    Courage 137, Friendship 164, Love from "Explore Limit Valley". World DS: Friendship 96, Kindness 62, Courage for 6400 tamer points. An earlier list called them
    missing, because the scripts give them through a variable.
- **Saves of the originals** (`src/sav.lua`, layouts in `data/games/<id>/save.lua`): checksum, both copies and all fields come from the programs.
  DS was compared with a real save on the original's screens: names, levels, HP, MP, stats with and without gear, money, food, items, quests
  and place agree. Dawn and Dusk: nobody has a real late save, so one was made up (story over, four islands with 28 Digimon and 4 eggs, 50 goods, full
  bag). Both originals loaded it, showed it on their screens and saved it themselves, and all that was made up was still in that file. Levels, stats,
  islands, goods, memory, food needed, growth and EXP by race agree with ours; the place was compared with a save made on Login Mountain. That
  showed four mistakes, now right: eggs eat nothing (0x020CE040); a friend's Digimon that lives here after a link is not one's own (bit 1 at
  +0x120, overlay 12, 0x022A68E4), it stays out and one's own is back; names of islands end with a letter for "island" (0x5E); and the
  favours that ask for a number of species (World DS, 24 and 35) count those met or owned, which never gets less, not those with scan data.
  Which island was on the Digivice is not kept, it is drawn anew.
- **Saves for the originals** (`src/savout.lua`): the originals do not run the script of the place after loading, they take the people, exits and
  wild groups from the save. So our script of the place is run on a copy of the state and what it puts there is written. Exports of all three games
  were loaded in DeSmuME (menus, farm, talk, wild battles, exits and saving again work) and in melonDS (menu, walking, farm on view, wild battles).
  A state no story leads to can hang the original: it draws forever when nobody of a wild group fits (0x02054304), so a save made up by hand
  should not stand in the Union Room of Dawn before the story does.
  *Ours:* the people of the place stand still until it is entered again. How often each Digimon was met and defeated and the most damage at once
  go along as well. What does not fit is told before the export.
- **Farm islands in Dawn and Dusk:** tables, prices, food, growth, EXP, the outcome of goods and trainings (five a day) and the turns of the
  Digimon (every 7680 field steps one of the island on the Digivice, a battle counts as 3840) follow the program (addresses in
  `src/islands.lua` and `src/rom/dwfarm.lua`); a day and the goods looked at agree in melonDS (see Settled). The island on the Digivice is drawn anew whenever
  the upper screen comes back, among all Digimon living on islands (0x02287334); World DS draws among the farms. The clock goes up by one a frame while the upper screen shows the island
  (0x02287498), also during talks, and a battle adds 3840; what is left over behind the next eighth of the day is lost. It stands while nobody lives on an island, while a deed is shown
  (1529 to 1819 frames, so ours waits 1720, its own scene is shorter), while a script has put the island away (0xC8, until 0xC7), and from the end of a day until the question
  "Do you want to see the farm results?" is answered (all measured in melonDS, Dawn and Dusk alike). The eighth turn comes before that question, also after a battle. The tables of chances have a row for each tamer rank
  0 to 5 (0x021391F0). *Ours:* every island can have eight goods if its memory is enough
  (0x020CD894); the number of its ground only says how many the picture shows (0x0228E484), two on the first one.
  Read since: a discontent Digimon complains once a day (mark 0x1000), three days without talk or training raise the friendship by 2 (0x020CE5BC).
  The scene of a training (bubble, picture, points that hop) and the talk with a Digimon (topics by chance, lines of its personality, gifts,
  quizzes, +4 friendship once a day) follow the program and were compared in melonDS. The topic is drawn when the talk
  starts (0x02283DE0), so nothing shows beforehand. *Left out:* friends' Digimon, wireless training.
- **Skill pictures and sounds.** Every skill has a script for each side (`dat/wz`) that names its pictures (`dat/bgeff`), their places,
  times and sounds; all 870 of the first game and 1034 of Dawn and Dusk (the same in both, same interpreter) are read without an unknown
  opcode (`src/rom/skillfx.lua`). Compared with the first game running in melonDS: "Straight Punch" looks the same on the enemies' side; all others: see "second round". Read from the code too: the sounds of "miss", "critical",
  of values that rise or fall and of a Digimon that falls. The dark behind the pictures comes at once (12) or by one of 16
  levels a tick (13; 0x021FFAF8, the same in World DS). *Ours:* the pictures are drawn 1.5 times as large (`fxZoom`). One tick is 1/60 s: in a battle
  of Dawn in melonDS the counters of the main loop go up by 60 a second, none by 30, and the same in World DS. *Changed on purpose:* a picture that comes once per place goes to one target each, since our Digimon do
  not stand on five fixed places; the party has no boxes at the lower edge to put them on. Opcodes 21 to 26 scroll the layer of the pictures, a tick for each step; only
  Omni Blade, Positron Laser, Mega Tornado, Electro Blaster and Trinity Arm use them, none in Dawn and Dusk. They can be turned off in the settings, and a press skips one.
- **Pictures behind battles.** Read from the ROM (`src/rom/battlemap.lua`) with the tiles that change and the things in front of the enemies,
  which go by about three times as fast as the ground (seen like that in Digimon World DS in melonDS, picture 1). One tick of
  the changing tiles is 1/60 s, see "Skill pictures and sounds". *Our choice:* the modern battle screen leaves the things in front out, because they would cover the party.
  The first five
  points of the file `<n>a0n` are where the enemies stand, for every picture (0x021F9EA8; seen in melonDS for the third one).
- **Dawn and Dusk stats, skills and wild battles** come from the program's code and tables (addresses in `src/rom/dwpak.lua` and
  `src/encounter.lua`), and agree for the Digimon of one save (see Settled); of the enemies one was compared in melonDS (Kokuwamon,
  species 542, Lv 35): HP, all stats, resistances and skills are the same. Traits of wild Digimon (643 of 778 have some)
  count like those of one's own, except that none changes HP or MP (0x0222A16C to 0x0222A410); wild ones of Digimon World DS have none. Skill texts are read
  (`content.skillText`) and shown on the classic battle screens.
- **Farms.** All numbers and rules were read from the code and played for 300 days in the engine; one day was compared in melonDS (see
  Settled). The day counter goes up by one a frame in the field, also during talks, scenes and changes of place (0x021DB7F4, 0x02287588; measured in melonDS), and stands in
  menus and battles, while the upper screen shows a deed (flag 0x66; 27 to 42 s, mostly as long as the words are) or a script has put the farm away (0xD7), and until the question
  about the report is answered. So a day takes 12.8 minutes and its deeds, or about 16 battles (the steps of a battle stop at the next eighth of the day; the turn there comes back in
  the field). A day that ends in the field has an eighth turn before the report, one that ends with a battle has not (both seen in melonDS). *Not taken over:* the
  2 s before each turn, and the stop at the question whether to save (0x409); with "farmEvents" off no scene holds the clock; every wild battle counts, also a lost one; a Digimon without room on any farm waits outside and is not
  affected by days (the original has 40 places in all, 8 along and 4 x 8 on farms, and the days go through the farms only); training with a friend's Digimon is left out. Selling a farm is refused when
  its Digimon do not fit on the others.
- **Training in World DS** begins with its tool, as in the original (overlay 5, 0x02290DF8; played in melonDS 2026-12-31): one picks a tool from those the
  goods of the farm offer, then has it in the hand and uses it on any Digimon until one puts it back. Meanwhile a bar under each Digimon shows its stress,
  red with a cross when this training would take it above 100; then there is only the sound for no. The bar (frame, filled px, colours, 1 a tick) and the
  scene afterwards (bubble, picture, points, sounds, 70 ticks for a failure, at least 120 for the words about a success) are the original's. A value at its
  best already counts as a success, and a favour that asks for a training is met by a success only (0x0209F9C4). *Ours:* the lists stand beside the picture, "Training" is a row
  above the goods, and keys or pad take the tool from one Digimon to the next (L and R there) instead of moving it freely; mouse and finger carry it
  freely. The Digimon walk about on the whole farm screen, in the steps and the box of the original (0x020C4790), and stand still while the tool is over them
  or they train; ours also while they are chosen in the list. Those out of sight stand still there, ours walk on.
  Dawn, Dusk and Lost Evolution do it the same way (2027-01-01, Dusk not played), with another bar: in Dawn the trainings of today, of five, red after the
  last one; in Lost Evolution the strength that is left, never red, and words about one without any. Lost Evolution plays the picture first, whatever comes
  out of it, and 127 ticks later bubble, points, words and a second sound. Their Digimon walk on only every eighth time (Dawn 0x02064334; in Lost
  Evolution measured, the routine was not found).
- **Scenes.** Side scripts, routes of people, camera moves and the bubbles over heads ("!", "...", a drop) are read from the code; all 170
  places ran through with them; in melonDS only the first scene of Dawn and the one after a lost battle in World DS were compared. Where a bubble stands is read from the file of each figure (half its width, its height; Lost Evolution has a place of its own)
  and agrees with the first scenes of World DS and Lost Evolution in an emulator (2026-12-29). Everybody who walks looks where they go: the
  program takes the direction from the movement (Dawn 0x02062BB4) unless mark 0x4000 is set (0x5F and 0x60 there, 0x68 and 0x69 in World DS). The colour behind a map and who stands in front of whom are read as well. Skipped: the effects of the
  presentation before a new game (script 0). What looked like a picture for a new tamer rank (0x13C in place 7) is the player naming the new farm.
  Places have no other flashes or tints.
- **Story flags.** Most stand for a step of the story nobody has named; 0x71 is set at the end of the beginning, 0xA2 later (0x98F2, 0xAB0C). *Ours:* a start without a story, for
  tests (`--quick`), sets 0x71 and 0xA2 as for an early Data Forest (`data/games/dwds/game.lua`); a real game gets them from the scripts.
- **Dawn and Dusk scripts.** Every command of the 501 scripts has a known length, and all rectangles and people of all places were run in
  both games without an error; compared were the first scene, twelve doors and the people of some places (see Settled). Effect pictures (0xA8 to 0xB0), the fade to a
  colour (0x125, earlier taken for place titles) and people who fade away (0xFB to 0xFE, 0x15C, earlier taken for an earthquake) are read from
  the handlers and shown. A picture on the map stays where it is on the screen when the
  camera moves, unless 0x16F with -1 ties it to the map (0x020463F4); ours always moves with the map. No script moves the camera by a command while
  one is shown, and none uses -1. *Skipped:* see "What scripts still skip".
- **DigiLab in Dawn and Dusk:** all 1119 DNA recipes and 16 armor forms are read from the ROM; conditions, the values of the new one and the
  chances of a DNA digivolution without a new form follow the program (overlay 8, addresses in `src/lab.lua`), and every recipe was made once.
  A DigiEgg is not used up. The screens are ours: the original shows the steps on two screens with moving pictures. When the partner leaves
  a team that then has fewer than three, the first of the reserve moves up (0x020309B4). *Ours:* the partner may not be the last one in team and reserve: the
  program lists all Digimon without such a check. One that waits for a favour cannot be used (mark 0x100).
- **DigiEggs in Dawn and Dusk:** which egg two Digimon lay (0x02034AF8), its size (0x02035818), what it takes to hatch, what comes out and
  what it gets from the egg (0x02034D00, 0x02034E2C) follow the program; all 64 kinds were hatched once. *Our decision:* the original pairs
  one's own Digimon only with that of a friend over link play ("Digimon Matching"). There is no link play here, so the DigiLab lets two of
  one's own make an egg; both stay as they are. *Ours:* a new egg goes to a farm with room, else into the reserve
  (0x02035970 only makes it, in one of the 40 places); it gets EXP on the farm like any other, never fights, and hatches only on a farm. An egg inherits no skills: 0x020341F4 keeps its
  parents and grandparents with the names of their tamers, for a page. Ours keeps the species and shows them, and the list of the
  biggest eggs (0x02035970) in the DigiLab; tamers are left out, they are always the player. Four conditions of kinship and tamer
  (38 to 41 at 0x0203514C) are used by no egg in either game.
  A new egg gets the "Digiegg Born!!" screen (0x020347BC): words, numbers and places of the digits are the original's, its size counts tenths
  of a centimetre. *Ours:* the two parents coming together before it, the background (the film of the first stage) and all on one screen.
  *Not compared* with the original running, which needs a second player for it. Sprite 545, a frame "Hatching Conditions", is not used yet.
- **What scripts still skip.** World DS: small effects. Dawn and Dusk: 23 commands without a handler are used by the scripts that can be reached; all
  were looked at in the program. Most do what only the two screens need: the frame of the Digivice (0x17A, 0x17B), the farm view (0xC7, 0xC8), closing a
  box (0x9C), collisions that are switched off (0x73 to 0x76; ours never stop people in a scene). 0x14A saves by itself ("Saved!") and 0x142 restarts the
  console, both used once, at home after the end of the main story (flag 0xC3C from place 264; "Continue" clears it, 0x0202EB48).
  *Ours:* two seconds of black, then the game goes on, nothing is saved.
  0xE5 starts the moving colours of a place, which
  ours always move. 0x160 makes a person see-through (sprite mode, +0x80), so that 0x15C can fade them; built in.
- **Talks on the farm (World DS)** follow the program (0x02285050, 0x022853EC, 0x0228478C), see `src/chat.lua`: news once, else one of eleven topics by chance; presents and
  quizzes only until the first talk of a day, which alone brings friendship and less stress. After a present, a question or a wish (marks 0x80 to 0x200) the next talk is small talk. Some texts
  are left over: the groups 0x2C to 0x37 are introductions of twelve species, for which the overlay even has a table (fourth pointer of 0x0229513C), but
  the program never reads it (Dawn and Dusk do); 0x2B, 0x48 and 0x49 are asked for by neither of the two functions that choose a topic. *Ours:* a new farm, goods or neighbour from before a save was imported are no news.
- **Favours of Digimon (World DS):** who asks for which one (0x0208B40C) was compared with the program in melonDS, 8,000 drawn cases, all the same. The farm it
  has to live on goes by the kind of ground, not by the number of the farm type (0x0208B23C); an egg never asks.
- **Playing time.** Ours counts seconds, also those of fast forward. World DS adds one a frame, 60 a second, and takes 64 for a second, so its hour lasts 64 minutes.
- **Shops.** The rare shops (1 and 3) have no
  condition of their own: they are opened only by people in place 10, which one has to reach. The stock is drawn anew when flag 0x3F0 is off, and drawing
  sets it (0x020D5F14).
- **Digivolving, degenerating, scan data.** Read from the code; every digivolution of the ROM was tried in the engine; those compared in
  melonDS had the same values (see Settled). Five digivolved Digimon of a real save (Lv 17 to 29) have about the stats our engine gives when each form was
  raised a few levels longer than needed.
  Traits that protect from an element: the code looks one element further than the help says ("Halo", for Holy, protects from Dark, and
  "Shadow Walk", for Dark, from nothing). We follow the code; `Reader.trait` in src/rom/evolve.lua is the place to change that. The traits
  Digivolve Soul and Mutation (kind 0x2F) are read nowhere in the program, so they do nothing in the original either.
- **Favours (quests).** Read from the code and played through by a simulation; one was compared in melonDS (see Settled), and two were played on the screen
  with a real save from the talk on the farm to the reward: 29 (training) and 30 (the ghost, three scenes in the Chrome Mine one after the other). Quest 54 says
  it needs 200 gallery entries, but the code reads that byte as -56, so it is always met; we do the same. "Highest level"
  and "most Digimon" are the best so far, as in the original; a save from before counts from what is there now. Tamer points (`state.points`)
  come from levels gained, training, favours and scripts (all read from the code). A Digimon in an old save gets a random personality when it is loaded.
- **Travel gate.** The list of areas and their conditions are read from the code. The screen of World DS with
  the picture of each area, its sounds and the mark on those not visited is the original's (0x0208A948, compared in melonDS). Ours: the dots that
  show how many areas there are.
- **Quests in Dawn and Dusk** follow the program (addresses in `src/union.lua`): conditions, flags, changes of the places, reward. Every
  counter has the quests of its own union or group. The byte with which the client is compared is its
  personality (+0x1D, 0x021FC20C). *Ours:* a Digimon that asks has to live on a farm island, the program goes through all 40 (0x021FBE2C);
  at the counter, "Not offered yet" lists only what the story has reached.
- **How far the stories play through** (test players with a very strong team, so this says nothing about how hard the fights are). World DS: a new game
  on foot goes from the first scene through the fight against Chronomon Destroy Mode into free play and wins the next fight in the Core Field; what
  is left are the 7 Demon Lords, whose favour asks for 15 allies of the Mega stage. Dusk: to the end with credits, and through "The Legendary Tamer"
  after them. Dawn: through "The Final Battle", credits and the quests after them. The players of Dawn and Dusk jumped to the place where the next
  flag is set; on foot from a new game Dawn is under way, Dusk not tried yet. Every flag of the main story of World DS has a script that sets it
  (5F, 62, 66, 286, 288 and 3F1 are only asked for or set by the program).
- **Modern battle screen.** The things in front of the enemies (plants, posts) stay out there: tried between enemies and team in the
  pictures of DS and Dawn, they stood under the feet of the team or behind the wheel. 35 species of DS have no walking sprite (named ones: Tortomon,
  Datamon, Devitamamon, Ebemon, ShineGreymon, MirageGaogamon, ClavisAngemon, Healing Plant); in the team they show their battle sprite.
- **Digivolving in Dawn and Dusk** follows the program: conditions (0x020326C0), one step back at a time and only on conditions of its own
  (overlay 7, 0x0228D45C), four learned skills that stay in every form besides the one of the species. A skill is learned when its level is
  reached; with four known, the player chooses. A Digimon that joins knows only the first
  skill of its species, whatever its level (0x02030C64 clears the other three; ours gave it all up to its level until then).
  The Digimon that may not
  change (number at 0x02139848) is the client of the quest that is on (0x021FA9A8). Flag 0xE6B is a switch of the developers: digivolving
  without conditions; no script sets it.
- **Coliseum in Dawn and Dusk:** the four exams for the tamer ranks are part of the scripts and were played, won and lost, with a boosted team.
  The scripts ask with flag 0xC3E which of the two games it is; the program answers it (0x0202EB1C), a save cannot change it. Link play and the
  DigiColiseum over the net are left out.
- **Gate to the areas in Dawn and Dusk:** places, flags and names are the original's; it shows a list, the original a map with symbols.
  The entrance of the active quest is taken as soon as its area is chosen, and the second entrance in the table is never used (both 0x02046530).
- **World map of Dawn and Dusk (the gate, 0x020CA154), new:** map, points, signs, pictures, species and tune 35 are the original's; this replaces the list
  in the entry above. The cursor is the original's too (0x020CAEAC, measured in melonDS): 2 px in a sixtieth of a second, it
  stays on an area below 10 px away, going back leads to the city by halves, and choosing asks "Return to ...?" or "Go to ...?" with "No" chosen.
  As ours shows more of the map, the map follows the cursor in its own way. Sprite 447 is a bar of
  lines that wanders over the picture, sprite 442 a glowing swirl on areas 5 and 20 once they are open (0x020CA918).
- **Reflections in water (ours, World DS):** 63 places have them. How high the ground lies above the water is measured in the picture (16 px in most
  places, steps of 16 px); high bridges are written down by hand from their shadow on the water. Guessed, as no shadow shows: the bridges at
  the top right of picture 150 (96 px) and of picture 199 (80 px). The small pools of Digi-Central on picture 37, the sea floor and the lava
  have no reflections.
- **Calumon's report (ours, World DS):** two screens are one here: list left, details right. Food, days and marks match the original's pages for the same save. The player's own face stands in the balloon of the call, as seen in the original. The number of the day is the running one in all three games (World DS 0x204 of the save, Dawn and Dusk 0x258), and an imported save goes on from there; there is no call in Dawn and Dusk.
- **The Egg Shell** of Dawn and Dusk has no use, it is only for sale. Chocolate and Sundae lower stress (+0x72, confirmed by the digivolving conditions and the tutorial).
- **Following Digimon** walk 10 steps (20 pixels) behind each other, measured in melonDS. A loaded game puts them where the save says.
- **Films.** The five films, the same in all three games, are the backgrounds of a Digimon that changes its form, one per stage of the new form; there are no story
  films. Which one, how fast and when everything turns white is read from the code (DS 0x02047384, 0x020474E4). In DS tune 32 belongs to going
  back (overlay 6, state 0x4B3 of 0x02295574), and ours plays it for joining as well, which the original only has between two consoles; an egg of Dawn and Dusk that
  hatches shows the film of its stage with tune 31 (0x02078664). Compared with Dawn in melonDS (Coronamon to Firamon, picture by picture): film alone, old form,
  words, white, new form, stage and name come at the same times. *Ours:* a press skips to the white, all is on one screen with the changed stats, new traits are
  named, and very tall Digimon stand lower, so that the head is seen.
- **Tamer rank** rises only by story script 0x10B, five times, all in map script 7. In saves from before this was kept, it is
  restored from the story flags set at the same moment. The order is that of the
  developers' lists in script 0 (0x92, 0x97, 0xDE, 0xEC, 0x109).
- **Growth.** Each stat gain at level-up is rolled as in the original (DS 0x0207FB70, Dawn 0x020558E8): the average is recalculated from the level, what the
  rolls gave more or less is kept beside it (`m.extra`). Digimon from before that have the average.
- **Dawn and Dusk beginning:** boy or girl, name, team, then the story from the scripts. The ones that turn back into rookies are made new
  (0x0202E7AC, 0x02030D44): level of the species in `dat/dm`, no gear, the name stays. Nothing is
  shown between the nicknames and the story (a new game of Dawn played in melonDS: it fades straight to the first place). Rank limits are those of Digimon World DS.
- **Number of wild ones in Dawn and Dusk** depends on the quest that is on (overlay 0, 0x0220798C). Without one it is always a single one.
- **Checked against the originals by a program.** melonDS was built as a library (kept apart from this repository because of its licence) and
  runs next to this engine in one process. For the rules it calls the original's own routine on invented fighters with the same random numbers; for
  the pictures it goes to each place and into a fight against each kind of Digimon and compares the screen px by px (5 bits for each colour).
  - *Rules, World DS, Dawn and Dusk:* damage, healing, status, changed stats, EXP, level-ups and the order of turns come out the same. What wild
    Digimon do was compared by how often they do it. Items, digivolving and the farm: see the second round below.
  - *Put right by it:* Skill Adept and Skill Master make only a status last longer; the chances of changed stats, a status in place of another and
    resistances in Dawn and Dusk; those that are down count for the order of turns; whom wild ones help and heal; a skill
    that a wild one knows twice (Patamon in Dawn and Dusk) was used too often; and water and lights over a
    map were mixed the wrong way round (12/16 of the water and 6/16 of the ground instead of the other way), so that they looked duller.
  - *Left out on purpose:* the fourth hit of Multi Gatling (skill 502, Dawn and Dusk) reads the number of the skill as a place once its target has
    fallen; ours goes on to the next one. A wild one in World DS with a skill for its own side that reaches more than there are places reads old
    memory; ours stays within the places.
    Dawn and Dusk do the like with skills that raise resistances when no place reaches two of its side; ours takes anyone. In all three the colours that move in the place one leaves go on once more in the new place and leave a
    few of its colours mixed up; ours do not. World DS lifts the darkest colours of figures from 0 to 1 of 31.
  - *Now a choice in the menu* (mistakes of the original, on = put right): attacks that knock out by chance (they left the enemy with its HP), and
    skills that raise all resistances (Dawn and Dusk left out four of the eight).
  - *Lost Evolution.* Actions, the order and number of turns, the start and end of a turn, running away, the choices of wild Digimon and "Auto", EXP, money and scan
    data of a victory, level-ups, friendship, digivolving and going back come out the same on invented fighters. It reckons with floats of single
    precision, so ours does too.
    - *Put right:* wild Digimon left no items behind; EXP won on the highest level was lost instead of counting on; going back took too many stats
      and did not raise the highest level (+0, 1, 2, 4, 5, 5, 0 by stage); those in reserve got no friendship; the bonus for EXP and money was
      the best one instead of the sum.
    - *Put right in fights:* what lasts some turns lasted one too long; a confused one attacks the other side with its weakest skill; poison hurts
      once, after everybody has acted; the order at equal speed; skills that throw one out of the fight were missing; HP and MP drained are
      half of the damage; skills that drain cause no counter and no stagger; "Auto" chose by chance; the last one standing of both sides
      cannot be knocked out at once.
    - *Left as they are:* the traits for finding items (35 to 37) do nothing, as in the original;
      its page of a victory hides the names of evolution plates one does not know, ours shows them.
    - *Seen:* one screen of 248 places: 246 are the same in every px; two of Thriller Ruins (2361, 2370) have a hole of one px, light green in the
      original; ours shows it as well since round 24 (12 pictures have such holes). The standing figures of 304 wild Digimon; Kimeramon differs in 4 black px, see "Attacks and hits". Everybody and everything on the maps
      in these screens. The six places of scenes (1040 to 1045) are the same in every px.
  - *Seen:* one screen of 170 places of World DS and of 245 each of Dawn and Dusk; the standing pictures of all figures of wild Digimon. The
    second round has their pictures of attacks and of being hit.
- **Checked against the originals by a program, second round** (December 2026): what the first one left out.
  - *Digivolving, going back and scan data* (World DS, Dawn, Dusk; 3000 times each): the same, except the line of Numemon, which `src/offline.lua` changes
    on purpose. Put right: what a Digimon that goes back in World DS knows of its forms, and that one that was a Mega once stays at that.
  - *Items* (10,000 uses in World DS, 9,400 each in Dawn and Dusk, 2,000 in Lost Evolution): the same. Put right: whom an item for several reaches in the
    menu (neighbours, never across the end of a row), and items that give more EXP work only in a battle.
  - *Farm* (World DS 1,850 days and 1,512 deeds, Dawn and Dusk 1,400 days and 11,200 deeds, Lost Evolution 600 days and 3,300 trainings): the same.
    Put right: in World DS they grow slower as soon as the food would not last another day, not the day after; what makes a stat weaker knows no
    limit; of several cross ones anyone does something; eggs do nothing; Digimon without a race learn nothing by living on an island. A Digimon stays at its
    workshop, and what it makes is decided at the end of each day (Lost Evolution, 0x020EADFC). The original forgets the islands
    that come after one without Digimon, and mixes up machine and water Digimon when a training gives twice the EXP; both are a choice under "Fixes"
    (`islands` and `training`, on at first) since round 20.
  - *People and things on the maps* (World DS, Dawn, Dusk): 1.6 million px of them on all maps. What was not found again are things of the place before,
    left there by the way the test jumps, and what is hidden behind the player or a window.
  - *Skills.* The scripts were followed tick by tick (870 of World DS, 1034 of Dawn, 1300 of Lost Evolution; Dusk has the files of Dawn, a sample was
    run), with the numbers the console is told for mixing. Put right: a show of n ticks is seen (n + 1) times its rounds and one more; the first
    picture of each round stays a tick longer; the pictures are mixed with the background by both numbers of a frame, not only by the first; there is one
    mixing for all pictures of a screen, told last by the one that changed last, and the picture a sequence begins with covers the
    background (`M.mixed` in `src/rom/skillfx.lua`). In Lost Evolution a frame stays twice its ticks and two more, its files say how far a picture is
    moved, it gets darker in 31 steps, mixes a little weaker (14 of 16 become 13), and what fills the screen is not mixed at all. *Left:* 650
    of World DS ends before its pictures do; in 16 skills of World DS that also show something on the other screen the first picture there is
    hardly seen for four ticks, by a number left over from the battle. The pictures themselves are the same in every px (2,025 frames of World DS, 1,480
    of Dawn, every sequence of Lost Evolution; there the console sometimes falls behind, so that a large last picture is cleared before all of it was seen).
  - *Attacks and hits.* The pictures of all figures: the same in World DS, Dawn and Dusk. The figures of Lost Evolution stood still in ours; now they
    move, attack and are hit as there (`M.fighter`, animations 0 to 2 of SPR_NANR). Six of them (Kimeramon, GKuwagamon, Cherubimon, AVolcamon, Examon,
    Merukimon) have pictures that differ in 1 to 38 px: these use colours their files do not have. The console shows there what stands behind them in its memory,
    colours of other sprites, which depend on who else is in the fight (seen in melonDS); ours leaves them black.
  - *Credits and scenes of Lost Evolution.* Put right: both screens, the names, who walks past, the colours of the fireworks; pictures and shining
    letters that were missing.
- **Compared with the running originals** (melonDS, the same save in both; December 2026). The same in both unless noted:
  - *Dawn:* a loaded Digimon's level, HP, MP, stats, traits and techniques; two digivolutions; Digimon from scan data (three species at 200 %); buying and selling;
    walking, sliding along walls, twelve doors, where people stand; the first scene; the travel map and where one arrives; a day on an island (food, growth
    and EXP of eight races on four terrains); price and size of the goods looked at. What was seen in Dawn counts for Dusk, which is the same program.
  - *World DS:* digivolving and two steps back; a farm day (food, EXP, levels of six Digimon); waking up after a lost battle (place, words, healed, money
    kept); one favour, word for word up to accepting it; the pages of the farm.
  - *Put right by it:* a new form gets a name at once and, in Dawn and Dusk, a new personality; the clerks for equipment and items there were swapped; who
    stands where behind a door; the fight above the first scene of Dawn; what a quest wants next; 46 points of the scan data are lost by the countdown;
    the "Quest" sign over areas not open yet; islands of an imported save had no picture; the bonfire helps every dragon of a farm and a level
    there fills HP and MP; talks on the farm; asking a favour brings no friendship.
  - *Not in ours:* +40 growth from a Digimon that visits over wireless. *Ours:* a "!" marks a Digimon with a favour in its menu already before the talk; the
    original shows a "Quest" sign over it once the favour is accepted.
- **Controller.** The owner tried a real pad: it works, and the button labels are right.
- **Dawn and Dusk are one program.** Compared word by word (addresses aside): 22 places of the main program differ, 2 of overlay 0 and 7 of overlay 17;
  overlays 1, 2, 6 to 16 are the same, so battles, menus, islands, shops and the DigiLab of Dusk are those of Dawn. Ours for Dusk had three mistakes, now
  put right: the player has looks of its own (4 and 5, in scenes 8 and 9; 0x020307B4), 48 of the 74 groups of wild Digimon have other conditions
  (8 bytes further in the record), and which menu pictures Dusk swaps for the next number is a list in the program (0x02119440).
- **Fleeing from a battle of the story** costs the turn in all three games (DS 0x0224D8D4, Dawn 0x02248DDC, the same in Dusk).
- **Gate Disk** next to the original in melonDS: in a town "Use" does nothing; in Dusk's Login Mountain one disk is gone, flag 0xBC1 is set
  for a moment and the player stands in the Dark Terminal, at the same spot as ours.
- **Whose save it is.** Dusk sets flag 0x46 at the start and takes only saves with it, Dawn only those without (0x0203F480). Both loaded a save made that
  way, and the import no longer asks.
- **Pictures in scenes of Dawn and Dusk.** They can start at a person (0x152) and stay with him (0x16F), a script waits until one has played (0x154, 114 times),
  and they go when their script ends (0x0203E7D4). Seen running: the dark signs over seven people on map 171, the black sun on map 231. The colours of people on the upper
  screen go up and down (0xCF, 0xCD), as those on the farm of World DS. Scenes on the upper screen and the credits were seen running in Dusk.
- **Opcode 0x14A of Dawn** asks at the end of a chapter whether to save (0x020D3680). Left out: our menu saves at any time.
- **Attacks that knock out at once (World DS)** give the status 2, the same that a fighter gets whose HP run out (0x0224C92C), so it falls, as in ours.
- **Selling** gives half the price for every kind of thing in Dawn and Dusk (0x0228D910).
- **Large bosses.** Every part is a fighter of its own (DS 0x0224A6AC; the tables of parts are the same in Dawn and Dusk): own turns, speed, skills,
  defence and resistances. A skill that covers several parts hits each of them, and all of it goes to the one with the HP, who also has the status; changed stats count for all parts, on
  the turns of the main one. Parts give no EXP, but food. So bosses act two to four times as often as before.
  The player aims at each part, as in the original; a skill for one place shows its picture there. The choice begins at the part with the HP: the others
  carry -1 HP and do not count (melonDS, Grimmon in Dawn).
- **Chance to hit.** The program puts the level of the attacker on both sides of the formula (DS 0x0224E040, Dawn 0x02248DDC), so the level of the
  target does not matter. The measurements of damage did not show it, as misses were too rare.
- **What wild Digimon do** (0x02250E28, 0x02250718, 0x0224F82C): skills by their weights without asking for MP, those of fixed places only while somebody
  stands there. Skills other than attacks go where they reach the most, else: help for attack, defence, spirit or speed to the one who has the least, what weakens attack,
  spirit or speed to the one who has the most, less defence or poison to the highest level or the fewest HP by chance, the rest to the highest level. The records have a field for
  running away at half the HP, but no species uses it.
- **Status in battle.** Poison hurts after what its owner did, a tenth of the full HP, and can knock it out; every status ends with the battle. In Dawn
  and Dusk confusion, paralysis and sleep of an attack do not replace another status (0x02248DDC). Skill byte 0x17 is the chance of stagger, only without another status.
- **Digivolve Disk** (World DS): used in battle it is gone and sets free skill 230 + 2 x race, + 1 above the first stage, on all five places and without
  MP (0x0224CFF8); for one race it heals the own side. The traits Friend Power and Finishing Power add 10 and 20 percent (0x0224CCA0).
- **How far away someone can be spoken to** (DS 0x020C5120, Dawn 0x02063DC0): 8 px beside the box of the person and 5 above or below, so 20 and 15 px from
  the feet, and not with the back to them. Checked in all places of DS and Dawn: whoever cannot be reached like that, behind a counter for example, has rectangles in front.
- **Who earns EXP.** All six, those who fight and those who wait, earn the full EXP while they stand.
- **Things on reserve and farm.** The menus reach those who fight and those who wait (0x0204C818). Who moves to a farm of World DS takes everything off (overlay 5,
  0x022942F8); the engine does the same. The same on the islands of Dawn and Dusk (0x020CD630 calls 0x0205F204 for each of the
  three things); ours let them keep it until round 20.
- **Names.** In the original a Digimon keeps the name it has when it changes form, even if that is the name of its old species (the late save has a Garurumon
  called Tsunomon), and only eight letters of it. Ours shows the whole name of the new species unless it has a nickname; since round 20 that is the
  fix "names" of World DS, Dawn and Dusk and can be turned off. A save tells the two apart by comparing the name with those of all species.
- **Renamon and PawnChessmon in the late save** are stronger because of their farm: a Scale of level 3 gives 10 HP a day up to 400, a Sandbag attack. The
  growth tables are right.
- **Resistances.** The same numbers everywhere in the program, no reordering; the engine is right even where it looks odd (Greymon and fire).
- **Colours behind the places of Dawn and Dusk** come from the third number in dat/ec/enctbl.bin, one of ten in overlay 0 (0x02207978); earlier taken for
  colours of the battle pictures. The places were black there.
- **Small events on the farm** in the first game, read from the code (0x02287070, 0x022871BC): at every eighth of a day one Digimon of the
  farm on view does something. Friendship below 10 or 20 comes first (once a day each), then food that will not last (once a day per farm),
  then by the number of goods 0, 30, 60, 80 or 91 % that it uses one of them at once, and 3 % each for friendship, less stress and money.
  Who does what was compared with the program in melonDS, 524 cases, all the same. One that has complained in a talk is silent until its friendship changes
  (marks 4 and 8, 0x020A0908). *Not built in:* moving to another farm clears these marks in the original (0x022942F8).
  Which farm is on view is drawn whenever the upper screen comes back: seen in melonDS after the menu, never after going to another place (Dawn 22 times,
  World DS 4 times). After a battle the scripts of
  Dawn open the view again (0xC7), and after a shop its upper screen is built anew (seen in melonDS, on a farm without Digimon, so no change of farm was
  seen). *Assumed:* also after other screens of ours that cover the field. Growth from a deed counts at the end of the day for a Digimon of
  the right race (0x022880E0, by race as ours). What was done today is in the save of the original (0x43D8 in World DS), so ours saves the list too
  and takes it from an imported save.
- **Upper screen with the farm** in the first game, read from the code (0x02286A28, 0x0208E524) and compared with melonDS: the frame, whose
  "D" and "DIGIVICE" are the clock of the farm day (one part more every eighth), the sign, the lines, the order in which they go and come
  back, the name, the balloon with portrait, name and tail, and the pace of the words. Dawn and Dusk: the same
  parts in gold, read from the code of both (Dusk has no colours of its own here), Dawn's compared with melonDS. The sign says "CALL!"
  once the day is over and nobody has answered; ours does so until the
  question about the report is answered, either way, or the report is read (Dawn and Dusk do not ask).
- **Result of a deed on the farm.** The picture w_qa01 of each game, green in the first, orange in Dawn and Dusk (both seen in melonDS, Dusk's read from the
  ROM), no portrait. It comes in from the left in 8 steps, stays 120 and leaves to the right in 8 (Dawn 0x0202C294, the same in the first game,
  0x020AC884). Ours does the same; *ours:* it grows when a text has more than three lines.
- **Beginning of Dawn.** Compared with melonDS: boy or girl, name, team, then a nickname for each Digimon, the middle one first. After every
  name typed World DS, Dawn and Dusk ask whether it is right, with "No" chosen; so does ours. A Digimon whose suggested name is kept has its whole
  name or its first eight letters, see "names" under "Fixes".
- **Walking and wild battles in Dawn.** Measured in melonDS: 120 map pixels per second, diagonally 2 across and 1 down, as in the first
  game; a battle at 50000, and what a step adds is rolled again after 100 steps (0x022049C4), not after 30. A step there is one pixel, so
  120 a second, twice as many as in the first game: a battle came after 309 steps, 2.6 seconds of walking.
- **Encounter rate and walking speed.** One field step per frame (60 a second), 120 map pixels per second, about
  3 to 4 seconds of walking per battle. Measured in melonDS in normal play from a save.
- **Large bosses of Dawn and Dusk** (0x02248638, in Dusk 0x02248838) change once their HP are below a share of the full ones: that takes the turn,
  shuffles their resistances and raises attack, defence or spirit by a tenth (`data/games/dawn/changes.lua`). Parts without HP of their own change on
  their first turns. Read by running the original's routine for every boss.
- **Skill targets.** Bit 2 is the chosen place, bits 1 and 0 lie to its right (the original's range display).
- **Gate Disk.** Dawn and Dusk: using it (overlay 7, 0x02284E8C) takes one, sets flag 0xBC1 and closes the menu; script 0 then goes on at 0xA96 and leads
  to the Shine Terminal (map 12) or the Dark Terminal (map 34), rectangle 19. Not in towns: flag 0xBCE, set by opcode 0x14C (0x020492A4) for pictures below 0x35.
  World DS has one in its tables (number 0x30, price 2) without any effect in the use routine (0x020809FC); no shop, wild Digimon or script command gives it.
- **Credits** (`src/scenes/credits.lua`), read from the code; only those of Lost Evolution were compared with the running game. World DS (map script 7 at 0x11C26, opcode 0x132
  mode 19, screen 0x020C8E7C): 46 pages of the file "staff", each comes in 100 steps, stays 90, goes in 100, and 60 more until the next, about four and a
  half minutes; the last one stays until a button is pressed; then flags 0x404 to 0x406 and 0x3ED. Dawn and Dusk (opcode 0x117 with 3, asked for with sub
  15, screen 0x020E5D88): the player and the own Digimon walk past, nine beside each of 42 pages, one pixel a step, about six and a half minutes; who is touched cheers and
  tells the name. *Ours:* the second button goes to the last page, both screens stand beside or above each other, a touch cheers for a second (in the original
  as long as one holds), lines are centred, the speed of the pattern
  behind World DS and the colours of the letters.
- **Fixes** (decided 2026-12-23). Mistakes of the originals are kept, but a category of the settings puts them right for the game that is loaded, on at
  first (`src/fixes.lua`, `fixes` in `data/games/<id>/game.lua`, texts `fix.*`). So far: *gear* (Dawn and Dusk): the program adds the resistances of a
  thing slot by slot although both have the elements in another order (0x02056894), so the Ice Robe raises Fire (values seen in memory; 13 logged hits fit this order, 3 of them only this one); the fix goes by the names. *heal* (World DS):
  an enemy that chooses a heal among its usual skills writes no action down, and the action of the turn before is carried out once more, also by one of
  the player's Digimon (0x02250E28, Dawn 0x0224C390; seen with a changed copy of the ROM). 11 kinds have such a heal, among them GrdiAngemon and
  Seraphimon at the end of place 127. *Ours in the fix:* it heals the one with the smallest share of its HP, and chooses something else while
  nobody needs it. In Dawn and Dusk only two records without a name have such a heal, and no fight uses them. Without the fix
  whatever was done last is repeated (round 20, melonDS): a skill, an item (another one is used up), a flight that failed and may succeed now,
  the words of a lost turn. After an item the original stands still for ever; ours goes on.
- **Where the team is healed** (2026-12-28). *World DS:* by the scene of a transfer pad on the way home (0x3D68 in overlay 3), after a lost battle and in
  some scenes, not by Digi-Central itself. The middle of a pad is a rectangle of its own that does nothing, but leads home without healing in Drain
  Tunnel and, for a part of the story, in Training Peak: *pads* under Fixes. 21 of 27 pads used in an emulator; scenes of the story stood in the way of
  six. The button is silent in the rectangle one arrived in until all are left or a script says 0x112. The original is silent after every rectangle that
  was used, ours only after arriving. *Dawn and Dusk:* pads between Tamer Home and the city (0xDB). *Lost Evolution:* a few scenes (138). Read, not played.
- **A battle menu that refuses** (Dawn and Dusk): opcode 0x158 locks commands, a bit for each in the order Fight, Move, Item, Defend, Flee. Only
  the fight against a Kokuwamon in the story uses it, for Move, Defend and Flee. Seen in melonDS: they look as always, but choosing them does nothing.
  Without MP nothing
  but an item is left, and Defend stays refused: without items the original is stuck (seen in melonDS). *Ours:* Defend is let through for a
  Digimon without MP for any of its skills.
- **How enemies stand on the classic battle screen.** Each figure has a head file with its shadow and its middle, and is drawn from an origin 96 px
  above its place, so each stands or floats in its own way (Dawn 0x021FC7D0, 0x021FDB20; the same files in World DS). Large bosses are drawn from
  the place of the part with the HP. The view is 60 px down and wanders by half a pixel a frame; it needs 5 frames to what is aimed at and 22 to the
  middle of an enemy that acts or is shown (0x0222B6C0, 0x02230794, 0x02230CA8). Pictures, camera and stripes compared with melonDS in the
  fight against Kokuwamon. The icon for earth is certain too (table at 0x02100F14).
- **Classic battle screens.** Items, the choice of one's own Digimon, an item being used, hits, an enemy's turn, results and level pages were compared
  with Dawn in melonDS; Dusk has the same with its own parts, World DS the same code with other numbers (seen there: an enemy's turn, the start of
  a story battle, and later its lists of skills and things, cards, numbers and results, see below). An item plays the picture of a skill (Dawn: +8 of its record, World DS: +0xC).
  The cards of a side come in with what happens to it: first the figure is hit and blinks, with "CRITICAL!", then the number rises over the card;
  other effects have pictures of words. Results: all EXP run down a point a tick, then a page with the values before and after for each new
  level (0x022444F4, 0x022465E8). *Ours:* that page names the skill learned, where Dawn only says that there is one; "On guard!" is our wording.
- **Cards, lists and results of the classic battle screens**, compared px by px in all four games (round 21). *Put right:* boxes, words, arrows and
  colours of the lists, "---" where there is nothing, the ground gets darker by a fixed amount while a skill plays; bars are 32 px with the colour of
  what is missing behind them, at least 1 px, digits of HP and MP stand 4 px apart. On cards World DS has short names ("MAngemon", at most 8 letters, 0x0211A688)
  and Lost Evolution its own ("WereGarurumonB"); under an enemy one aims at 64 px are seen of them. The page of a new level shows the values without what is worn
  (World DS, Dawn and Lost Evolution), and in Dawn and Dusk the sign of the stage. The descriptions of skills in Dawn and
  Dusk belonged to the skill nine numbers further on. The original shows a Digimon by the name it had when it was named, ours by that of its present species.
- **Who acts several times in a row (Lost Evolution)** gets the words "ACTION CHAIN" and "START!!" and a red number on its card that counts what is left
  to do; for the next action the card comes from the left, and the order of turns stays as it is. Our rules did that already, the screen did not say so.
  Times are measured to 1/60 s with a wild one and with one of the team.
- **The sign in the middle of the menu (Lost Evolution)** is the last command of that Digimon, whatever it was, not only "Auto"; it opens the same list or
  aiming again and does not repeat the skill. The four signs fly in together, 29/60 s after the card has landed; the one beside the chosen sign comes out from
  behind it. The label of each command stands there on the pixels of the original.
- **Pages of a battle come and go (Lost Evolution)**, measured in steps of 1/60 s (round 22). Once something is chosen, the four signs fly out the way they
  came, 16 px a step, and the one in the middle shrinks; 19 steps after that it happens, and after 37 the next page is there: cards of skills from above and
  below, things from the right, the menu again the way it came. The last command counts as soon as it is chosen, even if one goes back. Things stand there in
  up to nine rows whose colour tells what they do, and the list goes on at its other end; skills without enough MP have striped cards.
- **Results of a battle (Lost Evolution)** (round 22): the battle gets dark, and the page appears while the EXP already run, a point every second tick. "LEVEL UP!"
  comes again with each level and is gone after about a second; the figures go on cheering. *Ours:* the page names the skill that was learned.
- **Moving and changing (Lost Evolution)**, measured in steps of 1/60 s (round 22). The enemies' cards come from above and the own ones from below, 8 px a step, while
  the card of who acts goes to the left. The cursor goes only to empty places and begins at the last of them; nobody trades places. The card flies up,
  across and down, 4 px a step, and the cursor is then where it came from. The red mark there pulses once in two seconds; the arrows of "Support" grow, in the other games as well.
  "Change" shows the team above and "ReliefDigimon" below: one picks somebody in either row, then somebody in the other one, and the two cards cross; Back ends it, and
  the turn is over once somebody changed. A fallen one may come in as well, but as long as nobody in front stands "Back" does nothing (0x0224BD54); the
  command needs somebody in the reserve who stands (0x02250A04), and for one that was thrown out anybody comes, fallen or not (0x0225E4A8).
- **Relief Digimon in battle** (played in DeSmuME: full teams in World DS and Dawn, a team put into memory in Lost Evolution; Dusk is
  taken to be the same).
  When all in front are down and somebody who waits still stands, the battle goes on: "Change out with able Digimon", then the page "ReliefDigimon", as many
  changes as one likes, "END" once somebody in front stands, no turn is paid (World DS 0x02233530 and 0x02231BC4, Lost Evolution 0x022502B4). A battle is lost only
  when all six are down, which is looked at before a victory (0x022335A4). World DS and Lost Evolution let fallen ones come in there, too, Dawn does not.
  "SWAP" on the page for moving changes one with one that waits and stands, asks "Change / Cancel", and takes the turn; poison does not hurt then (0x0223B64C, Dawn
  0x02241C44). Those who wait have clocks that run all the time and count for the slowest and fastest (0x0224A0C8), but their turns pass; who comes in acts when its own
  clock says so. *Ours:* the pages come and go at times taken from every sixth picture, "Change / Cancel" does not grow when it appears. The modern look has the same
  page with the portraits, drawn by the theme (`src/ui/battle/change.lua`), and words for each step. The words before the page are the same in all
  games, Lost Evolution has "Switch to a Digimon that can fight." There somebody has to take over even when the enemies fell at the same time.
- **Pages of a battle in World DS and Dawn** (round 23), measured in steps of 1/60 s: the tables `pace` in `data/games/*/classic.lua` say when title, buttons, card, list
  and the two rows leave and arrive, 8 px a step. The button one pressed blinks twice. For moving, the cursor begins at the first empty place, goes only to empty
  ones, and is at the first one again after each move; a touch on somebody does nothing. The card flies 48 px up and down in 16 steps each and 4 px a step across.
  Half of the ground shows through the empty places there, but nothing of the plants in front; the chosen one is red instead of blue and does not
  pulse. "Back" from aiming leads to the skills or things again, in Lost Evolution as well. The list of things has times of its own in Dawn; Dusk
  moves like Dawn, at most one step apart (round 24). When one aims at an enemy, the red on the ground is at its brightest until it gets dark for the first
  time (step 46 in World DS), then goes down and up in 15 steps each, and stands still once one confirms or goes back; the bars come in step 17, the sign "HP"
  beside them in step 34 (World DS) and 19 (Dawn), and go at once. *Ours:* World DS stands still for some steps while it loads the cards for a thing; that is left out.
- **Enemies move in battle.** The head file has three rows of pictures: standing, attacking, being hit, one tick is 1/60 s (0x021FDA1C). Both looks show them.
- **Stripes on the ground:** the files `b_hani00` are the same byte for byte in all three games.
- **Aiming on the classic and modern battle screen** follows Dawn: what a skill covers moves as a whole, stops at the edge and begins where the most
  living enemies stand (0x022339E0, 0x02234658); the parts of a large boss do not count for that. While one aims, up and down move the classic view
  2 px a frame (0x02234C98), since the head of a tall enemy is cut off at first in the original too. The same in World DS (0x0223B64C, melonDS), where the view takes
  10 frames to what is aimed at instead of 5. The rule was run for all sets of enemies and all skills: no difference in any game. In Lost Evolution the view
  wanders a whole pixel a frame and slows down where it is going (melonDS).
- **Attack and Guard** (decided 2026-12-23). Digimon World DS has neither, so ours has neither: Skill, Move, Item, Run. Skill lists only learned skills and
  those of the gear, in Dawn and Dusk too, where Guard stays because the originals have it. Whoever has no MP left for a skill can move, use things
  or try to flee. Trying to flee from a battle of the story fails and costs the turn, as in the original.
- **Scenes on the upper screen, Dawn and Dusk** (decided 2026-12-23) play in a window at the top of the field, which slides in from above and slides and
  fades out again when they end (`src/ui/upperscene.lua`, sizes and times in `data/ui/field.lua`). The words stand below it. The window and its
  movement are ours.
- **"The Legendary Tamer"** (decided 2026-12-23), the last main quest of Dawn and Dusk, wants the player to have used wireless communication once, which
  nobody can here. This counts as met.
- **Move and Defend.** Seen in melonDS (Dawn): moving to another of the five places is free, any number of times, and the turn goes on; only
  empty places can be chosen. Defend protects one place of the own side, costs the turn and lasts until the protector acts again; damage
  there is halved except for critical hits (0x02249138, 0x02249CC8). Moving is just as free in Digimon World DS (seen in melonDS as well).
- **Damage in Dawn.** Compared with melonDS in a fight against one Megadramon (started with the commands of a script), with 16 skills of all
  eight elements and changed stats of the enemy: 48 hits, all as our formula says, with the bonuses for the own element (115 %, 5 % more
  critical hits), resistances, flat damage and critical hits. Skills that hit twice settle both hits at the same moment and show them one after the other, each with its own target (World DS 0x0223B64C, Dawn 0x02241C44).
- **Damage in Digimon World DS.** Compared with melonDS on a copy of a save: 27 hits of three Digimon on two wild ones, some of them
  with their stats changed in memory. The formula of `data/rules.lua` fits once weapons, traits and the help of neighbours are counted;
  critical hits were too rare to compare. *New from it:* a Digimon helps those directly beside it (species byte 0x28, Dawn and Dusk 0x2C).
- **Rewards.** 0x64 in `dat/en` is money ("bit"), 0x66 is food in kg (result screen).
- **Layers of the places.** Read from the program: one table of colours for all layers, see-through layers (water in the Macro Sea,
  lights, circuits), colours that move, and every layer follows the camera. The colours move on 60 times a second (measured in
  World DS, Dawn, Dusk and Lost Evolution: the period of each is the one in the file). The colour behind a place is set only while flag 1001 is off (0x02090D38);
  no script sets that flag, so ours always sets the colour.
- **Degenerating in DS** (settled): the menu asks for story flag 0x84 (0x02293378), not for the item. The scene after the fight with
  Machinedramon, who became SkullGreymon, in the Chrome Mine sets the flag (script 0x20F86); back in Central Phil then hands over the Return Chip
  (item 430, script 0xC8DE). The engine does the same.
- **The page of the forms (DigivolutionRoute)** is built like the original: branches around the chosen form, later forms only as far as the
  Digimon knows them. The rule (same in DS, Dawn and Dusk, verified in the code: DS 0x02295378, Dawn overlay 7 0x0228B398; the marks of all
  nine Digimon of a real save agree): not the story decides, but each Digimon by itself. It knows the forms one stage further than it ever
  got; a Champion shows Ultimates but no Mega. Going back forgets nothing. Digivolving does not ask for it, and the DigiDex of DS does not
  read the list of later forms at all; that our DigiDex shows them is our own addition. Ours differs in one more point: branches open by
  walking there, in the original with A.
- **Who is in the DigiDex** (settled for all three games; World DS overlay 6, 0x02299A90; Dawn overlay 7, 0x022A2B94). Byte 0x3B of the
  record in `dat/dm` says whether a species is in there at all: 239 of 426 in World DS, 397 of 502 in Dawn and Dusk. Bosses, their parts and
  the DigiEggs of battles never are. The number shown is the place among those. One that was neither met (a flag set when a battle with it
  begins) nor had keeps its row as a line of dashes without a number; a dot marks those the player had. The number of those met
  counts bosses without a row, too (World DS 0x020A0F58; the owner's save: 51 of 239 with 50 named, in the original and in ours). *Ours:* a later form that was not met is a shadow without a name; what it
  takes stays readable. The rest was seen in melonDS and read (round 20): four orders, by number, by name (a table, World DS 0x0210C6A4, Dawn
  0x020F0778), by species and by scan data. In the first two the dashes keep their places, in the others they come last. The page with the scan
  data shows the habitat (byte 0x39 of the record) with a picture, who befriended it, and how often it was met and defeated: met counts when a
  battle begins, defeated when one goes down, both up to 999 and also when one runs away afterwards. Whoever has 100 % of the scan data of a species
  counts as having befriended it (World DS 0x020A04C0, Dawn 0x02033B88), also for a digivolution in Dawn that asks for it. "Tamer Info"
  counts the DigiDex and the quests in tenths of a percent (in Dawn and Dusk without those of the other city), all defeated, the most
  damage of one hit and the highest level. *Ours:* its page is the third one of the DigiDex, without the number of friends, which needs a second console.
- **The opening of World DS** (decided 2026-12-24): the school's computer room plays as in the original (melonDS), by the game's own script (script 0,
  0x4116 to 0x4692, then place 15), after gender and name. The computer's screen, the upper one of the DS, stands in the window of the upper
  scenes, at the left. Start does not skip it there, so nothing does here; the texts go on one by one.
- **Place 0 of World DS** has no name, no picture and no triggers, and none of the 930 exits leads there; a new game begins at 16. So no player
  gets there, and the engine treats it as a place that does not exist. Place 0 of Dawn and Dusk is a real one.
- **Share and Save to Downloads on Android**: the calls were checked against a Java on the PC and against the function list of Android 16, not on a phone.
