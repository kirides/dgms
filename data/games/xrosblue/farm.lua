-- The farm islands of Super Xros Wars: where their tables are (src/rom/sxfarm.lua) and what the program itself adds.
-- Rules: src/sxislands.lua. See data/games/lostevo/farm.lua for what is the same.
return {
  rules = "src.sxislands",
  given = -1, -- no island before the story gives one
  goods = { address = 0x020DFDBC, count = 60, first = 237, size = 24 },
  kinds = {
    "hp",
    "sp",
    "atk",
    "spirit",
    "spd",
    "def",
    [16] = "nothing",
    [17] = "money",
    [18] = "work",
    first = 7,
    most = { hp = 9999, sp = 9999, atk = 1000, spirit = 1000, spd = 1000, def = 1000 },
  },
  trainings = { address = 0x02113C60, count = 45 },
  workshops = {
    address = 0x02113B70,
    count = 10,
    texts = 1011,
    limits = 0x02115A5C,
    makes = 0x02115A88,
    steps = 22,
  },
  -- Those who explore (0x020A9260). worth: what counts how much as the story goes on: the last flag that is set
  expedition = {
    team = 8,
    first = 0x02115690,
    second = 0x021156A0,
    late = 0x021156B8,
    over = 1134,
    lists = 0x021156F4,
    count = 20,
    worth = { { 1131, 0.4 }, { 1132, 0.4 }, { 1133, 1 }, { 1134, 1.5 } },
    medal = 141, -- what there is only later
  },
  page = "src.ui.islandpage",
  boards = 9,
  levels = 10,
  terrain = { list = 0x02112AA6, exp = 0x02114E60, prices = 0x0211453C },
  music = { list = 0x02112ADC, exp = 0x0211480C, prices = 0x021146A4 },
  spots = { address = 0x02112B24, digimon = 8, goods = 6, firstGood = 8 },
  service = true, -- the shop for goods sells boards as well, but no islands
  flag = 155, -- the day is over, the script of the place asks about the report
  max = 6,
  names = { 1003, 88 },
  longest = 8,
  carry = 99,
  start = { digimon = 8, goods = 6 },
  report = { "growth", "events", "work", "search" },
  day = 28800, -- sixtieths of a second (0x0207331C)
  period = 3600, -- then somebody does something on every island
  clock = true,
  holds = true,
  turns = { address = 0x0211375C, most = 6 },
  find = { { 294, 60 }, { 295, 90 }, { 296, 100 } },
  most = 60000, -- EXP a day
  trainings_a_day = 5, -- its strength
  tool = { shows = "strength", tells = true },
  -- Once a day (0x0208AAA0); how likely depends on level and friendship
  meal = { gives = { 5, 3, 1 } },
  unhappy = 0,
  angry = 0,
  talk = { friendship = 0 },
  quiet = { days = 3, friendship = 0 },
}
