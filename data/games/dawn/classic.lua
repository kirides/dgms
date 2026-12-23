-- The original battle screens of Digimon World Dawn, see data/games/dwds/classic.lua. Every part is there twice, gold for Dawn and purple for Dusk.
return {
  title = { 6, 160, 0 },
  menu = {
    { id = "skill", sprite = 8 }, { id = "move", sprite = 20 }, { id = "item", sprite = 12 }, { id = "guard", sprite = 24 }, { id = "run", sprite = 14 },
    x = 208, y = 24, step = 20, height = 16, inset = 0,
  },
  confirm = { 16, 192, 8 }, back = { 18, 192, 32 }, moveBack = { 18, 192, 56 }, buttonHeight = 16,
  windows = { skills = { 64, 0 }, items = { 68, 0 }, side = 66, note = { 70, 2, 4, 93, 23 } }, up = 28, down = 30,   -- number, how far left; note: also the visible part
  cursor = 26, next = { 60, 8, 128 },
  orderCard = { party = 44, enemy = 46 }, actorCard = 40, foeCard = 42, actorFrame = 38,
  placeCard = { party = 48, enemy = { 50, 52, 54, 56, 58 } }, noCard = 496, support = { atk = 169, def = 170, spirit = 171, spd = 172 },
  race = 148, face = 1119,
  digits = { damage = 32, heal = 34 }, words = { range = 141, mp = 142, effect = 143, element = 145, stock = 146 },
  elements = { 166, 167, 161, 168, 163, 165, 164, 162 },      -- the table of the program (0x02100F14), in the order of `elements`
  scan = { frame = "bt_scanbg", sprite = 160, sight = 1008 },
  bars = 493, hp = 36,
  shadows = { 0, 1, 2, 3, 4, 5 }, miss = 74, critical = 76, levelUp = 132,
  marks = { tiles = "b_hani01", colours = "b_dwaku" },
  -- what happens to somebody, in words
  effects = { atk = { 84, 86 }, def = { 88, 90 }, spirit = { 92, 94 }, spd = { 96, 98 }, resist = { 138, 139 }, counter = { 140, 140 },
    poison = 133, confusion = 134, paralysis = 136, sleep = 137 },
  -- the pages of a won battle; races: in the order of `races`, rows of them that fit; total, food: y; drops: x, y of the title
  results = { team = "bt_exp_pn00", won = "bt_exp_pn01", level = "bt_lvup_pn", next = 150, titles = 151, skip = 149, arrow = 359, more = 358,
    races = { 155, 156, 152, 157, 159, 154, 153, 158 }, ink = { { 0.28, 0.32, 0.34 }, { 0.48, 0.58, 0.62 } }, rows = 5, total = 136, drops = { 160, 48 } },
  colours = { bt_lvup_pn = "bt_exp_pn01" },
  panels = { grid = "bt_me_bak", info = "bt_hlp_pn", heads = "bt_all_pn%02d", next = "bt_ndm_pn", met = "bt_enc_a", boss = "bt_wrn_a" },
  -- 05 and 20 show places without a battle picture of their own: the ones after them begin with the same
  heads = { 0, 3, 6, 9, 12, 12, 15, 18, 21, 24, 27, 30, 33, 36, 39, 42, 45, 46, 49, 52, 52, 55, 58, 61, 64, 65, 66, 69, 72, 73, 74, 75 },
  fonts = { text = "font00", name = "font_dg", number = "font_s" },
  box = { fill = { 0.64, 0.22, 0.09 }, line = { 1, 0.6, 0.2 } },
  text = { box = { { 1, 1, 1 }, { 0.26, 0.5, 0.7 } }, info = { { 0.28, 0.32, 0.34 }, { 0.48, 0.58, 0.62 } }, label = { { 1, 0.95, 0.4 }, { 0.5, 0.42, 0.1 } }, card = { { 0.82, 0.94, 1 }, { 0.13, 0.35, 0.5 } } },
}
