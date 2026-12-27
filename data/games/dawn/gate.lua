-- The map with the areas of Digimon World Dawn (state 0x020CA154, table of the areas arm9.areas): sprites and their
-- animations, see src/ui/worldmap.lua. Its other parts are in menu.lua (map.*).
local S = require("data.games.dawn.sprites").gate
return {
  panel = "wmap",
  w = 64,
  h = 24, -- the map in tiles, wider than the screen
  home = 0, -- the area one starts from: the city (0x020CC8C4)
  cities = 2, -- to so many of the first areas one "returns" (0x020CA154)
  area = { sprite = S.area }, -- the blinking point
  cursor = { sprite = S.cursor, way = 0, there = 1 }, -- on its way, on an area
  arrows = { sprite = S.arrows, left = 1, right = 3 }, -- there is more of the map
  quest = { sprite = S.quest, anim = 1 }, -- where the quest leads to
  marks = { [5] = { S.marks, 0 }, [20] = { S.marks, 1 } }, -- glowing swirls, once their area is open (0x020CA918)
  -- a bar of light lines that wanders down the screen, 35 % of it (0x0202E268)
  lines = { sprite = S.lines, anim = 0, share = 5 / 16 },
  new = { sprite = S.new, x = 48, y = 48 }, -- "NEW!!" on the picture of an area
  species = { sprite = S.species, count = 8, none = 8 }, -- signs of the species living there
  tune = 35,
  sounds = { move = 0, ok = 1, back = 3 },
}
