-- What mods let a Digimon have in a battle besides the one status and the changed values of the originals: frozen,
-- burning, shielded and so on, any number of them at once. Without such mods nothing here is ever asked, as nobody has
-- m.ails = { { def, turns = how many of its own turns are left (nil: the whole battle), n = how often, by }, ... }.
-- A def (content.statuses[id], made by src/modding/api.lua):
--   id, name, kind = "status" (counts as an ailment: cured by what cures all), "buff" or "debuff"
--   stats = { atk, def, spirit, spd = { add, percent } }, resist = { [element] or all = n }
--   deals, takes = percent more (or less) damage given and taken
--   stops = percent of its turns that are lost, says = what is said then ("{1}" is its name)
--   turn = { hp, mp = { value, percent } } after each of its turns, below 0 it is damage; kills = false: it stays at 1 HP
--   wakes = percent: a hit ends it; most = how often it can add up
--   began(m, one), turned(m, one), struck(m, one, damage, attacker), ended(m, one): functions of the mod, or nil
local Num = require("src.num")
local A = {}

local function whole(v) return v < 0 and math.ceil(v) or math.floor(v) end
local function body(m) return m.main or m end

function A.find(m, id)
  for i, one in ipairs(body(m).ails or {}) do
    if one.def.id == id then return one, i end
  end
end

local function lose(m, i)
  local one = table.remove(m.ails, i)
  if #m.ails == 0 then m.ails = nil end
  if one.def.ended then one.def.ended(m, one) end
end

function A.drop(m, id)
  local one, i = A.find(m, id)
  if one then lose(body(m), i) end
  return one ~= nil
end

-- How well m is protected from it by what it wears and what it is, 0 to 100
function A.guard(content, m, id)
  local n = 0
  local function look(t) n = n + (t and t.guards and t.guards[id] or 0) end
  look(content.species[m.id])
  for _, item in pairs(m.equip or {}) do
    look(content.items and content.items[item])
  end
  for _, trait in ipairs(m.traits or {}) do
    look(content.traits and content.traits[trait])
  end
  return math.min(100, n)
end

-- Puts it on m. turns: nil for as many as usual. Once more makes it last again, and stronger where it adds up.
function A.give(m, def, turns, by)
  m = body(m)
  if m.hp <= 0 then return nil end
  turns = turns or def.turns
  local one = A.find(m, def.id)
  if one then
    one.turns = one.turns and turns and math.max(one.turns, turns)
    one.n = math.min(def.most or 1, one.n + 1)
  else
    one = { def = def, turns = turns, n = 1, by = by }
    m.ails = m.ails or {}
    m.ails[#m.ails + 1] = one
    if def.began then def.began(m, one) end
  end
  return one
end

-- What is made of a value of m
function A.stat(m, key, v)
  local more = 0
  for _, one in ipairs(body(m).ails or {}) do
    local s = one.def.stats and one.def.stats[key]
    if s then more = more + one.n * ((s.add or 0) + whole(v * (s.percent or 0) / 100)) end
  end
  return more == 0 and v or math.max(1, v + more)
end

function A.resist(m, element)
  local n = 0
  for _, one in ipairs(body(m).ails or {}) do
    local r = one.def.resist
    if r then n = n + one.n * ((r[element] or 0) + (r.all or 0)) end
  end
  return n
end

-- What becomes of n damage from a to d
function A.damage(a, d, n)
  local share = 100
  for _, one in ipairs(body(a).ails or {}) do
    share = share + one.n * (one.def.deals or 0)
  end
  for _, one in ipairs(body(d).ails or {}) do
    share = share + one.n * (one.def.takes or 0)
  end
  if share == 100 then return n end
  return share <= 0 and 0 or Num.clamp(math.floor(n * share / 100), 1, 9999)
end

-- A turn of m begins: what is over goes. Returns what takes the turn from it, or nil. rng(n) -> 1..n
function A.begin(m, rng)
  for i = #(m.ails or {}), 1, -1 do
    local one = m.ails and m.ails[i]
    if one and one.turns then
      if one.turns <= 0 then
        lose(m, i)
      else
        one.turns = one.turns - 1
      end
    end
  end
  for _, one in ipairs(m.ails or {}) do
    if (one.def.stops or 0) >= rng(100) then return one end
  end
end

local function amount(t, max, n) return n * whole((t.value or 0) + max * (t.percent or 0) / 100) end

-- A turn of m is over. Returns results as those of a skill (src/combat.lua): { who, damage, heal or sp }
function A.finish(m)
  local r, all = {}, {}
  for i, one in ipairs(m.ails or {}) do
    all[i] = one
  end
  for _, one in ipairs(all) do
    local t = one.def.turn
    if t and m.hp > 0 then
      local hp, mp = t.hp and amount(t.hp, m.stats.hp, one.n) or 0, t.mp and amount(t.mp, m.stats.sp, one.n) or 0
      if hp < 0 then
        local n = math.min(-hp, one.def.kills == false and m.hp - 1 or 9999)
        m.hp = math.max(0, m.hp - n)
        if n > 0 then r[#r + 1] = { who = m, damage = n, down = m.hp == 0 } end
      elseif hp > 0 then
        local n = math.min(m.stats.hp - m.hp, hp)
        m.hp = m.hp + n
        if n > 0 then r[#r + 1] = { who = m, heal = n } end
      end
      if mp ~= 0 and (m.sp or -1) >= 0 then
        local n = Num.clamp(m.sp + mp, 0, m.stats.sp) - m.sp
        m.sp = m.sp + n
        if n > 0 then r[#r + 1] = { who = m, sp = n } end
      end
    end
    if one.def.turned and m.hp > 0 then one.def.turned(m, one) end
  end
  m.hp = Num.clamp(m.hp, 0, m.stats.hp)
  return r
end

-- What a skill or item gives to those it reaches: gives = { { def, chance = percent, turns, itself }, ... }. results: of
-- the skill itself, more are added. a: who used it. targets: all it reached; attack: only those that were hit get it
function A.land(content, a, what, targets, results, rng, attack)
  local hit, sum = {}, {}
  for _, r in ipairs(results) do
    if r.damage and body(r.who) ~= body(a) then
      hit[r.who], sum[r.who] = true, (sum[r.who] or 0) + r.damage
    end
  end
  for m, n in pairs(sum) do
    local all = {}
    for i, one in ipairs(m.ails or {}) do
      all[i] = one
    end
    for _, one in ipairs(all) do
      if one.def.struck then one.def.struck(m, one, n, a) end
      if m.hp > 0 and (one.def.wakes or 0) >= rng(100) then A.drop(m, one.def.id) end
    end
  end
  for _, g in ipairs(what.gives or {}) do
    local done, list = {}, g.itself and { a } or targets
    for _, m in ipairs(list) do
      m = body(m)
      if not done[m] and m.hp > 0 and (g.itself or not attack or hit[m]) then
        done[m] = true
        local chance = (g.chance or 100) * (100 - (g.def.kind == "buff" and 0 or A.guard(content, m, g.def.id))) / 100
        if chance >= rng(100) then
          A.give(m, g.def, g.turns, a)
          results[#results + 1] = { who = m, ail = g.def }
        elseif not attack then
          results[#results + 1] = { who = m, miss = true }
        end
      end
    end
  end
  for _, id in ipairs(what.cures or {}) do
    for _, m in ipairs(targets) do
      if A.drop(m, id) then results[#results + 1] = { who = body(m), cured = true } end
    end
  end
end

-- Has it something that a cure for everything takes away?
function A.curable(m)
  for _, one in ipairs(body(m).ails or {}) do
    if one.def.kind == "status" then return true end
  end
  return false
end

function A.cure(m)
  m = body(m)
  local any = false
  for i = #(m.ails or {}), 1, -1 do
    if m.ails[i].def.kind == "status" then
      lose(m, i)
      any = true
    end
  end
  return any
end

-- The names of all it has, for the screens
function A.names(m)
  local out = {}
  for i, one in ipairs(body(m).ails or {}) do
    out[i] = one.def.name .. (one.n > 1 and " x" .. one.n or "")
  end
  return out
end

return A
