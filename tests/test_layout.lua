-- Helpers that place things on the screen: src/ui/layout.lua. Run: luajit tests/test_layout.lua
package.loaded["src.core.view"] = { zoom = function() return 2 end }
local L = require("src.ui.layout")
local function same(a, b)
  assert(#a == #b)
  for i, v in ipairs(a) do
    if type(v) == "table" then
      same(v, b[i])
    else
      assert(v == b[i], ("%s, not %s"):format(v, b[i]))
    end
  end
end

-- Numbers and boxes
assert(L.clamp(5, 1, 3) == 3 and L.clamp(-5, 1, 3) == 1 and L.clamp(2, 1, 3) == 2)
assert(L.clamp(5, 1, 0) == 1, "the least wins, as for the choice in an empty list")
assert(L.share(3, 4) == 0.75 and L.share(0, 0) == 0 and L.share(9, 4) == 1)
local boxes = L.row(3, 10, 20, 30, 8, 2)
same(boxes, { { 10, 20, 30, 8 }, { 42, 20, 30, 8 }, { 74, 20, 30, 8 } })
same(L.column(2, 10, 20, 30, 8, 2), { { 10, 20, 30, 8 }, { 10, 30, 30, 8 } })
same(L.inset({ 10, 20, 30, 8 }, 2), { 12, 22, 26, 4 })
assert(3 * L.split(100, 3, 5) + 2 * 5 <= 100 and 3 * (L.split(100, 3, 5) + 1) + 2 * 5 > 100)
assert(L.holds(boxes[1], 10, 20) and not L.holds(boxes[1], 41, 20) and L.holds(boxes[1], 41, 20, 1))
assert(L.find(boxes, 43, 21) == 2 and L.find(boxes, 41, 21) == nil and L.find(nil, 1, 1) == nil)

-- Text; every letter is `size` px wide
local function font(size)
  return {
    getHeight = function() return size end,
    getWidth = function(_, text) return size * select(2, text:gsub("[^\128-\191]", "")) end,
  }
end
local large, small = font(10), font(5)
assert(L.middle(0, 15, large) == 2.5 and L.centred("ab", large, 0, 40) == 10)
local text, used = L.fit("Agumon", 60, large, small)
assert(text == "Agumon" and used == large)
text, used = L.fit("Agumon", 40, large, small)
assert(text == "Agumon" and used == small)
text, used = L.fit("Jäger é", 25, large, small)
assert(text == "Jä..." and used == small, "cut between letters, not inside of one")
print("layout: ok")
