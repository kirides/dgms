-- The map of the areas (src/ui/worldmap.lua): every area is reached by keys, the chosen one stands beside the card in
-- every shape of window, touch, going back. luajit tests/test_worldmap.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local View = require("src.core.view")
local U, C = require("data.ui.worldmap"), require("data.ui.skin")
View.density = function() return View.scale end
local W, H = 512, 192
local clear = string.char(0, 0, 0, 0)
require("src.app").content = {
  game = { maps = { gates = { screen = { panel = "map", w = W / 8, h = H / 8, home = 1, sounds = {} } } } },
  battleParts = { panel = function() return { w = W, h = H, rgba = clear:rep(W * H) } end },
  menuPart = function(name) return name == "map.card" and { w = 103, h = 74, rgba = clear:rep(103 * 74) } or nil end,
}
local Map = require("src.ui.worldmap")

local places = {
  { 30, 50 },
  { 260, 60 },
  { 276, 60 },
  { 200, 90 },
  { 60, 150 },
  { 400, 150 },
  { 300, 170 },
  { 480, 50 },
  { 490, 160 },
}
local areas = {}
for k, p in ipairs(places) do
  areas[k] = { k = k - 1, name = "Area " .. k, x = p[1], y = p[2] }
end
assert(
  Map.fits(areas) and not Map.fits({}) and not Map.fits({ { k = 0, name = "A" } }),
  "a list without places has no map"
)
local function open() return Map.new(areas) end

local m = open()
assert(m.cursor == 2, "it starts at home")
local seen, todo, n = { [2] = true }, { 2 }, 1
while #todo > 0 do
  local i = table.remove(todo)
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    m.cursor = i
    local j = m:towards(d[1], d[2])
    if j and not seen[j] then
      seen[j] = true
      todo[#todo + 1] = j
      n = n + 1
    end
  end
end
assert(n == #areas, "all areas can be reached")
m = open()
for _ = 1, #areas do
  m:pressed("tab_next")
end
assert(m.cursor == 2, "tab goes round")
m:pressed("right")
assert(m.cursor == 3 and m.x == 260, "on its way")
for _ = 1, U.glide do
  m:tick()
end
assert(m.x == 276 and m.left == 0 and m:pressed("primary") == 2)
assert(open():pressed("secondary") == #areas, "back is behind the last one")

for _, size in ipairs({ { 1280, 720 }, { 640, 480 }, { 720, 720 }, { 1255, 906 }, { 2400, 1080 }, { 1920, 1080 } }) do
  View.w, View.h = View.usualSize(size[1], size[2])
  View.scale = math.min(size[1] / View.w, size[2] / View.h)
  m = open()
  local z, w, h, top, left = m:layout()
  assert(math.abs(z * View.scale - math.floor(z * View.scale + 0.5)) < 0.02, "whole px")
  assert(h * z + U.band + C.footer <= View.h + 0.01 and top <= 16, "room for the band")
  for i, a in ipairs(areas) do
    m = open()
    m.cursor = i
    local camera, right = m:aim(w)
    assert(camera >= 0 and camera <= W - w, "inside of the map")
    local x, cx, _, cw = a.x - camera, m:card(z, w, left)
    if right then
      assert(x + 20 <= (cx - left) / z, "the card does not cover the area")
    else
      assert(x - 20 >= (cx - left + cw) / z, "nor on the left")
    end
    m.camera = camera
    assert(m:pointer(left + x * z, (a.y - top) * z) == i - 1, "a tap on the chosen area enters")
    m = open()
    m.cursor = i
    m.camera = camera
    assert(m:pointer(cx + 5, 12 * z) == i - 1, "so does one on its picture")
    m = open()
    m.cursor = i == 1 and 2 or 1
    m.camera = camera
    if ({ m:aim(w) })[2] == right then
      m:pointer(left + x * z, (a.y - top) * z)
      assert(m.cursor == i, "a tap on another one goes there")
    end
  end
  assert(open():pointer(5, View.h - 5) == #areas, "the sign goes back")
end

-- The map has a tune of its own; staying brings the one of the place back, a journey leaves that to the next place
local Sound = require("src.sound")
local tune
Sound.music, Sound.playing = function(n) tune = n end, function() return tune end
require("src.app").content.game.maps.gates.screen.tune = 35
tune = 7
m = open()
assert(tune == 35)
m:pressed("secondary")
assert(tune == 7, "the old tune goes on")
m = open()
m:pressed("primary")
assert(tune == 35 and not Sound.own)
print("world map tests passed")
