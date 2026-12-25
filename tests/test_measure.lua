-- Widths of texts that are kept (src/core/measure.lua):  luajit tests/test_measure.lua
package.path = "./?.lua;" .. package.path
local asked = 0
local Font = {}
Font.__index = Font
function Font:getWidth(text)
  asked = asked + 1
  return self.wide * #text
end
function Font:getHeight()
  asked = asked + 1
  return self.high
end
function Font:getWrap(text, w)
  asked = asked + 1
  local out = {}
  for i = 1, #text, w do
    out[#out + 1] = text:sub(i, i + w - 1)
  end
  return w * self.wide, out
end
function Font:setFallbacks(other) self.wide = other.wide end
local a, b = setmetatable({ wide = 6, high = 12 }, Font), setmetatable({ wide = 9, high = 20 }, Font)
local Measure = require("src.core.measure")
Measure.MOST = 50
Measure.install(a)
Measure.install(b) -- once is enough
for _ = 1, 3 do
  assert(a:getWidth("four") == 24 and b:getWidth("four") == 36 and a:getHeight() == 12 and b:getHeight() == 20)
end
assert(asked == 4, "each is asked once")
for _ = 1, 3 do
  local w, lines = a:getWrap("abcdef", 4)
  assert(w == 24 and #lines == 2 and lines[2] == "ef")
  w, lines = a:getWrap("abcdef", 3)
  assert(w == 18 and #lines == 2 and lines[2] == "def")
end
assert(asked == 6, "each width once")
a:setFallbacks({ wide = 7 })
assert(a:getWrap("abcdef", 4) == 28, "broken anew")
for i = 1, 700 do
  assert(#select(2, b:getWrap("x" .. i, 1)) == #("x" .. i))
end
assert(a:getWidth("four") == 28 and b:getWidth("four") == 36, "other letters, other widths")
for i = 1, 500 do
  assert(a:getWidth(("x"):rep(i)) == 7 * i)
end
assert(not pcall(a.getWidth, a, nil), "an error stays one")
print("measure ok")
