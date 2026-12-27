-- The map with the areas of Digimon World Dawn and Dusk, see src/ui/worldmap.lua. Sizes in px of its picture, those of
-- the band in px of the view.
return {
  need = { w = 200, h = 176 }, -- at least so much of the map is shown; the sky above it may be cut
  band = 46,
  name = 21, -- the band below the map with name and species: how high it is at least, its first row
  margin = 12,
  icon = 17, -- of the words in it; from one sign of a species to the next, in px of the picture
  -- the cursor, all from the original: px in a sixtieth of a second, how near it stays on an area, how far the open areas
  -- lie from the edge of the screen at least, how far it stays away from that edge itself; width of a screen
  speed = 2,
  snap = 10,
  edge = 32,
  rim = 8,
  screen = 256,
  tilt = 0.38, -- of a stick, from which on it counts as a direction
  camera = 0.12, -- how fast the map follows
  reach = 14, -- a finger this near an area means it
  card = { gap = 6, clear = 36, x = 3, y = 3 },
  -- the frame in a corner, and where the picture of the area begins in it, how far the chosen area stays away; the
  -- arrows at the sides stand this far from the edge
  arrow = 12,
  boss = { x = -20, y = 5, w = 40, h = 11 }, -- the banner of one, from the place of the area
  colours = { name = { 1, 0.93, 0.35 }, words = { 1, 1, 1 } },
}
