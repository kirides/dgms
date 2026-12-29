-- Field screen settings. The walking values are the original's, read from its code and measured in melonDS.
return {
  -- so many map pixels are always in view, in whole pixels of the window; a DS screen shows 256 x 192, ours has more on
  -- top
  view = { w = 288, h = 216 },
  tick = 1 / 60, -- the original runs one field step per frame, 60 a second
  speed = 2, -- map pixels per step (120 per second); a diagonal moves 2 across and 1 down
  body = { w = 6, h = 5 }, -- half the size of the box that collides, centred on the feet (12 x 10 pixels)
  raise = 0.15, -- share of the way per step when the view makes room for a balloon
  -- The view runs ahead of the one it follows, by a pixel each step he walks: so far to the sides, up and down. The same
  -- in all four games (World DS 0x021FCB90, Dawn 0x02201BA0, Lost Evolution 0x020A6344).
  ahead = { side = 30, up = 15, down = 0 },
  -- a finger moves the view (setting "Minimap: swipe"): share of the way per step, after the finger and back
  swipe = { follow = 0.5, back = 0.2 },
  screen = { w = 256, h = 192 }, -- what the DS shows: where a scene moves the view, it counts from there
  reach = { x = 8, y = 5 }, -- how far around the box of a person one can speak to them, in map pixels
  -- steps between the player and the first Digimon behind, and between the Digimon: 20 pixels in the original (melonDS)
  follow = 10,
  character = 30, -- height in map pixels of the walking Digimon (battle sprite, until field sprites are read)
  -- reflections in water (src/ui/water.lua): how strong, how much of the colour `tint` is mixed in, how much weaker
  -- with each px down; the ripple: how fast it runs, and how close its waves are
  water = {
    alpha = 0.5,
    tint = { 0.25, 0.5, 0.75 },
    mix = 0.3,
    fade = 0.012,
    speed = 3,
    wave = 0.7,
    -- measuring how high the ground lies: how far down water is looked for, a bridge's shadow below the bridge, how far
    -- to the sides, and how far from the edge one can stand, in px; settle: px a second the height changes on the way
    -- up or down
    reach = 220,
    bridge = 150,
    aside = 32,
    inland = 48,
    settle = 80,
  },
  -- scenes of the upper screen of Dawn and Dusk (src/ui/upperscene.lua): w x h px in a window `top` px from the upper
  -- edge, with `below` px of the view left for the words; steps it takes to come and to go
  -- side, clear: a picture that belongs to what somebody does below, as in the opening of World DS, keeps `side` px
  -- from the left edge, and the view moves until the player is `clear` px to the right of it
  upper = { w = 256, h = 192, top = 8, below = 90, come = 20, go = 30, side = 10, clear = 56 },
  minimap = 96, -- longest side of the minimap
  -- the farm in its place (src/ui/farmview.lua): the upper screen of the original, w x h px, about `size` px of the
  -- view wide; times in field steps, 60 a second
  farm = {
    w = 256,
    h = 192,
    size = 172,
    fade = 30,
    patience = 20, -- so many frames of a scene pass before the view makes way for it
    stay = 120,
    longest = 900, -- how long the result of a deed is shown, and a deed at most
    -- the box with the result (0x02286D18): the picture `panel` of the game, its part pic = { x, y, w, h } stands at
    -- `at`; in a higher box the row `cut` is repeated. It moves `speed` px per step for `come` steps on its way in and
    -- out (0x0202C294). x, y, w, h, round, edge, fill: the box without that picture.
    -- text: where, how wide, px from line to line, { letter, edge }; Dawn and Dusk have their own in farm.screen.result
    result = {
      panel = "w_qa01",
      pic = { 8, 0, 208, 72 },
      at = { 24, 56 },
      cut = 40,
      come = 8,
      speed = 32,
      x = 26,
      y = 66,
      w = 206,
      h = 62,
      round = 6,
      edge = { 0.086, 0.478, 0.349 },
      fill = { 0.38, 0.922, 0.635 },
      text = { x = 48, y = 72, w = 164, row = 16, colours = { { 0.067, 0.47, 0.35 }, { 0.22, 0.81, 0.47 } } },
    },
    walk = 1, -- px per step
    think = 16,
    box = { 32, 24 }, -- someone with nothing to do thinks again after so many steps, and stays that near to its place
    never = 5400, -- the longest scene
    -- words are written letter by letter, so many steps each, and then stay (measured, DS)
    read = { least = 110, letter = 8 },
    -- without a deed the original shows the farm like the picture of a camera: every second line is lighter (values
    -- measured on the screen); that goes when something happens and comes back afterwards, share per step
    live = { light = { 40 / 255, 91 / 255, 137 / 255 }, off = 2 / 35, on = 4 / 35 },
    most = 4,
  }, -- deeds that wait to be shown
}
