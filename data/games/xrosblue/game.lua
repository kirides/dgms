-- Digimon Story: Super Xros Wars Blue (Japan). Red (data/games/xrosred) is the same program with other scripts.
return {
  id = "xrosblue",
  title = "Digimon Story: Super Xros Wars Blue",
  tint = { 0.15, 0.35, 0.80 },
  reader = "src.rom.superxros",
  codes = { "TBFJ" },
  scripts = "DXW_BF_SCRIPT_ROM",
  edition = 0, -- some quests are only in one version
  playerName = "Taiki", -- as in the game: nobody is asked for a name
  speciesCount = 397,
  firstSpecies = 0,
  shadow = 264,
  -- Addresses in the running game
  arm9 = {
    characters = 0x0210CDF4,
    characterCount = 769,
    looks = 0x020E83C4, -- 18 bytes each, see src/rom/superxros.lua
    base = 0x020EB9C4, -- 64 bytes for each species
    enemies = 0x020F1D04, -- 64 bytes each
    enemyCount = 660,
    skills = 0x020FC204, -- 44 bytes each
    skillCount = 1276,
    recipes = 0x020E092C, -- 14 bytes for each DigiXros
    traits = 0x020E035C, -- 12 bytes each
    traitCount = 124,
    drops = 0x020E4320, -- 20 bytes each
    dropCount = 395,
    elements = 0x020DEB8C, -- 6 bytes for each pair of family and type
    elementCount = 59,
    gains = 0x0210CDE0, -- addresses of how much a level gives, for each of five kinds
    natures = 0x0210A048, -- 4 x s8 for each of eight natures: more by chance for the four stats
    fuse = 0x020DE9F0, -- 6 x u8 percent for each of five kinds: Jogress Up, then DigiFusion
    exp = 0x020DECF0, -- u32 EXP in all for each level
    pictures = 0x020DDD74, -- 8 x s16 for each picture of a map
    sheets = 0x020DBC50, -- 3 x s16 for each picture of the size of a screen
    things = 0x020DC430, -- { u32 hash of its name, s32 sprite } of what stands on maps
    thingCount = 34,
    scripts = 0x02112B7C, -- { s16 place, s16 file }
    scriptCount = 238,
  },
  -- Texts: 1000 x archive + file; `places` a file of its own; 200 texts of the story in each file
  texts = {
    archives = 6,
    names = 0,
    species = 179,
    traits = 1099,
    items = 3775,
    places = 1006,
    story = 2000,
    about = 3000,
    help = 4000,
    quests = 1000,
    lists = {
      races = { id = "race", at = 73, count = 9 },
      elements = { id = "element", at = 67, count = 6, first = 1 },
      statTypes = { id = "stattype", at = 54, count = 5 },
      families = { id = "family", at = 82, count = 32 },
      skillKinds = { id = "skillkind", at = 123, count = 3 },
      ["quests.personalities"] = { id = "personality", at = 115, count = 8 },
    },
  },
  sounds = {
    file = "sound_data.sdat",
    tunes = 272,
    battle = { 10 }, -- 0x021F7A44
    win = 4,
    winWild = 4,
    page = 0,
    evolve = 3,
    counter = 0,
    menu = { move = 0, ok = 1, back = 2, no = 3, turn = 3 },
  },
  without = { stress = true }, -- values of a Digimon that this game does not have
  law = "src.sxcombat", -- the rules of its battles
  -- The last boss (0x021F7A44). Below half its HP it goes on as `into` (0x021FED90 on, 0x02216688), in every fourth round
  -- it strikes with all of `strikes` instead (0x0221463C, 0x02203D1C), and `ally` warns in the round before and lands
  -- nine criticals out of ten (0x021F55D4). Texts: as it changes, as it strikes, the warning
  finale = { id = 956, into = 957, ally = 381, strikes = { 980, 985 }, texts = { 1001, 125, 126, 127 } },
  elements = { [0] = "None" },
  progress = { ranks = {}, flags = {} },
  maps = {
    start = { map = 0, trigger = 0 },
    -- The script of place 9000 sets these flags and gives the first two
    story = {
      map = 0,
      trigger = 0,
      named = true,
      money = 0,
      flags = { [1129] = true, [160] = true, [166] = true },
      party = { { 356, 1 }, { 357, 1 } },
    },
    hero = { girlFlag = 0x10000, boyFlag = 0x10001, boy = 668, girl = 668, characters = {} },
    lead = 768, -- this character is the first Digimon of the team
    body = { w = 16, h = 10 },
    emotes = 263,
    single = true, -- pictures that move are often only on the lower screen, so it keeps its size
    emoteTicks = 30,
  },
  countsWins = true,
  shops = {
    items = 0x020E6210, -- 12 bytes each
    count = 719,
    records = {
      [0] = { 0x020DEE80, 12 },
      { 0x020E1528, 28 },
      { 0x020DFDBC, 24 },
      { 0x020E27C0, 32 },
      { 0x020DF1A4, 4 },
    },
    stock = { lists = 0x021133B0, count = 17 }, -- u32 each: things to use, to wear, goods
    carry = { gear = 9999 },
  },
  melodies = { address = 0x020DF830, count = 71 },
  staff = { address = 0x02116A18, fade = 20, seen = { 0x570, 0x572 } }, -- seen: flags of the first time and a later one
  airports = { address = 0x020DEA2C, count = 22, about = 1002 },
  backdrops = {
    first = 273,
    count = 37,
    w = 472,
    places = { { 60, 180 }, { 148, 180 }, { 236, 180 }, { 324, 180 }, { 412, 180 } },
  },
  encounterRoll = 100,
  friendship = { 0, 0 },
  maxMoves = 4,
  lab = { scene = "src.scenes.sxlab", tune = 0 },
  union = { rules = "src.lequests" },
  farm = require("data.games.xrosblue.farm"),
  special = "src.sxworld",
  slots = { "weapon", "armor" },
  autoGear = true,
  protect = "self", -- who guards protects nobody else
  moveEmpty = "last",
  bagTurns = true,
  reliefFirst = true,
  autoAndChange = true,
  starters = {
    "シャウトモン",
    "バリスタモン",
    "クラモン",
    "パタモン",
    "アグモン",
    "ガブモン",
  }, -- for tests
  starterLevel = 1,
}
