-- The cards of the turn order and the menu that come sliding in: luajit tests/test_slide.lua
package.path = "./?.lua;" .. package.path
local S = require("src.ui.battle.slide")
assert(table.concat(S.landings(), " ") == "44 54 62 66 66", "as in the original")
local drop = S.drop({ 144, 96, 64, 32, 0 })
assert(
  S.above(drop, 1, -5) == 176
    and S.above(drop, 1, 22) == 88
    and S.above(drop, 1, 44) == 0
    and S.above(drop, 2, 22) == 128
)
-- a high window has more of them, in the same time and one after the other
local many = {}
for i = 1, 14 do
  many[i] = (14 - i) * 32
end
local plan = S.drop(many)
for i, p in ipairs(plan) do
  assert(p.land <= S.all + 1e-6 and p.from < p.land and (i == 1 or p.from > plan[i - 1].from))
  assert(S.above(plan, i, 0) == many[i] + 32 and S.above(plan, i, S.all + 1) == 0)
  for t = 0, 70 do
    if i > 1 then
      assert(many[i] - S.above(plan, i, t) <= many[i - 1] - S.above(plan, i - 1, t), "never past the one below")
    end
  end
end

-- a new turn: every landing is heard once however long the steps are, the menu only when it opens
for _, by in ipairs({ 0.3, 1, 7, 100 }) do
  local cards, menus, own = 0, 0, 0
  for t = 0, 100, by do
    local n = S.heard(t, t + by, false)
    cards = cards + n
    local k, m = S.heard(t, t + by, true)
    own, menus = own + k, menus + (m and 1 or 0)
  end
  assert(cards == 5 and own == 6 and menus == 1)
end
assert(
  S.plate(0) == 96
    and S.plate(12) == 0
    and S.card(0) == 160
    and S.card(20) == 0
    and S.row(0, 20) == 80
    and S.row(5, 40) == 0
    and S.row(5, math.huge) == 0
)
print("slide tests passed")
