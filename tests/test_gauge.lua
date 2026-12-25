-- The bars of a battle, which run to the new HP and MP: luajit tests/test_gauge.lua
package.path = "./?.lua;" .. package.path
local Gauge = require("src.ui.battle.gauge")
local LOOK, STEP = { time = 0.32, soft = 0.5, hard = 0.05, heavy = 0.5 }, 0.02

local m = { hp = 200, sp = 40, stats = { hp = 200, sp = 40 } }
assert(Gauge.shown(m, "hp") == 200 and Gauge.share(m, "hp") == 1, "without a gauge: what is left")
local all = { m }
Gauge.update(all, STEP, LOOK)
assert(Gauge.shown(m, "hp") == 200, "it begins where the HP are")

-- The bar goes to `hp`: always onwards and exactly there at the end. Answers its steps as shares of the way.
local function run(hp)
  local from, steps = m.hp, {}
  local was = from
  m.hp = hp
  for i = 1, 16 do
    Gauge.update(all, STEP, LOOK)
    steps[i], was = (Gauge.shown(m, "hp") - was) / (hp - from), Gauge.shown(m, "hp")
    assert(steps[i] > 0 and (i == 16 or was ~= hp))
  end
  assert(was == hp)
  return steps
end
local light, middle, heavy, healed = run(198), run(150), run(0), run(200)
assert(light[1] < light[8] / 4 and light[16] < light[8] / 4, "slow at both ends")
assert(light[1] < middle[1] and middle[1] < heavy[1], "the more damage, the faster it begins")
assert(heavy[1] > heavy[8] and heavy[16] < heavy[8] / 4, "a heavy blow strikes at once and runs out slowly")
assert(math.abs(healed[1] - healed[16]) < 1e-9, "no blow when it is healed")

-- hit again on the way: on from where the bar is
m.hp = 100
for _ = 1, 3 do
  Gauge.update(all, STEP, LOOK)
end
local on = Gauge.shown(m, "hp")
assert(on < 200 and on > 100)
m.hp = 20
Gauge.update(all, STEP, LOOK)
assert(Gauge.shown(m, "hp") < on and Gauge.shown(m, "hp") > 20)
Gauge.update(all, 5, LOOK)
assert(Gauge.shown(m, "hp") == 20, "a long pause does not lead past it")

-- MP that a skill takes start softly, however many; the bar of HP stays
m.sp = 0
Gauge.update(all, STEP, LOOK)
assert(Gauge.shown(m, "sp") < 40 and Gauge.shown(m, "sp") > 39 and Gauge.shown(m, "hp") == 20)
for name in pairs(m) do
  assert(name == "hp" or name == "sp" or name == "stats", "nothing that would get into the save")
end

-- somebody else in between, and a new battle: it begins with what is left
Gauge.forget(m)
assert(Gauge.shown(m, "sp") == 0)
Gauge.update(all, STEP, LOOK)
m.hp = 60
Gauge.clear()
Gauge.update(all, STEP, LOOK)
assert(Gauge.shown(m, "hp") == 60)

m.hp, m.fled = 0, true
Gauge.update(all, STEP, LOOK)
assert(Gauge.shown(m, "hp") == 0, "gone at once with one who runs away")
print("ok")
