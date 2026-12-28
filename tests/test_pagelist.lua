-- The stylus on the list of the DigiLab's pages (src/ui/pagelist.lua): arrows, slider, rows
package.path = "./?.lua;" .. package.path
local none = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
package.loaded["src.ui.twoscreens"], package.loaded["src.ui.page"], package.loaded["src.ui.pen"] = none, none, none
local List = require("src.ui.pagelist")
local look = require("data.games.lostevo.digilab").list

local rows, sounds = {}, 0
for i = 1, 35 do
  rows[i] = { name = tostring(i) }
end
local function new()
  local l = List.new({ look = { list = look }, sound = function() sounds = sounds + 1 end }, 1)
  l:set(rows, true)
  return l
end
-- Touches x, y for so many steps
local function touch(l, x, y, steps)
  l:down(x, y)
  for _ = 1, steps do
    l:held(x, y)
  end
  return l:up(x, y)
end

-- the arrow is as large as its picture
local l = new()
touch(l, 87, 171, 1)
assert(l.top == 1 and l.at == 2)
touch(l, 71, 165, 1)
touch(l, 88, 165, 1)
assert(l.top == 1)
-- held: at once, in step 17, and from step 22 on in each
l = new()
touch(l, 80, 165, 16)
assert(l.top == 1)
l = new()
touch(l, 80, 165, 21)
assert(l.top == 2)
l = new()
touch(l, 80, 165, 24)
assert(l.top == 5)
-- where it covers a row, that is chosen too
l = new()
touch(l, 80, 157, 1)
assert(l.top == 1 and l.at == 7)
-- a row is chosen by a short touch only, one that is chosen already asks
l = new()
assert(not touch(l, 40, 100, 22) and l.at == 1)
assert(not touch(l, 40, 100, 20) and l.at == 3)
assert(touch(l, 40, 100, 3))
-- the slider
l = new()
touch(l, 240, 40, 1)
touch(l, 240, 159, 1)
assert(l.top == 0)
touch(l, 240, 158, 1)
assert(l.top == 29)
touch(l, 240, 100, 1)
assert(l.top == 15 and sounds > 0)
print("pagelist ok")
