-- The rules of a fight in Digimon Story: Lost Evolution (overlay 2, addresses at each part), where they differ from
-- those of the older games in src/combat.lua: turns go round by speed, damage and hits have formulas of their own,
-- friendship counts, and defeat costs less. Same functions with the same arguments and results, so the battle does not
-- care; game.law names the file. Everything else is taken over from there.
--
-- A fighter has besides: loyalty (friendship, 1 to 100), degree (how many stages it has gone up and down in all),
-- stage, stunned = true when it loses its next turn, and own = { hit, crit } of an enemy.
local Combat = require("src.combat")
local Rules = require("data.rules")
local Num = require("src.num")
local Ails = require("src.ails")
local Fixes = require("src.fixes")
local L = setmetatable({}, { __index = Combat })
function L.hits() return 1 end -- no skill of this game hits several times

local STATUS = {
  [0x0A] = "ko",
  [0x0B] = Combat.CONFUSION,
  [0x0C] = Combat.POISON,
  [0x0D] = Combat.PARALYSIS,
  [0x0E] = Combat.SLEEP,
}
local STAT = { [5] = "atk", [6] = "def", [8] = "spd" }
L.LOYALTY = 30 -- of enemies

local body, single = Combat.body, Num.single
local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end
local function friendship(m) return m.enemy and L.LOYALTY or m.loyalty or Rules.loyalty end
local function gear(m, key) return m.gear and m.gear[key] or 0 end

-- Everything is reckoned in numbers of 32 bits, as in the original
local function add(a, b) return single(a + b) end
local function mul(a, b) return single(a * b) end
local function div(a, b) return single(a / b) end

-- What a stat is now without traits and help: skills change this
local function current(m, key)
  m = body(m)
  local mod = m.mods and m.mods[key]
  local v = m.stats[key] - gear(m, key) + (mod and mod.add or 0)
  return m.ails and Ails.stat(m, key, v) or v
end

-- What helps attack and defence: traits, those beside it and, if somebody does, a fifth of its friendship
local function helped(m, key, stat)
  m = body(m)
  local more = m.support and m.support[key] or 0
  return add(add(stat, gear(m, key)), add(more, div(more > 0 and friendship(m) or 0, 5)))
end

-- The part of it that comes from traits, without what it wears
local function sumOf(m, key)
  local sum = 0
  for _, v in ipairs(m.gear and m.gear.shares and m.gear.shares[key] or {}) do
    sum = sum + v
  end
  return sum
end

-- Everybody helps those right beside it, on both sides. One on several places stands on its leftmost here (0x02252638).
local function left(m) return m.place and m.place - math.floor(((m.wide or 1) - 1) / 2) end
function L.support(units)
  for _, m in ipairs(units) do
    m.support = nil
    for _, o in ipairs(units) do
      if o ~= m and not m.main and not o.main and (o.enemy or false) == (m.enemy or false) then
        if o.lends and o.hp > 0 and left(o) and left(m) and math.abs(left(o) - left(m)) == 1 then
          m.support = m.support or {}
          for stat, v in pairs(o.lends) do
            m.support[stat] = (m.support[stat] or 0) + v
          end
        end
      end
    end
  end
end

function L.move(units, m, place)
  if not Combat.move(units, m, place) then return false end
  L.support(units)
  return true
end

-- beginning -------------------------------------------------------------------
-- An enemy may take two or three places. The others are parts of it as those of a large boss (src/combat.lua), but
-- without turns, HP and stats of their own.
local function widen(content, enemies)
  local sum, any = 0, false
  for _, m in ipairs(enemies) do
    local w = m.wild or content.species[m.id].wild
    m.wide = math.max(1, w and w.wide or 1)
    sum, any = sum + m.wide, any or m.wide > 1
  end
  if not any then return end
  while sum > 5 do -- there are five places; the groups of the game always fit
    sum = sum - table.remove(enemies).wide
  end
  local place = math.max(0, math.floor((5 - sum) / 2)) + 1
  for _, m in ipairs(enemies) do
    m.parts = {}
    for i = 0, m.wide - 1 do
      if i ~= math.floor((m.wide - 1) / 2) then
        m.parts[place + i] = setmetatable({ main = m, place = place + i, parts = false }, { __index = m })
      end
    end
    m.place = place + math.floor((m.wide - 1) / 2)
    place = place + m.wide
  end
end

function L.prepare(content, enemies) widen(content, enemies) end

local function enter(content, m)
  Combat.clear({ m })
  m.stunned, m.ahead, m.among = nil, nil, nil
  if m.main then return end
  m.shielded = Fixes.on(content.game, "defence")
  local sp = content.species[m.id]
  m.lends, m.stage = L.lends(content, m), sp.base and sp.base.stage or 0
  local wild = m.wild or sp.wild
  m.own = wild and { hit = wild.hit or 0, crit = wild.crit or 0 } or nil
  m.flees = wild and wild.flees or 0
end

function L.begin(content, units)
  local rank = 0
  for _, m in ipairs(units) do
    enter(content, m)
    if not m.main then
      m.rank, rank = rank + (m.enemy and 6 or 0), rank + 1
    end
  end
  units.acted, units.last, units.first = {}, nil, nil
  L.support(units)
end

-- `new` comes from the reserve for `old` and acts from the next round on. Only one that left in this very turn is as it
-- was: it may still act if it had not (seen in melonDS).
function L.replace(content, units, old, new)
  for i, m in ipairs(units) do
    if m == old then units[i] = new end
  end
  Combat.clear({ old })
  old.stunned = nil
  enter(content, new)
  local gone = units.gone or {}
  units.gone, gone[old] = gone, units.acted[old] or false
  units.acted[old], units.acted[new] = nil, gone[new] ~= false or nil
  units.last, new.rank = nil, new.rank or 5
  L.support(units)
end

-- What a victory gives (0x02240214, 0x022523A0): the EXP or money of all enemies together, first with the traits of all
-- who stand, the reserve too, then with what they wear: of that one after the other only what is more than all so far
function L.reward(team, key, n)
  local traits, worn = 0, 0
  for _, m in ipairs(team) do
    if m.hp > 0 then
      local own = sumOf(m, key)
      local more = gear(m, key) - own
      traits, worn = traits + own, worn + (more > worn and more or 0)
    end
  end
  n = n + math.floor(n * traits / 100)
  return n + math.floor(n * worn / 100)
end
L.things = 5 -- one of each enemy

-- After every battle, won or not (0x0225357C): who fell gets up with 1 HP and is less of a friend, the others are more.
L.friends = true
function L.clear(units)
  Combat.clear(units)
  for _, m in ipairs(units) do
    m.stunned, m.ahead, m.among, m.rank = nil, nil, nil, nil
    if not m.enemy then
      local down = m.hp <= 0
      m.hp, m.loyalty = down and 1 or m.hp, Num.clamp(friendship(m) + (down and -4 or 1), 1, 100)
    end
  end
end

-- turn order ------------------------------------------------------------------
-- Each acts once in a round, the fastest first; a change of speed counts at once for those who still wait.
function L.steps(units) L.support(units) end

local function speed(m)
  m = body(m)
  return add(gear(m, "spd") + (m.support and m.support.spd or 0), current(m, "spd"))
end

-- Where two are equally fast, enemies come before the team and the last of a side before the first (0x0224FC48)
local function faster(a, b)
  local x, y = speed(a), speed(b)
  if x ~= y then return x > y end
  return (a.rank or 0) > (b.rank or 0)
end

-- first: true or false when the enemies or the team come before the others in this round
local function waiting(units, acted, hp, first)
  local best
  local function before(m)
    if not best then return true end
    local a, b = (m.enemy or false) == first, (best.enemy or false) == first
    if first ~= nil and a ~= b then return a end
    return faster(m, best)
  end
  for _, m in ipairs(units) do
    if not m.main and not acted[m] and hp(m) > 0 and before(m) then best = m end
  end
  return best
end

-- One side was taken by surprise: in the first round all of the other act before it. enemies: is it they who begin?
function L.surprise(units, enemies) units.first = enemies end
local function hpOf(m) return m.hp end

-- How often it acts in a row (0x022518AC): only the very fast may do more than one thing. The mean of the other side
-- counts the fallen, too. The original adds the trait for critical hits here instead of the one for speed: that looks like
-- a mistake, but is far below what matters.
local TIMES = { { 4, 1600, 25 }, { 3, 800, 35 }, { 2, 300, 45 } }
local function times(m, units, rng)
  local sum, n = 0, 0
  for _, o in ipairs(units) do
    if not o.main and (o.enemy or false) ~= (m.enemy or false) then
      sum, n = add(sum, current(o, "spd") + gear(o, "spd")), n + 1
    end
  end
  local own = sumOf(m, "spd")
  local v = add(current(m, "spd"), gear(m, "spd") - own + sumOf(m, "crit"))
  local ahead = add(v, -div(sum, math.max(1, n)))
  for _, t in ipairs(TIMES) do
    if rng(98) < div(add(v, -t[2]), 10) and rng(99) <= add(t[3], ahead) then return t[1] end
  end
  return 1
end

function L.next(units)
  L.support(units)
  units.acted, units.gone = units.acted or {}, nil
  local last = units.last
  if last and (last.ahead or 0) > 0 and last.hp > 0 then
    last.again = true
    return last
  end
  local m = waiting(units, units.acted, hpOf, units.first)
  if not m then
    units.acted, units.first = {}, nil
    m = waiting(units, units.acted, hpOf)
  end
  if not m then return nil end
  units.acted[m], units.last = true, m
  m.ahead, m.again, m.among = nil, nil, units
  return m
end

-- once: without what the one that acts will do besides
function L.preview(units, n, once)
  local out, acted, side = {}, {}, units.first
  if not once and units.last and units.last.hp > 0 then
    for i = 1, math.min(n, units.last.ahead or 0) do
      out[i] = units.last
    end
  end
  for m in pairs(units.acted or {}) do
    acted[m] = true
  end
  while #out < n do
    local m = waiting(units, acted, hpOf, side)
    if m then
      out[#out + 1], acted[m] = m, true
    elseif next(acted) then
      acted, side = {}, nil
    else
      break
    end
  end
  return out
end

-- start and end of a turn (0x0225677C, 0x02256BD4, 0x02251C54, 0x02251D18) -----
-- What lasts for some turns gets one turn older before anything else, so N turns are N turns of its own.
local function older(m)
  for k, mod in pairs(m.mods or {}) do
    mod.turns = mod.turns - 1
    if mod.turns <= 0 then m.mods[k] = nil end
  end
  if m.status then
    m.status.turns = m.status.turns - 1
    if m.status.turns <= 0 then m.status = nil end
  end
end

-- Does paralysis or confusion get it this time? The number falls with level and friendship and has to be beaten by the
-- one drawn, so whoever is strong suffers more often. It looks like the wrong way round, but the original does it so.
local function suffers(m, from, share, rng)
  local less = div(add(div(m.level, 25), div(friendship(m), share)), 10)
  return mul(from, add(1, -less)) < rng(99)
end

local function able(m, rng)
  if m.stunned then
    m.stunned = nil
    return "stunned"
  end
  local id = m.status and m.status.id
  if id == Combat.SLEEP then return "asleep" end
  if id == Combat.PARALYSIS and suffers(m, 55, 80, rng) then return "paralysed" end
  if id == Combat.CONFUSION and suffers(m, 80, 100, rng) then return "confused" end
  if not m.enemy and friendship(m) < 50 and 70 - friendship(m) >= rng(100) - 1 then return "disobeys" end
end

-- One that does several things in a row starts its turn only once.
function L.beginTurn(m, rng)
  if m.again then
    m.again, m.ahead = nil, m.ahead - 1
    return nil
  end
  m.protects = nil
  older(m)
  local why = able(m, rng)
  if not why and m.among then m.ahead = times(m, m.among, rng) - 1 end
  m.among = nil
  return why
end

local function hurt(m, n)
  m = body(m)
  if m.hp <= 0 then return end
  m.hp = Num.clamp(m.hp - n, 0, m.stats.hp)
  if m.hp == 0 then
    m.status, m.stunned = nil, nil
  end
end

-- Poison takes a tenth of the full HP (0x0225B15C), after the last thing it does in this turn.
function L.endTurn(m)
  if m.hp <= 0 or (m.ahead or 0) > 0 or not (m.status and m.status.id == Combat.POISON) then return nil end
  local n = math.min(9999, math.floor(m.stats.hp / 10))
  if n < 1 then return nil end
  hurt(m, n)
  return n
end

-- A confused one uses its weakest attack without looking where (0x02256CB8): against the other side as always, but it
-- hits only every other time. An enemy aims where its own side stands and may find nobody there.
function L.confused(m, own, foes, rng)
  local weak, power, at
  for _, s in ipairs(m.skills or {}) do
    if not s.own and (m.sp < 0 or m.sp >= L.cost(m, s)) then
      local target = L.aimAt(s, m.enemy and own or foes, rng)
      local value = target and s.effects[1] and s.effects[1].value
      if value and (not power or value < power) then
        weak, power, at = s, value, target.place
      end
    end
  end
  local target = weak and L.targetAt(weak, foes, at)
  if target then return weak, target end
end

-- skills ----------------------------------------------------------------------
-- Does it hit? (0x022510A8, 0x02250F58)
local function hits(a, d, skill, rng)
  if a.status and a.status.id == Combat.CONFUSION then return rng(100) <= 50 end
  local luck = add(single(0.9), mul(single(0.01), rng(20) - 1))
  local by = mul(single(2.2), add(div(friendship(a), 10), -3))
  by = add(skill.acc, add(by, (a.own and a.own.hit or 0) + gear(a, "hit")))
  by = add(add(div(a.level, 5), by), div(a.level - d.level, 4))
  local evades = add(d.eva or 0, mul(single(1.4), add(div(friendship(d), 10), -3)))
  evades = add(div(d.level, 20), evades)
  return mul(luck, mul(by, add(1, -div(evades, 100)))) > rng(100) - 1
end

-- 0x02251784, 0x02251844
local function critical(a, skill, rng)
  local more = 1 + skill.crit + (a.own and a.own.crit or 0) + gear(a, "crit")
  return add(div(a.level, 24), more) > rng(100)
end

L.STAGES = { [0] = 0, 0.9, 0.95, 1, 1.05, 1.1, 1.15 } -- the higher the stage of the attacker, the more (0x0225F298)

-- Damage of one hit that is not critical (0x02251478, 0x02251250, 0x0225138C). What skills do to the defence does not
-- change it in the original: the program asks for the defence the target came with. With the fix "defence"
-- (src/fixes.lua; m.shielded) it counts, as it does for the attack.
function L.damage(a, d, skill, power, rng)
  local luck = add(single(0.95), mul(single(0.01), rng(10) - 1))
  local against = d.resist and d.resist[skill.element] or 500
  if body(d).ails then against = against + Ails.resist(d, skill.element) end
  local atk = add(2 * power, helped(a, "atk", current(a, "atk")))
  atk = mul(atk, mul(add(1, div(a.level, 180)), add(2, div(power, 16))))
  atk = mul(add(1, div(add(5, div(a.degree or 0, 3)), 90)), div(atk, 4))
  atk = mul(against < 500 and 1.5 or 1, mul(luck, atk))
  local def = helped(d, "def", (d.shielded or body(d).ails) and current(d, "def") or d.stats.def - gear(d, "def"))
  def = mul(def, add(1, div(d.level, 120)))
  def = mul(add(1, div(add(5, div(d.degree or 0, 2)), 65)), def)
  def = mul(against > 500 and single(1.65) or 1, def)
  local n = mul(add(atk, -def), single(L.STAGES[a.stage or 3] or 1))
  n = add(n, div(mul(n, gear(a, "damage")), 100)) -- what it wears
  return Num.clamp(whole(n), 1, 9999), against ~= 500 and (against < 500 and "weak" or "resist") or nil
end

local function resistance(m, id)
  return m.gear and math.min(999, m.gear.immune[id] and 999 or m.gear.statusResist[id] or 0) or 0
end

-- A skill changes what is left of the stat, so the same one twice does more; how long that lasts goes by the first.
local function change(m, key, percent, turns)
  m.mods = m.mods or {}
  local mod, now = m.mods[key] or { add = 0, turns = turns + 1 }, current(m, key)
  mod.add = mod.add + add(now, mul(now, div(percent, 100))) - now
  m.mods[key] = mod
end

-- Is this the only one of both sides still standing? Then nothing knocks it out at once (0x02250394), so that somebody wins.
local function alone(sides)
  local n = 0
  for _, side in ipairs(sides or {}) do
    for _, m in ipairs(side) do
      if m.hp > 0 then n = n + 1 end
    end
  end
  return n == 1
end

-- What a skill does besides, to everybody it reaches (0x0225A288 to 0x0225B118). struck[m]: did it hit that place? One on
-- several places gets it once, and only if it was hit on the first of them. was: the status each one had before.
local function sideEffect(a, e, skill, targets, struck, was, rng, r, sides)
  local stat, status = STAT[e.type], STATUS[e.type]
  local value, before = e.value, nil
  for _, m in ipairs(targets) do
    local who = body(m)
    local first = who ~= before
    before = who
    if not first then -- done
    elseif stat then
      if struck[m] and who.hp > 0 then
        change(who, stat, e.value, skill.turns)
        r[#r + 1] = { who = who, mod = stat, up = e.value > 0 }
      end
    elseif e.type == 9 then
      if who.hp > 0 then
        who.mods = who.mods or {}
        who.mods.counter = { add = e.value, turns = skill.turns + 1 }
        r[#r + 1] = { who = who, mod = "counter", up = true }
      end
    elseif status ~= nil then
      local had = was[who] and was[who].id == status
      local against = resistance(who, status)
      if not had and against < 999 then
        -- As in the original, what one resists makes it less likely for those after it, too
        value = math.floor(value * (999 - against) / 999)
        if rng(1000) <= value and struck[m] and who.hp > 0 and not (status == "ko" and alone(sides)) then
          if status == "ko" then
            hurt(who, who.hp)
          else
            who.status = { id = status, turns = skill.turns + 1 + gear(a, "turns") }
          end
          r[#r + 1] = { who = who, status = status, down = who.hp == 0 }
        end
      end
    end
  end
end

-- Heals (0x0225A8A4): one on several places gets it at each. Only what gives HP grows with a trait of the healer.
local function help(a, e, targets, r)
  for _, one in ipairs(targets) do
    local m = body(one)
    if m.hp > 0 and e.type == 0x10 then
      local n = e.percent and math.floor(m.stats.hp * e.value / 100) or e.value
      n = math.min(m.stats.hp - m.hp, n + math.floor(n * gear(a, "heal") / 100))
      m.hp = m.hp + n
      r[#r + 1] = { who = m, heal = n }
    elseif m.hp > 0 and e.type == 0x11 and m.sp >= 0 then
      local n = math.min(m.stats.sp - m.sp, Rules.heal(e, m.stats.sp))
      m.sp = m.sp + n
      r[#r + 1] = { who = m, sp = n }
    elseif m.status and (e.type == 0x14 or e.type == 0x13 and m.status.id == Combat.POISON) then
      m.status = nil
      r[#r + 1] = { who = m, cured = true }
    end
  end
end

-- Brings back who fell, with a share of the HP
local function revive(targets, e, r)
  for _, m in ipairs(targets) do
    if body(m).hp <= 0 and m.place == left(body(m)) then
      m = body(m)
      m.hp = math.min(m.stats.hp, math.max(1, math.floor(m.stats.hp * e.value / 100)))
      r[#r + 1] = { who = m, revived = true }
      r[#r + 1] = { who = m, heal = m.hp }
    end
  end
end

-- Strikes every place it covers, each for itself (0x022587F4). Answers the damage of each place that was hit.
local function strike(a, skill, power, targets, rng, r)
  local struck, sum = {}, 0
  for i, m in ipairs(targets) do
    local who = body(m)
    local n, mark = L.damage(a, who, skill, power, rng)
    local hit, crit = hits(a, who, skill, rng), critical(a, skill, rng)
    if crit then n = 2 * n end
    if who.guarding then n = math.floor(n / 2) end
    if a.ails or who.ails then n = Ails.damage(a, who, n) end
    n = Num.clamp(n, 1, 9999)
    if hit then
      struck[m], sum = n, sum + n
    end
    r[i] = hit and { who = who, damage = n, crit = crit, mark = mark } or { who = who, miss = true }
  end
  return struck, sum
end

-- Some strike back what hit them, every other time: 0.55 of all of it comes at once, also from one that falls with
-- exactly that hit (0x02259020). was: the HP before.
local function returned(targets, struck, was, rng)
  local sum, by = 0, {}
  for _, m in ipairs(targets) do
    local who = body(m)
    if struck[m] and was[who] >= struck[m] and who.mods and who.mods.counter and rng(100) <= 50 then
      sum, by[m] = sum + struck[m], true
    end
  end
  return sum > 0 and Num.clamp(whole(mul(single(0.55), sum)), 1, 9999) or 0, by
end

-- Who was hit may lose its next turn. The numbers are drawn at once, but it counts only for who still stands.
local function stagger(targets, struck, skill, rng, r)
  if (skill.stagger or 0) <= 0 then return end
  for _, m in ipairs(targets) do
    local who = body(m)
    if struck[m] then
      local against = resistance(who, Combat.STAGGER)
      local chance = against > 99 and 0 or math.floor(skill.stagger * (100 - against) / 100)
      if rng(100) <= chance and not who.stunned and who.hp > 0 then
        who.stunned = true
        r[#r + 1] = { who = who, status = Combat.STAGGER }
      end
    end
  end
end

local function without(list, one)
  local out = {}
  for _, m in ipairs(list) do
    if m ~= one then out[#out + 1] = m end
  end
  return out
end

L.throws = true
-- Some attacks of enemies throw one of the team out of the fight, if there is somebody in the reserve who can come in for
-- it (side.reserve) and it is not the last one: not one that struck back, and what else the skill does passes it by.
local function throw(a, targets, struck, by, skill, side, was, rng, r)
  if not a.enemy or (skill.throws or 0) <= 0 or not (side and side.reserve) then return end
  local standing, out = 0, nil
  for _, m in ipairs(side) do
    if (was[m] or m.hp) > 0 then standing = standing + 1 end
  end
  if standing < 2 then return end
  for _, m in ipairs(targets) do
    if struck[m] and not by[m] and rng(100) <= skill.throws and not out then out = m end
  end
  if out then r[#r + 1] = { who = out, thrown = true } end
  return out
end

-- Results as those of Combat.use. The order in which numbers are drawn is that of the original (0x02257738, 0x02258B98).
-- sides: everybody in the fight, { team, enemies }.
function L.use(a, skill, targets, rng, side, _, sides)
  local r, out = {}, nil
  a = body(a)
  if a.sp and a.sp >= 0 then a.sp = math.max(0, a.sp - L.cost(a, skill)) end
  local was, had, struck, from = {}, {}, {}, 1
  for _, m in ipairs(targets) do
    was[body(m)], had[body(m)], struck[m] = body(m).hp, body(m).status, true
  end
  local hit = skill.kind == 0 and Combat.effect(skill, 1)
  if hit then
    local sum
    struck, sum = strike(a, skill, hit.value, targets, rng, r)
    for i, m in ipairs(targets) do -- damage ends a sleep (0x0225C8F0)
      local who = body(m)
      if struck[m] then
        hurt(who, struck[m])
        r[i].down = who.hp == 0
        if who.status and who.status.id == Combat.SLEEP then who.status = nil end
      end
    end
    local hp, sp = Combat.effect(skill, 2), Combat.effect(skill, 3) -- half of it comes back; no one answers these
    from = 2
    if hp or sp then
      from = 3
      if sum > 0 then
        local half = math.floor(Num.clamp(sum, 2, 9999) / 2)
        if hp then
          half = math.min(half, a.stats.hp - a.hp)
          a.hp = a.hp + half
          r[#r + 1] = { who = a, heal = half }
        elseif a.sp >= 0 then
          a.sp = math.min(a.stats.sp, a.sp + half)
        end
      end
    else
      local back, by = returned(targets, struck, was, rng)
      stagger(targets, struck, skill, rng, r)
      out = throw(a, targets, struck, by, skill, side, was, rng, r)
      if back > 0 then
        hurt(a, back)
        r[#r + 1] = { who = a, damage = back, down = a.hp == 0 }
      end
    end
  end
  if out then targets = without(targets, out) end
  for i = from, #skill.effects do
    local e = skill.effects[i]
    if e.type == 0x12 then
      revive(targets, skill.effects[i + 1] or e, r)
      break
    elseif skill.kind == 2 then
      help(a, e, targets, r)
    else
      sideEffect(a, e, skill, targets, struck, had, rng, r, sides)
    end
  end
  return r
end

-- MP; a trait saves some percent of it (0x0223EC9C)
function L.cost(m, skill)
  local sp = skill.sp or 0
  return math.max(0, sp - math.floor(sp * gear(m, "cost") / 100))
end

-- running and enemies ---------------------------------------------------------
-- Two times out of three, whoever is faster (0x02252914). Of traits only that of the one who runs counts, of what they
-- wear all of it, in the reserve too.
L.RUN = 66
function L.canRun(m, _, rng, party, reserve)
  local n = L.RUN + sumOf(m, "run")
  for _, list in ipairs({ party or { m }, reserve or {} }) do
    for _, o in ipairs(list) do
      if o.hp > 0 then n = n + gear(o, "run") - sumOf(o, "run") end
    end
  end
  return n > rng(100) - 1
end

-- Some enemies run themselves once they have few HP left, every other time (0x02253EE8).
function L.fleesNow(m, rng)
  return (m.flees or 0) > 0 and m.hp <= math.floor(m.stats.hp * m.flees / 100) and rng(99) <= 50
end

-- How far what a skill covers can move to the left and to the right without leaving the field
local function room(skill)
  if skill.all then return 0, 0 end
  local lo, hi = 5, 1
  for place in pairs(Combat.covers(skill, { place = 3 })) do
    lo, hi = math.min(lo, place), math.max(hi, place)
  end
  return lo - 1, 5 - hi
end

-- The target for a skill whose middle is at a place, if it reaches somebody there
function L.targetAt(skill, side, at)
  local target = { place = at, enemy = side[1] and side[1].enemy }
  local first = Combat.reach(side, skill, target)[1]
  if not first or first == target then return nil end
  target.over = first
  for _, m in ipairs(side) do
    if m.place == at and m.hp > 0 then return m end
  end
  return target
end

-- The places where a skill reaches somebody: the middle and up to two steps to each side (0x02253D9C)
local function aims(skill, side)
  local list, toLeft, toRight = {}, room(skill)
  for _, step in ipairs({ 0, -1, -2, 1, 2 }) do
    local target = step >= -toLeft and step <= toRight and L.targetAt(skill, side, 3 + step)
    if target then list[#list + 1] = target end
  end
  return list
end

-- One of them, each as likely as the other
function L.aimAt(skill, side, rng)
  local list = aims(skill, side)
  if skill.all then return list[1] end
  return list[1] and list[rng(#list)]
end

-- What an enemy does (0x02253C58): one of its skills by how often it uses them, wherever it reaches somebody. MP is not
-- asked for.
function L.choose(a, own, foes, basic, rng)
  for _ = 1, 51 do
    local n, pick = rng(100), nil
    for _, s in ipairs(a.skills or {}) do
      n = n - (a.weights and a.weights[s.id] or 0)
      if n <= 0 then
        pick = s
        break
      end
    end
    local target = pick and L.aimAt(pick, pick.own and own or foes, rng)
    if target then return pick, target end
  end
  return basic, L.aimAt(basic, foes, rng)
end

-- "Auto" (0x02256E58) -----------------------------------------------------------
-- How many living places a skill covers there
local function covered(skill, side, at)
  local n, covers = 0, Combat.covers(skill, { place = at })
  for _, m in ipairs(side) do
    for place = left(m), left(m) + (m.wide or 1) - 1 do
      if m.hp > 0 and covers[place] then n = n + 1 end
    end
  end
  return n
end

local function onePlace(skill) return skill.targets == 0 or skill.targets == 4 end

-- Where it covers the most who stand, tried in the middle, to the left and to the right. With `must` (who needs it) only
-- where that one is covered, and it stays in the middle if it is not covered there (0x02250AAC).
local function most(skill, side, must)
  local toLeft, toRight = room(skill)
  local function has(place) return not must or Combat.covers(skill, { place = place })[must.place] or false end
  if not has(3) then return L.targetAt(skill, side, 3) end
  local at, best = 3, must and 0 or covered(skill, side, 3)
  local function try(place)
    local n = covered(skill, side, place)
    if n > best and has(place) then
      at, best = place, n
    end
  end
  for step = 1, toLeft do
    try(3 - step)
  end
  for step = must and -toLeft or 1, toRight do
    try(3 + step)
  end
  return L.targetAt(skill, side, at)
end

-- The last of its skills with this effect that it has the MP for
local function lastOf(a, effect)
  local found
  for _, s in ipairs(a.skills or {}) do
    if s.own and s.effects[1] and s.effects[1].type == effect and a.sp >= L.cost(a, s) then found = s end
  end
  return found
end

-- The best friends heal who has less than a third left and bring back the fallen first.
local function rescue(a, party)
  local heals, revives = lastOf(a, 0x10), lastOf(a, 0x12)
  local worst, share = nil, 100
  for _, m in ipairs(party) do
    local now = math.floor(100 * m.hp / m.stats.hp)
    if m.hp > 0 and m.hp < math.floor(m.stats.hp / 3) and now < share then
      worst, share = m, now
    end
  end
  if heals and worst then return heals, onePlace(heals) and worst or most(heals, party, worst) end
  local down
  for _, m in ipairs(party) do
    if m.hp <= 0 and (not down or m.stats.hp > down.stats.hp) then down = m end
  end
  if revives and down then return revives, onePlace(revives) and down or most(revives, party, down) end
end

-- What one of the team does by itself; nothing means that it guards. The cheapest attack; a friend of 100 takes the
-- strongest where one or two places are left and somebody of that side can have more HP than half of its own, and the
-- widest against more. No chance in it, except that places are tried by it.
function L.auto(a, party, foes)
  local best = friendship(a) >= 100
  if best then
    local skill, target = rescue(a, party)
    if skill then return skill, target end
  end
  local places, strong = 0, false
  for _, m in ipairs(foes) do
    if m.hp > 0 then places = places + (m.wide or 1) end
    strong = strong or m.stats.hp > math.floor(a.stats.hp / 2) -- fallen or not
  end
  local pick, value
  for _, s in ipairs(a.skills or {}) do
    local cost = L.cost(a, s)
    if not s.own and a.sp >= cost and aims(s, foes)[1] then
      local n = -cost
      if best and places >= 3 then
        n = 0
        for _ in pairs(Combat.covers(s, { place = 3 })) do
          n = n + 1
        end
      elseif best and strong then
        n = s.effects[1] and s.effects[1].value or 0
      end
      if not value or n > value then
        pick, value = s, n
      end
    end
  end
  if not pick then return nil end
  if not onePlace(pick) then return pick, most(pick, foes) end
  local first -- the first who stands, or who has next to nothing left
  for place = 0, 4 do
    for _, m in ipairs(foes) do
      if m.hp > 0 and place + 1 >= left(m) and place + 1 < left(m) + (m.wide or 1) and m.hp < (first or 999999) then
        first = place
      end
    end
  end
  return pick, first and L.targetAt(pick, foes, first + 1)
end

return L
