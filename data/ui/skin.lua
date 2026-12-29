-- Colours and sizes of the menus, after those of the original: dark blue with fine lines, green and blue cards, golden
-- titles. The cards are darker than there, since thin modern letters need more contrast than the fat ones of the DS;
-- tests/test_contrast.lua watches over it.
return {
  ground = { 0.094, 0.125, 0.4 },
  line = { 0.065, 0.085, 0.31 },
  light = { 0, 0.68, 0.9 },
  lineEvery = 4,
  lights = { 53, 97, 151, 188, 243, 301 },
  drift = 4, -- rows of the bright lines, and how many px they move in a second
  header = 44,
  footer = 26,
  margin = 10,
  backAt = 2,
  placeDown = 0,
  placeAt = 8, -- where the 14 px of the words at the bottom begin on the plates of the ROM
  bar = { 0.2, 0.94, 0.36 },
  plate = { 0, 0.29, 0.31 },
  rim = { 0.6, 0.8, 0.95 },
  orb = { { 0.72, 0.09, 0.05 }, { 1, 0.3, 0.16 }, { 1, 0.75, 0.6 } },
  cards = {
    blue = {
      fill = { 0.09, 0.29, 0.7 },
      grid = { 0.11, 0.32, 0.74 },
      title = { 0.05, 0.17, 0.5 },
      edge = { 0.6, 0.83, 1 },
      dark = { 0.06, 0.13, 0.5 },
    },
    green = { fill = { 0, 0.33, 0.19 }, title = { 0, 0.22, 0.14 }, edge = { 0.36, 1, 0.6 }, dark = { 0, 0.25, 0.2 } },
    list = {
      fill = { 0, 0.26, 0.15 },
      title = { 0, 0.2, 0.12 },
      edge = { 0.2, 0.86, 0.5 },
      dark = { 0, 0.22, 0.2 },
      round = 5,
    },
    pale = {
      fill = { 0.7, 0.95, 0.56 },
      title = { 0.25, 0.78, 0.5 },
      edge = { 0.85, 1, 0.75 },
      dark = { 0.12, 0.5, 0.36 },
      round = 3,
    },
    grid = {
      fill = { 0.03, 0.2, 0.22 },
      grid = { 0.03, 0.32, 0.26 },
      title = { 0, 0.36, 0.2 },
      edge = { 0.2, 0.86, 0.5 },
      dark = { 0, 0.15, 0.2 },
    },
  },
  gold = { { 1, 0.86, 0.3 }, { 0.98, 0.6, 0.14 }, { 0.32, 0.12, 0.05 } }, -- upper half, lower half, outline
  signGold = { { 1, 0.98, 0.65 }, { 1, 0.88, 0.45 }, { 0.02, 0.12, 0.1 } },
  sign = { 0.02, 0.28, 0.26 },
  label = { { 1, 0.98, 0.35 }, { 1, 0.95, 0.25 }, { 0.2, 0.24, 0.12 } },
  bubble = { { 1, 1, 1 }, { 0.94, 0.97, 1 }, { 0.04, 0.05, 0.16 } },
  back = { { 1, 1, 1 }, { 0.82, 0.92, 1 }, { 0.02, 0.06, 0.2 } },
  row = { 1, 1, 1, 0.04 },
  chosen = { 0, 0.46, 0.27 },
  chosenEdge = { 0.45, 1, 0.65 },
  dim = { 0.62, 0.8, 0.7 },
  title = { 1, 0.93, 0.35 },
  bonus = { 1, 0.82, 0.72 },
  note = { 1, 0.93, 0.35 },
  marked = { 0.6, 0.27, 0.02 },
  hint = { 0, 0.4, 0.17 },
  bright = { 0, 0.42, 0.6 },
  pale = { 0.05, 0.32, 0.56 }, -- the bright lines of the original's background: text stands on them
  way = { 1, 0.45, 0.65 },
  branch = { 1, 0.8, 0.35 }, -- lines between forms: those it had, those it could have
  scan = { -- the bar of scan data
    full = { 1, 0.75, 0.2 },
    over = { 0.92, 0.12, 0.12 }, -- enough of it; what is beyond that
    silverAt = 500,
    -- instead of "over" from so many percent on
    silver = { { 0.97, 0.98, 1 }, { 0.55, 0.6, 0.7 }, shine = 0.6, stars = 3 },
    gold = { { 1, 0.95, 0.55 }, { 0.95, 0.62, 0.08 }, shine = 1, stars = 5 }, -- all there can be
  },
  trough = { 0.05, 0.08, 0.35 },
  mark = { 0.45, 0.8, 1 }, -- the dot of a Digimon the player had, in the DigiDex
  unknown = { 0.01, 0.07, 0.1 }, -- shadow of one that was never met
  thumb = { 0.36, 1, 0.75, 0.9 }, -- empty part of a bar; the scroll bar of a list
  rule = { 0.25, 0.7, 1 }, -- thin lines under values
  slot = { edge = { 0.1, 0.5, 0.85 }, fill = { 0.05, 0.12, 0.38 } }, -- a place of the battle
  shape = { 0.03, 0.08, 0.3 },
  form = { 0.32, 0.4, 0.62 }, -- a Digimon one does not know yet: on a card, on the page for digivolving
  key = { 0.15, 0.2, 0.32 },
  keyOn = { 0.3, 0.55, 0.95 },
  keyLine = { 0.45, 0.75, 1 },
  cross = { 0.6, 0.25, 0.3 }, -- keys to write a name; the red X
  member = { edge = { 0.1, 0.45, 0.8 }, fill = { 0.06, 0.18, 0.5 } },
  memberOn = { edge = { 0.95, 0.6, 0.12 }, fill = { 0.55, 0.3, 0.08 } }, -- one of the team beside the bag
  nameplate = { 0.6, 0.27, 0.02 },
  nameEdge = { 0.5, 0.2, 0 }, -- behind the player's name, and around the word before it
  strip = { 0.03, 0.3, 0.28, 0.9 },
  face = { 0.1, 0.2, 0.3 }, -- behind a Digimon of the team on the main page; inside its round frame
  device = { { 0.7, 1, 1 }, { 0.3, 0.9, 1 }, { 0.02, 0.2, 0.35 } },
  deviceLine = { 0.35, 0.95, 1 }, -- the sign above the main page
  reserve = { { 1, 0.85, 0.75 }, { 1, 0.6, 0.4 }, { 0.5, 0.1, 0.05 } },
  hintDot = { 0, 0.3, 0.14 },
  hp = { 0.45, 0.95, 0.72 },
  mp = { 0.68, 0.58, 1 },
  range = {
    on = { 1, 0.68, 0.1 },
    all = { 0.25, 0.6, 1 },
    off = { 0.32, 0.3, 0.22 },
    edge = { 0.86, 0.78, 0.5 },
    empty = { 0.36, 0.42, 0.52 }, -- for `off` where the boxes are small and have no edge
  },
  pages = { -- colours of the bubbles on the Digimon page
    { 0.1, 0.42, 0.78 },
    { 0.78, 0.24, 0.16 },
    { 0.08, 0.48, 0.2 },
    { 0.6, 0.42, 0 },
    { 0.72, 0.26, 0.5 },
  },
}
