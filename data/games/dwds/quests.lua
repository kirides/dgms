-- The 60 favours Digimon on the farm ask for: where they are in the ROM and what the program itself adds.
return {
  address = 0x02127678, count = 60,              -- 32 bytes each, see src/rom/quests.lua
  text = 84,                                     -- message file: title, conditions, description of each
  script = 0x1A9,                                -- the talk on the farm, in the table of map scripts
  talk = { first = 35, personality = 6, quests = 10 },  -- its words: first + 6 * personality + floor(quest / 10)
  result = 0x18,                                 -- script variable with the outcome, see src/quests.lua
  flags = { known = 0x2BC, accepted = 0x12D, done = 0x1C9 },   -- story flags, + number of the quest
  friendship = 50,                               -- of the Digimon that asked, when it is done
  personalities = { [0] = "Lazy", "Energetic", "Scared", "Wild", "Cool", "Prissy", "Obedient", "Graceful" },
  -- Flags the program keeps up to date while a quest is accepted (0x0209FA00): scan data of a species, or a species on
  -- the same farm. Quest 29 ends when its Digimon has trained (0x0209F9C4).
  progress = {
    [17] = { flags = { 0x295, 0x16C }, species = 82, scan = 100 },
    [20] = { flags = { 0x24F }, species = 60 },
    [21] = { flags = { 0x250 }, species = 42 },
    [22] = { flags = { 0x293, 0x174 }, species = 87, scan = 50 },
    [29] = { flags = { 0x251 }, trained = true },
    [32] = { flags = { 0x28D }, species = 167, scan = 150 },
    [35] = { flags = { 0x291, 0x197 }, species = 79, scan = 100 },
    [37] = { flags = { 0x290, 0x19C }, species = 116, scan = 100 },
  },
  -- Stage of a species by its number: { first number after it, stage }. 5 counts as 3 (0x020A3128, 0x020A3234).
  stages = { { 12, 0 }, { 66, 1 }, { 130, 2 }, { 144, 5 }, { 228, 3 }, { 426, 4 } },
}
