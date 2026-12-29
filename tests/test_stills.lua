-- Parts of the screen that seldom change are painted once and then drawn as one picture:  luajit tests/test_stills.lua
package.path = "./?.lua;" .. package.path
local width, colour, ink = 1, { 1, 1, 1, 1 }, "none"
local ox, oy, k, stack, canvases, drawn = 0, 0, 2, {}, 0, {}
local lg = {
  transformPoint = function(x, y) return ox + x * k, oy + y * k end,
  inverseTransformPoint = function(x, y) return (x - ox) / k, (y - oy) / k end,
  push = function() stack[#stack + 1] = { ox, oy, k, width, colour, ink } end,
  pop = function()
    ox, oy, k, width, colour, ink = unpack(table.remove(stack))
  end,
  reset = function()
    ox, oy, k, width, colour, ink = 0, 0, 1, 1, { 1, 1, 1, 1 }, "none"
  end,
  translate = function(x, y)
    ox, oy = ox + x * k, oy + y * k
  end,
  scale = function(s) k = k * s end,
  getLineWidth = function() return width end,
  setLineWidth = function(v) width = v end,
  getColor = function() return unpack(colour) end,
  setColor = function(...) colour = { ... } end,
  getFont = function() return ink end,
  setFont = function(f) ink = f end,
  newCanvas = function(w, h)
    canvases = canvases + 1
    return {
      getWidth = function() return w end,
      getHeight = function() return h end,
      setFilter = function() end,
      release = function() canvases = canvases - 1 end,
    }
  end,
  draw = function(_, x, y, _, s) drawn = { ox + x * k, oy + y * k, s * k } end,
}
love = { graphics = setmetatable(lg, { __index = function() return function() end end }) }
local Batch, App = { grouped = false }, { fonts = "usual" }
package.loaded["src.core.batch"], package.loaded["src.app"] = Batch, App
local S = require("src.core.stills")

local look, painted, font, at = "a", 0, nil, nil
local function key() return look end
local function paint(x, y)
  painted, font = painted + 1, App.fonts
  at = { lg.transformPoint(x, y) }
  lg.setLineWidth(width * 2)
  lg.setColor(0.1, 0.2, 0.3, 0.4)
  lg.setFont("small")
end
-- One picture of the game; whether the part was painted piece by piece in it
local function picture(x)
  S.prepare()
  local n = painted
  drawn, width, ink = {}, 1.5, "none"
  S.draw("card", key, x or 10, 20, 30, 8, paint, x or 10, 20)
  assert(width == 3 and colour[2] == 0.2 and ink == "small", "what it leaves is the same either way")
  return painted > n
end

assert(picture(), "the first time piece by piece")
App.fonts = "larger"
assert(picture(), "the same again: it is wanted from now on")
App.fonts = "usual"
local n = painted
assert(not picture() and painted == n + 1 and canvases == 1, "painted once, out of sight")
assert(font == "larger" and App.fonts == "usual", "with the letters it had")
assert(at[1] == 1 and at[2] == 1, "one px from the edge of its canvas")
assert(drawn[1] == 19 and drawn[2] == 39 and drawn[3] == 1, "px on px, where it was")
n = painted
for _ = 1, 50 do
  assert(not picture())
end
assert(painted == n and #stack == 0)

look = "b"
assert(picture(), "it looks different: at once")
assert(picture() and not picture())
assert(picture(10.25) and picture(10.25) and not picture(10.25) and at[1] == 1.5, "between two px as well")
for i = 1, 20 do
  look = "n" .. i
  assert(picture(), "what changes all the time is never kept")
end
look = "c"
assert(picture() and picture())
look = "d"
n = painted
assert(picture() and painted == n + 1, "changed since it was wanted: not painted in vain")
look = nil
assert(picture() and picture() and picture(), "nothing to keep")
look = "e"
Batch.grouped = true
assert(picture() and picture() and picture(), "not while all is noted first")
Batch.grouped = false
assert(picture() and picture() and not picture())
S.clear()
assert(canvases == 0 and picture(), "other fonts or colours")
assert(picture() and not picture() and canvases == 1)
for _ = 1, S.LONG + 2 do
  S.prepare()
end
assert(canvases == 0, "not seen for a while")

love._os, package.loaded["src.core.stills"] = "Vita", nil
S = require("src.core.stills")
assert(picture() and picture() and picture(), "not on the Vita")
print("ok")
