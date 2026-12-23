-- Where the places of Digimon World DS show water, by the number of their picture, see src/ui/water.lua. Colours as the layers below the people have them.
local out = {}
local function places(from, to, rule) for n = from, to do out[n] = rule end end

-- high: where all ground at the water is equally high; elsewhere it is measured in the picture. shadow: what shadows on the water look like, they tell the height of bridges
-- Digi-Central: the basin is a light layer over the floor
local basin = { light = { "3a8cff", "9cefff", "5abdff" }, high = 16, alpha = 0.8, tint = { 0.45, 0.72, 0.95 } }
out[36], out[38] = basin, basin
places(49, 52, { colours = { "52bdff", "3a9ce6", "428cc5", "2973b5" }, moving = true, high = 16, alpha = 0.7 })                         -- Data Forest
places(59, 65, { colours = { "4a9484", "3a735a", "318c6b", "3a846b" }, moving = true, alpha = 0.65, tint = { 0.2, 0.45, 0.38 } })      -- Drain Tunnel
places(89, 96, { colours = { "7329c5", "299c9c", "31739c", "5a19b5", "4a1094" }, moving = true, alpha = 0.6, tint = { 0.3, 0.35, 0.7 } })      -- Packet Swamp
places(97, 105, { colours = { "73d6ff", "4ad6e6", "5ac5e6", "84ffff", "ceffff" }, moving = true, high = 0, alpha = 0.65 })                       -- Mangrove Woods
places(125, 132, { colours = { "423ace", "29197b", "3a299c" }, moving = true, alpha = 0.65, tint = { 0.3, 0.3, 0.8 } })                 -- Hard Mountains
places(140, 148, { colours = { "08ceff", "1952ff", "3a84ff" }, high = 16, alpha = 0.65 })                                                      -- Sky Palace
places(149, 160, { colours = { "0000f7", "2963ff", "000894" }, shadow = { "000894" }, moving = true, alpha = 0.65, tint = { 0.15, 0.3, 0.95 } })               -- Tropical Isles
places(196, 199, { colours = { "8400f7", "420094", "a521ff", "210063" }, shadow = { "420094" }, moving = true, alpha = 0.65, tint = { 0.5, 0.2, 0.95 } })       -- Destroyed Belt

-- Bridges and arches: their shadow on the water, or the rock they end at, tells how high they are.
local function ground(n, list)
  local rule = {}
  for k, v in pairs(out[n]) do rule[k] = v end
  rule.ground = list
  out[n] = rule
end
ground(125, { { 20, 125, 190, 200, 64 } })
ground(126, { { 225, 35, 440, 130, 64 } })
ground(150, { { 392, 0, 600, 88, 96 } })
ground(151, { { 0, 130, 160, 240, 96 } })
ground(152, { { 640, 150, 768, 230, 64 } })
ground(153, { { 40, 0, 360, 140, 64 }, { 290, 266, 540, 384, 64 } })
ground(154, { { 640, 40, 768, 150, 64 }, { 600, 210, 768, 384, 64 }, { 100, 40, 380, 384, 16 }, { 380, 195, 599, 384, 16 } })
ground(156, { { 0, 90, 140, 200, 64 }, { 440, 145, 610, 235, 80 }, { 630, 160, 768, 235, 128 }, { 20, 240, 335, 384, 80 } })
ground(158, { { 590, 0, 768, 110, 80 }, { 320, 160, 450, 215, 16 } })
ground(159, { { 0, 50, 130, 140, 128 }, { 210, 150, 390, 235, 128 }, { 450, 180, 590, 250, 128 }, { 650, 60, 768, 130, 144 } })
ground(197, { { 240, 270, 390, 350, 32 }, { 440, 85, 570, 155, 48 } })
ground(199, { { 200, 250, 310, 330, 32 }, { 390, 80, 520, 140, 80 } })
return out
