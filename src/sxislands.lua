-- Rules for the farm islands of Digimon Story: Super Xros Wars, where they differ from src/leislands.lua (Lost
-- Evolution): every island has a turn in each period, all boards are there from the start on their first level, the
-- workshops draw what they make, and those who explore find parts of melodies as well.
local F = require("src.farm")
local Islands = require("src.islands")
local Items = require("src.items")
local Lost = require("src.leislands")
local Num = require("src.num")
local I = setmetatable({}, { __index = Lost })

local function cfg(content) return content.game.farm end
local function cut(n) return n < 0 and math.ceil(n) or math.floor(n) end
local function stats(content, m) return require("src.state").baseStats(content, m) end

-- t: number of a board of the ground. Every island has all boards on their first level; that of the music with the same
-- number plays (0x02057A94)
function I.add(state, content, t)
  local c = cfg(content)
  if #state.farms >= c.max then return nil end
  local f = F.new(c.levels * (t or 0), c.start)
  f.terrains, f.tunes, f.music = {}, {}, f.type
  for b = 0, c.boards - 1 do
    f.terrains[c.levels * b], f.tunes[c.levels * b] = true, true
  end
  state.farms[#state.farms + 1] = f
  F.prepare(state, content)
  return #state.farms
end

function I.offers() return {} end -- the story gives them all

-- EXP for the end of the day
local function gain(content, m, n)
  m.gained = m.gained or {}
  m.gained[0] = math.min(cfg(content).most, (m.gained[0] or 0) + n)
end

-- What the traits of m add to something (0x020A8F7C)
local function bonus(content, m, what)
  local n = 0
  for _, k in ipairs(content.species[m.id].base.traits or {}) do
    local t = content.traits[k]
    if t and t.level <= m.level then n = n + (t.bonus[what] or 0) end
  end
  return n
end

-- What e does to m with this outcome; returns the changes. EXP counts twice for the race it is for.
local function apply(state, content, m, e, outcome)
  if e.what ~= "exp" then return Islands.apply(state, content, m, e, outcome) end
  local v = e.values[outcome]
  if v == 0 then return {} end
  if e.race == content.species[m.id].base.race then v = 2 * v end
  gain(content, m, v)
  return { { what = "exp", race = "all", value = v } }
end

-- What happens on island i: goods to train with that are used, money somebody finds, or nothing (0x02084274)
local function deed(state, content, i, rng)
  local c, goods, use = cfg(content), F.goods(state, i), {}
  local chance, n = content.farm.turns[math.min(#goods, c.turns.most)], rng(100) - 1
  if n < chance.goods then
    for _, g in ipairs(goods) do
      if not I.workshop(state, content, g) then use[#use + 1] = g.kind end
    end
    local kind = use[1] and use[rng(#use)]
    return kind and rng(100) <= content.farm.goods[kind].levels[1].effect.chance and kind or nil
  elseif n < chance.goods + chance.bond then
    n = rng(100)
    for _, o in ipairs(c.find) do
      if n <= o[2] then return o[1] end
    end
  end
end

-- One of each island that does not work does something (0x02084014). Returns what is seen on the island that is shown;
-- the rest is only in the report.
function I.turn(state, content, _, rng)
  local seen
  local shown = I.shown(state)
  for i = 1, #state.farms do
    local kind, free = deed(state, content, i, rng), {}
    for _, m in ipairs(F.digimon(state, i)) do
      if not m.egg and not m.job then free[#free + 1] = m end
    end
    if kind and #free > 0 then
      local e, m = content.farm.goods[kind].levels[1].effect, free[rng(#free)]
      local outcome = Islands.outcome(e.weights, rng)
      local d = { m = m, farm = i, good = kind, outcome = outcome, changes = apply(state, content, m, e, outcome) }
      if i == shown then
        seen = d
      else
        state.deeds = state.deeds or {}
        state.deeds[#state.deeds + 1] = d
      end
    end
  end
  return seen
end

-- As in Lost Evolution: several periods can be over at once
function I.pass(state, content, n, rng)
  if #(state.farms or {}) == 0 then return false end
  local c, d, last = cfg(content), nil, nil
  while n > 0 and (state.dayTime or 0) < c.day do
    local step = math.min(n, c.period - (state.dayTime or 0) % c.period)
    n = n - step
    d = select(2, Islands.pass(state, content, step, rng, I.turn))
    last = d or last
  end
  return (state.dayTime or 0) >= c.day and not d, last
end

-- Training takes one of its strength, whatever comes of it (0x0208B2D8)
function I.train(state, content, m, id, rng)
  if not m.farm then return false, "farm" end
  local t
  for _, o in ipairs(I.trainings(state, content, m.farm)) do
    if o.id == id then t = o end
  end
  if not t then return false, "none" end
  if (m.trained or 0) >= cfg(content).trainings_a_day then return false, "stress" end
  m.trained = (m.trained or 0) + 1
  local outcome = Islands.outcome(t.effect.weights, rng or love.math.random)
  return true, apply(state, content, m, t.effect, outcome)[1], 0, outcome
end

-- A DigiNoir, once a day. Returns how good it was, 1 to 3, or false and "egg", "fed" or "full" (0x0208AAA0)
function I.feed(_, content, m, rng)
  if m.egg or m.fed then return false, m.egg and "egg" or "fed" end
  if (m.trained or 0) <= 0 then return false, "full" end
  local n = (rng or love.math.random)(100) - 1
  local well = math.floor((m.level + (m.loyalty or 0)) / 50) + 50
  local how = n < math.floor(well / 5) and 1 or n < well and 2 or 3
  m.fed, m.trained = true, math.max(0, m.trained - cfg(content).meal.gives[how])
  return how
end

-- Percent that m makes something with g (0x02082A00)
function I.chance(state, content, g, m)
  return Num.clamp(I.workshop(state, content, g).chance + bonus(content, m, "work"), 0, 100)
end

-- What m made, or nil. The stronger it is, the better; the work makes it stronger, too (0x02091520, 0x020ADADC)
local function make(state, content, g, m, rng)
  local w = I.workshop(state, content, g)
  if w.chance + bonus(content, m, "work") < rng(100) - 1 then return nil end
  local own = stats(content, m)
  local all = math.floor((own.atk + own.spirit + own.spd + own.def + (m.loyalty or 0)) / 5)
  local n = math.floor(all / 2.5) + bonus(content, m, "work") + rng(100)
  for _, k in ipairs({ "atk", "spirit", "spd", "def" }) do
    F.change(state, content, m, { what = k, value = math.floor(1 + n / 250), max = 1000, chance = 100 }, 100)
  end
  gain(content, m, 2 * n)
  for i, limit in ipairs(content.farm.limits) do
    if n < limit then return w.makes[i] end
  end
end

local function up(list, n)
  for _, o in ipairs(list) do
    if n <= o[1] then return o[2] end
  end
end

-- What m finds when it explores, as a number of the tables or nil, and its EXP (0x020A9260). The second roll stays
-- until there is a new one, and counts for those without one, too.
local second = 0
local OTHER = { [100] = 7, [101] = 4 } -- lists that a flag could swap, which nothing sets (0x020A903C)
local function find(state, content, m, rng)
  local e, x, trait = cfg(content).expedition, content.farm.explore, bonus(content, m, "explore")
  local worth = e.worth[1][2]
  for _, o in ipairs(e.worth) do
    if state.flags[o[1]] then worth = o[2] end
  end
  local first = rng(200) + cut(trait * worth)
  local list = up(x.first, first)
  if not list then
    second = rng(240)
    list = up(state.flags[e.over] and x.late or x.second, second) or -1
  end
  list = OTHER[list] or list
  local n, got = 1, nil
  if list == 9 then
    n, got = 25, e.medal
  elseif list >= 0 then
    local own = stats(content, m)
    n = cut(trait / 10 + rng(10) + (own.atk + own.spirit + own.spd + own.def) / 500)
    got = x.lists[list][Num.clamp(n, 1, e.count)]
  end
  return got, cut(1.5 * n + 1.5 * first + 3 * second)
end

local MELODY = 10000 -- this and more: a part of the melody of a species
local function explorers(state, content, rng, found)
  for _, m in ipairs(I.team(state)) do
    local got, exp = find(state, content, m, rng)
    gain(content, m, exp)
    if got and got >= MELODY then
      require("src.sxworld").melody(state, content, got - MELODY, 1)
      found[#found + 1] = { m = m, melody = got - MELODY }
    elseif got then
      Items.add(state, content, got)
      found[#found + 1] = { m = m, item = got }
    end
  end
end

local function workers(state, content, rng, made)
  for _, g in ipairs(state.goods or {}) do
    local m = g.farm and I.workshop(state, content, g) and I.worker(state, content, g)
    local item = m and make(state, content, g, m, rng)
    if item then
      Items.add(state, content, item)
      made[#made + 1] = { m = m, item = item, farm = g.farm }
    end
  end
end

-- The end of a day (0x0208EF04). It changes no friendship here.
function I.day(state, content, rng)
  rng = rng or love.math.random
  local made, found = {}, {}
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      m.fed = nil
    end
  end
  explorers(state, content, rng, found)
  workers(state, content, rng, made)
  local report = Islands.day(state, content)
  report.made, report.found = made, found
  return report
end

return I
