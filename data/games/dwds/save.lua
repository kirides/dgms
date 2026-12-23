-- The save of the original Digimon World DS, for src/sav.lua. Found in the program (what the menus and the farm read and write)
-- and compared with a real save. The program writes its state (RAM 0x021DB5F8) to the chip as it is, twice, one after the other.
return {
  size = 0x7DC0, copies = { 0, 0x7E00 },             -- each copy starts with an MD5 over itself, with those 16 bytes as zero
  counter = 0x18,                                    -- the higher one is newer
  money = 0x1F0, food = 0x1F4, time = 0x1F8, dayTime = 0x1FC,       -- time in 1/64 seconds; dayTime in field steps
  farmDays = 0x204,                                  -- number of the running farm day, from 1 on (0x020A07E8): 36 in a real save, and on the sign of the report at its end
  name = 0x1E4, rank = 0x3E34, points = 0x3E38,
  map = 0x56D0, pos = 0x56D4,                        -- u16; s16 x, y of the first of the people there, the player
  wireless = { 0x5548, 0x554A, 0x554C },             -- won, lost, matches
  flags = { at = 0x4D6C, count = 0x9A0 },
  met = 2000, twins = true,                          -- flag of species 0: the player had met one; twins: see src/quests.lua
  owned = 0x640,                                     -- flag of species 0: the player had one
  scan = { at = 0x4EA0, count = 426 },               -- u32 per species: met, defeated and scanned, ten bits each
  team = 0x20C,                                      -- u32: who stands in the five places, then who comes along
  -- u32 id first, 0 = free. Fields of 16 bits unless src/sav.lua says otherwise.
  mons = { at = 0x234, count = 40, size = 0x180, stats = { hp = 0x40, sp = 0x46, atk = 0x48, def = 0x4A, spirit = 0x4C, spd = 0x4E },
    personality = 0x1D, traits = 0x22, forms = 0xA4, unseen = 0xA0, highest = 0xEE, hp = 0x3C, sp = 0x44, aptitude = 0x52, loyalty = 0x70, stress = 0x72, level = 0x74,
    raceExp = 0x78, left = 0x9C, resist = 0xF2, farm = 0x104 },
  farms = { at = 0x3E40, count = 4, size = 0x6C, name = 8, bytes = { type = 0x1C, digimon = 0x1D, goods = 0x1E, exp = 0x1F, food = 0x20, picture = 0x21 },
    goodsIds = 0x24, monIds = 0x44 },
  goods = { at = 0x3FF0, count = 50, size = 0x14, levels = 3 },
  gear = { { 0x4448, 150 } },                        -- 12 bytes: id, number, id of the Digimon that wears it
  use = { 0x4B50, 50 }, keys = { 0x4CE0, 70 },       -- 8 bytes: id, number, how many; u16 numbers
  favor = 0x443C,                                    -- the Digimon whose favour is on
}
