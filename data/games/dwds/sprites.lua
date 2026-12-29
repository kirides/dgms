-- The menu sprites of Digimon World DS by name: numbers of its sheets (`menuSprites` in game.lua), found by drawing
-- them all. Which picture of a sheet is what: data/games/frames.lua. Where they stand: classic.lua, menu.lua, gate.lua.
return {
  battle = {
    title = 3, -- "Battle Menu"
    skill = 4,
    swap = 5, -- to those who wait
    item = 6,
    run = 7,
    confirm = 8,
    back = 9,
    move = 10,
    over = 11, -- "End" there
    cursor = 12,
    up = 13,
    down = 14,
    damage = 284, -- digits
    heal = 358,
    -- the turn order
    next = 285,
    ownTurn = 335,
    foeTurn = 336,
    -- windows
    skills = 287,
    side = 288,
    items = 289,
    note = 290,
    -- cards: whose turn it is, and those in their places
    ownActor = 333,
    foeActor = 334,
    actorFrame = 355,
    ownPlace = 337,
    foePlaces = { 338, 339, 340, 341, 342 },
    noCard = 986,
    hp = 1087, -- beside the bar of an enemy one aims at
    bars = 969, -- HP, MP and "Lv" of one line of INFORMATION
    scan = 357,
  },
  -- what happens to somebody, in words; of pairs the first is for up, the second for down
  words = {
    miss = 292,
    critical = 293,
    atk = { 297, 298 },
    def = { 299, 300 },
    spirit = { 301, 302 },
    spd = { 303, 304 },
    levelUp = 319,
    poison = 320,
    confusion = 321,
    paralysis = 323,
    sleep = 324,
    resist = { 325, 326 },
    counter = { 327, 327 },
  },
  signs = {
    range = 328,
    mp = 329,
    effect = 330,
    element = 331,
    narrow = 356, -- "Effect" beside the list of skills
    large = { range = 970, mp = 971, effect = 972 }, -- those of the upper screen
    stock = 332,
    race = 343,
    elements = { [0] = 461, 460, 459, 458, 454, 455, 457, 456 }, -- in the order of `elements` in game.lua
    support = { atk = 1004, def = 1005, spirit = 1006, spd = 1007 },
  },
  -- icons in lists, see src/rom/icons.lua; { sheet, picture } where one sheet has several
  icons = { use = 978, key = 978, weapon = { 977, 0 }, armor = { 977, 1 }, ring = { 977, 2 } },
  trainings = 399,
  emotes = 0x21C, -- the bubbles over people's heads
  field = { boy = 0, girl = 1, shadows = 623 }, -- field sprites; shadows: the first of them (0x020C8110)
  results = {
    skip = 344,
    titles = 345,
    races = { 346, 351, 347, 353, 352, 348, 350, 349 }, -- "Dragon EXP" ..., in the order of `races` in game.lua
    next = 354,
    arrow = 526,
    more = 976,
  },
  menu = {
    digimon = 532, -- the signs of the main menu
    digifarm = 533,
    items = 534,
    save = 535,
    quests = 536,
    hint = 999,
    heart = 962,
    stand = 505, -- what a Digimon of the route stands on
    standNow = 506,
    way = 510,
  },
  report = { arrows = 489, titles = 497, marks = 499 }, -- of Calumon
  gate = { arrows = 495, pictures = 1019, new = 1017, back = 1036 }, -- pictures: the first of one for each area
}
