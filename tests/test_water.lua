-- Where the picture of a place shows water: luajit tests/test_water.lua
package.path = "./?.lua;" .. package.path
love = love
  or {
    graphics = {},
    keyboard = {},
    system = { getOS = function() return "Windows" end },
    timer = {},
    window = {},
    filesystem = {},
  }
local Water, Layers = require("src.ui.water"), require("src.ui.layers")
local blue, sand, none = "\82\189\255\255", "\255\222\148\255", "\0\0\0\0"
local function see(...)
  return (Water.mask(...):gsub(".", function(c) return c == "\255" and "w" or "." end))
end
local colours = { [1] = blue, [2] = sand, [7] = blue, [8] = sand }
local low = { w = 4, h = 2, index = "\1\1\7\0\1\8\7\0", palette = { blue, sand, [7] = sand, [8] = sand } }
low.palette[9] = none
local high = { w = 2, h = 2, index = "\2\0\0\1", palette = colours }
for _, memory in ipairs(Water.memory and { true, false } or { false }) do -- both ways of reading
  Water.memory, high.blend = memory, nil
  assert(see({ low }, 4, 2, { colours = { "52bdff" } }, {}) == "ww..w...")
  assert(
    see({ low, high }, 4, 2, { colours = { "52bdff" } }, {}) == ".w..ww..",
    "what lies above hides the water, and can be water"
  )
  assert(see({ low }, 4, 2, { moving = true }, { [7] = true }) == "..w...w.", "colours that move")
  assert(see({ low }, 4, 2, { empty = true }, {}) == "...w...w", "nothing there")
  high.blend = { 0.5, 0.5 }
  assert(see({ low, high }, 4, 2, { colours = { "52bdff" } }, {}) == "ww..w...", "one looks through a light layer")
  assert(
    see({ low, high }, 4, 2, { light = { "52bdff" } }, {}) == ".....w..",
    "water that is a light layer over the floor"
  )
end
assert(
  Layers.below({}, { name = "a" })
    and not Layers.below({}, { name = "b" })
    and Layers.below({ spriteOver = true }, { name = "b" })
)
-- How high the ground lies: free, then 16 px of wall, then water; a rock at the edge does not count; a beach; a bridge
-- with its shadow
do
  local w, h, water, shadow, wall = 64, 80, {}, {}, {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local at = y * w + x
      water[at + 1] = (x < 40 and y >= 36 or x >= 40 and y >= 24) and "\255" or "\0"
      shadow[at + 1] = x >= 56 and y >= 48 and y < 56 and "\255" or "\0"
      wall[at] = x < 40 and y >= 20 or x >= 40 and y >= 20 or x < 8 and y >= 4 or x == 40 or x == 52
    end
  end
  local rise = Water.rise(w, h, function(x, y) return wall[y * w + x] end, table.concat(water), table.concat(shadow))
  assert(rise(20, 10) == 16 and rise(12, 2) == 16 and rise(4, 2) == 16, "a wall of 16 px, with a rock beside it")
  assert(rise(48, 10) == 0 and rise(60, 10) == 32, "a beach, and a bridge")
  local island = Water.rise(
    w,
    h,
    function(_, y) return y >= 12 end,
    (("\255"):rep(w * 10) .. ("\0"):rep(w * 50) .. ("\255"):rep(w * 20))
  )
  assert(island(20, 11) == 0, "at the foot of an island one wades")
  local place = { rule = { ground = { { 0, 0, 9, 9, 64 } } }, rise = rise }
  assert(
    Water.high(place, 5, 5) == 64 and Water.high(place, 20, 10) == 16 and Water.high({ rule = { high = 8 } }, 1, 1) == 8
  )
end

-- The places of the first game
for n, rule in pairs(require("data.games.dwds.water")) do
  assert(type(n) == "number" and (rule.high or 0) >= 0 and rule.alpha <= 1)
  for _, c in ipairs(rule.colours or rule.light) do
    assert(c:match("^%x%x%x%x%x%x$"), n .. ": " .. c)
  end
end
-- Without reflections nothing is made for them; turned on in a place, they come, and go again
do
  local Settings, rule = require("src.settings"), { colours = { "52bdff" }, high = 0 }
  local was = { love.graphics.newImage, love.image }
  love.graphics.newImage = function()
    return { setFilter = function() end }
  end
  love.image = { newImageData = function() return { release = function() end } end }
  local function map() return { layers = { { name = "a", w = 1, h = 1, rgba = blue } } } end
  Settings.reflections = false
  local m = Water.prepare(map(), rule)
  Water.switch(m, map)
  assert(not m.water and m.dry == rule)
  Settings.reflections = true
  Water.switch(m, map)
  assert(m.water and m.water.rule == rule and not m.dry)
  Settings.reflections = false
  Water.switch(m, map)
  assert(not m.water and m.dry == rule)
  Settings.reflections, love.graphics.newImage, love.image = true, was[1], was[2]
end
print("water tests passed")
