-- The original battle screens of Digimon World Dawn, see data/games/dwds/classic.lua. Many parts are there twice, gold
-- for Dawn and purple for Dusk: S, the sprites.lua of the game.
return function(S)
  local B = S.battle
  return {
    title = { B.title, 160, 0 },
    menu = {
      { id = "skill", sprite = B.skill },
      { id = "move", sprite = B.move },
      { id = "item", sprite = B.item },
      { id = "guard", sprite = B.guard },
      { id = "run", sprite = B.run },
      x = 208,
      y = 24,
      step = 20,
      height = 16,
      inset = 0,
    },
    confirm = { B.confirm, 192, 8 },
    back = { B.back, 192, 32 },
    moveBack = { B.back, 192, 56 },
    buttonHeight = 16,
    windows = { skills = { B.skills, 0 }, items = { B.items, 0 }, side = B.side, note = { B.note, 2, 4, 93, 23 } },
    up = B.up,
    down = B.down, -- number, how far left; note: also the visible part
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
    scan = { frame = "bt_scanbg", sprite = B.scan, sight = 1008 },
    bars = B.bars,
    hp = B.hp,
    shadows = { 0, 1, 2, 3, 4, 5 },
    miss = S.words.miss,
    critical = S.words.critical,
    levelUp = S.words.levelUp,
    marks = { tiles = "b_hani01", colours = "b_dwaku" },
    -- what happens to somebody, in words
    effects = S.words,
    -- the pages of a won battle; races: in the order of `races`, rows of them that fit; total, food: y; drops: x, y of
    -- the title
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
      labels = { S.results.labels, -8, 32 },
      stages = S.results.stages,
      ink = { { 0.28, 0.32, 0.34 }, { 0.48, 0.58, 0.62 } },
      rows = 5,
      total = 136,
      drops = { 160, 48 },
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
    -- 05 and 20 show places without a battle picture of their own: the ones after them begin with the same
    -- stylua: ignore
    heads = {
      0, 3, 6, 9, 12, 12, 15, 18, 21, 24, 27, 30, 33, 36, 39, 42,
      45, 46, 49, 52, 52, 55, 58, 61, 64, 65, 66, 69, 72, 73, 74, 75,
    },
    fonts = { text = "font00", name = "font_dg", number = "font_s", level = "font_s2" },
    empty = { hp = { 2 / 31, 2 / 31, 17 / 31 }, mp = { 4 / 31, 9 / 31, 8 / 31 } },
    box = { fill = { 0.64, 0.22, 0.09 }, line = { 1, 0.6, 0.2 } },
    text = {
      box = { { 30 / 31, 1, 1 }, { 7 / 31, 15 / 31, 21 / 31 } },
      dim = { { 25 / 31, 25 / 31, 25 / 31 }, { 15 / 31, 19 / 31, 21 / 31 } },
      info = { { 7 / 31, 8 / 31, 9 / 31 }, { 15 / 31, 19 / 31, 21 / 31 } },
      label = { { 1, 0.95, 0.4 }, { 0.5, 0.42, 0.1 } },
      card = { { 0.82, 0.94, 1 }, { 0.13, 0.35, 0.5 } },
    },
  }
end
