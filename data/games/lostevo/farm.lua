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
    light = { 0.07, 0.07, 0.07 },
    name = { font = 0, x = 164, y = 167, w = 84, colours = { { 0.97, 0.97, 0.97 }, { 0.02, 0.25, 0.24 } } },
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
  price = 30000, -- of an island
  carry = 99,
  start = { digimon = 8, goods = 6 },
  report = { "growth", "events", "work", "search" }, -- the pages of its report
  day = 36000, -- field steps
  period = 4500, -- after so many one Digimon does something
  battle = 2250,
  trainings_a_day = 5,
  unhappy = 20,
  angry = 10,
  talk = { friendship = 4 },
  quiet = { days = 3, friendship = 0 },
}
