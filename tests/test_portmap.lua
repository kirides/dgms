-- The world map of the DigiPorts (src/ui/portmap.lua): every port is reached by keys, map and page fit into every shape
-- of window, the chosen port is seen, touch, going back. luajit tests/test_portmap.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local View = require("src.core.view")
local U, C = require("data.ui.portmap"), require("data.ui.skin")
View.density = function() return View.scale end
local cfg = require("data.games.lostevo.ports")
require("src.app").content = { ports = { cfg = cfg, words = {} }, battleParts = {} }
local Map = require("src.ui.portmap")

local places = {
  { 24, 112 },
  { 136, 152 },
  { 184, 56 },
  { 156, 116 },
  { 44, 192 },
  { 220, 168 },
  { 40, 432 },
  { 152, 440 },
  { 188, 368 },
}
local areas = { ports = {}, unknown = {} }
for k, p in ipairs(places) do
  areas[k] = { k = k - 1, name = "Port " .. k, about = "", x = p[1], y = p[2] }
end
assert(Map.fits(areas) and not Map.fits({ ports = {} }) and not Map.fits({ { k = 0, name = "A" } }))

local m = Map.new(areas)
local seen, todo, n = { true }, { 1 }, 1
while #todo > 0 do
  local i = table.remove(todo)
  for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
    m.cursor = i
    local j = m:towards(d[1], d[2])
    if j and not seen[j] then
      seen[j], todo[#todo + 1], n = true, j, n + 1
    end
  end
end
assert(n == #areas, "all ports can be reached")

m = Map.new(areas)
m:pressed("right")
assert(m.cursor ~= 1 and m.x == 24 and m.heading == "right", "on its way")
for _ = 1, U.glide do
  m:tick()
end
assert(m.x == areas[m.cursor].x and m.left == 0, "there")
m:pressed("left")
assert(m.heading == "left")
assert(m:pressed("primary") == m.cursor - 1 and m:pressed("secondary") == #areas)

for _, s in ipairs({ { 640, 360 }, { 480, 480 }, { 360, 640 }, { 256, 384 }, { 960, 400 } }) do
  View.w, View.h, View.scale = s[1], s[2], 2
  local l = m:layout()
  local p, a = l.page, l.map
  local w, h = cfg.screen.size[1] * l.z, cfg.screen.size[2] * l.z
  assert(p.x >= 0 and p.y >= 0 and p.x + w <= View.w + 0.5 and p.y + h <= View.h - C.footer + 0.5, "the page fits")
  assert(a.x >= 0 and a.x + a.w <= View.w + 0.5 and a.y + a.h <= View.h - C.footer + 0.5, "the map fits")
  assert(a.x + a.w <= p.x + 0.5 or p.y + h <= a.y + 0.5, "they do not lie on each other")
  for i, port in ipairs(areas) do
    m.cursor = i
    local top = m:aim(l)
    local y = port.y - top
    assert(y - 40 >= -0.5 or top == 0, "the pointer above the port is seen")
    assert(y >= 0 and y <= a.h / l.z, "the port is seen")
    m.camera, m.left = top, 0
    m.cursor = i % #areas + 1
    m:pointer(a.x + port.x * l.z, a.y + y * l.z)
    assert(m.cursor == i, "a finger on a port chooses it")
    assert(m:pointer(a.x + port.x * l.z, a.y + y * l.z) == i - 1, "and again goes there")
  end
  assert(m:pointer(p.x + 5, p.y + 5) == m.cursor - 1, "so does the page")
  assert(m:pointer(5, View.h - 3) == #areas, "back")
end
print("ok")
