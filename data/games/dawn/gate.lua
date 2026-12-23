-- The map with the areas of Digimon World Dawn (state 0x020CA154, table of the areas arm9.areas): sprites and their animations, see src/ui/worldmap.lua.
-- Its other parts are in menu.lua (map.*).
return {
  panel = "wmap", w = 64, h = 24,                          -- the map in tiles, wider than the screen
  home = 0,                                                -- the area one starts from: the city (0x020CC8C4)
  area = { sprite = 441 },                                 -- the blinking point
  cursor = { sprite = 443, way = 0, there = 1 },           -- on its way, on an area
  arrows = { sprite = 440, left = 1, right = 3 },          -- there is more of the map
  quest = { sprite = 236, anim = 1 },                      -- where the quest leads to
  marks = { [5] = { 442, 0 }, [20] = { 442, 1 } },         -- glowing swirls, once their area is open (0x020CA918)
  lines = { sprite = 447, anim = 0, share = 5 / 16 },      -- a bar of light lines that wanders down the screen, 35 % of it (0x0202E268)
  new = { sprite = 400, x = 48, y = 48 },                  -- "NEW!!" on the picture of an area
  species = { sprite = 147, count = 8, none = 8 },         -- signs of the species living there
  tune = 35, sounds = { move = 0, ok = 1, back = 3 },
}
