-- The theme "Time Stranger", after the menus and battles of Digimon Story: Time Stranger: dark slabs of glass over the
-- darkened place one is at, white letters, amber for what matters, thin lines and small dots. Drawn by
-- src/ui/look/stranger.lua, which reads `look...` from here.
local dark, slab = { 0.03, 0.035, 0.05 }, { 0.055, 0.065, 0.09 }
local function card(fill)
  return { fill = fill or slab, grid = false, title = { 0.17, 0.18, 0.2 }, edge = { 0.5, 0.54, 0.6 }, dark = dark }
end
local white, amber = { 1, 1, 1 }, { 1, 0.72, 0.12 }
return {
  look = "stranger",
  balloon = "data.themes.stranger_balloon",
  parts = { "^map%.", "^travel", "^heart" }, -- parts of the ROM that stay: pictures rather than frames
  skin = {
    ground = { 0.17, 0.18, 0.2 },
    line = dark,
    light = { 0.5, 0.9, 1 }, -- ground: the brightest the place behind the menus gets
    bar = { 0.75, 0.78, 0.82 },
    plate = dark,
    rim = { 0.4, 0.43, 0.48 },
    cards = {
      blue = card(),
      green = card(),
      list = card(),
      grid = card({ 0.045, 0.055, 0.075 }),
      pale = { fill = { 0.82, 0.84, 0.86 }, title = { 0.6, 0.62, 0.65 }, edge = white, dark = dark },
    },
    gold = { white, white, dark },
    signGold = { white, white, dark },
    sign = slab,
    label = { { 0.66, 0.74, 0.83 }, { 0.66, 0.74, 0.83 }, dark },
    bubble = { white, white, dark },
    back = { white, white, dark },
    row = { 1, 1, 1, 0.05 },
    chosen = { 0.2, 0.21, 0.24 },
    chosenEdge = white,
    dim = { 0.6, 0.63, 0.67 },
    title = { 1, 0.93, 0.7 },
    bonus = { 0.5, 0.74, 1 },
    note = { 1, 0.8, 0.3 },
    marked = { 0.5, 0.29, 0.02 },
    hint = slab,
    bright = slab,
    pale = slab,
    way = amber,
    branch = { 0.25, 0.9, 0.75 },
    trough = { 0.16, 0.17, 0.2 },
    thumb = { 1, 1, 1, 0.9 },
    rule = { 0.36, 0.39, 0.43 },
    shape = { 0.36, 0.39, 0.44 },
    form = { 0.36, 0.39, 0.44 },
    key = { 0.14, 0.15, 0.18 },
    keyOn = { 0.62, 0.3, 0 },
    keyLine = { 0.8, 0.83, 0.88 },
    cross = { 0.3, 0.32, 0.36 },
    member = { edge = { 0.36, 0.39, 0.43 }, fill = slab },
    memberOn = { edge = white, fill = { 0.3, 0.2, 0.05 } },
    nameplate = { 0.17, 0.18, 0.2 },
    nameEdge = dark,
    slot = { edge = { 0.5, 0.54, 0.6 }, fill = dark },
    strip = { 0.03, 0.035, 0.05, 0.85 },
    face = { 0.12, 0.2, 0.21 },
    device = { white, white, dark },
    deviceLine = { 0.5, 0.54, 0.6 },
    reserve = { { 1, 0.93, 0.7 }, { 1, 0.93, 0.7 }, dark },
    hintDot = dark,
    hp = amber,
    mp = { 0.93, 0.95, 1 },
    range = {
      on = amber,
      all = { 0.25, 0.9, 0.75 },
      off = { 0.16, 0.17, 0.2 },
      edge = { 0.5, 0.54, 0.6 },
      empty = { 0.36, 0.42, 0.52 }, -- for `off` where the boxes are small and have no edge
    },
    pages = { slab, slab, slab, slab, slab },
  },
  -- Calumon's report, see data/ui/report.lua
  report = {
    strip = 38,
    ink = { 0.8, 0.84, 0.9 },
    name = white,
    good = { 0.35, 0.95, 0.78 },
    bad = { 1, 0.62, 0.55 },
    line = { 0.36, 0.39, 0.43 },
    chosen = white,
    days = { 1, 0.93, 0.7 },
    today = { white, white, dark },
    next = { amber, amber, dark },
    back = { white, white, dark },
  },
  colours = {
    white = white,
    amber = amber,
    orange = { 1, 0.45, 0.05 },
    dark = dark,
    grey = { 0.62, 0.66, 0.72 },
    line = { 0.5, 0.54, 0.6 },
    teal = { 0.25, 0.9, 0.75 },
    cream = { 1, 0.93, 0.7 },
    foe = { 0.95, 0.16, 0.26 },
    danger = { 1, 0.32, 0.2 },
    dash = { 0.55, 0.95, 1 },
  },
  -- the place behind the menus: this colour, and so much of its own light
  behind = { shade = { 0.02, 0.025, 0.04 }, light = 0.15 },
  -- the wheel of the main page and that of the battle: how far in the ring begins and ends, the disc in the middle, the
  -- lines farthest out
  wheel = {
    inner = 25,
    outer = 63,
    disc = 20,
    orbit = 78,
    letters = { 13, 12, 11, 10, 9, 8, 7, classic = { "small", "tiny" } },
  },
  cards = { width = 142, height = 38, gap = 3, lean = 5 },
  rail = { small = 21, large = 34, gap = 4, bend = 10 },
}
