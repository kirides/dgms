-- The farm islands of Digimon World Dawn: where their tables are and what the program itself adds. Rules:
-- src/islands.lua, format: src/rom/dwfarm.lua. Dusk has the same with other addresses.
local S = require("data.games.dawn.sprites")
return {
  gate = "a DigiFarm PC", -- the way there (script opcode 0xD3)
  rules = "src.islands", -- instead of those of Digimon World DS in src/farm.lua
  goods = { address = 0x0212DA8C, count = 0x56 }, -- 48 bytes each; first the things to place, from 0x4E on events
  trainings = { address = 0x0212D54C, count = 47, names = 0x021021A8 }, -- 28 bytes each; 47 = none
  -- 92 bytes per terrain board and 8 x s8 per music board. The names of both are in one table, those of the music from
  -- 17 on.
  terrains = { address = 0x0212CEE8, count = 17 },
  music = { address = 0x0212CEA0, count = 9, tunes = 0x0212EB44 }, -- tunes: u8 per board, what plays on the island
  boards = { names = 0x02101F5C, music = 17 },
  -- What a species of each stage needs: 5 x weight, then 7 x number of its weight by stage
  needs = 0x0211C044,
  -- Overlay 9: what the farm shop takes. lists: { address of the numbers, count, address of the prices by number }
  shop = {
    overlay = 9,
    island = 0x0228F0A0,
    dpu = 0x0228F0B0,
    memory = 0x0228F064,
    music = { 0x0228F0D4, 8, 0x0228F0F4 },
    terrain = { 0x0228F118, 16, 0x0228F158 },
  },
  -- Chances in percent (overlay 6, 0x02297EF4): what a Digimon does when its turn comes. finds: by tamer rank, a small,
  -- else a nice one, else a treasure; bond: by tamer rank, a bond, else gratitude.
  events = {
    find = 3,
    bond = 6,
    food = 9,
    bonds = { 100, 80, 60, 40, 20, 0 },
    finds = { { 90, 100 }, { 55, 95 }, { 30, 90 }, { 10, 70 }, { 5, 45 }, { 0, 10 } },
    goods = { bond = 0x4E, thanks = 0x4F, find = 0x50, food = 0x53, unhappy = 0x54, angry = 0x55 },
  },
  -- Upper screen, as in the first game (overlay 6, 0x02286C6C and 0x02286F64), in gold; Dusk has the same picture. The
  -- lines are df_win_s.
  screen = {
    panel = "df_win",
    clock = { first = 8, parts = 8, dark = 16 },
    sign = { 223, 255, 12 },
    light = { 129 / 255, 72 / 255, 26 / 255 },
    name = { font = "font00", x = 160, y = 168, w = 88, colours = { { 0.97, 0.97, 0.97 }, { 0.81, 0.45, 0.16 } } },
    result = { x = 32, y = 72, w = 192, row = 16, colours = { { 0.95, 0.89, 0.86 }, { 0.64, 0.35, 0.16 } } },
  },
  max = 4,
  carry = 50, -- islands; goods owned
  -- What they say (overlay 6): 16 bytes for each personality, as in the first game, and the species with an
  -- introduction of their own. No species has the personalities 1 and 6, nobody wrote their words ("farm talk text").
  chat = { overlay = 6, address = 0x0229663C, count = 8, topics = 0x4A, files = 1, own = 12, trains = true },
  talk = { friendship = 4 }, -- for the first one of a day
  start = { digimon = 4, memory = 8 },
  step = { digimon = 1, memory = 8 },
  best = { digimon = 8, memory = 32 },
  spots = 8,
  given = 0xCB1, -- flag of the story: the first island is there
  day = 61440,
  period = 7680,
  -- field steps until a day is over; every period one Digimon does something; a battle counts as this many
  battle = 3840,
  holds = true, -- the clock runs during talks and stands while the view shows a deed, see Field:farmClock
  shows = 1720, -- so many steps the original shows one, on average (melonDS)
  call = "report.asked", -- after a day the player is asked whether to read the report
  trainings_a_day = 5,
  -- As in data/games/dwds/farm.lua: the bar shows the trainings of today and is red after the last one
  tool = { bar = 237, shows = "trained" },
  rests = 8, -- one with nothing to do walks on only every eighth time (0x02064334)
  -- when one trains (overlay 6, 0x02293D34): the numbers, what is heard when it went very well
  scene = { digits = S.battle.damage, sound = 0x15 },
  unhappy = 20,
  angry = 10, -- friendship below which it lets the others know
  quiet = { days = 3, friendship = 2 }, -- so many days without a talk or a training do it good
}
