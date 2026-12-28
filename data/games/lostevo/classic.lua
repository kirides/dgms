-- The original battle screens of Digimon Story: Lost Evolution, see data/games/dwds/classic.lua. They are built like
-- those of Dawn; its own are the menu, a cross of signs, the skills on cards in the colour of their element, and the
-- pages of a won battle. Numbers found by drawing all sprites, places measured in melonDS.
local S = require("data.games.lostevo.sprites")
local B, P = S.battle, S.battleSheets
return {
  -- the first four always, the others only beside their neighbour (`opens` names what a finger finds there), the one in
  -- the middle once "Auto" was used; label: how its word is held, x and y from the middle of the sign, then those of
  -- the word
  menu = {
    { id = "skill", word = "battle.attack", sprite = B.fight, 128, 64, label = { B.labelRight, 0, 17, -38, 26, -8 } },
    { id = "move", sprite = B.move, 96, 96, label = { B.labelUp, 1, -71, -56, -70, -45 }, opens = "change" },
    { id = "item", sprite = B.item, 160, 96, label = { B.labelUp, 0, -72, -56, -6, -45 } },
    { id = "guard", sprite = B.guard, 128, 128, label = { B.labelRight, 1, 17, -38, 26, -8 }, opens = "run" },
    {
      id = "run",
      word = "battle.escape",
      sprite = B.run,
      128,
      160,
      label = { B.labelRight, 1, 17, -38, 26, -8 },
      beside = "guard",
    },
    { id = "auto", sprite = B.auto, 128, 32, label = { B.labelRight, 0, 17, -38, 26, -8 }, beside = "skill" },
    {
      id = "change",
      word = "battle.swap",
      sprite = B.change,
      64,
      96,
      label = { B.labelUp, 4, -39, -56, -38, -45 },
      beside = "move",
    },
    {
      id = "middle",
      128,
      96,
      anim = 2,
      after = true,
      labels = { -- by the command that stands there
        skill = { B.labelRight, 2, 17, -38, 26, -27 },
        auto = { B.labelRight, 2, 17, -38, 26, -27 },
        guard = { B.labelRight, 3, 17, -38, 26, -27 },
        run = { B.labelRight, 3, 17, -38, 26, -27 },
        move = { B.labelUp, 3, -56, -57, 26, -45 },
        change = { B.labelUp, 3, -56, -57, 26, -45 },
        item = { B.labelUp, 2, -56, -57, 26, -45 },
      },
    },
    cross = {
      skill = { left = "move", right = "item", down = "guard", up = "auto" },
      auto = { down = "skill" },
      move = { right = "item", up = "skill", down = "guard", left = "change" },
      change = { right = "move" },
      item = { left = "move", up = "skill", down = "guard" },
      guard = { left = "move", right = "item", up = "skill", down = "run" },
      run = { up = "guard" },
      after = { -- once the middle is there
        skill = { down = "middle" },
        move = { right = "middle" },
        item = { left = "middle" },
        guard = { up = "middle" },
        middle = { up = "skill", down = "guard", left = "move", right = "item" },
      },
    },
    never = B.never,
  },
  cards = { -- the skills: sprites by element, 0 is none; x, y of the first one, two at a time
    sprites = { [0] = B.cards + 2, B.cards, B.cards + 1, B.cards + 2, B.cards + 3, B.cards + 4, B.cards + 5 },
    x = 64,
    y = 20,
    step = 48,
    up = B.more,
    down = B.more + 1,
  },
  back = { B.back, 190, 160 },
  bagBack = { B.back, 191, 100 }, -- of the list of those who wait
  moveBack = { B.back, 190, 160, touch = -52 }, -- touch: for a finger so far from the upper edge, below 0 from the lower one
  ownUp = 88, -- the own cards from the lower edge while somebody moves
  -- "Change": y of the cards of the team and of those who wait, the frame, and the empty card in other colours
  relief = {
    front = 16,
    wait = 112,
    frame = { B.relief, 24, 136 },
    back = { B.back, 190, 160, touch = 58 },
    empty = {
      [0x1010] = { 0, 0, 0 },
      [0x1008] = { 8, 40, 89 },
      [0x0031] = { 0, 186, 251 },
    },
  },
  buttonHeight = 16,
  -- the things: rows in the colour of what they do, two animations of the sprite each; x, y of the first one, how many
  -- are seen, where the arrows are
  rows = {
    sprite = B.rows,
    x = 48,
    y = 8,
    step = 16,
    most = 9,
    colours = { hp = 0, sp = 1, full = 2, exp = 4, other = 3 },
    up = { B.more, 120, 0 },
    down = { B.more + 1, 120, 160 },
  },
  windows = { skills = { B.skills, 0 }, items = { B.items, 0 }, side = B.side, note = { B.note, 0, 4, 128, 24 } },
  describe = { B.items, 28, 47 }, -- what a skill does, over the upper screen
  up = B.up,
  down = B.down,
  cursor = B.cursor,
  next = { B.next, 8, 128 },
  orderCard = { party = B.ownTurn, enemy = B.foeTurn },
  actorCard = B.ownActor,
  foeCard = B.foeActor,
  actorFrame = B.actorFrame,
  actor = { down = 8, frame = 8, now = 1, most = -3, up = 1, level = 1 }, -- how far from the places of the older games
  plate = 4, -- HP and MP of INFORMATION, too
  named = 2, -- and the names on cards
  one = 6, -- a level of one digit is so far from the place of two
  lanes = { ground = { 0, 0, 0 }, from = 0.24, to = 0.71 }, -- what is added to the ground one aims at
  placeCard = { party = B.ownPlace, enemy = B.foePlaces },
  noCard = B.noCard,
  chain = { word = B.chain, start = B.start, times = B.times }, -- who acts several times in a row
  support = S.signs.support,
  lends = { { 16, -16 }, { -16, 48 } }, -- where its words stand on a card: to the right, to the left
  race = S.signs.race,
  raceSigns = S.badges.races,
  badges = S.badges,
  talk = { more = S.talk.more, last = S.talk.last, ticks = 12 }, -- signs in the box of a talk
  -- the arrow of a better value is pink there; where the original keeps that one is not known
  recolour = {
    [S.results.more] = { [0xF7F7] = { 189, 115, 247 }, [0xFF9C] = { 255, 140, 239 }, [0xE621] = { 255, 214, 0 } },
  },
  tamers = S.tamers, -- the portraits of the player: boy, girl
  words = S.signs,
  elements = S.signs.elements,
  digits = { damage = B.damage, heal = B.heal },
  ownNames = true, -- the grey box names the skills of the team, too
  -- the start of a battle, src/ui/battle/scanpage.lua; page: seconds, taken from a recording at 20 pictures a second
  scan = {
    frame = P.scan,
    code = P.code,
    sprite = B.scan,
    sequence = 99, -- the sight, in BTLEFFPK.PAK
    rows = { 112, 16 },
    wash = { 0.22, 0.61, 0.8, 0.25 },
    alpha = 0.85,
    page = {
      still = 0.05,
      grow = 0.85,
      white = 0.25,
      clear = 0.35,
      sight = 0.85,
      spin = 0.6,
      turns = 2,
      stand = 0.25,
      leave = 0.25,
      roll = 1.2,
      shown = 0.5,
    },
  },
  bars = B.bars,
  hp = B.hp,
  names = true, -- a name under each enemy one aims at
  shadows = B.shadows,
  miss = S.words.miss,
  critical = S.words.critical,
  levelUp = S.words.levelUp,
  marks = { tiles = P.mark, pulse = { from = 6, to = 16, half = 60 } }, -- of 16; ticks from one to the other
  effects = S.words,
  results = {
    team = P.team,
    won = P.won,
    next = S.results.next,
    titles = S.results.titles,
    skip = S.results.skip,
    arrow = S.badges.arrow,
    more = S.results.more,
    window = P.window, -- of a new level
    badges = S.badges.sprite, -- races, and the stages from this one on
    stages = S.badges.stages,
    levelSign = S.badges.level,
    skipAt = { 176, -4 },
    -- src/ui/battle/results.lua; bright: ticks for each of 16 steps from black; the words of a new level: how long they
    -- are seen and how many ticks they take for a px. The figures go on
    -- cheering, with that animation, which begins some ticks after the page.
    pace = {
      wait = 0,
      every = 2,
      dark = 15,
      black = 12,
      late = true,
      bright = 2,
      words = 62,
      rise = 4,
      cheer = 100,
      after = 6,
    },
    one = true, -- EXP in one sum, a page of its own for a new level
    ink = { { 1, 1, 1 }, { 0.12, 0.42, 0.6 } },
  },
  wander = 60, -- px a second the view goes to and fro
  ease = true, -- it slows down where it is going, see M.ease
  -- the patterns behind INFORMATION and NEXT DIGIMON wander: px a second to the left and up (melonDS); and where enemies
  -- stand in the small view (table 0x0225F270, which counts from the left edge of the screen)
  roll = { [P.info] = { 0, 30 }, [P.next] = { 60, 0 } },
  miniPlaces = { { 29, 167 }, { 47, 167 }, { 63, 167 }, { 81, 167 }, { 99, 167 } },
  panels = { grid = P.grid, info = P.info, heads = P.heads, next = P.next, met = P.met, boss = P.warning },
  -- numbers in FONT_NFTR.PAK; ink: the colours of their values, edge: the value of the edge
  fonts = { text = 0, level = 1, number = 2, name = 3 },
  inks = {
    [1] = { { 0.22, 0.47, 0.67 }, { 0.15, 0.93, 0.95 }, { 0.6, 0.98, 0.98 }, { 0.95, 0.98, 0.98 } },
    [2] = { { 0.22, 0.47, 0.67 }, { 0.98, 0.98, 0.98 } },
    [3] = { { 0.22, 0.47, 0.67 }, { 0.15, 0.93, 0.95 }, { 0.6, 0.98, 0.98 }, { 0.95, 0.98, 0.98 } },
  },
  box = { fill = { 0.05, 0.36, 0.78 }, line = { 0.62, 0.85, 1 } },
  text = {
    box = { { 1, 1, 1 }, { 0.15, 0.33, 0.55 } },
    info = { { 1, 1, 1 }, { 0.12, 0.33, 0.62 } },
    better = { { 0.35, 1, 1 }, { 0.05, 0.3, 0.6 } },
    label = { { 1, 0.95, 0.4 }, { 0.5, 0.42, 0.1 } },
    card = { { 0.82, 0.94, 1 }, { 0.13, 0.35, 0.5 } },
  },
}
