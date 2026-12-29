-- Which places tools/seamless.lua joins to one world, for each game. Everything else is found in the ROM: where the
-- places lie beside each other, where one picture ends and the next begins, and what fills the gaps.
--   places   numbers of the places; those that an exit leads to from another one of the list are joined
--   at       only where the tool can't see how two places lie: { [place] = { x, y } }, px from the first place
--   arrows   sprites of the arrows at the exits, which are left out where places are joined
--   light    only where the light of the exits has colours that are elsewhere, too: these colours. false: no light
--   over     true: what lies behind the light of an exit can be seen when it is like other ground, for bridges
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
    {
      id = "lava_river",
      seed = 7,
      turns = 700,
      places = { 127, 128, 129, 130, 131, 132, 133, 134, 135, 136, 137, 138 },
      arrows = { 459 },
      -- a ring that does not close: the ways 128 - 129, 128 - 135 and 134 - 135 get longer
      at = {
        [128] = { 320, 240 },
        [129] = { 832, 80 },
        [130] = { 1280, 224 },
        [131] = { 1712, 360 },
        [132] = { 1440, 560 },
        [133] = { 1264, 808 },
        [134] = { 672, 784 },
        [135] = { 0, 576 },
        [136] = { 1552, -56 },
      },
    },
    {
      id = "ancient_canyon",
      seed = 23,
      turns = 700,
      places = { 72, 73, 74, 75, 76, 77, 78, 79, 80 },
      arrows = { 459 },
      light = { 0xF7DEAD },
      at = { [74] = { -128, 592 } },
    },
    {
      id = "sky_palace",
      seed = 7,
      turns = 700,
      places = { 106, 107, 108, 109, 110, 111, 112, 113, 114 },
      arrows = { 459 },
      light = false,
      over = true, -- the covered bridges
    },
    {
      id = "sheer_valley",
      seed = 23,
      turns = 700,
      places = { 39, 40, 41, 42, 43, 44, 45 },
      arrows = { 459 },
      -- a ring that does not close: the way 43 - 44 gets longer
      at = { [42] = { 2064, 8 }, [43] = { 2768, -200 }, [44] = { 1968, -456 }, [45] = { 1344, -320 } },
      light = { 0xFFFFB5 },
      over = true,
    },
    {
      id = "undersea_drive",
      seed = 23,
      turns = 700,
      places = { 99, 100, 101, 102 },
      arrows = { 459 },
      light = { 0xCEFFFF },
      at = { [102] = { 384, -320 } },
    },
    {
      id = "undersea_drive_deep",
      seed = 7,
      turns = 700,
      places = { 103, 104, 105 },
      arrows = { 459 },
      light = { 0xCEFFFF },
    },
    {
      id = "destroyed_belt_1",
      seed = 23,
      turns = 700,
      places = { 153, 154, 155, 156 },
      arrows = { 459 },
      light = { 0xDEFFC5 },
    },
    {
      id = "destroyed_belt_2",
      seed = 7,
      turns = 700,
      places = { 157, 158, 159, 160 },
      arrows = { 459 },
      at = { [158] = { -336, 168 } },
    },
    {
      id = "destroyed_belt_3",
      seed = 23,
      turns = 300,
      places = { 161, 162, 163, 164 },
      arrows = { 459 },
      light = { 0xFFF7D6 },
      whole = { -- the big tree
        { place = 164, x = 37, y = 0, w = 6, h = 9 },
        { place = 164, x = 36, y = 1, w = 8, h = 6 },
      },
    },
    {
      id = "mangrove_woods",
      seed = 7,
      turns = 700,
      places = { 63, 64, 65, 66, 67, 68, 69, 70, 71 },
      arrows = { 459 },
      light = { 0xFFFFE6 },
      -- rings that do not close: some ways get longer
      at = {
        [64] = { -272, 248 },
        [65] = { -336, 504 },
        [66] = { 240, 432 },
        [67] = { -80, 704 },
        [68] = { 208, 880 },
        [69] = { 16, 1120 },
        [70] = { -536, 992 },
        [71] = { -840, 760 },
      },
    },
    {
      id = "tropical_isles",
      seed = 23,
      turns = 700,
      places = { 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126 },
      arrows = { 459 },
      light = { 0xFFFFD6 },
      over = true,
      -- rings that do not close: some bridges get longer
      at = {
        [116] = { 624, -200 },
        [117] = { 1152, -400 },
        [118] = { 1776, -200 },
        [119] = { 2336, -48 },
        [120] = { 1856, 288 },
        [121] = { 1344, 80 },
        [122] = { 2560, 448 },
        [123] = { 1360, 568 },
        [124] = { 1904, 776 },
        [125] = { 3184, 536 },
        [126] = { 3720, 312 },
      },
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
