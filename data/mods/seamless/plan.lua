-- Which places tools/seamless.lua joins to one world, for each game. Everything else is found in the ROM: where the
-- places lie beside each other, where one picture ends and the next begins, and what fills the gaps.
--   places   numbers of the places; those that an exit leads to from another one of the list are joined
--   at       only where the tool can't see how two places lie: { [place] = { x, y } }, px from the first place
--   arrows   sprites of the arrows at the exits, which are left out where places are joined
--   light    only where the light of the exits has a colour that is elsewhere in the pictures, too: that colour
--   whole    only for buildings and the like: { place, x, y, w, h } in cells stays as it is in the picture
--   runs     only for what the picture cuts off and nothing in it ends, like a river: a strip that goes on as it is, 2 cells
--            across for 1 down. { place, x, y (its upper left cell), w, h (cells, h at each column), to = 1: right and down,
--            -1: left and up, times }
--   turns    how often a part is made anew, 1000 if nothing is said
--   seed     the start of the random numbers; another one gives another landscape around the ways
return {
  dwds = {
    { id = "data_forest", places = { 14, 15, 16, 17, 18 }, arrows = { 459 }, seed = 53 },
    {
      id = "packet_swamp",
      seed = 23,
      turns = 700,
      places = { 55, 56, 57, 58, 62, 61 },
      arrows = { 459 },
      whole = { { place = 62, x = 65, y = 4, w = 31, h = 26 } }, -- the house
    },
    { id = "packet_swamp_deep", seed = 53, turns = 700, places = { 59, 60 }, arrows = { 459 } },
    {
      id = "hard_mountains",
      seed = 53,
      turns = 700,
      places = { 91, 92, 93, 94, 95, 96, 97 },
      arrows = { 459 },
      light = { 0xFFFFFF },
      -- two rings that do not close in the originals: the ways 91 - 92 and 95 - 97 get 48 and 32 px longer
      at = { [92] = { -400, 168 }, [94] = { -64, 336 }, [95] = { -240, 568 }, [97] = { -112, 888 } },
    },
  },
  dawn = {
    {
      id = "chip_forest",
      places = { 70, 71, 72, 73 },
      arrows = {},
      seed = 7,
      runs = {
        { place = 72, x = 60, y = 28, w = 4, h = 9, to = 1, times = 13 }, -- the river
        { place = 72, x = 3, y = 3, w = 4, h = 8, to = -1, times = 11 },
        { place = 73, x = 89, y = 10, w = 4, h = 7, to = 1, times = 12 }, -- the cliffs in the south
        { place = 73, x = 83, y = 26, w = 4, h = 7, to = 1, times = 14 },
      },
    },
  },
}
