-- Battle and progression rules. Stats, levels, EXP, skills, damage, running and wild choices follow the original (turn
-- order, status and effects are in src/combat.lua); guarding is that of Dawn and Dusk.
-- Change these freely; the engine only calls them.
local Ails = require("src.ails") -- what mods add; without them nobody has any
local R = {}

-- Stats of a tamed Digimon at a level: dat/dm base stats plus the average gain per level.
-- What was rolled instead of the average (R.gain) is kept in m.extra.
-- `growth` is content.growth; both are nil for demo data.
function R.stats(sp, level, growth)
  local b = sp.base
  if not (b and growth) then
    local v = (sp.id * 37) % 11
    return {
      hp = 30 + v + level * 7,
      sp = 12 + v + level * 2,
      atk = 8 + v % 5 + level * 2,
      def = 6 + (v * 3) % 5 + level * 2,
      spirit = 6 + v % 5 + level * 2,
      spd = 5 + (v * 7) % 7 + level,
    }
  end
  local out = {}
  for name, g in pairs(growth.gains[b.statType]) do
    local n, sum = math.max(g.range, 1), 0
    for i = 0, n - 1 do
      sum = sum + math.floor((g.min + i) / 10)
    end
    out[name] = math.max(1, math.floor(b[name] + (level - b.level) * sum / n + 0.5))
  end
  return out
end

-- What one level adds, rolled for every stat (DS 0x0207FB70, Dawn 0x020558E8). rng(n) -> 1..n. nil for demo data.
-- growth.rises: in Super Xros Wars more on higher levels, and more by its nature (0x0205B2F0). level: the new one
function R.gain(sp, growth, rng, level, nature)
  if not (sp.base and growth) then return nil end
  local out = {}
  for _, name in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
    local g = growth.gains[sp.base.statType][name]
    local min, range = g.min, g.range
    if growth.rises then
      local own = growth.nature and growth.nature[nature or 0]
      min, range = min + math.floor(level * 10 / 160), range + math.floor(level * 10 / 100) + (own and own[name] or 0)
    end
    out[name] = math.max(0, math.floor((min + rng(math.max(range, 1)) - 1) / 10))
  end
  return out
end

-- Stats of a wild one: straight from dat/en. sp < 0 means it never runs out.
function R.wildStats(sp)
  local w = sp.wild
  return { hp = w.hp, sp = w.sp, atk = w.atk, def = w.def, spirit = w.spirit, spd = w.spd }
end

-- A stat in a fight: with the change a skill made to it and the help of those beside it (src/combat.lua).
function R.stat(m, key)
  local v = m.stats[key] + (m.mods and m.mods[key] and m.mods[key].add or 0) + (m.support and m.support[key] or 0)
  return (m.main or m).ails and Ails.stat(m, key, v) or v
end

local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end

-- What the traits of one kind make of v: each takes its percentage of it and cuts off the rest (0x02080740). `sum`
-- where they are not known one by one.
function R.share(gear, kind, v, sum)
  local n = 0
  for _, p in ipairs(gear and gear.shares and gear.shares[kind] or { sum or 0 }) do
    n = n + whole(v * p / 100)
  end
  return n
end

local single = require("ffi").new("float[1]")
local function f32(n)
  single[0] = n
  return single[0]
end

-- What skills have changed about the resistance to this element for the moment
function R.resistChange(m, element)
  local all, one = m.mods and m.mods.resist, m.mods and m.mods["resist" .. element]
  local n = (all and (not all.of or all.of[element]) and all.add or 0) + (one and one.add or 0)
  return (m.main or m).ails and n + Ails.resist(m, element) or n
end

-- Damage of one hit, as in Digimon World DS (overlay 2, 0x0224DBD4). Left out:
-- a flag that raises attack by 20%. Dawn and Dusk (Dawn: overlay 2, 0x02248DDC) use the same formula and add bonuses
-- for the own element. rng(n) returns 1..n. Returns nil for a miss, else damage and
-- whether it was critical. landed: how many hits of this skill have landed before (Dawn and Dusk: the bonus of the own
-- element for critical hits is added again for each, 0x02249C70). power is the value of the skill's damage effect. The
-- chance to hit has the level of the attacker on both sides (DS 0x0224E040, Dawn 0x02248DDC), so the level of the
-- target does not matter.
function R.damage(a, d, skill, power, rng, landed)
  local function roll(n) return rng(n) - 1 end
  local gear = a.gear or {}
  local own = a.affinity and a.affinity[skill.element] -- Dawn and Dusk: elements a species is good at
  local hit = whole(
    ((skill.acc + (gear.hit or 0)) * 10 + 2 * a.level) * (1000 - ((d.eva or 0) * 10 + 2 * a.level)) / 1000
  ) + (own and 20 or 0)
  if hit <= roll(1000) then return nil end
  -- The original works with numbers of 32 bits here and rounds after every step, which can make 1 point of difference
  local atk = f32(R.stat(a, "atk") + 0.75 * R.stat(a, "spirit")) * f32(1 + f32(a.level / 400))
  atk = f32(f32(atk) / 4 * f32(2 + f32(power / 14)))
  local def = f32(f32(R.stat(d, "def") + R.stat(d, "spirit") / 2) * f32(f32(power / 64) + f32(0.4)))
  local res = skill.element > 0 and d.resist and d.resist[skill.element] or 500
  if skill.element > 0 then res = res + R.resistChange(d, skill.element) end
  local dmg = whole(f32(atk - def)) -- below 0 when the defence is stronger: then what is added below is lost in it
  if own then dmg = whole(dmg * 115 / 100) end
  if a.affinity then
    dmg = dmg - whole(dmg * whole((res - 500) / 10) / 100)
    if dmg < 0 then dmg = 1 end -- Dawn and Dusk (0x02249BC8)
  else
    dmg = whole(dmg * whole((1500 - res) / 10) / 100)
  end
  -- Traits against an element, or all of them; an attack without one goes through (0x0224CE70)
  local less = d.gear and d.gear.reduce
  -- Dawn and Dusk leave out Wind, also for those against all (0x0224BC88)
  if less and skill.element > 0 and not (a.affinity and skill.element == 4) then
    dmg = dmg - R.share(d.gear, skill.element, dmg, less[skill.element]) - R.share(d.gear, "all", dmg, less.all)
  end
  local crit = skill.crit
      + (gear.crit or 0)
      + ((a.loyalty or 0) >= 100 and 5 or 0)
      + (own and 5 * ((landed or 0) + 1) or 0)
    > roll(100)
  if d.guarding and not crit then dmg = whole(dmg * R.guard) end
  local more = (gear.damage or 0) + (crit and whole(dmg / 2) or 0)
  dmg = whole(dmg * (95 + roll(11)) / 100) + more -- the spread is of the damage without the half of a critical hit
  return math.max(1, math.min(9999, dmg)), crit
end
R.guard = 0.5 -- Dawn and Dusk (0x02249CC8); Digimon World DS has no such command

-- HP or MP restored by a skill: a fixed value or a percentage of the maximum.
function R.heal(effect, max)
  return math.min(9999, effect.percent and math.floor(max * effect.value / 100) or effect.value)
end

-- For wild ones without a skill they can use, and for demo data: a copy of the weakest free skill. The originals have
-- no plain attack.
R.basicSkill = {
  name = "Attack",
  sp = 0,
  element = 0,
  kind = 0,
  effects = { { type = 1, value = 3 } },
  hits = 1,
  targets = 4,
  acc = 99,
  crit = 3,
}

-- Speed of a wild one is rolled when the battle starts: up to 10% more or less, or up to 4% from 100 on (World DS
-- 0x0203CF40, Dawn 0x020820CC).
function R.wildSpeed(spd, rng)
  local by = rng(spd < 100 and 11 or 5) - 1
  if rng(2) == 1 then by = -by end
  return math.max(1, math.floor(spd * (100 + by) / 100))
end

-- Walking adds a group's step value to a counter; a battle starts at the limit (both from the ROM).
-- It counts once per field step that moved the player, so 60 times a second (data/ui/field.lua tick), and the value is
-- rolled again after every encounterRoll steps. Measured in melonDS in normal play: 235 and 185 steps, so about 3 to 4
-- s of walking per battle.
R.encounterLimit = 50000
R.encounterRoll = 30
R.wildLevels = { 3, 7 } -- demo data only: the ROM fixes the level per species
R.run = { faster = 75, slower = 50 } -- of 106: is the runner faster than the average enemy?
-- Loyalty, 0 to 100: a confused Digimon acts with a chance of loyalty - 25 percent, a paralysed one with loyalty - 50;
-- below 33 it may disobey. It falls by 5 when knocked out and rises by 1 for a victory. Wild ones have 90.
-- ids of lang/
R.statusNames =
  { [0] = "status.0", [1] = "status.1", [3] = "status.3", [4] = "status.4", [5] = "status.5", [6] = "status.6" }
R.wildLoyalty = 90
R.loyalty = 33 -- of a Digimon that just joined
-- EXP needed to leave `level`.
R.expPerLevel = function(level, sp, growth)
  if sp and sp.base and growth then return growth.exp[sp.base.growth][math.min(level, 98)] end
  return 10 + level * 6
end
R.expReward = function(enemy, sp) return sp and sp.wild and sp.wild.expTotal or 4 + enemy.level * 3 end
R.carry = { each = 99, gear = 50 } -- of one thing to use; weapons, armour and rings: 50 of each category
R.maxMoney = 999999 -- also the limit for food (kg)
R.names = { player = 5, digimon = 8, farm = 12 } -- longest names, in letters
R.maxPoints = 999999 -- tamer points
R.partySize = { front = 3, reserve = 3, all = 40 } -- how many fight, wait and are owned at most
R.wildPartySize = { 1, 3 } -- min, max enemies per wild battle

return R
