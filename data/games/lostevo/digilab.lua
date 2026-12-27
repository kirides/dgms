-- The DigiLab and its list of Bug Plates on both screens, as measured in the original (melonDS, 2026-12-27). Sprites and
-- pictures by their numbers; places in px of a screen, parts of pictures in tiles: { x, y, w, h }. Texts: the file `lab`
-- of data/games/lostevo/restore.lua, `menu` and `view` say which others.
return {
  title = 21,
  ground = 50,
  -- The ground of the pages that show one thing alone: its last eight colours, in 31sts, so many steps each
  -- stylua: ignore
  waves = {
    sheet = 58,
    every = 6,
    colours = {
      { 4, 10, 23 }, { 7, 16, 27 }, { 10, 22, 31 }, { 7, 16, 27 }, { 4, 10, 23 }, { 1, 4, 19 }, { 1, 4, 19 }, { 1, 4, 19 },
    },
  },
  -- The upper screen: a box with what the chosen button is for
  about = { sheet = 51, part = { 0, 37, 32, 6 }, x = 0, y = 112, text = { x = 8, y = 120 } },
  -- The buttons in their order, three in a row; opens: what src/scenes/digilab.lua does, those without it are missing
  -- in this rebuild; text: what the box says
  buttons = {
    { sprite = 29, x = 16, y = 32, text = 0, opens = "plates" },
    { sprite = 30, x = 96, y = 32, text = 1, opens = "sets" },
    { sprite = 31, x = 176, y = 32, text = 2, opens = "trees" },
    { sprite = 32, x = 16, y = 96, text = 3, opens = "scans" },
    { sprite = 33, x = 96, y = 96, text = 4, opens = "own" },
    { sprite = 34, x = 176, y = 96, text = 5, opens = "loads" },
    across = 3,
    w = 64,
    h = 48,
  },
  looks = { free = 0, missing = 1, chosen = 2 }, -- movements of a button
  cursor = { sprite = 35, free = 0, sure = 2 },
  back = { sprite = 2984, x = 8, y = 168, w = 56 },
  -- "Return to the Entrance?": the box and its answers
  question = {
    sheet = 20,
    box = { 0, 0, 32, 6 },
    y = 24,
    text = { 6, y = 40, font = 4 },
    answers = { { text = 7, y = 88, words = 96 }, { text = 8, y = 128, words = 136 } },
    chosen = { 0, 12, 32, 4 },
    other = { 0, 7, 32, 4 },
  },
  list = {
    title = 22,
    head = { sheet = 51, part = { 0, 37, 32, 6 }, y = -8, text = 51, words = 8 },
    sign = { sprite = 2889, bag = 1, group = 5, x = 144, y = 42 }, -- a word over the rows
    rows = { sheet = 103, part = { 0, 0, 32, 17 }, y = 32, first = 64, h = 16, x = 8, w = 224, count = 6 },
    dark = { 0, 115, 255, 41, 156, 255 }, -- the rows by turns
    name = 32,
    count = { x = 142, one = 152, w = 8 }, -- how many: the sign, the place of a single digit, how wide digits are
    icon = { sprite = 55, x = 16, unknown = 36, plain = 9 }, -- that of the race (0x0210CF30)
    rank = { sprite = 2888, unknown = 7 },
    knob = { sprite = 2880, x = 235, from = 41, to = 150 },
    up = { sprite = 2883, anim = 0, x = 72, y = 56 },
    down = { sprite = 2883, anim = 1, x = 72, y = 156 },
    -- the stylus: how large the arrows are, the steps in which the list goes on while it is held there, for how many steps
    -- at most it touches a row that it chooses; the slider: from where on, y of its upper end, how long the way is,
    -- between which lines a touch takes it
    touch = {
      size = 16,
      first = 16,
      second = { up = 20, down = 21 },
      tap = 20,
      slider = { x = 232, y = 43, h = 108.75, from = 41, to = 158 },
    },
    view = { sprite = 37, x = 256, y = 168, w = 104 },
    empty = { text = 54, x = 72, y = 96 },
    -- the plate on the upper screen
    plate = { sheet = 55, part = { 0, 17, 32, 20 }, y = 32, slow = 21 },
  },
  -- What the upper screen says of a plate, in the list and where one is looked at alone; by the number in their file
  menu = { selected = 42, x = 82, grade = 18, tree = 20 },
  view = { selected = 50, x = 80, grade = 69, tree = 70 },
  -- DigiPlates that are to be set: the plate, then the tree
  sets = {
    title = 23,
    head = 74,
    selected = 48,
    alone = { selected = 51, x = 80, grade = 69, tree = 70 },
    x = 80,
    grade = 18,
    tree = 20,
    view = { sprite = 38, x = 256, y = 168, w = 104 },
  },
  -- Digimon of the team and the farm (0x020F583C). Row and upper screen: where the name, its signs, level, group stand
  own = {
    title = 27,
    head = 27,
    row = { name = 16, signs = 80, level = 120, group = 144 },
    count = { sheet = 103, part = { 0, 22, 7, 3 }, x = 88, y = 168, right = 136, of = 40 },
    -- a refusal: steps until its box makes its sound and is there, until it is gone; those that are refused have a sign
    -- instead of stage, race and level
    says = { box = 4, there = 6, gone = 6 },
    signs = { favor = 31, job = 34 },
    naming = { tune = 6, hold = 15 }, -- steps in the dark before the page for a name
    sort = { sprite = 41, x = 256, y = 168, w = 104, title = 11, rows = { 12, 13, 14, 15 }, close = 16 },
    groups = { party = 3, bank = 4, team = 5 },
    -- those that cannot change, by a mark they have: a DigiEgg, one of a quest, one with a task (0x020F57E8). There is a
    -- text for those of the Expedition Team too (33), which is never shown
    refused = { { "egg", 28 }, { "favor", 29 }, { "job", 32 } },
    upper = {
      sheet = 51,
      part = { 32, 0, 17, 16 },
      x = 8,
      y = 48,
      name = { x = 16, y = 56 },
      signs = { x = 80, y = 72 },
      level = { x = 119, y = 62 },
      bars = { { x = 24, y = 72 }, { x = 80, y = 72 } },
      numbers = { { x = 37, y = 80 }, { x = 93, y = 80 } },
      values = { x = 16, numbers = 80, y = 88 },
      stands = { x = 200, y = 152 },
    },
  },
  -- The forms next to the present one (0x020F3B34): one step back, itself, one step on, up to three below each other.
  -- lines, by the column: from the first place of it, then from those below; { known, unknown } are movements
  forms = {
    signs = { sprite = 46, x = { 44, 128, 212 } },
    x = { 44, 128, 212 },
    y = { 60, 108, 156 },
    ground = { sprite = 47, dx = -24, dy = -12, now = 1, known = 2, unknown = 0 },
    lines = {
      sprite = 48,
      { x = 64, y = 48, first = { 0, 4 }, more = { 2, 6 } },
      false,
      { x = 144, y = 48, first = { 1, 5 }, more = { 3, 7 }, dx = 16 },
    },
    shape = { 65 / 255, 130 / 255, 65 / 255 },
    label = { sprite = 54, dx = -40, dy = 12, text = { 0, 0, 1 } },
    box = { sheet = 51, part = { 0, 17, 32, 20 }, y = 32 },
    name = { x = 16, y = 40 },
    stands = { x = 224, y = 52 },
    icons = { x = 80, y = 56 },
    level = { x = 119, y = 46 },
    verdict = { sprite = 51, x = 168, y = 32 },
    asks = { x = 16, title = 34, font = 6, y = 72, first = 88 },
    menu = { look = 36, up = 37, down = 38, close = 17 },
    -- the question, on the lower screen, and what would change, on the upper one
    up = { text = 39, yes = 40, no = 41, gear = { text = 45, yes = 46, no = 47 } },
    down = { text = 42, yes = 43, no = 44, gear = { text = 48, yes = 49, no = 50 } }, -- gear: if it wears something
    compare = {
      new = 128, -- how far beside the present form the new one stands
      icons = { x = 80, y = 56 },
      arrow = { sprite = 53, name = { 112, 40 }, x = 148, y = 72 },
      label = 16,
      y = 72,
      values = { 88, 184 }, -- where the old and the new ones begin; "/100" of the ability comes behind them
    },
  },
  -- The film behind a Digimon that changes or is made: its words, how far beside their place in each step; `pale` and
  -- `new` of its pages: it gets whiter, a 31st every so many steps, until then
  film = {
    every = 6,
    y = { above = 0, below = 172 },
    font = 7,
    -- stylua: ignore
    come = { 205, 164, 132, 105, 84, 68, 54, 43, 35, 28, 23, 18, 15, 12, 10, 8, 6, 5, 4, 3, 3, 2, 2, 1, 1, 0 },
    -- stylua: ignore
    go = { 1, 2, 4, 6, 8, 11, 15, 19, 24, 31, 38, 47, 58, 71, 86, 104, 127, 153, 185, 223, 269 },
  },
  -- DigiConvert: the species one has met, what they are like, the film
  scans = {
    title = 26,
    head = 9,
    row = { icon = 16, name = 32, number = 152, rate = 184 },
    signs = { { text = 10, x = 124 }, { text = 11, x = 184 }, y = 40 },
    sort = { title = 12, rows = { 13, 14, 15, 16 }, close = 17 },
    refused = { full = 18, plates = 19, scan = 20 },
    ask = { text = 21, yes = 22, no = 23 },
    count = { sheet = 51, part = { 0, 60, 7, 3 }, x = 88, y = 168, right = 136 },
    ring = { sprite = 42, x = 200, y = 152 },
    stands = { x = 200, y = 152 },
    naming = { tune = 5, hold = 18 }, -- steps in the dark before the page for a name
    elements = { x = 88, y = 152 }, -- the signs of its attributes; below them those of its weaknesses
    film = {
      tune = 4,
      light = 14,
      begins = 18,
      star = { sprite = 59, x = 128, y = 96, at = 75 },
      words = 133,
      leave = 280,
      pale = 367,
      new = 547,
      burst = 553,
      fades = 549,
      form = 699,
      over = 854,
      feet = 139,
    },
    -- the upper screen meanwhile: the box stands further in, how much there is of its data above it
    made = {
      frame = { sheet = 51, part = { 33, 49, 20, 6 }, x = 64, y = 0 },
      dx = 56,
      dy = 8,
      percent = { sprite = 121, y = 18, x = { 136, 116, 96 }, sign = 11, signX = 156 },
      -- after the button: twice white for a moment, half of it in the first and the last step, then slowly and back; the
      -- number counts down meanwhile
      flashes = { 58, 66 },
      slow = { 72, 132, 192 },
    },
  },
  -- Digimon Load (0x0210CFC0, 0x020B0788): the lists of the one that gets something and of the one it gets it from, why
  -- one cannot be taken, two questions, then a bar gets full. Times in steps since the last answer
  loads = {
    title = 28,
    main = 56,
    sub = 57,
    refused = { friend = 67, egg = 68, favor = 69, job = 71, few = 55, party = 59, same = 58 },
    asks = {
      { text = 60, yes = 61, no = 62 },
      { text = 63, yes = 64, no = 65 },
      opens = 4,
      holds = 3,
      gone = 28,
      back = 27,
    },
    icons = { x = 80, y = 56 },
    level = { x = 120, y = 46 },
    walks = { x = 224, y = 52 },
    -- the lower screen: a bar for each of the two, the place beside its top
    rows = {
      sheet = 51,
      part = { 0, 43, 32, 4 },
      plain = { 8, 8, 240, 16, 24, 0, 17 },
      { y = 32, text = 72 },
      { y = 80, text = 73 },
      word = { x = 8, y = 8 },
      name = { x = 88, y = 8 },
      signs = { x = 152, y = 24 },
      level = { x = 191, y = 14 },
      walks = { x = 232, y = 24 },
    },
    box = { sheet = 51, part = { 32, 55, 30, 9 }, x = 8, y = 120 },
    ready = { sheet = 51, part = { 0, 63, 30, 3 }, x = 8, y = 120 },
    bar = { sheet = 51, part = { 8, 59, 24, 3 }, x = 32, y = 152, w = 192, h = 24 },
    times = {
      dark = 28,
      light = 54,
      sound = 114,
      runs = 116,
      complete = 315,
      flash = 316, -- white twice, 4 steps each way
      says = 395,
      ends = 7,
    },
    says = { text = 66 },
    holds = 11, -- steps in the dark before the second list
  },
  -- A species as the DigiDex shows it (from its tree): what is known of it, its scan data. Texts of `view`
  gallery = {
    title = 25,
    upper = { sheet = 51, part = { 32, 16, 30, 19 }, x = 8, y = 32 },
    lower = { sheet = 51, part = { 32, 35, 17, 14 }, x = 0, y = 32 },
    name = { x = 24, y = 40 },
    race = { x = 24, y = 72, words = 44 }, -- the sign, where the word beside it begins
    family = { x = 128, y = 72, words = 148 }, -- see `bare` of `signs`
    kinds = 56, -- their words
    walks = { x = 224, y = 48 },
    about = { x = 16, y = 80 },
    ring = { sprite = 42, x = 184, y = 152 },
    stands = { x = 184, y = 144 },
    label = { x = 16, y = 40 },
    rows = { about = 170, scan = 171, plate = 172, stats = 173, x = 16, y = 72, w = 104 },
    frame = { sprite = 36, x = 16, y = 72 },
    -- steps in which it gets light, before that until the tune of the DigiLab and in the dark, from a button to its sound
    -- and to the other text on the upper screen
    light = 4,
    opens = { 12, 14 },
    returns = 11,
    sounds = 4,
    turns = 5,
    -- its first DigiPlate; steps from a button to the dark, in which it gets dark, in the dark before it and after it
    plate = {
      box = { sheet = 59, part = { 0, 17, 30, 20 }, x = 8, y = 32 },
      head = { text = 51, x = 80, y = 40, w = 96 },
      name = { x = 32, y = 64, w = 112 },
      signs = { x = 16, y = 80 },
      rate = { text = 76, x = 16, y = 96, ones = 136, sign = 144 },
      tree = { text = 70, x = 16, y = 112, words = 120 },
      about = { x = 16, y = 128 },
      dark = 2,
      fade = 4,
      opens = 13,
      shuts = 15,
    },
    -- the better the DigiPlates are repaired, the more one is told: how far the text goes, in sixths, by percent; from
    -- how many percent on the habitat, how often it was met and how often it was beaten is known
    told = { { 100, 6 }, { 90, 5 }, { 80, 4 }, { 70, 3 }, { 50, 2 }, { 0, 1 }, habitat = 70, met = 80, won = 90 },
    scan = {
      { text = 174, x = 24, y = 128 },
      { text = 175, x = 128, y = 64 },
      { text = 176, x = 128, y = 96 },
      { text = 177, x = 128, y = 128 },
      { text = 178, x = 128, y = 144 },
      habitat = { x = 24, y = 60, words = { x = 144, y = 80 }, unknown = 179 },
      tamer = { x = 144, y = 112 },
      met = { x = 240, y = 128 },
      won = { x = 240, y = 144 },
      percent = { sprite = 121, y = 144, x = { 56, 38, 20 }, sign = 11, signX = 78, signY = 142 },
    },
    -- the signs of the families (0x021443BC)
    -- stylua: ignore
    families = {
      [0] = 10, 18, 14, 12, 11, 16, 15, 17, 13, 15, 11, 21, 18, 19, 14, 11, 16, 15, 19, 18, 21, 20, 11, 21, 14, 10, 20, 14,
      10, 16, 21, 22, 23,
    },
    -- pictures of the places where they live and the names of those (0x021442EC)
    -- stylua: ignore
    habitats = {
      [0] = { 129, 0 }, { 153, 3 }, { 154, 4 }, { 155, 5 }, { 130, 6 }, { 131, 7 }, { 132, 8 }, { 133, 9 }, { 134, 10 },
      { 135, 11 }, { 137, 12 }, { 138, 13 }, { 151, 14 }, { 139, 15 }, { 140, 16 }, { 141, 17 }, { 142, 18 }, { 143, 19 },
      { 146, 20 }, { 147, 21 }, { 144, 22 }, { 145, 23 }, { 148, 24 }, { 149, 25 }, { 150, 26 },
      none = { 58 },
    },
  },
  -- What a species is like at the level it begins with: a menu, then a page for each. Texts of `view`
  stats = {
    ground = 58,
    title = 106,
    turns = 4, -- steps in which it gets dark and light
    begins = 34, -- steps from a button to the dark
    holds = { menu = 10, back = 11, far = 13, strength = 10, skills = 9, traits = 7 }, -- steps in the dark before each page
    bars = 1746,
    menu = {
      line = { sheet = 57, part = { 0, 32, 32, 5 }, text = 111, x = 8, y = 8 },
      button = { sheet = 57, part = { 22, 0, 22, 16 }, x = 40, y = 40, h = 24, w = 176 }, -- all five in one part
      buttons = {
        { text = 149, opens = "strength" },
        { text = 150, opens = "skills" },
        { text = 151 },
        { text = 152, opens = "traits" },
        { text = 153 },
      },
      words = { x = 64, y = 48, w = 128 },
      frame = { sprite = 118, x = 48, y = 48 },
      box = { sheet = 59, part = { 32, 0, 17, 16 }, x = 8, y = 48 },
      name = { x = 16, y = 56 },
      signs = { x = 80, y = 72 },
      level = { x = 120, y = 64 },
      bars = { anim = 0, x = 24, y = 48, fill = { 40, 96, y = 74 }, numbers = { 33, 89, y = 80 } },
      labels = { 16, 17, 18, 20, 21, x = 16, y = 88, right = 100 },
      stands = { x = 200, y = 144 },
    },
    strength = {
      upper = { sheet = 59, part = { 32, 16, 30, 18 }, x = 8, y = 40 },
      lower = { sheet = 59, part = { 32, 34, 30, 18 }, x = 8, y = 8 },
      name = { x = 16, y = 48 },
      bars = { anim = 3, x = 14, y = 40, fill = { 30, 86, y = 66 }, numbers = { 25, 81, y = 72 } },
      labels = { 27, 20, 16, 17, 18, x = 16, y = 88, right = 104 },
      kinds = { 28, 29, 30, x = 144, y = 56, h = 40, words = 162, sign = 88 },
      walks = { x = 128, y = 56 },
      rows = { 19, 21, 22, 25, 26, 23, 24, x = 16, y = 24, values = 80 },
      elements = { x = 88, y = 88 },
      right = { x = 144, y = 24, skill = 31, exp = 32, next = 33, unit = 34 },
    },
    skills = {
      upper = { sheet = 59, part = { 0, 17, 30, 20 }, x = 8, y = 24 },
      line = { sheet = 59, part = { 0, 38, 32, 5 }, text = 132, x = 8, y = 8 },
      lower = { sheet = 59, part = { 0, 43, 30, 16 }, x = 8, y = 40 },
      head = { text = 44, x = 80, y = 32, w = 96 },
      name = { x = 24, y = 56 },
      labels = {
        { 60, 24, 72 },
        { 62, 24, 88 },
        { 64, 24, 104 },
        { 61, 136, 72 },
        { 63, 136, 88 },
        { 65, 136, 104 },
      },
      power = { x = 112, y = 88 },
      kind = { x = 80, y = 104 },
      cost = { x = 232, y = 88 },
      level = { x = 232, y = 104 },
      about = { x = 32, y = 128 },
      element = { x = 96, y = 88 },
      range = { x = 200, y = 72 },
      heads = { { 54, 40, 48 }, { 62, 136, 48 }, { 61, 168, 48 }, { 63, 208, 48 } },
      rows = {
        x = 16,
        y = 72,
        w = 224,
        h = 24,
        count = 4,
        name = 40,
        power = 160,
        cost = 232,
        element = 24,
        range = 164,
      },
    },
    traits = {
      upper = { sheet = 59, part = { 0, 17, 30, 20 }, x = 8, y = 24 },
      line = { sheet = 59, part = { 0, 38, 32, 5 }, text = 117, x = 8, y = 0 },
      lower = { sheet = 59, part = { 0, 59, 30, 16 }, x = 8, y = 40 },
      head = { text = 47, x = 48, y = 32, w = 160 },
      name = { x = 24, y = 64 },
      about = { x = 24, y = 88 },
      -- the text of a row and its place
      rows = { { 35, 48 }, { 36, 64 }, { 37, 80 }, { 38, 96 }, x = 16, w = 224, names = 128 },
      support = { 39, 120 },
      skill = { 40, 144 },
    },
    -- the five places something reaches: sprite 1768, and those it reaches in two colours, rim and inside
    range = { sprite = 1768, x = 1, y = 5, step = 6, rim = { 251, 81, 32 }, inside = { 251, 195, 0 } },
  },
  -- What stands in the middle where something is refused
  refusal = { sheet = 20, part = { 0, 0, 32, 6 }, y = 72, text = 88, arrow = { sprite = 16, x = 232, y = 96 } },
  -- The film while it changes (0x020F6430), in steps since it began
  change = {
    tune = 4,
    light = 12,
    begins = 18, -- of the film itself
    shape = 72, -- a white shape
    shown = 151, -- has all its colours
    words = 228,
    leave = 375,
    pale = 463, -- gets whiter, a 31st every so many steps
    new = 641,
    burst = 651,
    fades = 645, -- the white goes, as fast
    form = 797, -- the new one gets its colours, twice as fast
    over = 950,
    feet = 139,
    ends = 125, -- from the button to the dark
  },
  -- A name for the new form
  nickname = {
    ground = 107,
    ring = { sprite = 42, x = 128, y = 152 },
    stands = { x = 128, y = 152 },
    title = 1, -- these texts are in the file `own`
    name = { x = 80, y = 32, w = 96 },
    marks = { sprite = 3006, now = 0, other = 1, x = 80, y = 32, w = 8 },
    pages = { sprite = 3004, y = 32, 56, 176 },
    letters = { sprite = 3007, x = 16, y = 72, sign = 1, cases = { x = 40, y = 120, capitals = 4, small = 5 } },
    buttons = { sprite = 3008, x = 16, y = 152 }, -- movement 0: none is chosen, 1 to 3: that one
    cursor = { sprite = 3005, key = 0, case = 3 },
    sure = 33,
    yes = 11,
    no = 12,
  },
  -- What stands beside a Digimon's name: its stage and its race, the sign of a level; and the bars of HP and MP, with
  -- the colours of the full part from the top on
  signs = {
    badges = 55,
    bare = { [30] = 2, [31] = 2, [32] = 2 }, -- families whose word begins that many px further to the left
    stage = 24, -- the movement of the first stage
    level = 45,
    bars = 57,
    inside = { x = 16, y = 2, w = 32 },
    -- stylua: ignore
    fill = {
      { { 40, 251, 154 }, { 251, 243, 243 }, { 170, 251, 211 }, { 40, 251, 154 } },
      { { 113, 89, 251 }, { 251, 243, 243 }, { 162, 138, 251 }, { 113, 89, 251 } },
    },
  },
  trees = {
    title = 24,
    head = 75,
    sheet = 51,
    name = { part = { 0, 43, 32, 4 }, top = 40, x = 24, y = 48, plain = { 8, 48, 240, 16, 24, 0, 17 } },
    icon = { x = 8, y = 64 },
    text = { part = { 0, 47, 32, 6 }, top = 136, x = 16, y = 144, plain = { 16, 144, 224, 32, 20, 0, 11 } },
    shown = { x = 32, by = 38, y = 128, anim = 5 }, -- the Digimon that stand for it
  },
  -- The Digivolution Tree (0x02109100 to 0x0210A000); percent: beside the middle of the lower screen, in each row. Steps
  -- in the dark until the tune and until it gets light, after a list, the gallery and the way to another tree
  tree = {
    opens = { 20, 24 },
    returns = { 22, 26 },
    warps = { 10, 12, dark = 3 },
    name = { right = 240, y = 16, font = 3 },
    percent = { font = 1, x = { [0] = 26, 26, 26, 24, 16, 16 }, y = { [0] = 32, 32, 24, 20, 20, 16 } },
    look = { sprite = 39, x = 256, y = 168, w = 104 },
    warp = { sprite = 40, x = 256, y = 168, w = 104 },
  },
  -- A tree with its plate (0x02106F00 to 0x02108760)
  set = {
    band = { sheet = 51, part = { 0, 53, 32, 6 }, x = 0, y = -8 },
    tree = { x = 24, y = 0, icon = { 8, 16 } },
    plate = { right = 240, y = 16 },
    box = { sprite = 192, y = 192, open = 144, shut = 232, all = 3, free = 2, held = 0 }, -- and its movements
    handle = { x = 3, y = -63, w = 21, h = 60 }, -- beside where the box stands
    inside = { x = 24, y = -107 },
    plates = { open = 216, shut = 304, y = 136 }, -- where the plate is, in the open box and in the shut one
    touch = { sprite = 193, anim = 1, x = 128, y = 96 },
    done = {
      sheet = 17,
      species = { part = { 0, 52, 32, 10 }, text = 76, sound = 255, arrow = 120 },
      thing = { part = { 0, 46, 32, 6 }, text = 78, sound = 127, arrow = 88 },
      x = 8,
      y = 72,
      top = 64,
      stands = { x = 128, y = 136, anim = 0 },
      quiet = 31 / 127, -- so loud is the music meanwhile
      arrow = { sprite = 16, x = 232 },
    },
    burst = 60, -- when a plate is complete
  },
  score = { x = 120, w = 8, digits = 3, points = 19, after = 146 }, -- three cells for the number, then "Points"
  look = {
    ground = 58,
    sheet = 59,
    part = { 0, 17, 30, 20 },
    x = 8,
    y = 32,
    behind = 98,
    plate = { x = 16, y = 16 },
    opens = { hold = 14, light = 4 }, -- steps in the dark, then until it is light
    shuts = { late = 18, dark = 4, hold = 11 },
    back = { sprite = 1807, x = 8, y = 168, w = 64 },
  },
  -- The small menus, by how many rows they have besides their title
  choice = {
    sheet = 53,
    x = 32,
    h = 16,
    fill = { x = 40, w = 176 },
    boxes = {
      [3] = { part = { 0, 8, 24, 10 }, y = 64, first = 72 },
      [5] = { part = { 0, 30, 24, 14 }, y = 48, first = 56 },
    },
    manual = 52,
    auto = 53,
    close = 17,
  },
  sounds = {
    move = 0,
    yes = 1,
    no = 2,
    refused = 3,
    box = 4,
    slide = 8,
    begin = 9,
    lands = 235,
    complete = 236,
    shines = 237,
    runs = 238,
    loads = 248,
    loaded = 6,
    take = 252,
    warp = 239,
    wrong = 253,
    place = 254,
  },
}
