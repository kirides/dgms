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
    { sprite = 30, x = 96, y = 32, text = 1, opens = "sets" },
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
    count = { x = 142, one = 152, w = 8 }, -- how many: the sign, the place of a single digit, how wide digits are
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
  -- DigiPlates that are to be set: the plate, then the tree
  sets = {
    title = 23,
    head = 74,
    selected = 48,
    x = 82,
    grade = 18,
    tree = 20,
    view = { sprite = 38, x = 256, y = 168, w = 104 },
  },
  trees = {
    title = 24,
    head = 75,
    sheet = 51,
    name = { part = { 0, 43, 32, 4 }, top = 40, x = 24, y = 48 },
    icon = { x = 8, y = 64 },
    text = { part = { 0, 47, 32, 6 }, top = 136, x = 16, y = 144 },
    shown = { x = 32, by = 38, y = 128, anim = 5 }, -- the Digimon that stand for it
  },
  -- The Digivolution Tree (0x02109100 to 0x0210A000); percent: beside the middle of the lower screen, in each row
  tree = {
    name = { right = 240, y = 16, font = 3 },
    percent = { font = 1, x = { [0] = 26, 26, 26, 24, 16, 16 }, y = { [0] = 32, 32, 24, 20, 20, 16 } },
    look = { sprite = 39, x = 256, y = 168, w = 104 },
    warp = { sprite = 40, x = 256, y = 168, w = 104 },
  },
  -- A tree with its plate (0x02106F00 to 0x02108760)
  set = {
    band = { sheet = 51, part = { 0, 53, 32, 6 }, x = 0, y = -8 },
    tree = { x = 24, y = 0, icon = { 8, 16 } },
    plate = { right = 240, y = 16 },
    box = { sprite = 192, y = 192, open = 144, shut = 232, all = 3, free = 2, held = 0 }, -- and its movements
    handle = { x = 3, y = -63, w = 21, h = 60 }, -- beside where the box stands
    inside = { x = 24, y = -107 },
    plates = { open = 216, shut = 304, y = 136 }, -- where the plate is, in the open box and in the shut one
    touch = { sprite = 193, anim = 1, x = 128, y = 96 },
    done = {
      sheet = 17,
      species = { part = { 0, 52, 32, 10 }, text = 76, sound = 255, arrow = 120 },
      thing = { part = { 0, 46, 32, 6 }, text = 78, sound = 127, arrow = 88 },
      x = 8,
      y = 72,
      top = 64,
      stands = { x = 128, y = 136, anim = 5 },
      quiet = 31 / 127, -- so loud is the music meanwhile
      arrow = { sprite = 16, x = 232 },
    },
    burst = 60, -- when a plate is complete
  },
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
  sounds = {
    move = 0,
    yes = 1,
    no = 2,
    box = 4,
    slide = 8,
    begin = 9,
    lands = 235,
    complete = 236,
    shines = 237,
    runs = 238,
    take = 252,
    warp = 239,
    wrong = 253,
    place = 254,
  },
}
