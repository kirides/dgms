-- The shared picture of the labels in two colours (src/core/labels.lua): when one is painted, what happens when there is
-- no room. luajit tests/test_labels.lua
package.path = "./?.lua;" .. package.path
local canvases, drawn, set, quads = 0, {}, nil, 0
local lg = {}
for _, name in ipairs({
  "push",
  "pop",
  "origin",
  "scale",
  "setFont",
  "setColor",
  "setScissor",
  "setShader",
  "setBlendMode",
  "clear",
  "print",
}) do
  lg[name] = function() end
end
function lg.setCanvas(c) set = c end
function lg.getCanvas() return set end
function lg.transformPoint(x, y) return x, y end
lg.inverseTransformPoint = lg.transformPoint
function lg.newCanvas(w, h)
  canvases = canvases + 1
  local c = { w = w, h = h, setFilter = function() end }
  function c.release() c.gone = true end
  return c
end
function lg.newQuad(x, y, w, h, sw, sh)
  quads = quads + 1
  assert(x >= 0 and y >= 0 and x + w <= sw and y + h <= sh, "outside of the picture")
  return { x = x, y = y, w = w, h = h }
end
function lg.draw(sheet, quad)
  assert(not sheet.gone, "drawn from a picture that is gone")
  drawn[#drawn + 1] = quad
end
love = { graphics = lg }
require("src.core.late").label = lg.draw
local L = require("src.core.labels")
local wide = 60
local font = { getWidth = function() return wide end, getHeight = function() return 20 end }
local A, B, C = { 1, 1, 1 }, { 1, 0, 0 }, { 0, 0, 0 }
local function label(text, top) return L.draw(text, 3, 4, font, top or A, B, C, 15, 1, 1) end
local function picture(names, top)
  L.prepare()
  drawn = {}
  local n = 0
  for _, name in ipairs(names) do
    if label(name, top) then n = n + 1 end
  end
  assert(n == #drawn and set == nil)
  return n
end

-- Painted once it was the same in two pictures
assert(picture({ "a", "b" }) == 0 and picture({ "a", "b" }) == 0 and canvases == 0)
assert(picture({ "a", "b" }) == 2 and canvases == 1 and L.painted == 2)
assert(picture({ "a", "b" }) == 2 and L.painted == 2)
-- What fades never is
for i = 1, 30 do
  assert(picture({ "a" }, { 1, 1, 1, i / 40 }) == 0)
end
assert(L.painted == 2)

-- No two lie over each other, also after the picture was too small and got larger
local many = {}
for i = 1, 60 do
  many[i] = "label " .. i
end
for _ = 1, 3 do
  picture(many)
end
assert(picture(many) == 60, "all of them have room")
for i, p in ipairs(drawn) do
  for k = i + 1, #drawn do
    local q = drawn[k]
    assert(p.x + p.w <= q.x or q.x + q.w <= p.x or p.y + p.h <= q.y or q.y + q.h <= p.y, "two in one place")
  end
end
-- Others take the place of those not seen any more, and it does not grow for them
local size = L.size()
for round = 1, 20 do
  local others = {}
  for i = 1, 50 do
    others[i] = round .. "." .. i
  end
  for _ = 1, 3 do
    picture(others)
  end
  assert(picture(others) == 50)
end
assert(L.size() == size)

-- More than fits: the rest is drawn letter by letter, and nothing is painted again and again
local most = {}
for i = 1, 400 do
  most[i] = "much " .. i
end
for _ = 1, 4 do
  picture(most)
end
local before = L.painted
local n = picture(most)
picture(most)
assert(n > 100 and n < 400 and L.painted == before and L.size() == L.WIDE * L.MOST)

-- Goes when nobody needs it, and with a new window
for _ = 1, L.LONG + 2 do
  picture({})
end
assert(L.size() == 0)
for _ = 1, 3 do
  picture({ "a" })
end
L.clear()
assert(L.size() == 0 and picture({ "a" }) == 0 and picture({ "a" }) == 0 and picture({ "a" }) == 1)
wide = 600 -- wider than the picture
for _ = 1, 5 do
  assert(picture({ "wide" }) == 0)
end
assert(L.size() == L.WIDE * L.HIGH, "one that is too long takes no room")
print("labels ok")
