-- The cursor of "Relief Digimon" and moving to empty places: luajit tests/test_relief.lua
package.path = "./?.lua;" .. package.path
local Relief = require("src.ui.battle.relief")
local a, b, c, x, y = { place = 1 }, { place = 3 }, { place = 5 }, {}, {}
local r = Relief.new({ a, b, c }, { x, y }, 5)
local function at(row, col) assert(r.row == row and r.col == col, r.row .. " " .. r.col) end
r:move("right")
at(1, 5)
r:move("left")
at(1, 3) -- from one to the next, not to the empty places
r:move("up")
at(1, 3)
r:move("down")
at(2, 3)
r:move("left")
at(2, 3)
r:move("right")
r:move("right")
at(2, 4)
r:move("up")
at(1, 3) -- the nearest one, of two the left one
r.col = 5
r:move("down")
at(2, 4)
-- picked: the place above, whether somebody stands there or not, and every place of the other row
assert(r:pick() == nil)
at(1, 4)
assert(r:pick() == nil and r.picked, "nobody stands there")
r:move("down")
at(1, 4)
r:move("left")
r:move("left")
at(1, 2)
r:move("left")
local old, new = r:pick()
assert(old == a and new == y)
assert(r:back())
at(2, 4)
assert(not r:back())
r.row, r.col = 1, 1
r:pick()
at(2, 3)
r:move("left")
at(2, 3)
old, new = r:pick()
assert(old == a and new == x)

-- World DS, Dawn and Dusk: first who leaves, then the cursor only goes to those who may come in
y.down = true
local z = {}
r = Relief.new({ a, b, c }, { y, x, z }, 1, function(m) return not m.down end)
r:move("down")
at(1, 1) -- not before somebody is picked
assert(r:pick() == nil)
at(2, 4)
r:move("left")
at(2, 4)
r:move("right")
at(2, 5)
old, new = r:pick()
assert(old == a and new == z)
assert(r:back())
at(1, 1)
r = Relief.new({ a }, { y }, 1, function(m) return not m.down end)
assert(r:pick() == nil and not r.picked, "nobody may come in")
print("relief tests passed")
