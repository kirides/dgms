-- Game definition for Digimon World DS (USA, game code ADNE, and the German patch of it).
-- The engine only knows formats; this file says where this game keeps what.
local Sprites = require("data.games.dwds.sprites")

return {
  id = "dwds",
  -- src/fixes.lua; species that show it
  fixes = {
    { id = "wild", species = { 13, 9 } },
    { id = "routes", species = { 242, 71 } },
    { id = "heal", species = { 247, 274 } },
    { id = "ko", skills = { 196, 65 } },
    { id = "names", species = { 67, 193 } },
    -- The cell in the middle of a transfer pad is a rectangle of its own, where one arrives. In these places it leads
    -- home as well, but past the healing scene of the pad (0x3D68 in overlay 3): in Drain Tunnel always, in Training
    -- Peak in one part of the story, with the flags `set` and without `clear`.
    {
      id = "pads",
      pads = {
        { map = 25, middle = 0, pad = 12 },
        { map = 24, middle = 3, pad = 4, set = { 0x7D, 0x7F, 0x94 }, clear = { 0x8D } },
      },
    },
  },
  offline = require("data.games.dwds.offline"),
  title = "Digimon World DS",
  tint = { 0.63, 0.61, 0.45 }, -- average colour of the cover art, for the launcher
  reader = "src.rom.dwds", -- module that turns the ROM into engine content
  -- What is other in another region, see src/games.lua
  editions = { J = require("data.games.dwds.japan") },
  codes = { "ADNE" }, -- accepted NDS game codes (header 0x0C)
  arm9 = {
    nameTable = 34731232, -- 0x0211F4E0: u32 offsets to species names
    shortNames = 0x0211A688, -- the same with eight letters at most, on the cards of a battle
    spriteTable = 34675712, -- 16-byte entries, u16 = battle sprite index (dat/BTCHR/<n>.c/.p/.l)
    gainTable = 0x021357E0, -- stat gains per level: 7 stat types x 6 x {range, min}
    expTable = 0x02135B40, -- 3 growth curves x 99 u32
    skillTable = 0x02113698,
    skillCount = 435, -- 24 bytes each
    skillNames = 0x0211CBD0, -- u32 offsets to skill names
    byName = { 0x0210C6A4, 399 }, -- the species by their names, for the DigiDex: u32 each
    placeNames = 0x0210B014, -- u32 offsets to 31 area names ("Data Forest", ...)
    fieldSprites = 0x02107F34, -- per field sprite 4 x u16: file numbers of its tiles, animation, palette, outline
    -- 3 x u16 per sprite: file numbers in dat/spr; u32 pointers to palette names
    menuSprites = { files = 0x0210933C, palettes = 0x02130EA0 },
    mapObjects = 0x0212D2C0, -- u32 pointers by map picture: totems, exit arrows, portals, ...
    textFiles = 0x021374E8, -- u32 pointers to the paths of the message files, by the number scripts use
    people = 0x02117C40, -- u32 offsets to the names of people (script names from 1000 on)
    menuStyles = 0x02116B7C, -- 16 bytes per kind of list menu; the last s16 is its message file, -1 = menuTexts
    menuTexts = 0x02119350, -- u32 offsets to the rows of list menus
    itemTexts = 21, -- message file with a text for each item to use
    itemNames = {
      { 0, 0x0210B388 },
      { 0x32, 0x0210DBD8 },
      { 0xBB, 0x0210F82C },
      { 0x163, 0x0210D3CC },
      { 0x1AD, 0x0210CCE0 },
      { 0x1F3 },
    },
    -- first item id of each table of u32 offsets; the last entry is the end
    bossParts = { 0x02135834, 39 }, -- 5 x s32 per large Digimon: the species with the HP, then its other parts
    placeOfMap = 0x02127030, -- u8 per map script, starting with script 1: index into placeNames
  },
  tables = {
    dm = { dir = "dm", size = 60 }, -- species base record (tamed Digimon)
    en = { dir = "en", size = 108 }, -- wild enemy record, one per species, level included
    sk = { dir = "sk", size = 88 }, -- digivolutions
    ec = { dir = "ec", size = 102 }, -- encounter groups
    dex = "dat/msg/DigZknHelp.sdb",
  },
  -- Films behind a Digimon that changes its form (0x02047384): one per stage of the new form, seen from line y on, h
  -- lines. The tune during the change (`back`: when it goes back or joins another), the effect when it begins and when
  -- it is done (0x02047728, 0x02047D34).
  films = {
    dir = "dat/movie",
    stage = { [0] = 4, 0, 1, 2, 3, 2 },
    round = 30,
    ticks = 4,
    y = 24,
    h = 144,
    tune = 27,
    back = 32,
    effect = 9,
  },
  -- Sound archive; the other numbers are tunes (0 to 34) and, in `menu`, effects (0 to 157) of it. Places name their
  -- own tune.
  sounds = {
    file = "dat/SND/sound_data.sdat",
    fade = 16, -- pictures until another tune begins
    battle = 16,
    win = 34,
    winWild = 30,
    title = 28,
    -- logged in melonDS with the pictures beside them
    opening = { flash = 35, open = 39, scan = 41, found = 42, card = 44, menu = 14 },
    page = 25,
    -- the main menu and the farm have tunes of their own, shops do not; the place's comes back afterwards (0x0204AEE8,
    -- 0x020B3F18)
    farm = 21,
    menu = { move = 0, ok = 1, back = 3, no = 4, pay = 10, turn = 13 },
    -- What the words over a Digimon sound like (0x02258EB4 in overlay 2, one per word) and a Digimon that falls
    -- (0x02235824).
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
  -- After the last promotion (0x020C8E7C, table 0x021282C0): words, pictures behind them, 60ths of a second to come, to
  -- stay, to go and between two pages; flags they set. letters: colours of the font's pixels; text: where the lines
  -- begin; dark: steps of our fade
  credits = {
    file = "staff",
    tune = 29,
    ground = "m_bg02",
    back = "ec_bgd01",
    fade = 100,
    stay = 90,
    pause = 60,
    text = 64,
    dark = 16,
    flags = { 0x404, 0x405, 0x406, 0x3ED },
    letters = { { 1, 1, 1 }, { 0.05, 0.2, 0.35 } },
    pages = (function()
      local p = { 44 }
      for i = 0, 43 do
        p[#p + 1] = i
      end
      p[#p + 1] = 45
      return p
    end)(),
  },
  -- The DigiDex: a u16 for each place, its picture on the page with the scan data (0x0229BE94)
  dex = { overlay = 6, pictures = 0x0229F36C, places = 31 },
  battlefields = "dat/BTMAP", -- pictures behind battles, see src/rom/battlemap.lua
  shadows = Sprites.field.shadows,
  -- src/rom/icons.lua
  icons = {
    items = Sprites.icons,
    trainings = Sprites.trainings,
    race = Sprites.signs.race,
    elements = Sprites.signs.elements,
  },
  talk = require("data.games.dwds.talk"), -- speech balloons
  menu = require("data.games.dwds.menu"), -- parts of the original menus
  classic = require("data.games.dwds.classic"), -- parts of the original battle screens
  moveEmpty = "first", -- one moves only to places where nobody stands, the cursor begins at the first one
  swapOnMove = true, -- the page for moving has a button "SWAP" to those who wait
  reliefFrom = "first", -- there one begins at the left, else at the one that acts
  disk = { first = 230 }, -- the skills of the Digivolve Disk, see C.diskSkill in src/combat.lua
  bareFarm = true, -- on a farm nobody wears anything (overlay 5, 0x022942F8)
  skillFx = true, -- dat/wz and dat/bgeff, see src/rom/skillfx.lua
  -- Field maps: overlay 3 holds the map scripts, dat/MAP the pictures. See src/rom/maps.lua.
  maps = {
    overlay = 3,
    quietArrival = true, -- the button does nothing in the rectangle one arrived in (0x022018E4, 0x02093770)
    count = 171,
    ops = require("data.games.dwds.scriptops"),
    -- A new game, without a Digimon: the school's computer room. It is no place of its own but the part of script 0 at
    -- 0x4116, 0x100000 + where it begins (src/rom/maps.lua). It sets flag 0x279 and goes on at place 15, trigger 0.
    story = { map = 0x104116, trigger = 0, flags = {} },
    -- What the upper screen shows there, by the numbers of the game (table 0x0213537C): files of dat/bg. The others it
    -- has (8: an empty frame behind the lists of the original menus) are left out.
    panels = { [0xAE] = "op_us_dt00", [0xAF] = "op_us_dt01" },
    -- The travel gate in Digi-Central (script opcode 0x110): first flag of the open areas and of those visited, their
    -- area names.
    water = require("data.games.dwds.water"), -- where the places show water, see src/ui/water.lua
    gates = {
      flags = 0x20C,
      seen = 0x220,
      count = 17,
      areas = 0x02116B58,
      last = { 0x27F, 0x286, 0x204 },
      new = " (new)",
      back = "Back",
      screen = require("data.games.dwds.gate"),
    },
    emotes = Sprites.emotes,
    hero = { boy = Sprites.field.boy, girl = Sprites.field.girl, girlFlag = 0x68 },
    -- With --quick, --map, --battle or --fight: the middle of Data Forest with `starters`.
    start = { map = 16, trigger = 0 },
    startFlags = { [0x71] = true, [0xA2] = true }, -- story flags of an early Data Forest (they pick wild groups)
    named = 168, -- scripts 1..168 have an area name
  },
  -- Names as the game shows them; matched against known Digimon in a save.
  growths = { [0] = "Early", "Normal", "Late" },
  statTypes = { [0] = "Balance", "Attack", "Defense", "Spirit", "Speed", "HP", "MP" },
  -- in the order of their EXP values
  races = { [0] = "Dragon", "Beast", "Aquan", "Bird", "Insect", "Machine", "Dark", "Holy" },
  elements = { [0] = "None", "Dark", "Holy", "Energy", "Fire", "Thunder", "Water", "Wind" }, -- of skills
  charset = require("data.games.dwds.charset"),
  items = require("data.games.dwds.items"),
  -- the scan at the start of a battle, see data/ui/battle.lua
  scanning = { ready = 48, shape = 17, found = 78, colour = 128, gone = 144, each = 193, cards = 216 },
  shops = require("data.games.dwds.shops"),
  quests = require("data.games.dwds.quests"),
  evolve = require("data.games.dwds.evolve"),
  ownMoves = require("data.games.dwds.ownmoves"), -- which each is known for, see src/ownmove.lua
  farm = require("data.games.dwds.farm"),
  progress = require("data.games.dwds.progress"),
  flags = require("data.games.dwds.flags"), -- names of the story flags, for mods
  save = require("data.games.dwds.save"),
  conditions = require("data.games.dwds.conditions"),
  -- u32 each; the first one sets the flag, the next the one behind it
  passwords = { address = 0x02135FE4, count = 3, digits = 8, flag = 0x302 },
  befriendedCondition = 21,
  -- Starting party, by species name as the ROM spells it. Missing names are skipped.
  playerName = "Tamer", -- when nobody was asked for a name
  starters = { "Agumon", "Gabumon", "Patamon" },
}
