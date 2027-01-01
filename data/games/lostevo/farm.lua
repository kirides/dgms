-- The farm islands of Lost Evolution: where their tables are (src/rom/lefarm.lua) and what the program itself adds.
-- Rules: src/leislands.lua.
local Sprites = require("data.games.lostevo.sprites")
return {
  rules = "src.leislands",
  goods = { address = 0x02125400, count = 60, first = 226 }, -- 22 bytes each; the number of the first among the items
  -- What a Digimon can do with goods when it is told to: 30 trainings of 40 bytes, 10 workshops of 104 bytes with the
  -- things they make, percent by stage and by ten levels that it works; and what the Expedition Team brings home: rows
  -- of 28 bytes for every three levels, a thing for each stage and EXP
  trainings = { address = 0x0215B888, count = 30 },
  workshops = { address = 0x0215B478, count = 10, stages = 0x0215B467, levels = 0x0215B46E },
  expedition = { address = 0x0215BD38, count = 25, stages = 6, team = 8, least = 10, of = 120 },
  page = "src.ui.islandpage", -- of the menu
  boards = 9, -- of the ground and of music, each with ten levels
  levels = 10,
  -- Overlay 0: picture, music and name of each board; where the Digimon stand and, from the sixth backwards, the goods;
  -- s16 EXP a day [board][level][race]; u32 prices [board][level]
  terrain = { list = 0x02260B2E, exp = 0x02261DF8, prices = 0x022614D4 },
  music = { list = 0x02260B64, exp = 0x022617A4, prices = 0x0226163C },
  spots = { address = 0x02260BAC, digimon = 8, goods = 6, firstGood = 9 },
  service = true, -- the shop for goods sells islands and boards as well
  call = "report.arrived", -- after a day the player is asked whether to read the report
  -- What lies over the picture of the farm, as in data/games/dawn/farm.lua. The panel is two screens wide: at the right
  -- the same with a dark clock, whose part `clock.box` fills from below as the day goes on.
  screen = {
    panel = Sprites.sheets.farm,
    clock = { parts = 12, box = { 0, 0, 23, 26 } },
    sign = { Sprites.farm.sign, 256, 8 },
    -- Every second line is mixed with this colour, as measured in melonDS: 5/16 of it and 10/16 of the picture
    light = { 25 / 255, 123 / 255, 107 / 255, own = 5 / 16, behind = 10 / 16 },
    name = { font = 0, x = 162, y = 168, w = 85, colours = { { 189 / 255, 1, 1 }, { 25 / 255, 123 / 255, 107 / 255 } } },
    result = {
      x = 32,
      y = 72,
      w = 192,
      row = 16,
      colours = { { 0.2, 0.3, 0.35 }, { 0.85, 0.9, 0.92 } },
      edge = { 0.13, 0.75, 0.72 },
      fill = { 1, 1, 1 },
    },
  },
  max = 4,
  names = { 3021, 6 }, -- the file and the first of the texts "Farm 1" to "Farm 4", what the keyboard suggests
  longest = 8, -- letters of a typed name
  price = 30000, -- of an island
  carry = 99,
  start = { digimon = 8, goods = 6 },
  report = { "growth", "events", "work", "search" }, -- the pages of its report
  day = 36000, -- sixtieths of a second. The clock runs in battles and menus as well (0x020EB2E8), not on the farm
  period = 4500, -- after so many one Digimon does something
  clock = true,
  holds = true, -- it stands while the view shows a deed, see Field:farmClock
  shows = 2020, -- so many steps the original shows one, on average (melonDS)
  -- What it does (0x021122A0): percent by the number of goods on its island, first to use some of them, then that it is
  -- grateful, then that it finds something. The numbers are those of the pictures among the goods, with percent.
  turns = { address = 0x0215C0AC, most = 6 },
  bond = { { 281, 70 }, { 282, 100 } },
  find = { { 283, 60 }, { 284, 90 }, { 285, 100 } },
  trainings_a_day = 5, -- its strength; a training takes 1 and does 2 good to its friendship unless it fails (0x02249A2C)
  trained = 2,
  -- As in data/games/dwds/farm.lua: the bar shows the strength that is left; one without any is told about
  tool = { bar = 89, shows = "strength", tells = true },
  -- What one sees of it (0x022496A0, measured): ticks from the picture to the result and until its words can be closed;
  -- what is heard then, by outcome
  scene = { digits = Sprites.battle.damage, lead = 127, words = 137, results = { 65, 65, 66, 66 } },
  rests = 8, -- one with nothing to do walks on only every eighth time
  -- Once a day a meal gives strength back (0x02249524): how much, and how likely that is from which friendship on
  meal = { gives = { 1, 3, 5 }, moods = { { 67, 20, 60 }, { 34, 40, 50 }, { 0, 60, 35 } } },
  daily = 5, -- friendship at the end of a day, for all on the farm and in the Expedition Team (0x02112AA4)
  unhappy = 20,
  angry = 10,
  talk = { friendship = 0 },
  quiet = { days = 3, friendship = 0 },
}
