-- lua tests/test_results.lua: the count of what a won battle brought
package.path = "./?.lua;" .. package.path
local Results = require("src.ui.battle.results")
local a = { level = 5, need = 10, levels = { 20, 30 }, before = {}, after = {} }
local b = { level = 9, need = 100, levels = {} }
local c = { level = 7, need = 5, levels = {}, down = true }
local d = { level = 99, need = 0, levels = {} }
local function new() return Results.new({ total = 40, exp = { [0] = 40 }, team = { a, b, c, d } }) end
local r = new()
assert(r:next() == nil, "a key at once does nothing")
assert(not r:update(1), "it waits for a second")
assert(r.left == 40)
assert(r:update(10 / 60), "ten points: a level")
assert(
  r.team[1].level == 6 and r.team[1].need == 20 and r.team[2].need == 90 and r.team[3].need == 5 and r.team[4].need == 0
)
local how, up = r:next()
assert(how == "count" and up and r.left == 0)
assert(r.team[1].level == 7 and r.team[1].need == 20 and r.team[2].need == 60 and r.team[3].level == 7)
assert(r:next() == "page" and r.pages[r.page] == a)
assert(r:next() == "over")
-- it ends by itself at the same place
r = new()
for _ = 1, 200 do
  r:update(1 / 60)
end
assert(r.left == 0 and r.team[1].level == 7 and r.team[1].need == 20 and r:next() == "page")
-- Lost Evolution: it runs with the page, a point every other tick, and a level is there with the point after
local pace = require("data.games.lostevo.classic").results.pace
r = Results.new({ total = 40, exp = { [0] = 40 }, team = { a, b, c, d } }, pace)
assert(not r:runs() and r:next() == nil, "the battle gets dark first")
for _ = 1, pace.dark + pace.black do
  assert(r.left == 40 and not r:update(1 / 60))
end
assert(r:runs())
for _ = 1, 20 do
  assert(not r:update(1 / 60))
end
assert(r.left == 30 and r.team[1].need == 0 and r.team[1].level == 5)
r:update(1 / 60)
assert(r:update(1 / 60) and r.team[1].level == 6 and r.team[1].need == 19)
assert(r:next() == "count" and r.left == 0 and r.team[1].level == 7 and r.team[1].need == 20)
-- a level reached with the very last point is there, too
r = Results.new({ total = 10, exp = {}, team = { a } }, pace)
r:update((pace.dark + pace.black + 20) / 60 + 0.001)
assert(r.left == 0 and r.team[1].level == 6 and r.team[1].need == 20)
print("results tests passed")
