-- Colours of the modern battle screen in the theme "Classic" for Digimon Story: Lost Evolution, in place of those of
-- `wheel.colours` and `pieces` in data/ui/battle.lua: blue plates with neon edges, lime for whose turn it is and orange
-- for enemies, as on the cards of its own battles.
return {
  wheel = {
    bright = { 0.55, 1, 0.97 },
    glow = { 0, 0.78, 0.85 },
    ring = { 0.08, 0.72, 0.78 },
    line = { 0.2, 0.9, 0.9 },
    dark = { 0, 0.05, 0.13 },
    shade = { 0, 0.05, 0.12, 0.6 },
    band = { 0, 0.15, 0.3, 0.88 },
    glass = { { 0, 0.3, 0.5, 0.95 }, { 0, 0.06, 0.2, 0.95 } },
    plate = { { 0.1, 0.48, 0.92 }, { 0, 0.16, 0.6 } },
    edge = { 0, 0.08, 0.32 },
    hint = { 0.72, 1, 0.97 },
    hot = { { 0.9, 1, 0.42 }, { 0.6, 0.8, 0.05 } },
    hotPlate = { { 0.5, 0.58, 0.06 }, { 0.22, 0.27, 0 } },
    hotEdge = { 0.13, 0.17, 0 },
  },
  pieces = {
    card = { { 0.03, 0.24, 0.62, 0.92 }, { 0, 0.08, 0.32, 0.95 } },
    active = { { 0.32, 0.38, 0.03, 0.95 }, { 0.12, 0.15, 0, 0.95 } },
    list = { { 0, 0.17, 0.4, 0.95 }, { 0, 0.06, 0.2, 0.97 } },
    row = { { 0.42, 0.5, 0.04, 0.95 }, { 0.42, 0.5, 0.04, 0.15 } },
    tile = { { 0.08, 0.42, 0.88, 0.95 }, { 0, 0.12, 0.45, 0.95 } },
    foe = {
      edge = { 1, 0.72, 0.36 },
      glow = { 0.95, 0.45, 0.05 },
      plate = { { 0.62, 0.32, 0.08, 0.95 }, { 0.26, 0.11, 0.01, 0.95 } },
    },
    hp = { 0.3, 0.95, 0.62 },
    sp = { 0.56, 0.46, 1 },
    enemy = { 0.3, 0.95, 0.62 },
  },
}
