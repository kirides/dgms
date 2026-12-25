-- The world map of the DigiPorts of Lost Evolution, see src/ui/portmap.lua. Sizes in px of its pictures.
return {
  gap = 0, -- between the map and the page about the port
  least = 120, -- so much of the map is seen at least where the page stands above it
  glide = 14, -- sixtieths of a second the pointer flies
  camera = 0.14, -- how fast the map follows
  reach = 16, -- a finger this near a port means it
  part = { w = 72, h = 56, gap = 16 }, -- the pictures of the parts of the world
  colours = { name = { 1, 0.85, 0.1 }, words = { 1, 1, 1 }, remark = { 0.25, 0.33, 0.25 } },
}
