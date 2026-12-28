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
  game = { maps = { gates = { screen = { panel = "map", w = W / 8, h = H / 8, home = 1, cities = 2, sounds = {} } } } },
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

local Input = require("src.core.input")
local held = { 0, 0 }
Input.move = function() return held[1], held[2] end
local function run(m, n, x, y)
  held = { x or 0, y or 0 }
  for _ = 1, n do
    m:tick()
  end
  held = { 0, 0 }
end

-- The numbers were seen in the original (melonDS): 2 px in a sixtieth, on an area below 10 px away, home by halves
local m = open()
assert(m.cursor == 2 and m.home == 2, "it starts at home")
run(m, 4, -1)
assert(m.x == 252 and m.cursor == 2 and m.lit[1] == 260, "still on the area")
run(m, 1, -1)
assert(m.x == 250 and m.cursor == nil and m.lit == nil, "10 px away it is not")
assert(m:pressed("primary") == nil and m.question == nil, "nothing to choose there")
run(m, 1, 0.9)
assert(m.x == 260 and m.cursor == 2, "it jumps on the area")
run(m, 300, -1, 1)
assert(m.x == 8 and m.y == 184, "the edge of the map")
m:pressed("secondary")
m:tick()
assert(m.x == 134 and m.y == 122, "half of the way home")
run(m, 3, 1)
run(m, 9)
assert(m.cursor == 2 and m.x == 260 and m.target == nil, "at home")
assert(m:pressed("secondary") == nil and m.target == nil, "where one leaves by choosing it")

-- The question: "No" is chosen at first
assert(m:pressed("primary") == nil and m.question.cursor == 2)
run(m, 9, 1)
assert(m.x == 260, "nothing moves meanwhile")
assert(m:pressed("primary") == nil and m.question == nil)
m:pressed("primary")
assert(m:pressed("left", true) == nil and m.question.cursor == 2 and m:pressed("left") == nil)
assert(m:pressed("primary") == 1 and m.question == nil, "the area, counted from 0")
m = open()
m:pressed("primary")
assert(m:pressed("secondary") == nil and m.question == nil and m.cursor == 2)
-- without the city one can only leave
m = Map.new({ areas[1] })
assert(m.cursor == 1 and m:pressed("secondary") == 1, "back is behind the last one")
assert(m.range[1] == 8 and m.range[2] == 376, "no further than the screen of the original goes")

for _, size in ipairs({ { 1280, 720 }, { 640, 480 }, { 720, 720 }, { 1255, 906 }, { 2400, 1080 }, { 1920, 1080 } }) do
  View.w, View.h = View.usualSize(size[1], size[2])
  View.scale = math.min(size[1] / View.w, size[2] / View.h)
  m = open()
  local z, w, h, top, left = m:layout()
  assert(math.abs(z * View.scale - math.floor(z * View.scale + 0.5)) < 0.02, "whole px")
  assert(h * z + U.band + C.footer <= View.h + 0.01 and top <= 16, "room for the band")
  for i, a in ipairs(areas) do
    m = open()
    m:put(i)
    local camera, right = m:aim(w)
    assert(camera >= 0 and camera <= W - w, "inside of the map")
    local x, cx, _, cw = a.x - camera, m:card(z, w, left)
    if right then
      assert(x + 20 <= (cx - left) / z, "the card does not cover the area")
    else
      assert(x - 20 >= (cx - left + cw) / z, "nor on the left")
    end
    m.camera = camera
    assert(m:pointer(left + x * z, (a.y - top) * z) == nil and m.question, "a tap on the chosen area enters")
    m = open()
    m:put(i)
    m.camera = camera
    assert(m:pointer(cx + 5, 12 * z) == nil and m.question, "so does one on its picture")
    m = open()
    m:put(i == 1 and 2 or 1)
    m.camera = camera
    if ({ m:aim(w) })[2] == right then
      m:pointer(left + x * z, (a.y - top) * z)
      run(m, 12)
      assert(m.cursor == i, "a tap on another one goes there")
    end
  end
  m = open()
  m:put(1)
  assert(m:pointer(5, View.h - 5) == nil and m.target.home, "the sign goes back")
  m = open()
  assert(m:pointer(5, View.h - 5) == nil and m.question, "from the city out of the map")
end

-- The map has a tune of its own; staying brings the one of the place back, a journey leaves that to the next place
local Sound = require("src.sound")
local tune
Sound.music, Sound.playing = function(n) tune = n end, function() return tune end
require("src.app").content.game.maps.gates.screen.tune = 35
tune = 7
m = Map.new({ areas[1] })
assert(tune == 35)
m:pressed("secondary")
assert(tune == 7, "the old tune goes on")
m = open()
m:pressed("primary")
m:pressed("left")
m:pressed("primary")
assert(tune == 35 and not Sound.own)
print("world map tests passed")
