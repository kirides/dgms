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
local Fixes = require("src.fixes")
local L = setmetatable({}, { __index = Combat })

local STATUS = {
  [0x0A] = "ko",
  [0x0B] = Combat.CONFUSION,
  [0x0C] = Combat.POISON,
  [0x0D] = Combat.PARALYSIS,
  [0x0E] = Combat.SLEEP,
}
local STAT = { [5] = "atk", [6] = "def", [8] = "spd" }
L.LOYALTY = 30 -- of enemies

local body = Combat.body
local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end
local function friendship(m) return m.enemy and L.LOYALTY or m.loyalty or Rules.loyalty end
local function gear(m, key) return m.gear and m.gear[key] or 0 end

-- What a stat is now without traits and help: skills change this
local function current(m, key)
  m = body(m)
  local mod = m.mods and m.mods[key]
  return m.stats[key] - gear(m, key) + (mod and mod.add or 0)
end

-- What helps it: its traits, those beside it and, if somebody does, a fifth of its friendship
local function helped(m, key)
  m = body(m)
  local more = m.support and m.support[key] or 0
  return gear(m, key) + more + (more > 0 and math.floor(friendship(m) / 5) or 0)
end

-- beginning -------------------------------------------------------------------
-- An enemy may take two or three places. The others are parts of it as those of a large boss (src/combat.lua), but
-- without turns, HP and stats of their own.
local function widen(content, enemies)
  local sum, any = 0, false
  for _, m in ipairs(enemies) do
    local w = content.species[m.id].wild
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
  m.stunned = nil
  if m.main then return end
  m.shielded = Fixes.on(content.game, "defence")
  local sp = content.species[m.id]
  m.lends, m.stage = L.lends(content, m), sp.base and sp.base.stage or 0
  m.own = sp.wild and { hit = sp.wild.hit or 0, crit = sp.wild.crit or 0 } or nil
  m.flees = sp.wild and sp.wild.flees or 0
end

function L.begin(content, units)
  for _, m in ipairs(units) do
    enter(content, m)
  end
  units.acted, units.last, units.more = {}, nil, 0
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
  units.last, units.more = nil, 0
  L.support(units)
end

-- After every battle, won or not (0x0225357C): who fell gets up with 1 HP and is less of a friend, the others are more.
L.friends = true
function L.clear(units)
  Combat.clear(units)
  for _, m in ipairs(units) do
    m.stunned = nil
    if not m.enemy then
      local down = m.hp <= 0
      m.hp, m.loyalty = down and 1 or m.hp, Num.clamp(friendship(m) + (down and -4 or 1), 1, 100)
    end
  end
end

-- turn order ------------------------------------------------------------------
-- Each acts once in a round, the fastest first; a change of speed counts at once for those who still wait.
function L.steps(units) L.support(units) end

local function speed(m) return current(m, "spd") + helped(m, "spd") end

local function waiting(units, acted, hp)
  local best
  for _, m in ipairs(units) do
    if not m.main and not acted[m] and hp(m) > 0 and (not best or speed(m) > speed(best)) then best = m end
  end
  return best
end
local function hpOf(m) return m.hp end

-- How often it acts in a row (0x022518AC): only the very fast may do more than one thing.
local TIMES = { { 4, 1600, 25 }, { 3, 800, 35 }, { 2, 300, 45 } }
local function times(m, units, rng)
  local sum, n = 0, 0
  for _, o in ipairs(units) do
    if not o.main and (o.enemy or false) ~= (m.enemy or false) and o.hp > 0 then
      sum, n = sum + speed(o), n + 1
    end
  end
  local v = speed(m)
  local ahead = v - (n > 0 and math.floor(sum / n) or v)
  for _, t in ipairs(TIMES) do
    if rng(98) < (v - t[2]) / 10 and rng(99) <= t[3] + ahead then return t[1] end
  end
  return 1
end

function L.next(units, rng)
  L.support(units)
  units.acted, units.gone = units.acted or {}, nil
  local last = units.last
  if last and (units.more or 0) > 0 and last.hp > 0 then
    units.more = units.more - 1
    return last
  end
  local m = waiting(units, units.acted, hpOf)
  if not m then
    units.acted = {}
    m = waiting(units, units.acted, hpOf)
  end
  if not m then return nil end
  units.acted[m], units.last = true, m
  units.more = rng and times(m, units, rng) - 1 or 0
  return m
end

function L.preview(units, n)
  local out, acted = {}, {}
  if units.last and units.last.hp > 0 then
    for i = 1, math.min(n, units.more or 0) do
      out[i] = units.last
    end
  end
  for m in pairs(units.acted or {}) do
    acted[m] = true
  end
  while #out < n do
    local m = waiting(units, acted, hpOf)
    if m then
      out[#out + 1], acted[m] = m, true
    elseif next(acted) then
      acted = {}
    else
      break
    end
  end
  return out
end

-- start and end of a turn (0x02256BD4, 0x02251C54, 0x02251D18) -----------------
-- A chance that gets smaller with level and friendship
local function weakness(m, from, share) return from * (1 - (m.level / 25 + friendship(m) / share) / 10) end

function L.beginTurn(m, rng)
  m.protects = nil
  if m.stunned then
    m.stunned = nil
    return "stunned"
  end
  local id = m.status and m.status.id
  if id == Combat.SLEEP then return "asleep" end
  if id == Combat.PARALYSIS and rng(100) <= weakness(m, 55, 80) then return "paralysed" end
  if id == Combat.CONFUSION and rng(100) <= weakness(m, 80, 100) then return "confused" end
  if not m.enemy and friendship(m) < 50 and 70 - friendship(m) >= rng(100) - 1 then return "disobeys" end
end

local function hurt(m, n)
  m = body(m)
  if m.hp <= 0 then return end
  m.hp = Num.clamp(m.hp - n, 0, m.stats.hp)
  if m.hp == 0 then
    m.status, m.stunned = nil, nil
  end
end

-- Poison takes a tenth of the full HP, then what lasts for some turns is one turn older.
function L.endTurn(m)
  if m.hp <= 0 then return nil end
  local n
  if m.status and m.status.id == Combat.POISON then
    n = math.max(1, math.floor(m.stats.hp / 10))
    hurt(m, n)
  end
  if m.status then
    m.status.turns = m.status.turns - 1
    if m.status.turns <= 0 then m.status = nil end
  end
  for k, mod in pairs(m.mods or {}) do
    mod.turns = mod.turns - 1
    if mod.turns <= 0 then m.mods[k] = nil end
  end
  return n
end

-- A confused one turns its weakest attack against its own side: that skill and whom it is aimed at.
function L.confused(m, side, rng)
  local weak, power
  for _, s in ipairs(m.skills or {}) do
    local e = Combat.effect(s, 1)
    if s.kind == 0 and e and (not power or e.value < power) then
      weak, power = s, e.value
    end
  end
  if not weak then return nil end
  local skill = setmetatable({ own = true, sp = 0 }, { __index = weak })
  return skill, L.aimAt(skill, side, rng)
end

-- skills ----------------------------------------------------------------------
-- Does it hit? (0x02250F58)
local function hits(a, d, skill, rng)
  if a.status and a.status.id == Combat.CONFUSION and rng(100) > 50 then return false end
  local acc = skill.acc + (a.own and a.own.hit or 0) + gear(a, "hit")
  acc = acc + 2.2 * (friendship(a) / 10 - 3) + a.level / 5 + (a.level - d.level) / 4
  local evades = d.level / 20 + (d.eva or 0) + 1.4 * (friendship(d) / 10 - 3)
  return acc * (1 - evades / 100) * (0.89 + 0.01 * rng(20)) > rng(100) - 1
end

L.STAGES = { [0] = 0, 0.9, 0.95, 1, 1.05, 1.1, 1.15 } -- the higher the stage of the attacker, the more (0x0225F298)

-- Damage of one hit (0x02251478, 0x02251250, 0x0225138C), and whether it is critical. What skills do to the defence
-- does not change it in the original: the program asks for the defence the target came with. With the fix "defence"
-- (src/fixes.lua; m.shielded) it counts, as it does for the attack.
function L.damage(a, d, skill, power, rng)
  local atk = (1 + (5 + (a.degree or 0) / 3) / 90)
    * (2 * power + current(a, "atk") + helped(a, "atk"))
    * (1 + a.level / 180)
    * (2 + power / 16)
    / 4
    * (0.94 + 0.01 * rng(10))
  local def = ((d.shielded and current(d, "def") or d.stats.def - gear(d, "def")) + helped(d, "def"))
    * (1 + d.level / 120)
    * (1 + (5 + (d.degree or 0) / 2) / 65)
  local against = d.resist and d.resist[skill.element] or 500
  if against < 500 then atk = atk * 1.5 end
  if against > 500 then def = def * 1.65 end
  local n = Num.clamp(whole((atk - def) * (L.STAGES[a.stage or 3] or 1)), 1, 9999)
  local crit = math.floor(a.level / 24) + skill.crit + (a.own and a.own.crit or 0) + gear(a, "crit") > rng(100) - 1
  if crit then n = math.min(9999, 2 * n) end
  if d.guarding then n = math.max(1, math.floor(n / 2)) end
  return n, crit, against ~= 500 and (against < 500 and "weak" or "resist") or nil
end

local function resistance(m, id) return m.gear and (m.gear.immune[id] and 999 or m.gear.statusResist[id]) or 0 end

-- A skill changes what is left of the stat, so the same one twice does more; how long that lasts goes by the first.
local function change(m, key, percent, turns)
  m = body(m)
  m.mods = m.mods or {}
  local mod = m.mods[key] or { add = 0, turns = turns + 1 }
  mod.add = mod.add + whole(current(m, key) * percent / 100)
  m.mods[key] = mod
end

-- had: the status it had before the hit; the same one does not begin again
local function sideEffects(a, m, skill, rng, r, had)
  local who = body(m)
  for _, e in ipairs(skill.effects) do
    if who.hp <= 0 and e.type ~= 0x12 then return end
    local stat, status = STAT[e.type], STATUS[e.type]
    if stat then
      change(who, stat, e.value, skill.turns)
      r[#r + 1] = { who = who, mod = stat, up = e.value > 0 }
    elseif e.type == 9 then
      who.mods = who.mods or {}
      who.mods.counter = { add = e.value, turns = skill.turns + 1 }
      r[#r + 1] = { who = who, mod = "counter", up = true }
    elseif status ~= nil then
      local value = e.value * (999 - math.min(999, resistance(who, status))) / 999
      local new = status == "ko" or had ~= status and not (who.status and who.status.id == status)
      if new and value > rng(1000) - 1 then
        if status == "ko" then
          hurt(who, who.hp)
        else
          who.status = { id = status, turns = skill.turns + 1 + gear(a, "turns") }
        end
        r[#r + 1] = { who = who, status = status, down = who.hp == 0 }
      elseif skill.kind ~= 0 then
        r[#r + 1] = { who = who, miss = true }
      end
    end
  end
end

local function more(a, n) return math.min(9999, n + math.floor(n * gear(a, "heal") / 100)) end

local function help(a, m, skill, r)
  m = body(m)
  local revived = false
  for _, e in ipairs(skill.effects) do
    if e.type == 0x12 and m.hp <= 0 then
      revived = true
      r[#r + 1] = { who = m, revived = true }
    elseif e.type == 0x10 and (m.hp > 0 or revived) then
      local n = e.percent and math.floor(m.stats.hp * e.value / 100) or e.value
      n = math.min(m.stats.hp - m.hp, more(a, n))
      m.hp = m.hp + n
      r[#r + 1] = { who = m, heal = n }
    elseif e.type == 0x11 and m.hp > 0 and m.sp >= 0 then
      local n = math.min(m.stats.sp - m.sp, more(a, Rules.heal(e, m.stats.sp)))
      m.sp = m.sp + n
      r[#r + 1] = { who = m, sp = n }
    elseif m.status and (e.type == 0x14 or e.type == 0x13 and m.status.id == Combat.POISON) then
      m.status = nil
      r[#r + 1] = { who = m, cured = true }
    end
  end
  if revived then m.hp = math.max(1, m.hp) end
end

-- Skills that strike nobody: they heal, help, or harm in another way
local function assist(a, skill, targets, rng, r)
  for _, m in ipairs(Combat.whole(targets)) do
    if skill.kind == 2 then
      help(a, m, skill, r)
    elseif skill.own or hits(a, body(m), skill, rng) then
      sideEffects(a, m, skill, rng, r)
    else
      r[#r + 1] = { who = body(m), miss = true }
    end
  end
end

-- One hit of the skill at m with everything that follows. Answers the damage, and what m strikes back. Damage ends a
-- sleep (0x0225C8F0). One on several places is hurt at each of them, but the rest happens to it only once
-- (0x0225A324, 0x0225A6B8). was: the status each one had when the skill began; it takes effect at all places at once.
local function strike(a, m, skill, power, rng, r, was, done)
  local who, returned = body(m), 0
  if not hits(a, who, skill, rng) then
    r[#r + 1] = { who = who, miss = true }
    return 0, 0
  end
  local dmg, crit, mark = L.damage(a, who, skill, power, rng)
  hurt(who, dmg)
  r[#r + 1] = { who = who, damage = dmg, crit = crit, mark = mark, down = who.hp == 0 }
  if who.hp == 0 then return dmg, 0 end
  if who.mods and who.mods.counter and rng(100) <= 50 then returned = math.max(1, math.floor(dmg * 0.55)) end
  local had = was[who]
  if had and had.id == Combat.SLEEP and who.status == had then who.status = nil end
  if not done[who] then sideEffects(a, m, skill, rng, r, had and had.id) end
  done[who] = true
  local stun = (skill.stagger or 0) * (100 - math.min(100, resistance(who, Combat.STAGGER))) / 100
  if who.hp > 0 and not who.stunned and stun > rng(100) - 1 then
    who.stunned = true
    r[#r + 1] = { who = who, status = Combat.STAGGER }
  end
  return dmg, returned
end

-- Results as those of Combat.use.
function L.use(a, skill, targets, rng)
  local r = {}
  a = body(a)
  if a.sp and a.sp >= 0 then a.sp = math.max(0, a.sp - L.cost(a, skill)) end
  local hit = skill.kind == 0 and Combat.effect(skill, 1)
  if not hit then
    assist(a, skill, targets, rng, r)
    return r
  end
  local hp, sp = Combat.effect(skill, 2), Combat.effect(skill, 3) -- percent of the damage that comes back
  local back, returned, was, done = 0, 0, {}, {}
  for _, m in ipairs(targets) do
    was[body(m)] = body(m).status
  end
  for _, m in ipairs(targets) do -- each place of a wide one for itself
    if body(m).hp > 0 then
      local dmg, own = strike(a, m, skill, hit.value, rng, r, was, done)
      returned = returned + own
      if hp then back = back + math.floor(dmg * hp.value / 100) end
      if sp and a.sp >= 0 then a.sp = math.min(a.stats.sp, a.sp + math.floor(dmg * sp.value / 100)) end
    end
  end
  if back > 0 then
    back = math.min(back, a.stats.hp - a.hp)
    a.hp = a.hp + back
    r[#r + 1] = { who = a, heal = back }
  end
  if returned > 0 then
    hurt(a, returned)
    r[#r + 1] = { who = a, damage = returned, down = a.hp == 0 }
  end
  return r
end

-- MP; a trait saves some percent of it
function L.cost(m, skill)
  local sp = skill.sp or 0
  return math.max(0, math.floor(sp * (100 - gear(m, "cost")) / 100))
end

-- running and enemies ---------------------------------------------------------
-- Two times out of three, whoever is faster (0x02252914). party: all their traits count.
L.RUN = 66
function L.canRun(m, _, rng, party)
  local n = L.RUN
  for _, o in ipairs(party or { m }) do
    if o.hp > 0 then n = n + gear(o, "run") end
  end
  return n > rng(100) - 1
end

-- Some enemies run themselves once they have few HP left, every other time.
function L.fleesNow(m, rng) return (m.flees or 0) > 0 and 100 * m.hp / m.stats.hp < m.flees and rng(100) <= 50 end

-- One of the places where a skill reaches somebody, each as likely as the other
function L.aimAt(skill, side, rng)
  local list = {}
  for at = 1, skill.all and 1 or 5 do
    local target = { place = skill.all and 3 or at, enemy = side[1] and side[1].enemy }
    local first = Combat.reach(side, skill, target)[1]
    if first and first ~= target then
      target.over = first
      for _, m in ipairs(side) do
        if m.place == target.place and m.hp > 0 then target = m end
      end
      list[#list + 1] = target
    end
  end
  return list[1] and list[rng(#list)]
end

-- What an enemy does: one of its skills by how often it uses them, wherever it reaches somebody. MP is not asked for.
function L.choose(a, own, foes, basic, rng)
  local total, list = 0, {}
  for _, s in ipairs(a.skills or {}) do
    local weight = a.weights and (a.weights[s.id] or 0) or 1
    local target = weight > 0 and L.aimAt(s, s.own and own or foes, rng)
    if target then
      total = total + weight
      list[#list + 1] = { s, target, weight }
    end
  end
  if total == 0 then return basic, L.aimAt(basic, foes, rng) end
  local n = rng(total)
  for _, one in ipairs(list) do
    n = n - one[3]
    if n <= 0 then return one[1], one[2] end
  end
end

return L
