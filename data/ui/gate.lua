-- The travel gate: where things stand, in px of the original's picture. The group (name, picture, arrows) is centred,
-- the bar with the words runs along the lower edge. See src/ui/gate.lua.
return {
  need = { 208, 176 }, -- at least so much of its px fit into the view
  group = { x = 32, y = 13, w = 192, h = 128 }, -- its place on the screen of the original
  banner = { 33, 14, 190, 21 },
  inner = { 66, 16, 124, 16 },
  frame = { 77, 37, 102, 102 },
  picture = { 80, 40, 96, 96 },
  left = { 51, 73, 22, 31 },
  right = { 183, 73, 22, 31 },
  dots = {
    y = 146,
    step = 7,
    size = 3,
    now = { 1, 0.66, 0.2 },
    other = { 0.32, 0.38, 0.61 },
    edge = { 0.16, 0.2, 0.33 },
  },
  bar = { h = 20, below = 6, left = 32 },
  back = { w = 32, h = 33 },
  slide = { from = 160, step = 16 }, -- it comes from below, so many px each sixtieth of a second
  sharp = { name = { 0.02, 0.13, 0.27 }, words = { 1, 1, 1 }, slant = -0.2 },
  -- the banner of a boss (src/ui/bossmark.lua): its place on the picture; slant, rim and height of the letters are
  -- shares of its height
  boss = {
    at = { -7, 38, 110, 21 },
    cut = 0.35,
    edge = 0.08,
    letters = 1.05,
    back = { 0.78, 0.05, 0.1, 0.94 },
    shine = { 1, 0.45, 0.35, 0.3 },
    rim = { 1, 0.85, 0.35 },
    words = { 1, 1, 1 },
    shadow = { 0.25, 0, 0.05 },
  },
  -- drawn by us where the game has no pictures
  plain = {
    banner = { 0.13, 0.71, 1 },
    inner = { 0.45, 0.97, 1 },
    frame = { 0.23, 0.26, 0.39 },
    edge = { 0.32, 0.38, 0.61 },
    bar = { 0.32, 0.38, 0.61, 0.95 },
    arrow = { 1, 0.66, 0.2 },
    back = { 0.1, 0.16, 0.8 },
    new = { 1, 0.35, 0.05 },
    land = {
      { { 0.62, 0.86, 1 }, { 0.42, 0.74, 0.4 } },
      { { 1, 0.8, 0.55 }, { 0.8, 0.66, 0.4 } },
      { { 0.35, 0.4, 0.75 }, { 0.75, 0.88, 0.98 } },
    },
  },
}
