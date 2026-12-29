-- The speech balloon, drawn by us after the one of Digimon World DS (src/ui/balloon.lua). Lengths in px of the
-- original; places from the corner that Balloon.place gives. Each shape is filled a few times, one inside the other:
-- `inset` px further in, on top `top` px in.
local dark = { 0.19, 0.19, 0.19 }
return {
  -- words in another colour (src/ui/marked.lua): the places in the palette of the game's letters for letter and edge
  -- (0x02051C64 of Dawn), and the colour of our own, sharp letters
  marks = { { 9, 12, sharp = { 0.78, 0, 0.2 } }, { 14, 15, sharp = { 0, 0.34, 0.24 } }, { 8, 4, sharp = { 1, 1, 1 } } },
  -- the letters: of the game (letter, edge), and our own sharp ones, which need more contrast; the name on its plate,
  -- sharp
  letters = { { 0.19, 0.443, 0.573 }, { 0.255, 0.73, 0.953 } },
  ink = { 0.02, 0.13, 0.27 },
  name = { 1, 1, 1 },
  keep = 12, -- how many finished balloons are kept: one for each place of the tail
  segments = 20, -- of a quarter of a round end
  room = { 0, -16, 184, 104 }, -- what a finished picture covers: x, y, w, h
  body = {
    x = 7,
    y = 7,
    w = 170,
    h = 56,
    round = 42, -- round: how far the round ends reach in
    layers = {
      { inset = 0, colour = dark },
      { inset = 1.1, colour = { 0.1, 0.71, 0.97 } },
      { inset = 2.3, colour = { 0.74, 0.94, 1 }, body = true },
      { inset = 2.1, top = 4.3, colour = { 0.48, 0.87, 1 } },
    },
  },
  -- the tail: half as wide as `half` where it leaves the balloon and `flare` wider in the curve that leads into it;
  -- steps: pieces it is made of
  tail = { middle = 8, half = 6.5, flare = 5, curve = 0.3, length = 19, steps = 28 },
  plate = {
    x = 10,
    y = 0,
    w = 76,
    h = 16,
    round = 8,
    layers = {
      { inset = 0, colour = dark },
      { inset = 1.1, colour = { 0.58, 0.87, 1 } },
      { inset = 2.1, colour = { 0.1, 0.19, 0.84 } },
      { inset = 2, top = 4, colour = { 0.13, 0.35, 1 } },
    },
  },
  -- behind the portrait: a disc with a lighter lower part that begins `level` below the middle, and a ring. The ring
  -- lies over the portrait from the angle `front` down, behind it above. level and front in radians. Where the ring
  -- reaches over the edge of the balloon, the dark outline goes around it, `edge` px wide, as in the original.
  ring = {
    x = 24,
    y = 32,
    r = 15.4,
    w = 1.7,
    edge = 1.1,
    colour = { 0.58, 0.87, 1 },
    above = { 0.06, 0.45, 0.61 },
    below = { 0, 0.52, 0.68 },
    level = 0.05,
    front = 0.45,
  },
  -- the arrow when a page is full: from its corner; `rise` px above its place in the original, so that it stays inside;
  -- up and down by one px every `beat` steps
  next = {
    w = 9,
    side = 4,
    h = 8,
    rise = 2,
    beat = 16,
    layers = {
      { inset = 0, colour = dark },
      { inset = 0.9, colour = { 1, 0.9, 0.24 } },
      { inset = 2.1, colour = { 1, 0.43, 0.04 } },
    },
  },
}
