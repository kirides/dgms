-- The theme "Cyber Sleuth", after the menus and battles of Digimon Story: Cyber Sleuth and Hacker's Memory: cyberspace
-- in deep blue with circuits, cyan light, black title strips between golden lines. The menus of the original are white
-- and grey in part; here they stay dark, so that letters are easy to read. Drawn by src/ui/look/cyber.lua, which reads
-- what is not `skin` or `parts`.
local white, cyan, gold, night = { 1, 1, 1 }, { 0.35, 0.92, 1 }, { 1, 0.8, 0.25 }, { 0.01, 0.03, 0.09 }
local function card(fill, grid)
  return {
    fill = fill or { 0.035, 0.11, 0.24 },
    grid = grid or false,
    title = { 0.02, 0.035, 0.07 },
    edge = { 0.3, 0.75, 0.95 },
    dark = night,
  }
end
return {
  look = "cyber",
  balloon = "data.themes.cyber_balloon",
  parts = { "^map%.", "^travel", "^heart" }, -- parts of the ROM that stay: pictures rather than frames
  skin = {
    ground = { 0.02, 0.28, 0.5 },
    line = { 0.03, 0.2, 0.46 },
    light = cyan,
    bar = cyan,
    plate = { 0.06, 0.08, 0.12 },
    rim = { 0.5, 0.6, 0.7 },
    cards = {
      blue = card({ 0.04, 0.14, 0.32 }),
      green = card(),
      list = card({ 0.03, 0.09, 0.2 }),
      grid = card({ 0.02, 0.08, 0.18 }, { 0.03, 0.13, 0.27 }),
      pale = { fill = { 0.82, 0.92, 0.97 }, title = { 0.55, 0.8, 0.92 }, edge = white, dark = night },
    },
    gold = { white, { 0.75, 0.95, 1 }, night },
    signGold = { white, { 0.85, 0.97, 1 }, night },
    sign = { 0.04, 0.2, 0.44 },
    label = { { 0.5, 0.92, 1 }, { 0.5, 0.92, 1 }, night },
    bubble = { white, white, night },
    back = { white, { 0.85, 0.97, 1 }, night },
    row = { 0.4, 0.8, 1, 0.07 },
    chosen = { 0.02, 0.4, 0.6 },
    chosenEdge = { 0.6, 0.97, 1 },
    dim = { 0.56, 0.68, 0.78 },
    title = gold,
    bonus = { 0.6, 1, 0.65 },
    note = { 1, 0.87, 0.35 },
    marked = { 0.55, 0.32, 0 },
    hint = { 0.02, 0.05, 0.12 },
    bright = { 0.03, 0.26, 0.52 },
    pale = { 0.03, 0.22, 0.46 },
    way = { 1, 0.4, 0.75 },
    branch = gold,
    trough = { 0.01, 0.02, 0.06 },
    thumb = { 0.35, 0.92, 1, 0.95 },
    rule = { 0.2, 0.6, 0.85 },
    shape = { 0.2, 0.5, 0.78 },
    form = { 0.2, 0.5, 0.78 },
    key = { 0.03, 0.17, 0.38 },
    keyOn = { 0.56, 0.33, 0 },
    keyLine = cyan,
    cross = { 0.04, 0.3, 0.6 },
    member = { edge = { 0.2, 0.6, 0.85 }, fill = { 0.04, 0.14, 0.32 } },
    memberOn = { edge = { 0.6, 0.97, 1 }, fill = { 0.02, 0.38, 0.58 } },
    nameplate = { 0.02, 0.24, 0.5 },
    nameEdge = night,
    slot = { edge = { 0.3, 0.75, 0.95 }, fill = { 0.02, 0.07, 0.17 } },
    strip = { 0.02, 0.05, 0.12, 0.9 },
    face = { 0.04, 0.2, 0.36 },
    device = { white, { 0.75, 0.95, 1 }, night },
    deviceLine = cyan,
    reserve = { gold, gold, night },
    hintDot = night,
    hp = { 0.35, 0.95, 0.5 },
    mp = { 0.4, 0.72, 1 },
    range = {
      on = gold,
      all = { 0.3, 0.8, 1 },
      off = { 0.05, 0.12, 0.24 },
      edge = { 0.35, 0.65, 0.85 },
      empty = { 0.36, 0.42, 0.52 }, -- for `off` where the boxes are small and have no edge
    },
    pages = { { 0.03, 0.2, 0.42 }, { 0.03, 0.2, 0.42 }, { 0.03, 0.2, 0.42 }, { 0.03, 0.2, 0.42 }, { 0.03, 0.2, 0.42 } },
  },
  -- Calumon's report, see data/ui/report.lua
  report = {
    strip = 38,
    ink = { 0.78, 0.92, 1 },
    name = white,
    good = { 0.45, 1, 0.65 },
    bad = { 1, 0.62, 0.68 },
    line = { 0.2, 0.6, 0.85 },
    chosen = cyan,
    days = gold,
    today = { white, { 0.75, 0.95, 1 }, night },
    next = { gold, gold, night },
    back = { white, { 0.75, 0.95, 1 }, night },
  },
  colours = {
    white = white,
    cyan = cyan,
    gold = gold,
    night = night,
    pink = { 1, 0.35, 0.72 },
    glow = { 0.05, 0.6, 1 },
    hint = { 0.75, 0.95, 1 },
    glass = { { 0.02, 0.2, 0.42, 0.92 }, { 0.01, 0.05, 0.16, 0.94 } },
    plate = { { 0.05, 0.12, 0.5 }, { 0.04, 0.06, 0.4 } },
    hot = { { 0.02, 0.45, 0.72 }, { 0.02, 0.26, 0.56 } },
    black = { { 0.03, 0.15, 0.17, 0.96 }, { 0.01, 0.05, 0.07, 0.96 } },
    green = { 0.4, 0.95, 0.85 },
    foe = { 1, 0.3, 0.42 },
    danger = { 1, 0.4, 0.25 },
    enemy = { 1, 0.32, 0.55 },
  },
  rail = { width = 42, height = 25, rise = 9, gap = 1.5 }, -- rise: how much higher the right side of a tile is
  -- the page: upper left, upper right, lower right, lower left
  sky = { { 0.03, 0.06, 0.32 }, { 0.02, 0.32, 0.48 }, { 0.02, 0.17, 0.46 }, { 0.02, 0.04, 0.25 } },
  -- the signs of the main page, by the last word of their ids
  signs = {
    digimon = { 0.16, 0.45, 1 },
    items = { 0.12, 0.72, 0.68 },
    equip = { 0.88, 0.2, 0.3 },
    quests = { 0.35, 0.75, 0.2 },
    digifarm = { 0.85, 0.68, 0.1 },
    digidex = { 0.92, 0.45, 0.12 },
    system = { 0.6, 0.28, 0.88 },
    save = { 0.5, 0.58, 0.66 },
  },
  minimap = { near = 1.7 }, -- how much larger than the square one its picture is
  placeName = { stay = 3, fade = 0.4 }, -- seconds
  -- the travel gate: place of the chosen area in shares of the view, radius of the large disc, from the chosen one to
  -- the next and further on
  area = {
    at = { 0.2, 0.36 },
    disc = 44,
    first = 30,
    step = 25,
    sky = { { 0.97, 0.98, 0.99 }, { 0.86, 0.9, 0.93 } },
    line = { 0.1, 0.5, 0.88 },
    dot = { 0.2, 0.68, 0.96 },
    on = { 1, 0.9, 0.16 },
    ink = { 0.02, 0.1, 0.3 },
  },
}
