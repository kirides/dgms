-- The speech balloon in the theme "Time Stranger": a dark slab with a thin edge, the portrait in an orange ring. What
-- each value means: data/ui/balloon.lua.
local base = require("data.ui.balloon")
local dark, line, slab, orange = { 0.03, 0.035, 0.05 }, { 0.62, 0.66, 0.72 }, { 0.07, 0.08, 0.105 }, { 1, 0.5, 0.08 }
return {
  letters = { { 1, 1, 1 }, { 0.3, 0.33, 0.4 } },
  ink = { 1, 1, 1 },
  name = { 1, 0.8, 0.3 },
  keep = base.keep,
  segments = 6,
  room = base.room,
  marks = {
    { 9, 12, letters = { { 1, 0.62, 0.55 }, { 0.42, 0.16, 0.12 } }, sharp = { 1, 0.62, 0.55 } },
    { 14, 15, letters = { { 0.35, 0.95, 0.78 }, { 0.06, 0.32, 0.26 } }, sharp = { 0.35, 0.95, 0.78 } },
    { 8, 4, letters = { { 1, 0.8, 0.3 }, { 0.4, 0.26, 0.04 } }, sharp = { 1, 0.8, 0.3 } },
  },
  body = {
    x = 7,
    y = 8,
    w = 170,
    h = 50,
    corner = 1.5,
    layers = {
      { inset = 0, colour = dark },
      { inset = 0.7, colour = line },
      { inset = 1.4, colour = slab },
      { inset = 2.4, top = 26, colour = { 0.05, 0.058, 0.08 }, body = true },
    },
  },
  tail = { middle = 8, half = 5, flare = 0, curve = 0, length = 13, steps = 12 },
  plate = {
    x = 10,
    y = 0,
    w = 86,
    h = 15,
    corner = 1.5,
    round = 2,
    layers = {
      { inset = 0, colour = dark },
      { inset = 0.7, colour = { 1, 0.72, 0.12 } },
      { inset = 0.7, top = 2, colour = { 0.14, 0.15, 0.18 } },
    },
  },
  ring = {
    x = 24,
    y = 32,
    r = 15.4,
    w = 1.6,
    colour = orange,
    above = { 0.12, 0.2, 0.21 },
    below = { 0.08, 0.14, 0.15 },
    level = 0.05,
    front = 0.45,
  },
  next = {
    w = 9,
    side = 0.6,
    h = 7,
    rise = 2,
    beat = 16,
    layers = { { inset = 0, colour = dark }, { inset = 0.9, colour = { 1, 0.72, 0.12 } } },
  },
}
