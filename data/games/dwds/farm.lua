-- The farms of Digimon World DS: where their tables are (overlay 5 unless they say otherwise) and what the program
-- itself adds.
return {
  overlay = 5,
  gate = "Farm Gate in Digi-Central", -- the only way there (script opcode 0xE2)
  types = { address = 0x0229552C, count = 10, names = 0x25 }, -- 58 bytes each; the names are rows of arm9.menuTexts
  -- scripts: by goods, 4 bytes; by type of farm and place, 36 bytes; first message file
  scenes = { use = 0x022953B4, walk = 0x02295270, speech = 26 },
  maps = { address = 0x022970F4, count = 35 }, -- 72 bytes each
  -- 12 bytes; message file; show: 4 bytes each, the picture that plays at the Digimon and its sound
  trainings = { address = 0x02295770, count = 50, names = 0x0211809C, text = 18, show = 0x022A1C38 },
  -- A training begins with its tool, which one uses on any Digimon of the farm: menu sprites of the first tool and of
  -- the bar for the stress. Elsewhere the tool is the `icon` of the training; shows = what the bar tells instead, see
  -- src/ui/farmtool.lua; tells = there are words about one that is too tired
  tool = { first = 399, bar = 462 },
  -- What one sees of a training (0x022901DC): menu sprite of the digits; ticks: the bubble when it came to nothing, all
  -- of that, and how long the words about a success stay at least
  scene = { digits = 284, bubble = 60, fails = 70, words = 120 },
  goods = {
    address = 0x02297ACC,
    count = 94,
    names = 0x02118A78,
    text = 17,
    effect = 16, -- 3 levels x 24 bytes
    first = 399,
    none = 449,
  }, -- the number of a training in the goods table is behind `first`
  -- what they say without a favour: 16 bytes each, u32 lines (5 x s16 per topic), weights, items
  chat = { address = 0x0229513C, count = 8, topics = 0x4A, files = 8 },
  said = 0x0229953C, -- what the screen says after a deed: 94 x 3 levels x (went well, or not)
  foodByStage = 0x022A1BBC, -- 6 x s16
  -- In the main program: what the farm service offers by rank (12 bytes, -1 ends), prices, and what each level costs
  offers = 0x021385F4,
  prices = 0x0213854C,
  packs = { [9] = 10, [10] = 100, [11] = 1000 },
  renovate = { size = 0x021387CC, exp = 0x02138880, food = 0x02138934 },
  -- Goods the shop can draw, by the rank they start at: { address, count } of 3 * kind + level - 1
  pools = {
    [0] = { 0x02138428, 16 },
    { 0x021383D8, 11 },
    { 0x02138448, 17 },
    { 0x02138360, 9 },
    { 0x0213851C, 24 },
    { 0x02138338, 4 },
  },
  onSale = 16,
  -- Rules
  -- What lies over the picture of a farm on the upper screen (0x02286600): the frame with a clock, the "D" and the
  -- letters of DIGIVICE, one colour for each part of the day that has passed, dark ones until then; the sign while
  -- nothing happens; the name of the farm.
  screen = {
    panel = "df_win",
    clock = { first = 8, parts = 8, dark = 16 },
    sign = { 450, 255, 12 },
    light = { 40 / 255, 91 / 255, 137 / 255 },
    name = { font = "font00", x = 160, y = 168, w = 88, colours = { { 0.86, 0.984, 0.984 }, { 0.19, 0.54, 0.796 } } },
  },
  call = "report.call", -- after a day the player is asked whether to read the report of Calumon: words of lang/
  surname = { max = 5, text = "Farm" }, -- the player types "Malfy", the farm is called "MalfyFarm"
  max = 4,
  places = 8,
  carry = 50, -- farms; goods that can be placed on one; goods owned
  day = 46080,
  battle = 3840, -- field steps (60 a second) until a day has passed; a wild battle counts as this many
  holds = true, -- the clock runs during talks and stands while the view shows a deed, see Field:farmClock
  hungry = 0x3EE, -- story flag: the food of the day was not enough
  rest = 30,
  hunger = 10,
  lonely = { days = 4, friendship = 2 },
  slower = 20,
  talk = { stress = 15, friendship = 4 }, -- the first talk of a day
  maxStress = 100,
  -- What a Digimon on the farm shown does by itself, once every period (0x02287070). Friendship below angry or unhappy
  -- comes first. chances: by the number of goods there, rolls below these percents: use one of them, friendship, less
  -- stress, money, else nothing.
  events = {
    period = 5760,
    angry = 10,
    unhappy = 20,
    anger = 38, -- anger: the kind of effect that lowers all values
    chances = { [0] = { 0, 3, 6, 9 }, { 30, 33, 36, 39 }, { 60, 63, 66, 69 }, { 80, 83, 86, 89 }, { 91, 94, 97, 100 } },
    thanks = 3, -- from this rank on the better kind of thanks and rest
    goods = { bond = 83, thanks = 84, nap = 85, rest = 86, find = 87, food = 91, unhappy = 92, angry = 93 },
  },
}
