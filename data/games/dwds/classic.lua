-- The original battle screens of Digimon World DS: which menu sprites, panels and fonts they are made of. Numbers found by drawing all sprites,
-- places measured in melonDS (src/ui/battle/classic.lua has what the games have in common).
return {
  title = { 3, 176, -8 },                       -- "Battle Menu": sprite, x, y on the lower screen
  menu = {                                      -- from top to bottom; the chosen one comes 16 pixels further in
    { id = "skill", sprite = 4 }, { id = "move", sprite = 10 }, { id = "item", sprite = 6 }, { id = "run", sprite = 7 },
    x = 208, y = 16, step = 24, height = 16, inset = 8,
  },
  confirm = { 8, 192, -8 }, back = { 9, 192, 16 }, moveBack = { 9, 192, 40 }, buttonHeight = 24,
  windows = { skills = { 287, 4 }, items = { 289, 0 }, side = 288, note = { 290, 2, 6, 125, 21 } }, up = 13, down = 14,
  cursor = 12, next = { 285, 8, 128 },
  orderCard = { party = 335, enemy = 336 }, actorCard = 333, foeCard = 334, actorFrame = 355,
  placeCard = { party = 337, enemy = { 338, 339, 340, 341, 342 } }, noCard = 986, support = { atk = 1004, def = 1005, spirit = 1006, spd = 1007 },
  race = 343, face = 597,                       -- face of a Digimon: this number + that of its battle sprite
  digits = { damage = 284, heal = 358 }, words = { range = 328, mp = 329, effect = 330, element = 331, stock = 332 },
  elements = { [0] = 461, 460, 459, 458, 454, 455, 457, 456 },
  scan = { frame = "bt_scanbg", sprite = 357, sight = 458 },        -- src/ui/battle/scan.lua; the sight is a script of dat/wz (0x022434D0)
  bars = 969,                                   -- HP, MP and "Lv" of one line of INFORMATION
  shadows = { 0, 1, 2 }, miss = 292, critical = 293, levelUp = 319,
  marks = { tiles = "b_hani01", colours = "b_dwaku" },
  effects = { atk = { 297, 298 }, def = { 299, 300 }, spirit = { 301, 302 }, spd = { 303, 304 }, resist = { 325, 326 }, counter = { 327, 327 },
    poison = 320, confusion = 321, paralysis = 323, sleep = 324 },
  results = { team = "bt_exp_pn00", won = "bt_exp_pn01", level = "bt_lvup_pn", next = 354, titles = 345, skip = 344, arrow = 526, more = 976,
    races = { 346, 351, 347, 353, 352, 348, 350, 349 }, ink = { { 0.22, 0.48, 0.62 }, { 0.27, 0.74, 0.96 } }, labels = { 960, -8, 32 }, low = 180, rows = 4, total = 104, food = 64, drops = { 16, 120 } },
  colours = { bt_lvup_pn = "bt_exp_pn01" },
  panels = { grid = "bt_me_bak", info = "bt_hlp_pn", heads = "bt_all_pn%02d", next = "bt_ndm_pn", met = "bt_enc_a", boss = "bt_wrn_a" },
  -- first battle picture of the panels 01, 02, ... with its small view (matched by their colours, then looked at)
  heads = { 0, 3, 6, 9, 12, 13, 16, 19, 22, 25, 28, 31, 34, 37, 40, 43, 46, 47, 50, 53, 54, 57, 60, 63, 66, 67, 68 },
  fonts = { text = "font00", name = "font_dg", number = "font_s" },
  box = { fill = { 0.125, 0.255, 0.54 }, line = { 0.45, 0.78, 0.97 } },
  text = { box = { { 1, 1, 1 }, { 0.26, 0.5, 0.7 } }, label = { { 1, 0.95, 0.4 }, { 0.5, 0.42, 0.1 } }, info = { { 0.22, 0.48, 0.62 }, { 0.27, 0.74, 0.96 } }, card = { { 0.82, 0.94, 1 }, { 0.13, 0.45, 0.62 } } },
}
