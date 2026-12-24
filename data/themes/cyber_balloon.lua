-- The speech balloon in the theme "Cyber Sleuth": dark blue glass with a cyan edge, the name on a black plate. What
-- each value means: data/ui/balloon.lua.
local base = require("data.ui.balloon")
local night, cyan, gold = { 0.01, 0.03, 0.09 }, { 0.35, 0.92, 1 }, { 1, 0.8, 0.25 }
return {
  letters = { { 1, 1, 1 }, { 0.12, 0.34, 0.6 } },
  ink = { 1, 1, 1 },
  name = { 1, 1, 1 },
  keep = base.keep,
  segments = 10,
  room = base.room,
  marks = {
    { 9, 12, letters = { { 1, 0.66, 0.72 }, { 0.45, 0.1, 0.25 } }, sharp = { 1, 0.66, 0.72 } },
    { 14, 15, letters = { { 0.5, 1, 0.7 }, { 0.05, 0.36, 0.3 } }, sharp = { 0.5, 1, 0.7 } },
    { 8, 4, letters = { { 1, 0.85, 0.35 }, { 0.4, 0.28, 0.05 } }, sharp = { 1, 0.85, 0.35 } },
  },
  body = {
    x = 7,
    y = 8,
    w = 170,
    h = 50,
    corner = 5,
    layers = {
      { inset = 0, colour = night },
      { inset = 0.8, colour = cyan },
      { inset = 2, colour = { 0.02, 0.11, 0.27 } },
      { inset = 3, bottom = 27, colour = { 0.035, 0.17, 0.38 }, body = true },
    },
  },
  tail = { middle = 8, half = 5.5, flare = 0, curve = 0, length = 15, steps = 12 },
  plate = {
    x = 10,
    y = 0,
    w = 86,
    h = 15,
    corner = 3,
    round = 3,
    layers = {
      { inset = 0, colour = gold },
      { inset = 0.9, colour = { 0.02, 0.035, 0.07 } },
      { inset = 1.5, bottom = 8, colour = { 0.07, 0.1, 0.16 } },
    },
  },
  ring = {
    x = 24,
    y = 32,
    r = 15.4,
    w = 1.7,
    colour = cyan,
    above = { 0.05, 0.36, 0.64 },
    below = { 0.03, 0.22, 0.46 },
    level = 0.05,
    front = 0.45,
  },
  next = {
    w = 9,
    side = 0.6,
    h = 7,
    rise = 2,
    beat = 16,
    layers = { { inset = 0, colour = night }, { inset = 0.9, colour = gold } },
  },
}
