-- Digimon World Dawn (USA). Dusk is the same game with other addresses: data/games/dusk/game.lua.
-- Decoded so far: names, dex, digivolutions, traits, stats, skills, wild Digimon, battle sprites, places and their
-- scripts.
local Sprites = require("data.games.dawn.sprites")
local actors = Sprites.field.actors

return {
  id = "dawn",
  -- src/fixes.lua; species or a thing that show it. No fight here has an enemy with a heal among its usual skills
  fixes = {
    { id = "wild", species = { 87, 407 } },
    { id = "gates", species = { 144, 494 } },
    { id = "gear", item = 191 },
    { id = "ko", skills = { 235, 374 } },
    { id = "resist", skills = { 134, 137 } },
    { id = "names", species = { 153, 222 } },
  },
  offline = require("data.games.dawn.offline"),
  title = "Digimon World Dawn",
  tint = { 0.65, 0.50, 0.37 }, -- average colour of the cover art, for the launcher
  reader = "src.rom.dwpak",
  codes = { "A3VE" },
  editions = { J = require("data.games.dawn.japan") }, -- what is other in another region, see src/games.lua
  firstSpecies = 65, -- ids below this are not species and have no name
  arm9 = {
    nameTable = 0x021066B4, -- u32 offsets to the names of species, as all tables of names
    menuSprites = 0x02119344,
    skillTable = 0x020F547C,
    skillCount = 517, -- 28 bytes each
    skillNames = 0x02109BDC,
    gainTable = 0x0211E298, -- stat gains per level: 7 stat types x 6 x {range, min}
    expTable = 0x0211E440, -- 3 growth curves x 99 u32
    lift = 0x0211C3B8, -- 4 x { flag, place + 0xEC, picture }: where the lift of the towns goes
    -- 21 x { x, y on the map / 8, card, picture, name, number, flag open, flag seen, flag ?, place + 0xEC, rectangle, a
    -- second place and rectangle }
    areas = 0x0211BE44,
    questFlags = 0x0211CCD8, -- the places of a new game: u16 flags up to 0xFFFF
    byName = { 0x020F0778, 397 }, -- the species by their names, for the DigiDex: u32 each
    placeNames = 0x020F0DAC, -- 76 names of places
    placeOfMap = 0x02100F4C, -- one byte per place: its name
    peopleNames = 0x02112998, -- everyone who can speak, by number
    walkers = 0x020F8D0C, -- 16 bytes per species and per enemy of the story: u32 walking sprite, u32 battle sprite, ...
    bossParts = { 0x0211E2EC, 17 }, -- 5 x s32 per large Digimon: the one with the HP, then its other parts
    bossRewards = 0x0211E8E4, -- { number, thing or 0xFFFF, bits } as u32 up to -1 (0x02054298)
    fieldSprites = 0x020FEDD8, -- 8 bytes each: numbers of tiles, animation, palette, outline
    -- first number and names of each kind of thing: farm goods, consumables, equipment, DigiEggs and the like
    itemNames = { { 0, 0x02102A58 }, { 0x56, 0x020EFC9C }, { 0x8F, 0x020F230C }, { 0x121, 0x020F161C } },
  },
  tables = {
    dm = { dir = "dm", size = 68 }, -- species base record (tamed Digimon)
    en = { dir = "en", size = 108 }, -- wild enemy record, one per species, level included
    sk = { dir = "sk", size = 112 }, -- digivolutions
  },
  -- The DigiDex: the first places have the picture of their area on the page with the scan data, all others this one
  -- (0x022A0A40)
  dex = { areas = 21, none = 401, places = 76 },
  -- files of dat/MSG.PAK; 100 species each from this one on. The skills begin at text 91 of theirs, compared in melonDS
  texts = { items = 10, dex = 24, maps = 34, skills = 130, skillFirst = 91 },
  charset = require("data.games.dawn.charset"),
  save = require("data.games.dawn.save"),
  -- Dusk sets this flag at the start and takes only saves with it, Dawn only those without (0x0203F480)
  writer = { flag = 0x46, set = false },
  elements = { [0] = "None", "Light", "Dark", "Fire", "Earth", "Wind", "Steel", "Water", "Thunder" },
  items = {},
  races = { [0] = "Holy", "Dark", "Dragon", "Beast", "Bird", "Machine", "Water", "Plant" },
  shops = require("data.games.dawn.shops"),
  farm = require("data.games.dawn.farm"),
  -- Tunes and effects by number; the archive has names for the tunes (bgm00 to bgm69). Battles: the number at the place
  -- (dat/ec/enctbl.bin) or the script's. win: 0x022446AC (overlay 2); menu: what the menus of the program play
  -- (0x0204BFA4); words: table 0x02254832 in overlay 2; title: the script with the opening pictures plays it (place 0).
  sounds = {
    file = "dat/snd/sound_data.sdat",
    fade = 16, -- pictures until another tune begins
    battle = 16,
    win = 32,
    winWild = 32,
    title = 29,
    -- the code asks for them at the same steps as World DS (0x0222FBAC, overlay 2), not heard
    opening = { flash = 35, open = 39, scan = 41, found = 42, card = 44, menu = 14 },
    page = 28,
    counter = 28, -- main menu (0x020397F0, heard in melonDS) and all kinds of shops
    change = 9, -- a large boss changes (0x0223D838)
    menu = { move = 0, ok = 1, back = 3, no = 4, turn = 13 },
    words = {
      miss = 131,
      critical = 53,
      up = 45,
      down = 46,
      status = 46,
      falls = 39,
      count = 50,
      levelUp = 51,
      page = 9,
    },
  },
  -- The credits (0x020E5D88, table 0x0212FA28): words, pictures of both screens and who walks past. count of them for a
  -- page, `apart` px; walk, cheer: animations; feet, text, name: heights on the screen; fin: the effect when the last
  -- page stands
  credits = {
    file = 17,
    tune = 30,
    title = "ec_bg01",
    back = "ec_bg02",
    dark = 16,
    letters = { { 1, 1, 1 }, { 0.2, 0.05, 0.1 } },
    parade = {
      count = 9,
      apart = 32,
      most = 40,
      boy = actors.boy,
      girl = actors.girl,
      lead = { walk = 13, cheer = 16 },
      walk = 15,
      cheer = 16,
      cheering = 60,
      feet = 160,
      text = 12,
      name = 108,
      fin = 27,
    },
    pages = (function()
      local p = { 0 }
      for i = 2, 28 do
        p[#p + 1] = i
      end
      for i = 31, 44 do
        p[#p + 1] = i
      end
      return p
    end)(),
  },
  encounterSteps = 2, -- counts in one field step: 120 a second, measured in melonDS (a battle after 309, in 2.6 s)
  encounterRoll = 100, -- steps between two rolls of what a step adds (0x022049C4), measured in melonDS too
  -- The scripts of the places: entries 236 to 500 of overlay 4; those before belong to the farms and the menus.
  -- quiet: while this flag is set nobody attacks. start: with --quick, --map and the like.
  maps = {
    overlay = 4,
    first = 236,
    count = 265,
    counts = require("data.games.dawn.scriptops"),
    quiet = 0xC1E,
    start = { map = 8, trigger = 3 },
    passing = { { 0, 0x45 }, { 0xC1C, 0xC7F } }, -- flags that are gone after "Continue" (0x0202EB48)
    hero = { girlFlag = 0xBBF, boy = Sprites.field.boy, girl = Sprites.field.girl, actors = actors },
    -- a new game: script 0 at 0x20D0, 0x0202E8D8
    story = { map = 47, trigger = 3, money = 100, flags = { [0xBD6] = true, [0xCA3] = true } },
    gates = { screen = require("data.games.dawn.gate") }, -- the map with the areas
    emotes = Sprites.emotes,
    bubbleSide = 2, -- the bubbles stand a whole body beside somebody, not half (0x0202B6E8)
    keeps = 156, -- Coronamon stays when the others turn back into rookies (0x0202E7DC)
  },
  -- The choice of the first team: its table in the overlay, the texts in dat/MSG.PAK (one file: names, what they are
  -- good for, questions)
  packs = { overlay = 17, address = 0x022A7C8C, file = 124, names = 17, title = 19, words = 20, ask = 28 },
  -- The quests of the Tamer Unions, see src/rom/dwquests.lua and src/union.lua. people: the first number that is no
  -- species. kinds: those of this city; main: those of the unions themselves. open, finished: flags of the first area.
  -- looks: flags that say how places look during a quest, and `step` further the same for good; of those `gone` can end
  -- and `come` can begin with it
  union = {
    address = 0x0220798C,
    count = 96,
    noFlag = 0x5B6,
    people = 0x30A,
    texts = { title = 21, about = 22, needs = 23 },
    kinds = { 0, 4 },
    main = { 0, 5 },
    open = 0xCB2,
    finished = 0xCF1,
    looks = { from = 0xE74, count = 0xC9, gone = 0x94, come = 0x35, step = 0xCB },
  },
  -- Films behind a Digimon that changes its form, as in DS (0x02077D84, 0x022899A8): the same five, always with tune 31
  films = {
    dir = "dat/movie",
    stage = { [0] = 4, 0, 1, 2, 3, 2 },
    round = 30,
    ticks = 4,
    y = 24,
    h = 144,
    tune = 31,
    back = 31,
    effect = 9,
  },
  -- stage of the species below each number (0x020CC230)
  stages = { { 0x61, 0 }, { 0xA8, 1 }, { 0x120, 2 }, { 0x191, 3 }, { 0x1F6, 4 } },
  -- A lost battle leads home, where a scene heals the party (0x020539A0; flags of the story 0xC25 and 0xC2C), unless
  -- the fight allows it.
  defeat = { map = 11, flag = 0xC25 },
  -- Gate Disk: script 0 goes on here and brings one to the terminal of the city; not in places with a picture below
  -- `towns` (0x020492A4)
  gate = { at = 0xA96, towns = 0x35 },
  -- wild ones without a quest: percent for a single one, the most at a time (overlay 0, 0x0220798C)
  noQuest = { one = 100, most = 1 },
  evolve = require("data.games.dawn.evolve"),
  battlefields = "dat/btmap", -- pictures behind battles, see src/rom/battlemap.lua
  -- files of changing tiles that count
  battlefieldChanges = { back = 1, front = 0, [12] = 2, [13] = 2, [14] = 2, [45] = 3 },
  statusStays = true, -- see src/combat.lua
  changes = require("data.games.dawn.changes"),
  flags = require("data.games.dawn.flags").dawn, -- names of the story flags, for mods
  moveEmpty = "first", -- one moves only to places where nobody stands, the cursor begins at the first one
  swapOnMove = true, -- the page for moving has a button "SWAP" to those who wait
  reliefStands = true, -- no fallen one comes in when all in front are down
  protect = true, -- "Guard" protects any place of the own side, see C.protect in src/combat.lua
  shadows = Sprites.field.shadows,
  -- src/rom/icons.lua
  icons = {
    items = Sprites.icons,
    race = Sprites.signs.race,
    elements = Sprites.signs.elements,
  },
  skin = require("data.games.dawn.skin"),
  -- parts of the original menus
  menu = require("data.games.dawn.menu")({
    mtm_st00 = { "mtm_st" },
    mu_fl_en = { "m_win_00" },
    m_win = { "m_win_00", "m_win_00" },
    m_win_hc = { "m_win_00" },
  }),
  talk = require("data.games.dawn.talk"), -- speech balloons
  -- parts of the original battle screens
  classic = require("data.games.dawn.classic")(Sprites),
  skillFx = true, -- dat/wz and dat/bgeff, see src/rom/skillfx.lua
  bareFarm = true, -- on an island nobody wears anything (0x020CD630)
  eggs = require("data.games.dawn.eggs"),
  lab = { overlay = 8, tune = 28, change = 31, dna = { 0x0228CE60, 1119 }, armor = { 0x0228CBA0, 16 } },
  befriendedCondition = 22,
  conditions = require("data.games.dawn.conditions"),
  starters = { "Agumon", "Gabumon", "Patamon" }, -- stand-ins, not the game's own starters
  starterLevel = 10, -- of these stand-ins, for tests and --quick; the scripts of the story give the real ones
}
