-- The EXP bars after a battle: luajit tests/test_tally.lua
package.path = "./?.lua;" .. package.path
local Tally = require("src.ui.battle.tally")
local LOOK = { fill = 0.5, run = 1 }
local a = { level = 22, full = 100, need = 40, levels = { 50, 200 } } -- two levels and 10 EXP
local b = { level = 9, full = 400, need = 300, levels = {} }
local c = { level = 7, full = 60, need = 5, levels = {}, down = true }
local d = { level = 99, full = 0, need = 0, levels = {} }
local e = { level = 5, full = 100, need = 100, levels = { 0 } } -- its last level
local function new(total) return Tally.new({ total = total or 100, team = { a, b, c, d, e } }, LOOK) end

local t = new()
assert(t.rows[1].had == 0.6 and t.rows[2].had == 0.25 and t.rows[3].idle == "down" and t.rows[4].idle == "top")
assert(not t:update(0.4) and not t:runs() and t.left == 100, "it waits for the rows")
local ups, last = 0, { 0, 0 }
for _ = 1, 100 do
  if t:update(1 / 60) then ups = ups + 1 end
  for i = 1, 2 do
    local r = t.rows[i]
    local now = r.level + Tally.part(r)
    assert(now >= last[i], "a bar only runs onwards")
    last[i] = now
  end
end
assert(ups >= 2 and t:over() and t.left == 0 and t.share == 1)
local function ended(x)
  local r = x.rows
  assert(r[1].level == 24 and r[1].from == 22 and r[1].need == 190 and r[1].full == 200)
  assert(r[2].level == 9 and r[2].need == 200 and Tally.part(r[2]) == 0.5)
  assert(r[3].level == 7 and r[3].need == 5 and not r[3].since)
  assert(r[4].level == 99 and Tally.part(r[4]) == 1)
  assert(r[5].level == 6 and Tally.part(r[5]) == 1)
end
ended(t)
assert(t:next() == "over")

-- a key at any time ends it at the same place, the next one leaves
for _, at in ipairs({ 0, 0.1, 0.9 }) do
  t = new()
  if at > 0 then t:update(at) end
  local how, up = t:next()
  assert(how == "count" and up and t.left == 0 and t:over())
  ended(t)
  assert(not t:update(1) and t:next() == "over")
end
t = new(0)
t:update(3)
assert(t.rows[1].level == 22 and t.left == 0 and t:next() == "over", "nothing to count")
print("tally tests passed")
