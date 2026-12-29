-- Digimon Story: Lost Evolution (Japan). The English translation "Operation Decoded" is the same game with other texts.
local Sprites = require("data.games.lostevo.sprites")

return {
  id = "lostevo",
  title = "Digimon Story: Lost Evolution",
  tint = { 0.30, 0.55, 0.60 },
  reader = "src.rom.lostevo",
  codes = { "BLEJ" },
  playerName = "Shuu",
  heroNames = { girl = "Kizuna" }, -- suggested on the keyboard, whose own letters are wide: src/typed.lua
  speciesCount = 376,
  shadow = 194, -- sprite of the shadows on maps, movements 1 to 3 are its sizes (0x020A7AC4)
  flatSprites = { [2508] = 56 }, -- "Repairing Failed...": the console takes it from SPR_NCBR, SPR_NCGR has other words
  firstSpecies = 54, -- the numbers before are DigiEggs
  -- Addresses in the running game; the tables are at the end of the main program
  arm9 = {
    looks = 0x02129FC8, -- 20 bytes each, see src/rom/lostevo.lua
    characters = 0x02154278,
    characterCount = 743,
    base = 0x021325EC, -- 56 bytes for each species
    enemies = 0x0213782C,
    enemyCount = 582,
    skills = 0x0212D9C0, -- 30 bytes each
    skillCount = 650,
    traits = 0x02124948, -- 10 bytes each
    traitCount = 72,
    elements = 0x02124568, -- 6 bytes for each pair of family and type
    elementCount = 58,
    evolutions = 0x02127D70, -- 28 bytes each, see src/rom/letrees.lua
    evolutionCount = 314,
    eggs = 0x02126274, -- 44 bytes for each DigiEgg, see src/rom/leeggs.lua
    trees = 0x0215AB08, -- 24 bytes each
    treeCount = 35,
    up = 0x02142233, -- percent of six stats that are left after digivolving, for each of six kinds of growth
    down = 0x0214220F,
    scan = 0x021421EB, -- percent of them a new Digimon gets on top for all the scan data there can be
    gains = 0x02142258, -- how much a level gives, for each of six kinds
    exp = 0x0214229C, -- u32 EXP in all for each level
    pictures = 0x02121F64, -- 8 x s16 for each picture of a map
    sheets = 0x02151BF4, -- 3 x u32 for each picture of the size of a screen
    scripts = 0x0215960C, -- { s16 place, s16 file }
    scriptCount = 351,
    spriteNames = 0x0211E904, -- u32 hash of the name of each sprite
  },
  -- Texts: 1000 x archive + file; `places` a file of its own; 200 texts of the story in each file
  texts = {
    archives = 6,
    names = 0,
    species = 65,
    traits = 897,
    skills = 969,
    items = 1619,
    places = 1003,
    story = 3000,
    help = 4000,
    about = 2000,
    quests = 1012,
    abilities = 2585, -- what some can do on the way: smash, cut, melt, dig, dive
    abilityCount = 5,
    abilityHelp = { file = 1013, at = 179 },
    lists = { -- into the lists of this file: names from `at` on, the first one gets number `first`
      races = { id = "race", at = 2597, count = 9 },
      elements = { id = "element", at = 2591, count = 6, first = 1 },
      statTypes = { id = "stattype", at = 2572, count = 6 },
      stages = { id = "stage", at = 2578, count = 7 },
      skillKinds = { id = "skillkind", at = 2651, count = 3 },
      families = { id = "family", at = 2606, count = 33 },
      ["quests.personalities"] = { id = "personality", at = 2639, count = 6 },
      ["progress.ranks"] = { id = "rank", at = 2645, count = 6 },
    },
  },
  -- Effects are sequences like the tunes, which start at number 272 (0x02121A60). Read from the code, not heard: the
  -- menu effects by the button in front of them, "battle" at 0x02121F0C (one of three by chance), "win" at 0x022563F8.
  sounds = {
    file = "sound_data.sdat",
    tunes = 272,
    battle = { 35, 36, 37 },
    win = 4,
    winWild = 4,
    page = 0,
    evolve = 3, -- while a Digimon changes, forwards and back alike (seen in melonDS)
    counter = 0, -- the main menu and the item shop (both seen in melonDS)
    menu = { move = 0, ok = 1, back = 2, no = 3, turn = 3 },
    words = { count = 17, levelUp = 18 },
    skills = { at = 0x0213F800, count = 85 }, -- the sounds that skills ask for; the battle has the same at 0x0225F63C
  },
  without = { spirit = true, stress = true }, -- values of a Digimon that this game does not have
  law = "src.lecombat", -- the rules of its battles
  elements = { [0] = "None" },
  progress = { ranks = {}, flags = { 1121, 1122, 1123, 1124, 1125 } }, -- the rank grows in the Colosseum
  maps = {
    start = { map = 2063, trigger = 100 },
    ending = { map = 1043, home = 1012, trigger = 0 }, -- where the story ends, and where that save goes on
    story = {
      map = 1040,
      trigger = 0,
      money = 0,
      flags = { [152] = true, [191] = true, [192] = true, [300] = true, [330] = true, [360] = true, [1102] = true },
    },
    -- characters: the player in three outfits; the boy is the next one, then the girl. girlFlag is ours; the game asks
    -- for boyFlag.
    hero = { girlFlag = 0x10000, boyFlag = 151, boy = 197, girl = 198, characters = { 376, 379, 382 } },
    lead = 742, -- this character is the first Digimon of the team
    body = { w = 16, h = 10 }, -- what stops the player
    emotes = Sprites.emotes,
    emoteTicks = 30, -- they go when their animation ends, all have 30 (0x020A7F2C)
  },
  countsWins = true, -- those defeated count when the battle is won
  ownStages = true, -- the stage is part of each species: 1 In-Training, 2 Rookie, 3 Champion, 4 Ultimate, 5 Mega, 6 Ultra
  -- The film behind a Digimon that changes its form, in the form of data/games/dawn/game.lua: always the second one
  -- (0x020F6430; the program names the first and never shows it). times: see src/scenes/evolve.lua, measured in melonDS.
  films = {
    file = "NCG_MOVIE/MV0002.bin",
    stage = {},
    round = 30,
    ticks = 4,
    y = 24,
    h = 144,
    tune = 3,
    back = 3,
    effect = 6,
    -- its own words: the file, then which text for what
    words = { file = 1009, hatching = 0, digivolved = 1, degenerated = 2, stage = 3, born = 4, newform = 5 },
    egg = { sprite = 59, y = 72 }, -- what a DigiEgg shows until it hatches, and its middle in the film (0x020ED734)
    times = {
      shape = 60,
      shown = 145,
      words = 210,
      stand = 120,
      pale = 444,
      burst = 633,
      clear = 170,
      form = { 150, 276 },
      over = 336,
    },
  },
  flags = require("data.games.lostevo.flags"), -- names of the story flags, for mods
  evolve = require("data.games.lostevo.evolve"),
  conditions = require("data.games.lostevo.conditions"),
  -- Things that bring a species back: from the first one on in the order of the species, two for each of `double`
  plates = {
    first = 286,
    -- stylua: ignore
    double = {
      200, 201, 213, 214, 226, 246, 265, 306, 313, 334, 335, 337, 344, 346, 347, 348, 349, 350, 353, 356, 358, 360, 362,
      363, 366,
    },
  },
  restore = require("data.games.lostevo.restore"),
  -- The page of an evolution tree: tables of the program (0x0210C0B8, 0x0210B8D8), and pictures of the size of a screen
  treepage = {
    rows = 0x0214555C,
    ways = 0x02145818,
    lines = 0x021455C8,
    lineCount = 83,
    cuts = 0x02145508,
    frames = 48,
    joints = 85,
    ground = 84,
    tune = 43,
  },
  -- Items, 16 bytes each, and the records of the seven kinds: { address, size }; the shops are in an overlay
  shops = {
    items = 0x021559B0,
    count = 953,
    records = {
      [0] = { 0x02124478, 10 },
      { 0x02126BE8, 34 },
      { 0x02125928, 34 },
      { 0x02125400, 22 },
      { 0x0212500C, 4 },
      { 0x02124C18, 4 },
      { 0x021246C4, 4 },
    },
    overlay = 0,
    lists = 0x022613BC,
    kinds = 0x0226137E,
    shops = 12,
    tools = { 884, 891 }, -- to clean Bug Plates with
    carry = { gear = 9999 }, -- the original counts each thing on its own
  },
  -- The pictures behind battles: numbers among the pictures of the size of a screen (0x0225F4C4), 59 tiles of them are
  -- used; where the enemies stand is as in the games before
  backdrops = {
    first = 173,
    count = 28,
    w = 472,
    places = { { 60, 180 }, { 148, 180 }, { 236, 180 }, { 324, 180 }, { 412, 180 } },
  },
  encounterRoll = 100, -- steps between two rolls of what a step adds (0x020AA54C), 60 a second as measured in melonDS
  ports = require("data.games.lostevo.ports"),
  farm = require("data.games.lostevo.farm"),
  report = require("data.games.lostevo.report"),
  passwords = { address = 0x02159544, count = 4, length = 8 }, -- for the Digimon in front of the base (map 1201)
  skin = require("data.games.lostevo.skin"),
  menu = require("data.games.lostevo.menu"),
  battle = require("data.games.lostevo.battle"),
  classic = require("data.games.lostevo.classic"),
  start = require("data.games.lostevo.start"),
  friendship = { 5, 20 }, -- of a new Digimon (0x020B01F8)
  legend = { points = 127500, quests = 48 }, -- see src/leworld.lua
  fixes = { { id = "legend" }, { id = "defence" }, { id = "training" }, { id = "islands" }, { id = "keyboard" } },
  union = { rules = "src.lequests" },
  special = "src.leworld",
  lab = { tune = 0, menu = require("data.games.lostevo.digilab") },
  slots = { "weapon", "armor" }, -- what a Digimon can wear
  autoGear = true, -- the page for it can put on the strongest things and take everything off
  protect = true, -- "Guard", see C.protect in src/combat.lua
  moveEmpty = "last", -- one moves only to places where nobody stands, the cursor begins at the last one
  bagTurns = true, -- in a battle the list of things goes on at its other end
  reliefFirst = true, -- somebody has to take over even when all enemies are down as well
  autoAndChange = true, -- the commands "Auto" and "Change"
  starters = { "Agumon", "Gabumon", "Patamon" }, -- for tests
  starterLevel = 10,
}
