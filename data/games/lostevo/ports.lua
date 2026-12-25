-- The world map of the DigiPorts of Lost Evolution (module at 0x020B8FB4, seen in melonDS): where its tables are (read by
-- src/rom/leports.lua), its sprites and their animations, see src/ui/portmap.lua.
return {
  count = 26,
  split = 12, -- so many ports are on the first of the two maps
  -- 6 x s16 for each port: its place in the next table, how far the map is scrolled when one looks at it, its name
  ports = 0x02123E58,
  -- 6 x s16 for each place: text about it, picture, x, y of the mark for a quest, -1, bits of the species living there
  places = 0x02123D20,
  sprites = 0x02123FB8, -- 8 x s16 for each port: sprite, order, movement, x, y ...
  texts = 1000, -- file with names and remarks
  words = { species = 52, where = 22 },
  quest = 15, -- places from this one on are on the second map
  screen = {
    maps = { { 75, 76, 77 }, { 78, 79, 80 } }, -- pictures one over the other
    w = 256,
    h = 512,
    -- the upper screen: ground, frames, name, species, remark
    ground = 83,
    board = 81,
    size = { 256, 189 },
    title = { sprite = 127, word = "World Map", at = { 128, 0 }, x = 46, y = 7, w = 164, h = 17 },
    name = { x = 8, y = 36, w = 240, h = 26 },
    living = { x = 12, y = 69, w = 128, h = 20 },
    remark = { x = 6, y = 150, w = 208, h = 36 },
    photo = { sprite = 129, x = 144, y = 68 }, -- the first of the pictures
    new = { sprite = 128, x = 216, y = 56 },
    face = { sprite = 1848, x = 218, y = 184 },
    species = {
      sprite = 55,
      { 24, 112 },
      { 44, 112 },
      { 64, 112 },
      { 84, 112 },
      { 104, 112 },
      { 34, 128 },
      { 54, 128 },
      { 74, 128 },
      { 94, 128 },
    },
    port = { sprite = 125, unknown = 0, known = 1, chosen = 2 },
    cursor = { sprite = 126, right = 0, left = 4 },
    arrows = { sprite = 124, up = 0, down = 2, x = 128, 8, 8 }, -- how far from the edge
    goal = { sprite = 123 },
    tune = 12,
  },
}
