-- The DigiLab and its list of Bug Plates on both screens, as measured in the original (melonDS, 2026-12-27). Sprites and
-- pictures by their numbers; places in px of a screen, parts of pictures in tiles: { x, y, w, h }. Texts: the file `lab`
-- of data/games/lostevo/restore.lua, `menu` and `view` say which others.
return {
  title = 21,
  ground = 50,
  -- The upper screen: a box with what the chosen button is for
  about = { sheet = 51, part = { 0, 37, 32, 6 }, x = 0, y = 112, text = { x = 8, y = 120 } },
  -- The buttons in their order, three in a row; opens: what src/scenes/digilab.lua does, those without it are missing
  -- in this rebuild; text: what the box says
  buttons = {
    { sprite = 29, x = 16, y = 32, text = 0, opens = "plates" },
    { sprite = 30, x = 96, y = 32, text = 1 },
    { sprite = 31, x = 176, y = 32, text = 2, opens = "trees" },
    { sprite = 32, x = 16, y = 96, text = 3, opens = "scans" },
    { sprite = 33, x = 96, y = 96, text = 4, opens = "own" },
    { sprite = 34, x = 176, y = 96, text = 5 },
    across = 3,
    w = 64,
    h = 48,
  },
  looks = { free = 0, missing = 1, chosen = 2 }, -- movements of a button
  cursor = { sprite = 35, free = 0, sure = 2 },
  back = { sprite = 2984, x = 8, y = 168, w = 56 },
  -- "Return to the Entrance?": the box and its answers
  question = {
    sheet = 20,
    box = { 0, 0, 32, 6 },
    y = 24,
    text = { 6, y = 40, font = 4 },
    answers = { { text = 7, y = 88, words = 96 }, { text = 8, y = 128, words = 136 } },
    chosen = { 0, 12, 32, 4 },
    other = { 0, 7, 32, 4 },
  },
  list = {
    title = 22,
    head = { sheet = 51, part = { 0, 37, 32, 6 }, y = -8, text = 51, words = 8 },
    bag = { sprite = 2889, anim = 1, x = 144, y = 42 },
    rows = { sheet = 103, part = { 0, 0, 32, 17 }, y = 32, first = 64, h = 16, x = 8, w = 224, count = 6 },
    dark = { 0, 115, 255, 41, 156, 255 }, -- the rows by turns
    name = 32,
    count = { x = 144, one = 152, w = 8 }, -- how many: the sign, the place of a single digit, how wide digits are
    icon = { sprite = 55, x = 16, unknown = 36, plain = 9 }, -- that of the race (0x0210CF30)
    rank = { sprite = 2888, unknown = 7 },
    knob = { sprite = 2880, x = 235, from = 41, to = 150 },
    up = { sprite = 2883, anim = 0, x = 72, y = 56 },
    down = { sprite = 2883, anim = 1, x = 72, y = 156 },
    view = { sprite = 37, x = 256, y = 168, w = 104 },
    empty = { text = 54, x = 72, y = 96 },
    -- the plate on the upper screen
    plate = { sheet = 55, part = { 0, 17, 32, 20 }, y = 32, slow = 21 },
  },
  -- What the upper screen says of a plate, in the list and where one is looked at alone; by the number in their file
  menu = { selected = 42, x = 82, grade = 18, tree = 20 },
  view = { selected = 50, x = 80, grade = 69, tree = 70 },
  score = { x = 120, w = 8, digits = 3, points = 19, after = 146 }, -- three cells for the number, then "Points"
  look = {
    ground = 58,
    sheet = 59,
    part = { 0, 17, 30, 20 },
    x = 8,
    y = 32,
    behind = 98,
    plate = { x = 16, y = 16 },
    back = { sprite = 1807, x = 8, y = 168, w = 64 },
  },
  -- Manual or Auto
  choice = {
    sheet = 53,
    parts = { { 0, 8, 24, 3, y = 64 }, { 0, 11, 24, 2, y = 88 }, { 0, 13, 24, 2, y = 104 }, { 0, 15, 24, 3, y = 120 } },
    x = 32,
    rows = { { text = 52 }, { text = 53 }, { text = 17 } },
    first = 72,
    h = 16,
    fill = { x = 40, w = 176 },
  },
  sounds = { move = 0, yes = 1, no = 2, box = 4 },
}
