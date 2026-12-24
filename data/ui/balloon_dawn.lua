-- The speech balloon of Digimon World Dawn and Dusk, drawn by us (src/ui/balloon.lua) after the parts of the original,
-- which are the same in both games: the bubble (mes_w), its tails and the name plate (sprite 347). What each value
-- means: data/ui/balloon.lua.
local dark, blue, bright, pale, body =
  { 0.192, 0.192, 0.192 }, { 0.16, 0.647, 0.84 }, { 0.322, 0.808, 1 }, { 0.84, 0.97, 1 }, { 0.58, 0.87, 1 }
local base = require("data.ui.balloon")
return {
  letters = { { 0.224, 0.255, 0.29 }, { 0.482, 0.612, 0.675 } },
  ink = { 0.1, 0.13, 0.17 },
  name = { 1, 1, 1 },
  keep = base.keep,
  segments = base.segments,
  room = { 0, -16, 184, 104 },
  marks = base.marks,
  -- the light at the top is a shape of its own that ends half way down; `tail`: inset of the tail where it differs
  body = {
    x = 6,
    y = 8,
    w = 172,
    h = 48,
    corner = 18,
    layers = {
      { inset = 0, colour = dark },
      { inset = 1, colour = blue },
      { inset = 1.6, top = 1, bottom = 2, colour = bright },
      { inset = 2, top = 2, bottom = 3, colour = body },
      { inset = 2.4, top = 2, bottom = 20, colour = pale, body = true },
      { inset = 3, top = 4, bottom = 20, colour = { 0.71, 0.937, 1 }, body = true },
      { inset = 3.6, top = 5, bottom = 3, colour = body, tail = 2.1 },
    },
  },
  tail = { middle = 8.5, half = 5.5, flare = 0, curve = 0, length = 20.5, steps = 28, power = 0.65 },
  plate = {
    x = 10,
    y = -1,
    w = 85,
    h = 16,
    round = 8,
    layers = {
      { inset = 0, colour = dark },
      { inset = 1, colour = { 0.71, 0.937, 1 } },
      { inset = 2, colour = { 0.1, 0.19, 0.84 } },
      { inset = 2.5, top = 3, bottom = 2, colour = { 0.1, 0.26, 0.97 } },
      { inset = 3, top = 4, bottom = 2, colour = { 0.13, 0.353, 1 } },
    },
  },
  ring = {
    x = 24,
    y = 32,
    r = 15.4,
    w = 1.2,
    colour = pale,
    above = { 0.16, 0.388, 0.482 },
    below = { 0.13, 0.45, 0.518 },
    level = -0.16,
    front = 0.45,
  },
  next = base.next,
}
