-- The save of the original Digimon World Dawn and Dusk, for src/sav.lua; the same in both, so it does not tell which
-- game wrote it. Found in the program of Dawn (state at RAM 0x021357C8, written as it is by 0x0205A920) and checked
-- with states of an emulator.
return {
  size = 0x7B2C,
  copies = { 0, 0x7B80 }, -- each copy starts with an MD5 over itself, with those 16 bytes as zero
  mark = "DSDIG2\0\0",
  counter = 0x18, -- at 0x10; the higher counter is newer
  money = 0x244,
  time = 0x24C,
  dayTime = 0x250, -- time in 1/64 seconds; dayTime in field steps
  farmDays = 0x258, -- number of the running farm day, from 1 on (0x02033958, 0x02033994)
  name = 0x238,
  rank = 0x3A28,
  points = 0x3A2C,
  map = 0x5458,
  firstMap = 0xEC,
  pos = 0x545C, -- the places are counted from 0xEC on, as in the table of the quests
  flags = { at = 0x4800, count = 0x1388 },
  owned = 0x78F,
  met = 0x983,
  scan = { at = 0x4A74, count = 501 },
  wireless = { 0x524C, 0x524E },
  matches = 0x5250,
  eggs = 0x5258,
  quest = 0x4084, -- s16, -1 for none
  team = 0x260,
  -- kind: bits; friend: one of a friend that lives here after a link, one's own is with the friend then (overlay 12,
  -- 0x022A68E4)
  mons = {
    at = 0x288,
    count = 40,
    size = 0x164,
    stats = { hp = 0x40, sp = 0x46, atk = 0x48, def = 0x4A, spirit = 0x4C, spd = 0x4E },
    personality = 0x1D,
    traits = 0x22,
    forms = 0xB4,
    unseen = 0xB0,
    highest = 0x107,
    hp = 0x3C,
    sp = 0x44,
    aptitude = 0x52,
    moves = 0x54,
    loyalty = 0x70,
    level = 0x76,
    raceExp = 0x78,
    left = 0x9C,
    gained = 0xA0,
    resist = 0x108,
    farm = 0x11C,
    trainings = 0x72,
    kind = 0x120,
    egg = 0x10,
    friend = 2,
    eggKind = 0x1F,
    eggSize = 0x20,
    parents = 0x12C,
  },
  -- bits for what was bought; island: the letter "Is." that ends every name (0x020CD26C)
  farms = {
    at = 0x3A34,
    count = 4,
    size = 0x78,
    name = 8,
    bytes = { type = 0x1C, music = 0x1D, digimon = 0x23, memory = 0x24 },
    island = 0x5E,
    terrains = 0x28,
    tunes = 0x2C,
    goodsIds = 0x30,
    monIds = 0x50,
  },
  goods = { at = 0x3C14, count = 50, size = 0x14, levels = 1 },
  gear = { { 0x408C, 99 } },
  use = { 0x4530, 57 },
  keys = { 0x46F8, 131 },
  -- Only for writing one, as in data/games/dwds/save.lua (Dawn 0x0202E8D8, 0x02030D44, 0x020CD184)
  tamer = 0x234,
  ids = 0x25C,
  best = 0x4086,
  new = { [0x230] = 1000 },
  fresh = { at = 0x12C, size = 8, count = 6, bytes = "\255\255\255" },
  tamerName = 0x15C, -- the parents; the player's name in a Digimon, 8 bits per letter
  seen = 0xC8,
  scene = {
    trail = 0x665C,
    behind = { 8, 16, 24 },
    view = 0x7988,
    zones = 1,
    rects = 0x79EC,
    still = 0,
    body = "\0\0\0\0",
  },
}
