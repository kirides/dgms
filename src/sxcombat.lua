-- The rules of a fight in Digimon Story: Super Xros Wars (overlay 0, addresses at each part). Three of the team stand in
-- front and three behind them, and all six act once in a round, the fastest first. Enemies reach only those in front;
-- who stands behind does half the damage. Several together can use a DigiXros. Same functions with the same arguments and
-- results as in src/combat.lua, so the battle does not care; game.law names the file.
--
-- *Ours:* the original asks for the commands of all six at the beginning of a round, this battle asks each one when its
-- turn comes. Whoever guards is the first of its round there; here the guard lasts until its next turn.
--
-- A fighter has besides: loyalty (friendship, 0 to 1000), rear = true behind the others, sx = what it wears and its
-- traits do about states (see `adds` in src/rom/superxros.lua), left = how often an enemy still acts in this turn.
local Combat = require("src.combat")
local Rules = require("data.rules")
local Num = require("src.num")
local Ails = require("src.ails")
local World = require("src.sxworld")
local State = require("src.state")
local L = setmetatable({}, { __index = Combat })

L.rear = true -- those who wait in other games stand behind the team here, and act
L.friends = true -- a battle does not change friendship
function L.hits(skill) return skill.parts and #skill.parts or 1 end

local body = Combat.body
local function friendship(m) return m.enemy and 0 or m.loyalty or Rules.loyalty end
local function gear(m, key) return m.gear and m.gear[key] or 0 end
-- Cuts off what is behind the point, or behind the first or second number after it (0x021F459C), in numbers of 32 bits
-- as the original: 1.15 * 100 is 115 there and a little less with more bits
local single = Num.single
local function cut(v, n)
  local by = 10 ^ (n or 0)
  v = single(single(v) * by)
  return single((v < 0 and math.ceil(v) or math.floor(v)) / by)
end
local function roll(rng, n) return rng(n) - 1 end -- 0 to n - 1

-- who takes part --------------------------------------------------------------
local LISTS = { "guard", "immune", "gives", "more", "team" }
local function gather(content, m)
  local out = { wornmore = {}, wornguard = {} } -- what comes of things counts apart in some places
  for _, k in ipairs(LISTS) do
    out[k] = {}
  end
  local function add(from)
    for _, k in ipairs(LISTS) do
      for key, v in pairs(from and from[k] or {}) do
        out[k][key] = (out[k][key] or 0) + (tonumber(v) or 1)
      end
    end
  end
  for _, t in ipairs(m.traits or {}) do
    add(content.traits and content.traits[t])
  end
  for _, id in pairs(m.equip or {}) do
    local it = content.items and content.items[id]
    add(it)
    for _, k in ipairs({ "more", "guard" }) do
      for key, v in pairs(it and it[k] or {}) do
        out["worn" .. k][key] = (out["worn" .. k][key] or 0) + v
        if k == "more" then out.more[key] = out.more[key] - v end
      end
    end
  end
  return out
end

-- What an enemy leaves depends on its kind (0x020E4320): one thing of a few, but nothing of the story and no DigiScore
-- that one has already (0x02053B3C).
function L.prepare(content, enemies, state, rules)
  for _, m in ipairs(enemies) do
    m.mute = rules and rules.noMelody
    local wild = m.wild or content.species[m.id].wild
    local leaves, list = wild and wild.leaves or {}, { of = 0 }
    for _, l in ipairs(leaves) do
      local it = content.items[l.item]
      if it and ((it.kind or 0) < 3 or not state or (state.items[l.item] or 0) == 0) then
        list.of = list.of + 1000 * l.weight
        list[#list + 1] = { item = l.item, weight = leaves.chance * l.weight }
      end
    end
    m.loot = #list > 0 and { own = list } or nil
  end
end

-- Takes the melodies of those who left them. Answers their names.
function L.won(state, content, enemies)
  local out = {}
  for _, m in ipairs(enemies) do
    if m.sings and not m.fled then
      World.melody(state, content, content.species[m.id].of or m.id, 1)
      out[#out + 1] = m.name
    end
  end
  return out
end

function L.clear(units)
  Combat.clear(units)
  for _, m in ipairs(units) do
    m.sx, m.again, m.left, m.sings = nil, nil, nil, nil
    m.finale, m.sure = nil, nil
  end
end

-- The last boss has rules of its own, see `finale` in data/games/xrosblue/game.lua
local function finale(content, units)
  local def, boss = content.game and content.game.finale, nil
  for _, m in ipairs(units) do
    if def and m.enemy and m.id == def.id then boss = m end
  end
  if not boss then return nil end
  local skill, parts = content.skills[def.strikes[1]], {}
  for id = def.strikes[1], def.strikes[2] do
    parts[#parts + 1] = content.skills[id]
  end
  local function text(i) return content.message(def.texts[1], def.texts[i]) end
  local f = { round = 0, calls = text(2), warns = text(4) }
  f.into = content.species[def.into].wild
  f.skills = State.skills(content, f.into, 99)
  f.all = { parts = parts, all = true, targets = 31, name = text(3) .. " " .. skill.name }
  setmetatable(f.all, { __index = skill })
  boss.finale = f
  for _, m in ipairs(units) do
    m.sure = not m.enemy and m.id == def.ally or nil
  end
  return f
end

-- After a turn: what somebody says, and whether the boss has changed
function L.after(a, units)
  local f = a.finale
  if not f or a.hp <= 0 or (a.left or 0) > 0 then return nil end
  if not f.changed and a.hp < math.floor(a.stats.hp / 2) then
    f.changed = true
    for _, k in ipairs({ "atk", "def", "spirit", "spd" }) do
      a.stats[k] = f.into[k]
    end
    a.level, a.times, a.skills, a.weights = f.into.level, f.into.times, f.skills, f.into.weights
    return a.name .. ": " .. f.calls, true
  end
  if f.round % 4 ~= 2 then return nil end
  for _, m in ipairs(units) do
    if m.sure and m.hp > 0 then return m.name .. ": " .. f.warns end
  end
end

function L.begin(content, units)
  L.clear(units)
  for _, m in ipairs(units) do
    m.sx = gather(content, m)
    local wild = m.enemy and (m.wild or content.species[m.id].wild)
    if wild then
      m.times, m.catch, m.flees, m.slips = wild.times or 1, wild.melody, wild.flees, wild.slips
    end
    local own = wild or content.species[m.id].base or {} -- without what is worn, which counts in another way
    m.dodge, m.aim = own.eva, own.aim
  end
  units.acted, units.finale = {}, finale(content, units)
end

-- The EXP is shared by those of the six who still stand, the money is not (0x021F5DB8)
function L.reward(team, key, n)
  local more, able = 0, 0
  for _, m in ipairs(team) do
    if key == "money" then more = more + gear(m, "money") end
    if m.hp > 0 then able = able + 1 end
  end
  if key == "exp" then return math.max(1, math.floor(n / math.max(1, able))) end
  return math.floor(n * (100 + more) / 100)
end
-- ... and each has more of it by what it wears and its traits
function L.share(m, n) return math.floor(n * (100 + gear(m, "exp")) / 100) end
L.things = 3 -- one of each enemy

-- stats -----------------------------------------------------------------------
-- What skills do adds up in two parts, what raises and what lowers it; each lasts as long as its first change said
-- (0x021FC23C). Never below 1 nor above four times what it was (0x021F4520).
local function current(m, key)
  m = body(m)
  local base = m.stats[key]
  local up, down = m.mods and m.mods[key], m.mods and m.mods[key .. "-"]
  local v = Num.clamp(base * (1 + (up and up.part or 0) + (down and down.part or 0)), 1, 4 * base)
  return m.ails and Ails.stat(m, key, v) or v
end

local function change(m, key, percent, turns)
  m.mods = m.mods or {}
  local slot = percent < 0 and key .. "-" or key
  local mod = m.mods[slot] or { add = 0, part = 0, turns = turns }
  mod.part = mod.part + percent / 100
  m.mods[slot] = mod
end

-- turns -----------------------------------------------------------------------
-- The fastest first (0x021F3F94). Two as fast: the higher level, then the place.
function L.steps() end
local function speed(m) return current(m, "spd") + 0.01 * (m.level or 1) + 0.001 * (5 - (m.place or 0)) end

-- first: true or false when the enemies or the team come before the others in this round
local function waiting(units, acted, first)
  local best
  local function before(m)
    if not best then return true end
    local a, b = (m.enemy or false) == first, (best.enemy or false) == first
    if first ~= nil and a ~= b then return a end
    return speed(m) > speed(best)
  end
  for _, m in ipairs(units) do
    if not m.main and not acted[m] and m.hp > 0 and before(m) then best = m end
  end
  return best
end

function L.surprise(units, enemies) units.first = enemies end

-- Strong enemies act up to four times in a row (+0x1A of their record).
function L.next(units)
  local last = units.last
  units.acted = units.acted or {}
  if last and (last.left or 0) > 0 and last.hp > 0 then
    last.again = true
    return last
  end
  local m = waiting(units, units.acted, units.first)
  if not m then
    units.acted, units.first = {}, nil
    if units.finale then units.finale.round = units.finale.round + 1 end
    m = waiting(units, units.acted)
  end
  if not m then return nil end
  units.acted[m], units.last = true, m
  m.left, m.again = (m.times or 1) - 1, nil
  return m
end

function L.preview(units, n)
  local out, acted, first = {}, {}, units.first
  for m in pairs(units.acted or {}) do
    acted[m] = true
  end
  while #out < n do
    local m = waiting(units, acted, first)
    if m then
      out[#out + 1], acted[m] = m, true
    elseif next(acted) then
      acted, first = {}, nil
    else
      break
    end
  end
  return out
end

-- One in front and one behind trade places; each keeps whether it has acted. St.swap has given them their places.
function L.replace(_, _, old, new)
  old.rear, new.rear = new.rear, old.rear
  old.guarding, old.protects = nil, nil
end

function L.protect(_, m)
  m.protects, m.guarding = m.place, true
end
function L.guards() end
function L.support() end

-- A turn begins. States last for so many turns of their own (0x021FF774); with the last one they are over before it
-- acts.
function L.beginTurn(m, rng)
  if m.again then
    m.again, m.left = nil, m.left - 1
  else
    for k, mod in pairs(m.mods or {}) do
      mod.turns = mod.turns - 1
      if mod.turns <= 0 then m.mods[k] = nil end
    end
    m.protects, m.guarding = nil, nil
  end
  local s = m.status
  if not s then return nil end
  s.turns = s.turns - 1
  if s.turns <= 0 then
    m.status = nil
  elseif s.id == Combat.SLEEP then
    return "asleep"
  elseif s.id == Combat.CONFUSION then
    return "confused"
  elseif s.id == Combat.PARALYSIS then -- 0x021F460C
    local stuck = 60 + roll(rng, 11) - 5 - (1 + m.level / 9) - (1 + current(m, "def") / 160)
    if stuck >= rng(100) then return "paralysed" end
  end
end
function L.endTurn() end -- poison hurts at once

-- skills ----------------------------------------------------------------------
-- MP; traits save some of it (0x021F73F8)
function L.cost(m, skill) return math.floor((skill.sp or 0) * math.max(0, 100 - math.abs(gear(body(m), "cost"))) / 100) end

-- Of two values of who strikes or is hit a skill takes a mixture (0x021F4D04, 0x021F4DD4).
local MIX = { [0] = { 1, 0 }, { 0.3, 0.7 }, { 0.65, 0.35 } }
local AGAINST = { [0] = { 1, 0 }, { 0.4, 0.6 }, { 0.7, 0.3 } }
local function mixed(m, key, mix)
  if mix[2] == 0 then return cut(current(m, key)) end
  return cut(single(single(single(mix[1]) * current(m, key)) + single(single(mix[2]) * current(m, "spirit"))))
end

-- How strong it hits: with a DigiXros the more the more take part, and the higher their levels (0x021F4EEC)
local function attack(a, skill, value)
  local with, levels = skill.recipe, 0
  if with then value = math.floor(value * 70 / 100) end
  local v = mixed(a, "atk", MIX[skill.look] or MIX[0]) + 3.5 * value
  v = single(single(v * cut(2 + value / 16, 2)) * cut(1 + a.level / 240, 2)) / 4
  for _, m in ipairs(with and a.together or {}) do
    levels = levels + m.level
  end
  return cut(single(v * cut(1 + (with and #with or 0) / 10, 1)) * cut(1 + levels / 1485, 2))
end

-- Without a skill (0x021F5878)
local function plain(a)
  local hp = a.stats.hp
  local v = current(a, "atk") + hp / 11 + 3.5 * (20 + hp / 300)
  return cut(single(single(single(v) * cut(2 + (20 + hp / 400) / 16, 2)) * cut(1 + a.level / 240, 2)) / 4)
end

local function defence(d, skill)
  local v = mixed(d, "def", AGAINST[skill.look] or AGAINST[0])
  return cut(single(v * cut(1 + d.level / 110, 2)) + single(current(d, "spd") / 12))
end

-- 0x021F516C, and what comes after it in 0x021F5BFC. Answers the damage and "weak" or "resist".
function L.damage(a, d, skill, value, rng, crit, element)
  local n = (skill.plain and plain(a) or attack(a, skill, value)) - defence(d, skill)
  n = single(n * cut(1 + single(single(single(8.8) + single(friendship(a) / 10)) / 89), 1))
  n = single(n * cut(1 - friendship(d) / 1800, 2))
  n = cut(Num.clamp(single(n * single(single(0.99) + single(single(0.01) * roll(rng, 4)))), 1, 99999))
  if skill.plain then return n end
  if crit then n = math.floor(n * 3 / 2) end
  local against, mark = d.resist and d.resist[element or skill.element] or 500, nil
  if against > 500 then
    n, mark = math.floor(n / 4), "resist"
  elseif against < 500 then
    n, mark = 2 * n, "weak"
  end
  n = math.max(1, n)
  if d.guarding then n = math.max(1, math.floor(n / 2)) end
  if a.rear then n = math.max(1, math.floor(n / 2)) end
  if skill.recipe then n = math.max(1, math.floor(n / 3)) end
  return n, mark
end

-- 0x021F4918, 0x021F4A88, 0x021F4BDC
local PLAIN_HITS = 75
local function hits(a, d, skill, rng)
  if skill.plain then return rng(100) <= PLAIN_HITS end
  local acc = skill.acc + a.level / 2 + current(a, "spirit") / 30 + friendship(a) / 24
  acc = acc + gear(a, "hit") + (a.aim or 0) + (a.level - d.level) / 4
  local quick = cut(friendship(d) / 90, 2) + cut(current(d, "spd") / 80, 2) + (d.dodge or 0) + cut(d.level / 6, 2)
  acc = acc * (1 - cut(quick / 100, 2)) * (1 - cut(gear(d, "eva") / 120, 2)) * (0.98 + 0.01 * roll(rng, 5))
  if d.status then acc = acc + 30 end
  if a.status and a.status.id == Combat.BLIND then acc = acc * 0.3 end
  return acc >= roll(rng, 101)
end

-- 0x021F55D4
local function critical(a, skill, rng)
  if skill.plain then return false end
  if a.sure then return roll(rng, 101) < 91 end
  return skill.crit + 1 + cut(a.level / 16) + cut(friendship(a) / 75) + gear(a, "crit") >= roll(rng, 101)
end

-- Does a state take hold? (0x021F5FAC) kind: a key of `sx`, nil where nothing protects from it
local NONE = {}
local function takes(a, d, chance, kind, rng, team)
  local from, to = a.sx or NONE, d.sx or NONE
  local n, less = chance + cut(a.level / 6) + cut(current(a, "spirit") / 99), cut(d.level / 9)
  if kind then
    if to.immune and to.immune[kind] then return false end
    n = n + (from.gives and from.gives[kind] or 0)
    less = less + (to.guard and to.guard[kind] or 0)
    for _, m in ipairs(team or NONE) do
      less = less + (m.sx and m.sx.team[kind] or 0)
    end
  end
  return n - less >= roll(rng, 101)
end

-- Poison and what takes HP or MP away (0x021F52E4)
local function bite(a, d, value, kind)
  local function part(m, list) return m.sx and (m.sx[list][kind] or 0) / 100 or 0 end
  local n = value * cut(1 + a.level / 330, 2) * cut(1 + friendship(a) / 1600, 2)
  n = n * cut(1 + part(a, "more"), 2) * cut(1 + part(a, "wornmore"), 2) * cut(1 - part(d, "wornguard"), 2)
  return math.max(1, cut(n))
end

local function hurt(m, n)
  m = body(m)
  m.hp = Num.clamp(m.hp - n, 0, m.stats.hp)
  if m.hp == 0 then
    m.status, m.mods = nil, nil
  end
end

-- Who falls may leave its melody (0x021F5758), more likely by what it is weak against.
local MELODIES = 27
local function sings(a, d, skill, mark, rng)
  if not d.enemy or not d.catch or d.mute or d.hp > 0 or d.sings ~= nil then return end
  local n = d.catch + gear(a, "melody") + cut(a.level / 6)
  for _, e in ipairs(skill.does or NONE) do
    if e.kind == MELODIES then n = n + e.chance end
  end
  n = n + (mark == "weak" and 50 or mark == "resist" and -50 or 0)
  d.sings = roll(rng, 101) <= n
end

local STAT = { [6] = "atk", [7] = "spirit", [8] = "spd", [9] = "def" }
local STATE = { [10] = Combat.PARALYSIS, [11] = Combat.SLEEP, [12] = Combat.CONFUSION, [13] = Combat.BLIND }
local CURES = { [21] = Combat.PARALYSIS, [22] = Combat.SLEEP, [23] = Combat.CONFUSION, [24] = Combat.BLIND }
local DRAIN, SIP, SHUFFLE, POISON, CURSE, HEAL, MANA, CURE, REVIVE = 14, 15, 16, 17, 18, 19, 20, 25, 26

local function living(list)
  local n = 0
  for _, m in ipairs(list) do
    if m.hp > 0 then n = n + 1 end
  end
  return n
end

-- One strike on everybody it reaches (0x021F5BFC). hit[m]: nil the first time, then whether that one struck
local function strike(a, skill, e, targets, rng, r, hit)
  for _, m in ipairs(targets) do
    if m.hp > 0 and hit[m] ~= false then
      hit[m] = hits(a, m, skill, rng)
      if hit[m] then
        local crit = critical(a, skill, rng)
        local n, mark = L.damage(a, m, skill, e.value, rng, crit, e.kind + 1)
        if a.ails or m.ails then n = Ails.damage(a, m, n) end
        hurt(m, n)
        if m.status and m.status.id == Combat.SLEEP then m.status = nil end -- it wakes up
        r[#r + 1] = { who = m, damage = n, crit = crit, mark = mark, down = m.hp == 0 }
        sings(a, m, skill, mark, rng)
      else
        r[#r + 1] = { who = m, miss = true }
      end
    end
  end
end

-- What takes HP or MP from one and gives them to the other; less = false where it has no end of them
local function take(a, m, key, n, r)
  if m[key] >= 0 then
    n = math.min(m[key], n)
    if key == "hp" then
      hurt(m, n)
      r[#r + 1] = { who = m, damage = n, down = m.hp == 0 }
    else
      m.sp = m.sp - n
    end
  end
  if a[key] < 0 then return end
  n = math.min(n, a.stats[key] - a[key])
  a[key] = a[key] + n
  r[#r + 1] = { who = a, [key == "hp" and "heal" or "sp"] = n }
end

-- Everything else a skill does to one it reaches
local function works(a, m, skill, e, rng, r, side, own)
  local k = e.kind
  if k == REVIVE then
    if m.hp > 0 then return end
    m.hp = math.max(1, math.floor(m.stats.hp * e.value / 100))
    r[#r + 1] = { who = m, revived = true }
    r[#r + 1] = { who = m, heal = m.hp }
  elseif m.hp <= 0 then -- nothing else helps
    return
  elseif STAT[k] then
    if own or takes(a, m, e.chance, nil, rng) then
      change(m, STAT[k], e.value, skill.turns)
      r[#r + 1] = { who = m, mod = STAT[k], up = e.value > 0 }
    end
  elseif STATE[k] then
    local id = STATE[k]
    if (not m.status or m.status.id ~= id) and takes(a, m, e.chance, id, rng, side) then
      m.status = { id = id, turns = skill.turns + gear(a, "turns") }
      r[#r + 1] = { who = m, status = id }
    end
  elseif k == DRAIN or k == SIP then
    local kind = k == DRAIN and "drain" or "sip"
    if takes(a, m, e.chance, kind, rng, side) then
      take(a, m, k == DRAIN and "hp" or "sp", bite(a, m, e.value, kind), r)
    end
  elseif k == SHUFFLE then
    if side.behind and living(side) > 1 and takes(a, m, e.chance, "shuffle", rng, side) then
      r[#r + 1] = { who = m, thrown = true }
    end
  elseif k == POISON then
    if takes(a, m, e.chance, Combat.POISON, rng, side) then
      local n = bite(a, m, e.value, Combat.POISON)
      hurt(m, n)
      r[#r + 1] = { who = m, status = Combat.POISON }
      r[#r + 1] = { who = m, damage = n, down = m.hp == 0 }
    end
  elseif k == CURSE then
    if takes(a, m, e.chance, "curse", rng, side) then
      hurt(m, m.hp)
      r[#r + 1] = { who = m, status = "ko", down = true }
    end
  elseif k == HEAL then -- 0x021F5520
    local n = cut(e.value * cut(1 + gear(a, "heal") / 100, 2) * cut(1 + current(a, "spirit") / 1500, 2))
    n = math.min(m.stats.hp - m.hp, n)
    m.hp = m.hp + n
    r[#r + 1] = { who = m, heal = n }
  elseif k == MANA then
    if m.sp < 0 then return end
    local n = math.min(m.stats.sp - m.sp, e.value)
    m.sp = m.sp + n
    r[#r + 1] = { who = m, sp = n }
  elseif m.status and (k == CURE or CURES[k] == m.status.id) then
    m.status = nil
    r[#r + 1] = { who = m, cured = true }
  end
end

local function anyone(list, rng)
  local out = {}
  for _, m in ipairs(list) do
    if m.hp > 0 then out[#out + 1] = m end
  end
  return #out > 0 and out[rng(#out)] or nil
end

-- side: those it was aimed at; side.behind: somebody stands there with whom one can trade places
function L.use(a, skill, targets, rng, side)
  local r, hit, struck = {}, {}, false
  a = body(a)
  if skill.parts then -- each on somebody else (0x021FE78C)
    r.strikes = {}
    for _, part in ipairs(skill.parts) do
      local m, from = anyone(targets, rng), #r + 1
      if not m then break end
      for _, one in ipairs(L.use(a, part, { m }, rng, side)) do
        r[#r + 1] = one
      end
      local after = { { who = m, hp = m.hp, sp = m.sp, status = m.status } }
      r.strikes[#r.strikes + 1] = { on = { m }, from = from, to = #r, after = after }
    end
    return r
  end
  if a.sp and a.sp >= 0 then a.sp = math.max(0, a.sp - L.cost(a, skill)) end
  local own = (targets[1] and targets[1].enemy or false) == (a.enemy or false)
  for _, e in ipairs(skill.does or NONE) do
    if e.kind <= 5 then
      struck = true
      strike(a, skill, e, targets, rng, r, hit)
    else
      for _, m in ipairs(targets) do
        if not struck or hit[m] then
          works(a, m, skill, e, rng, r, side, own)
          sings(a, m, skill, nil, rng)
        end
      end
    end
  end
  if skill.plain and not a.enemy and r[1] and r[1].damage then -- it hurts itself as well (0x02203930)
    local n = math.max(1, math.floor(r[1].damage * 7 / 10))
    hurt(a, n)
    r[#r + 1] = { who = a, damage = n, down = a.hp == 0 }
  end
  return r
end

-- DigiXros --------------------------------------------------------------------
-- Those of the team that a DigiXros needs, or nil while one of them is not there. ready: all of them can take part now
-- (0x021F688C): they stand, nothing ails them, and who begins it is in front.
function L.partners(a, skill, team)
  local out, ready = {}, not a.rear
  for _, id in ipairs(skill.recipe) do
    local found
    for _, m in ipairs(team) do
      if m.id == id and not (found and found.hp > 0) then found = m end
    end
    if not found then return nil end
    ready = ready and found.hp > 0 and not found.status
    out[#out + 1] = found
  end
  return out, ready
end

-- Without a skill, for those who have no MP left
L.PLAIN = {
  id = -1,
  plain = true,
  sp = 0,
  kind = 0,
  element = 1,
  targets = 4,
  turns = 0,
  effects = {},
  does = { { kind = 0, chance = 100, value = 0 } },
}

-- What one of the team can choose from: its skills, then each DigiXros whose others are there, and where the MP are
-- enough for no attack, one without a skill.
function L.skills(content, a, team)
  local out, strikes, sp = {}, false, content.species[a.id]
  for _, s in ipairs(a.skills or NONE) do
    out[#out + 1] = s
    strikes = strikes or not s.own and a.sp >= L.cost(a, s)
  end
  for _, id in ipairs(sp and sp.base and sp.base.xros or NONE) do
    local s = content.skills[id]
    if s and s.recipe and L.partners(a, s, team) then out[#out + 1] = s end
  end
  if not strikes then out[#out + 1] = L.PLAIN end
  return out
end

-- running and enemies ---------------------------------------------------------
function L.canRun(m, _, rng) return 60 + cut(current(m, "spd") / 50) + gear(m, "run") >= rng(100) end -- 0x021F4734

-- Some run with less than a tenth of their HP (0x0221463C).
function L.fleesNow(m, rng)
  return (m.flees or 0) > 0
    and m.hp < math.floor(m.stats.hp / 10)
    and rng(100) <= m.flees
    and rng(100) <= (m.slips or 0) + gear(m, "run")
end

-- One of its skills by how often it uses them, on anybody who stands (0x0221463C)
function L.choose(a, own, foes, _, rng)
  if a.finale and a.finale.round % 4 == 3 then
    a.left = 0
    return a.finale.all, anyone(foes, rng)
  end
  local n, list = roll(rng, 100), a.skills or NONE
  local pick = list[1] or L.PLAIN
  for _, s in ipairs(list) do
    n = n - (a.weights and a.weights[s.id] or 0)
    if n < 0 then
      pick = s
      break
    end
  end
  return pick, pick.itself and a or anyone(pick.own and own or foes, rng)
end

-- A confused one uses any of its skills, four times out of five on the wrong side (0x02214CA8).
function L.confused(a, own, foes, rng)
  local list = {}
  for _, s in ipairs(a.skills or NONE) do
    if a.sp < 0 or a.sp >= L.cost(a, s) then list[#list + 1] = s end
  end
  local s = #list > 0 and list[rng(#list)] or L.PLAIN
  if s.itself then return s, a end
  local helps = s.own or false
  if rng(100) <= 80 then
    helps = not helps
    s = setmetatable({ own = helps }, { __index = s })
  end
  return s, anyone(helps and own or foes, rng)
end

-- "Full power", the first of its four plans: the strongest skill it has the MP for, where that does the most
function L.auto(a, _, foes)
  local best, value = L.PLAIN, 0
  for _, s in ipairs(a.skills or NONE) do
    local n = 0
    for _, e in ipairs(s.does or NONE) do
      n = n + (e.kind <= 5 and e.value or 0)
    end
    if not s.own and a.sp >= L.cost(a, s) and n > value then
      best, value = s, n
    end
  end
  local target, least
  for _, m in ipairs(foes) do
    local against = m.resist and m.resist[best.element] or 500
    if m.hp > 0 and (not least or against < least) then
      target, least = m, against
    end
  end
  return best, target
end

return L
