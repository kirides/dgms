-- The HP and MP that the bars of a battle show: a change is not there at once, the bar runs to it, slowly at both ends.
-- The more damage it is, the sooner the bar is at full speed, like after a blow. Only the picture: no turn waits for
-- it. No LÖVE here. The bars are kept here and not at the fighters, because the team is saved with all it has.
local Num = require("src.num")
local G = {}
local VALUES = { "hp", "sp" }
local bars = {} -- [fighter] = { hp = bar, sp = bar }; a bar: { shown, from, to, t, start }

-- Slow at both ends and fastest at `at` of the way through (0 to 1)
local function eased(k, at)
  if k < at then return k * k / at end
  return 1 - (1 - k) * (1 - k) / (1 - at)
end

function G.clear() bars = {} end -- a battle begins
function G.forget(m) bars[m] = nil end -- m no longer takes part

-- What the bar of m shows of its "hp" or "sp"; whoever has no bar yet shows what is left
function G.shown(m, value)
  local b = bars[m]
  return b and b[value].shown or m[value] or 0
end

-- How full that bar is, 0 to 1
function G.share(m, value) return Num.share(G.shown(m, value), m.stats[value]) end

local function resting(n) return { shown = n, from = n, to = n, t = 0 } end

-- look: `drain` of data/ui/battle.lua
local function run(b, n, blow, dt, look)
  if b.to ~= n then
    b.start = look.soft + (look.hard - look.soft) * Num.clamp(blow / look.heavy, 0, 1)
    b.from, b.to, b.t = b.shown, n, 0
  end
  if b.shown == b.to then return end
  b.t = math.min(look.time, b.t + dt)
  b.shown = b.t >= look.time and b.to or b.from + (b.to - b.from) * eased(b.t / look.time, b.start)
end

function G.update(side, dt, look)
  for _, m in ipairs(side) do
    local of = bars[m]
    if not of or m.fled then -- the bar of one who ran away goes with it
      bars[m] = { hp = resting(m.hp), sp = resting(m.sp or 0) }
    else
      for _, value in ipairs(VALUES) do
        local n = m[value] or 0
        -- only damage strikes; what is healed or paid for a skill starts softly
        local blow = value == "hp" and (of.hp.to - n) / math.max(1, m.stats.hp) or 0
        run(of[value], n, blow, dt, look)
      end
    end
  end
end

return G
