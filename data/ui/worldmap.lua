-- The map with the areas of Digimon World Dawn and Dusk, see src/ui/worldmap.lua. Sizes in px of its picture, those of
-- the band in px of the view.
return {
  need = { w = 200, h = 176 }, -- at least so much of the map is shown; the sky above it may be cut
  band = 46,
  name = 21, -- the band below the map with name and species: how high it is at least, its first row
  margin = 12,
  icon = 17, -- of the words in it; from one sign of a species to the next, in px of the picture
  glide = 10,
  camera = 0.12, -- sixtieths of a second the cursor takes to an area; how fast the map follows
  reach = 14, -- a finger this near an area means it
  card = { gap = 6, clear = 36, x = 3, y = 3 },
  -- the frame in a corner, and where the picture of the area begins in it, how far the chosen area stays away; the
  -- arrows at the sides stand this far from the edge
  arrow = 12,
  boss = { x = -20, y = 5, w = 40, h = 11 }, -- the banner of one, from the place of the area
  colours = { name = { 1, 0.93, 0.35 }, words = { 1, 1, 1 } },
}
