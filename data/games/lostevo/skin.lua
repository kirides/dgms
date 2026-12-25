-- Colours of the menus of Digimon Story: Lost Evolution, in place of those of data/ui/skin.lua: deep blue with lines
-- like those of a circuit, cyan signs, blue windows, teal lists. The fills are darker than in the original, so that
-- thin letters can be read on them (tests/test_contrast.lua).
return {
  ground = { 0, 0, 0.45 },
  line = { 0.05, 0.16, 0.62 },
  light = { 0.1, 0.27, 0.72 },
  bar = { 0.29, 0.84, 0.81 },
  plate = { 0, 0.36, 0.46 },
  rim = { 0.61, 0.94, 1 },
  backAt = 6,
  backWide = 74, -- its button does not grow with the view
  placeAt = 7,
  placeDown = 6,
  cards = {
    blue = {
      fill = { 0, 0.27, 0.68 },
      grid = { 0.05, 0.34, 0.76 },
      title = { 0, 0.2, 0.62 },
      edge = { 0.8, 0.95, 1 },
      dark = { 0, 0, 0.3 },
    },
    green = {
      fill = { 0, 0.36, 0.34 },
      title = { 0, 0.28, 0.25 },
      edge = { 0.45, 0.97, 0.88 },
      dark = { 0, 0.12, 0.2 },
    },
    list = {
      fill = { 0, 0.27, 0.68 },
      title = { 0, 0.2, 0.62 },
      edge = { 0.8, 0.95, 1 },
      dark = { 0, 0, 0.3 },
    },
    grid = {
      fill = { 0, 0.05, 0.45 },
      grid = { 0, 0.12, 0.6 },
      title = { 0, 0.16, 0.55 },
      edge = { 0.55, 0.78, 0.9 },
      dark = { 0, 0, 0.25 },
    },
    tray = {
      fill = { 0.03, 0.74, 0.81 },
      title = { 0, 0.27, 0.4 },
      edge = { 0.65, 0.95, 1 },
      dark = { 0, 0.12, 0.25 },
    },
    route = { -- what a digivolution takes
      fill = { 0.4, 0, 0.8 },
      grid = { 0.46, 0.1, 0.86 },
      title = { 0.42, 0, 0.62 },
      edge = { 1, 1, 1 },
      dark = { 0, 0, 0 },
    },
    pale = {
      fill = { 0.65, 0.94, 1 },
      title = { 0.48, 0.77, 1 },
      edge = { 0.9, 1, 1 },
      dark = { 0, 0.3, 0.5 },
    },
  },
  gold = { { 1, 1, 1 }, { 0.72, 0.97, 1 }, { 0, 0.3, 0.45 } },
  sign = { 0.03, 0.4, 0.42 },
  signGold = { { 1, 1, 1 }, { 0.36, 1, 0.42 }, { 0.09, 0.03, 0.42 } },
  label = { { 1, 0.96, 0.3 }, { 1, 0.9, 0.2 }, { 0.05, 0.08, 0.3 } },
  back = { { 1, 1, 1 }, { 0.75, 0.9, 1 }, { 0.05, 0.08, 0.55 } },
  chosen = { 0.3, 0.3, 0.8 },
  chosenEdge = { 1, 0.93, 0.16 },
  title = { 1, 0.94, 0.25 },
  marked = { 0.32, 0.3, 0.02 },
  hint = { 0, 0.36, 0.46 },
  hintDot = { 0, 0.28, 0.4 },
  button = { 0, 0.4, 0.21 },
  headerTall = 44,
  face = { 0, 0.32, 0.45 },
  member = { edge = { 0.55, 0.8, 1 }, fill = { 0, 0, 0.62 } },
  memberOn = { edge = { 1, 0.93, 0.16 }, fill = { 0.3, 0.3, 0.8 } },
  nameplate = { 0, 0.36, 0.46 },
  nameEdge = { 0, 0.15, 0.3 },
  strip = { 0, 0.32, 0.45, 0.95 },
  -- lists of values: the cells of the names in turn, what stands in them, the cells of the values in turn, headings
  table = {
    names = { { 0.65, 0.94, 1 }, { 1, 1, 1 } },
    ink = { 0.03, 0.16, 0.3 },
    values = { { 0, 0.38, 0.37 }, { 0.02, 0.4, 0.22 } },
    title = { 0, 0.3, 0.52 },
    head = { 0.06, 0.32, 0.62 },
    bars = { { 0, 0.27, 0.68 }, { 0.05, 0.34, 0.76 } }, -- of techniques and traits, in turn
    over = { 1, 0.94, 0.25 }, -- headings and names on them
    soft = { 0.86, 0.95, 1 }, -- longer words
  },
  branch = { 0.4, 0.95, 0.45 },
  hp = { 0.55, 1, 0.78 },
  mp = { 0.75, 0.68, 1 },
  device = { { 1, 1, 1 }, { 0.6, 0.94, 1 }, { 0.02, 0.2, 0.42 } },
  deviceLine = { 0.29, 0.84, 0.81 },
}
