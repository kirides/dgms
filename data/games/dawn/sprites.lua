-- The menu sprites of Digimon World Dawn by name, as data/games/dwds/sprites.lua. Many parts are there twice, gold for
-- Dawn and one number further purple for Dusk: data/games/dusk/sprites.lua.
return {
  battle = {
    title = 6,
    skill = 8,
    swap = 10, -- to those who wait
    item = 12,
    run = 14,
    confirm = 16,
    back = 18,
    move = 20,
    over = 22, -- "End" there
    guard = 24,
    cursor = 26,
    up = 28,
    down = 30,
    damage = 32,
    heal = 34,
    hp = 36,
    actorFrame = 38,
    ownActor = 40,
    foeActor = 42,
    ownTurn = 44,
    foeTurn = 46,
    ownPlace = 48,
    foePlaces = { 50, 52, 54, 56, 58 },
    next = 60,
    skills = 64,
    side = 66,
    items = 68,
    note = 70,
    noCard = 496,
    bars = 493,
    scan = 160,
  },
  words = {
    miss = 74,
    critical = 76,
    atk = { 84, 86 },
    def = { 88, 90 },
    spirit = { 92, 94 },
    spd = { 96, 98 },
    levelUp = 132,
    poison = 133,
    confusion = 134,
    paralysis = 136,
    sleep = 137,
    resist = { 138, 139 },
    counter = { 140, 140 },
  },
  signs = {
    range = 141,
    mp = 142,
    effect = 143,
    element = 145,
    narrow = 144, -- "Effect" beside the list of skills
    large = { range = 395, mp = 396, effect = 397 }, -- those of the upper screen
    stock = 146,
    race = 148,
    elements = { 166, 167, 161, 168, 163, 165, 164, 162 }, -- the table of the program (0x02100F14)
    support = { atk = 169, def = 170, spirit = 171, spd = 172 },
  },
  icons = { use = 513, key = 513, weapon = { 512, 0 }, armor = { 512, 1 }, ring = { 512, 2 } },
  emotes = 0xE2,
  -- field sprites; actors: the player in scenes and in the credits (0x020307B4)
  field = { boy = 2, girl = 3, actors = { boy = 6, girl = 7 }, shadows = 898 },
  results = {
    skip = 149,
    next = 150,
    titles = 151,
    races = { 155, 156, 152, 157, 159, 154, 153, 158 },
    arrow = 359,
    labels = 499, -- "Attack" to "Aptitude"
    stages = { 147, 18 }, -- the sign of the stage beside that of the race, and the one of the lowest
    more = 358,
  },
  menu = {
    digimon = 477,
    digifarm = 478,
    items = 479,
    save = 480,
    quests = 481,
    hint = 483,
    heart = 500,
    stand = 549,
    standNow = 550,
  },
  -- the map with the areas; marks: glowing swirls, species: signs of those that live there
  gate = { quest = 236, new = 400, arrows = 440, area = 441, marks = 442, cursor = 443, lines = 447, species = 147 },
  egg = { banner = 544, numbers = 546 },
}
