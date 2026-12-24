-- Lists under a finger: dragging, rolling on, and taps on rows that are cut off: luajit tests/test_list.lua
package.path = "./?.lua;" .. package.path
local now = 0
love = {
  graphics = {},
  timer = { getTime = function() return now end, getDelta = function() return 1 / 60 end },
  filesystem = { getInfo = function() end },
}
package.loaded["src.app"], package.loaded["src.ui.icons"] = {}, {}
local Input, List = require("src.core.input"), require("src.ui.list")
local function near(a, b) return math.abs(a - b) < 0.001 end
local rows = { { title = "All" } }
for i = 1, 30 do
  rows[#rows + 1] = { label = "row " .. i }
end
local l = List.new(rows)
local function frame()
  now = now + 1 / 60
  List.begin()
  return l:scroll(10, 50, 200, 140)
end

assert(frame() == 0 and l.sel == 2 and l.top == 0 and l:last(0) == 7, "18 px a row with mouse and keys")
Input.touchMode = true
assert(frame() == 0 and l.fit == 5, "28 px for a finger")
assert(not List.drag("start", 300, 60, 0), "beside the list")
assert(List.drag("start", 60, 60, 0) and List.drag("move", 60, 30, -40))
assert(near(frame(), 12) and l.top == 1 and l.sel == 2, "follows the finger by px, the cursor stays")
local last, cut = l:last(12)
assert(cut and last == 7, "rows cut off at both edges")
assert(
  l:click(60, 51) == true and l:click(60, 50 + 17) == false and l.sel == 3,
  "taps count for the row that is seen there"
)
now = now + 0.2
List.drag("end", 60, 30, 0)
local at = l.pos
frame()
assert(near(l.pos, at), "a finger that rested leaves it there")
List.drag("start", 60, 100, 0)
now = now + 1 / 60
List.drag("move", 60, 80, -20)
List.drag("end", 60, 80, 0)
at = l.pos
for _ = 1, 10 do
  frame()
end
assert(l.pos > at + 10, "rolls on")
for _ = 1, 600 do
  frame()
end
at = l.pos
frame()
assert(near(l.pos, at), "and comes to rest")
List.drag("start", 60, 100, 0)
List.drag("move", 60, -9000, -9100)
frame()
assert(near(l.pos, #rows * 28 - 140), "not past the end")
local y, bar = l:thumb(l.pos % 28)
assert(near(y + bar, 190), "the bar is at the bottom, too")
List.drag("move", 60, 9000, 18000)
frame()
assert(l.pos == 0, "nor the beginning")
List.drag("end", 60, 100, 0)
l:move(1)
assert(frame() == 0 and not l.free, "with keys the cursor leads again")
print("list tests passed")
