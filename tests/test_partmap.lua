-- The page of a DigiPort for the part of the world (src/ui/partmap.lua): keys, touch, the moment before it goes, and that
-- it fits into every shape of window. luajit tests/test_partmap.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local View, C = require("src.core.view"), require("data.ui.skin")
View.density = function() return View.scale end
local cfg = require("data.games.lostevo.ports")
require("src.app").content = { ports = { cfg = cfg }, battleParts = {} }
local Page = require("src.ui.partmap")

local areas = { { part = 0, name = "A" }, { part = 1, name = "B" }, { part = 2, name = "C" }, question = "Where?" }
assert(Page.fits(areas) and not Page.fits({}) and not Page.fits({ { k = 0, x = 1 } }))

local m = Page.new(areas)
m:pressed("left")
assert(m.cursor == 3, "goes round")
m:pressed("right")
m:pressed("right")
assert(m.cursor == 2 and m:pressed("primary") == nil and m.answer == 1)
m:pressed("right")
assert(m.cursor == 2 and not m.over, "nothing moves any more")
for _ = 1, cfg.parts.wait do
  m:tick()
end
assert(not m.over, "the chosen picture is still seen")
m:tick()
assert(m.over == 1)
m = Page.new(areas)
m:pressed("secondary")
for _ = 0, cfg.parts.leave do
  m:tick()
end
assert(m.over == 3, "back")
m = Page.new({ areas[2] })
m:pressed("right")
assert(m.cursor == 1, "the only one")

for _, s in ipairs({ { 640, 360 }, { 480, 480 }, { 360, 640 }, { 256, 384 }, { 960, 400 } }) do
  View.w, View.h, View.scale = s[1], s[2], 2
  local z, x, y = Page.layout()
  local g = cfg.parts
  assert(x >= 0 and y >= 0 and x + g.w * z <= View.w + 0.5 and y + g.h * z <= View.h - C.footer + 0.5, "it fits")
  for n = 1, 3 do
    local some = { unpack(areas, 1, n) }
    for i, at in ipairs(g.at[n]) do
      m = Page.new(some)
      local px, py = x + (at[1] + 30) * z, y + (at[2] + 20) * z
      if i > 1 then
        m:pointer(px, py)
        assert(m.cursor == i and not m.answer, "a finger chooses it")
      end
      m:pointer(px, py)
      assert(m.answer == i - 1, "and again goes there")
    end
  end
  m = Page.new(areas)
  m:pointer(5, View.h - 3)
  assert(m.answer == 3)
end
print("ok")
