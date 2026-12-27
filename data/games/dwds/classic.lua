-- The original battle screens of Digimon World DS: which menu sprites, panels and fonts they are made of. Numbers found
-- by drawing all sprites, places measured in melonDS (src/ui/battle/classic.lua has what the games have in common).
local S = require("data.games.dwds.sprites")
local B = S.battle
return {
  near = 10, -- frames until the view is over what one aims at (0x0223D334), five in the others
  title = { B.title, 176, -8 }, -- "Battle Menu": sprite, x, y on the lower screen
  menu = { -- from top to bottom; the chosen one comes 16 pixels further in
    { id = "skill", sprite = B.skill },
    { id = "move", sprite = B.move },
    { id = "item", sprite = B.item },
    { id = "run", sprite = B.run },
    x = 208,
    y = 16,
    step = 24,
    height = 16,
    inset = 8,
  },
  confirm = { B.confirm, 192, -8 },
  back = { B.back, 192, 16 },
  moveBack = { B.back, 192, 40 },
  buttonHeight = 24,
  windows = { skills = { B.skills, 4 }, items = { B.items, 0 }, side = B.side, note = { B.note, 2, 6, 125, 21 } },
  bagUp = 67, -- the first line of the things, from the foot of the screen
  -- numbers of INFORMATION and of the stock stand in columns of 8 px, and "stock" is written small (melonDS)
  columns = 8,
  none = "---", -- the effect of a skill that does no damage; nothing in Dawn and Dusk
  up = B.up,
  down = B.down,
  cursor = B.cursor,
  next = { B.next, 8, 128 },
  orderCard = { party = B.ownTurn, enemy = B.foeTurn },
  actorCard = B.ownActor,
  foeCard = B.foeActor,
  actorFrame = B.actorFrame,
  placeCard = { party = B.ownPlace, enemy = B.foePlaces },
  noCard = B.noCard,
  support = S.signs.support,
  race = S.signs.race,
  digits = { damage = B.damage, heal = B.heal },
  words = S.signs,
  elements = S.signs.elements,
  -- src/ui/battle/scan.lua; the sight is a script of dat/wz (0x022434D0)
  scan = { frame = "bt_scanbg", sprite = B.scan, sight = 458 },
  bars = B.bars,
  shadows = { 0, 1, 2 },
  miss = S.words.miss,
  critical = S.words.critical,
  levelUp = S.words.levelUp,
  marks = { tiles = "b_hani01", colours = "b_dwaku" },
  effects = S.words,
  results = {
    team = "bt_exp_pn00",
    won = "bt_exp_pn01",
    level = "bt_lvup_pn",
    next = S.results.next,
    titles = S.results.titles,
    skip = S.results.skip,
    arrow = S.results.arrow,
    more = S.results.more,
    races = S.results.races,
    ink = { { 0.22, 0.48, 0.62 }, { 0.27, 0.74, 0.96 } },
    labels = { 960, -8, 32 },
    low = 180,
    rows = 4,
    total = 104,
    food = 64,
    drops = { 16, 120 },
  },
  colours = { bt_lvup_pn = "bt_exp_pn01" },
  -- the patterns behind INFORMATION and NEXT DIGIMON wander: px a second to the left and up (measured in melonDS)
  roll = { bt_hlp_pn = { 0, 15 }, bt_ndm_pn = { 60, 0 } },
  panels = {
    grid = "bt_me_bak",
    info = "bt_hlp_pn",
    heads = "bt_all_pn%02d",
    next = "bt_ndm_pn",
    met = "bt_enc_a",
    boss = "bt_wrn_a",
  },
  -- first battle picture of the panels 01, 02, ... with its small view (matched by their colours, then looked at)
  heads = { 0, 3, 6, 9, 12, 13, 16, 19, 22, 25, 28, 31, 34, 37, 40, 43, 46, 47, 50, 53, 54, 57, 60, 63, 66, 67, 68 },
  fonts = { text = "font00", name = "font_dg", number = "font_s", level = "font_s2", light = "font_n" },
  empty = { hp = { 2 / 31, 2 / 31, 17 / 31 }, mp = { 4 / 31, 9 / 31, 8 / 31 } },
  box = { fill = { 0.125, 0.255, 0.54 }, line = { 0.45, 0.78, 0.97 } },
  text = {
    box = { { 30 / 31, 1, 1 }, { 7 / 31, 15 / 31, 21 / 31 } },
    dim = { { 26 / 31, 26 / 31, 26 / 31 }, { 8 / 31, 23 / 31, 30 / 31 } },
    label = { { 1, 0.95, 0.4 }, { 0.5, 0.42, 0.1 } },
    info = { { 6 / 31, 14 / 31, 18 / 31 }, { 8 / 31, 23 / 31, 30 / 31 } },
    card = { { 0.82, 0.94, 1 }, { 0.13, 0.45, 0.62 } },
  },
}
