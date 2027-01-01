-- Rules for the farms. Data: content.farm (src/rom/farm.lua) and content.game.farm. The screens call these and show the
-- result.
--   state.farms = { { type, digimon, goods, exp, food, picture = levels from 1, spent = money for renovations }, ... }
--     at most four
--   state.goods = { { kind, level, age = days, left = days until the next level or nil, farm = index or nil, place =
--     1..8 }, ... } all owned
--   state.farm  = the Digimon that do not travel; m.farm = index of its farm, or nil when there was no room (it just
--               waits)
--   m.talked, m.trained: today; m.alone: days in a row without either. state.dayTime: field steps of this day.
-- rng(n) returns 1..n.
local T = require("src.lang").text
local Rules = require("data.rules")
local Items = require("src.items")
local Quests = require("src.quests")
local F = {}

local function cfg(content) return content.game.farm end
local function type_(content, f) return content.farm.types[f.type] end
local clamp = require("src.num").clamp
local function race(content, m)
  local sp = content.species[m.id]
  return sp.base and sp.base.race or sp.race or 0
end

function F.digimon(state, i)
  local out = {}
  for _, m in ipairs(state.farm) do
    if m.farm == i then out[#out + 1] = m end
  end
  return out
end

function F.goods(state, i) -- i = nil: those not placed anywhere
  local out = {}
  for _, g in ipairs(state.goods or {}) do
    if g.farm == i then out[#out + 1] = g end
  end
  return out
end

-- How many Digimon and goods still fit on a farm.
function F.room(state, content, i)
  local f = state.farms[i]
  return type_(content, f).digimon[f.digimon] - #F.digimon(state, i),
    type_(content, f).goods[f.goods] - #F.goods(state, i)
end

-- How many places for goods there are now; those from 1 to it can be used.
function F.places(state, content, i)
  local f = state.farms[i]
  return type_(content, f).goods[f.goods]
end

-- Put m on farm i, or on the first one with room. Returns false when there is none.
function F.place(state, content, m, i)
  for k = i or 1, i or #state.farms do
    if m.farm == k then return true end
    if F.room(state, content, k) > 0 then
      m.farm, m.away, m.job = k, nil, nil
      require("src.chat").arrived(state, content, m, k)
      return true
    end
  end
  return false
end

-- Make the state fit the rules: a first farm for games that never got one, and a place for everyone who has none.
function F.prepare(state, content)
  if not content.farm then return end
  state.farms, state.goods =
    state.farms or cfg(content).given and not state.flags[cfg(content).given] and {} or { F.new(0, cfg(content).start) },
    state.goods or {}
  for _, l in ipairs({ state.party, state.reserve }) do
    for _, m in ipairs(l) do
      m.farm = nil
    end
  end
  for _, m in ipairs(state.farm) do
    if m.farm and not state.farms[m.farm] then m.farm = nil end
    if not m.farm and not m.away then F.place(state, content, m) end
  end
end

-- What island i is called as long as nobody gives it a name
function F.unnamed(state, content, i) return type_(content, state.farms[i]).name or T("farm.special") end

-- How many letters a typed name has at most
function F.longest(content) return cfg(content).longest or Rules.names.farm end

function F.name(state, content, i) return state.farms[i].name or F.unnamed(state, content, i) end

function F.new(t, start)
  local f = { type = t, digimon = 1, goods = 1, exp = 1, food = 1, picture = 1, spent = 0 }
  for k, v in pairs(start or {}) do
    f[k] = v
  end
  return f
end

-- The story gives one (script opcode 0x141). Returns its index, or nil when there are four already.
function F.add(state, content, t)
  if #state.farms >= cfg(content).max then return nil end
  state.farms[#state.farms + 1] = F.new(t, cfg(content).start)
  F.prepare(state, content)
  require("src.chat").founded(state, content, #state.farms)
  return #state.farms
end

-- What a farm does ------------------------------------------------------------
local function effects(state, content, i, what)
  local list = {}
  for _, g in ipairs(F.goods(state, i)) do
    local e = content.farm.goods[g.kind].levels[g.level].effect
    if e.what == what then list[#list + 1] = e end
  end
  return list
end

-- Is there not enough food for another day? (0x020A0894)
function F.short(state, content)
  local eat, yield = F.food(state, content)
  return (state.food or 0) + yield < eat
end

-- How well a race grows there, in percent (0x02287DF0). Slower as soon as the food will not last another day.
-- What a fire did today counts for all of that race there (0x022880E0; seen in World DS).
function F.rate(state, content, i, r)
  local today = state.farms[i].spurt or {}
  local n = (type_(content, state.farms[i]).rate[r] or 100) + (today[r] or 0) -- some belong to no race
  for _, e in ipairs(effects(state, content, i, "rate")) do
    if e.race == r or e.race == "all" then n = n + e.value end
  end
  if F.short(state, content) then n = n - cfg(content).slower end
  return clamp(n, 0, 999)
end

-- Does something with this chance happen to a Digimon that grows at `rate`? (0x02288394)
local function lucky(chance, rate, rng)
  if chance >= 100 then return true end
  return rng(100) <= math.floor(chance * (400 + rate) / 500)
end

-- Food in kg a day: what the Digimon on farm i eat and what it yields. Without i: all farms. Goods that only yield
-- something with a chance count when rng is given and hits, or always without rng.
function F.food(state, content, i, rng)
  if not i then
    local eat, yield = 0, 0
    for k = 1, #state.farms do
      local a, b = F.food(state, content, k, rng)
      eat, yield = eat + a, yield + b
    end
    return eat, yield
  end
  local eat, yield = 0, type_(content, state.farms[i]).food[state.farms[i].food]
  for _, m in ipairs(F.digimon(state, i)) do
    eat = eat + content.farm.foodByStage[Quests.stage(content, m.id)]
  end
  for _, e in ipairs(effects(state, content, i, "food")) do
    if not rng or e.chance >= 100 or rng(100) <= e.chance then yield = yield + e.value end
  end
  return eat, yield
end

-- EXP a Digimon of race r gets there every day: { [race] = n }.
function F.exp(state, content, i, r)
  local f, out = state.farms[i], {}
  local t, rate = type_(content, f), F.rate(state, content, i, r)
  local function add(of, n)
    for k = 0, 7 do
      if of == "all" or of == k then out[k] = (out[k] or 0) + n end
    end
  end
  add(t.race, t.exp[f.exp])
  for _, e in ipairs(effects(state, content, i, "exp")) do
    add(e.race, e.value)
  end
  for k, n in pairs(out) do
    out[k] = math.floor(n * rate / 100)
  end
  return out
end

-- Raise one value of a Digimon. Returns { what, race or element, from, to } or nil when nothing changed, and the levels
-- gained.
local OWN = { hp = true, sp = true, atk = true, def = true, spirit = true, spd = true }
local function change(state, content, m, e, rate, rng)
  if not lucky(e.chance, rate, rng) then return nil end
  local St, from, to, gained = require("src.state"), nil, nil, 0
  local max = e.value > 0 and e.max or math.huge -- no limit for what makes it weaker (0x020CEF34)
  if OWN[e.what] then
    from = St.baseStats(content, m)[e.what]
    if from >= max then return nil, 0, from end
    to = clamp(from + e.value, 1, max)
    m.extra = m.extra or {}
    m.extra[e.what] = (m.extra[e.what] or 0) + to - from
    St.refresh(content, m)
    if e.what == "hp" or e.what == "sp" then m[e.what] = m.stats[e.what] end -- the original fills it up as well
  elseif e.what == "aptitude" then
    from = m.aptitude or 1
    if from >= max then return nil, 0, from end
    to = clamp(from + e.value, 1, math.min(99, max))
    m.aptitude = to
  elseif e.what == "resist" then
    local base = content.species[m.id].base
    from = (m.resistOwn and m.resistOwn[e.element] or 0) + (base and base.resist and base.resist[e.element] or 500)
    if from >= max then return nil, 0, from end
    to = math.min(max, from + e.value)
    m.resistOwn = m.resistOwn or {}
    m.resistOwn[e.element] = (m.resistOwn[e.element] or 0) + to - from
    St.refresh(content, m)
  elseif e.what == "stress" then
    from = m.stress or 0
    to = clamp(from + e.value, 0, cfg(content).maxStress)
    m.stress = to
  elseif e.what == "loyalty" then
    from = m.loyalty or Rules.loyalty
    to = clamp(from + e.value, 0, 100)
    m.loyalty = to
  elseif e.what == "exp" then
    local races = {}
    for r = 0, 7 do
      if e.race == "all" or e.race == r then races[r] = e.value end
    end
    return { what = "exp", race = e.race, value = e.value }, F.grow(state, content, m, races)
  end
  if from == to then return nil, 0, from end
  return to and { what = e.what, race = e.race, element = e.element, from = from, to = to }, gained
end

-- EXP, with the tamer points a new level is worth (0x0207F9D0). Returns the levels gained.
function F.grow(state, content, m, races)
  local before = m.level
  local gained = require("src.evolve").addExp(content, m, races, nil, state)
  if gained > 0 and content.quests then require("src.quests").best(state) end
  for l = before, before + gained - 1 do
    Items.points(state, math.floor((l + 2) / 2))
  end
  return gained
end

-- A day -----------------------------------------------------------------------
-- One of the Digimon on farm i does something (0x02287070): a grudge first, once a day each, then food that will not
-- last, once a day for each farm, then a find, a rest or one of the goods there. nil when nobody does anything.
-- Returns { m, good = kind of goods, level, outcome = 1 bad, 2 nothing, 3 good, changes, kind = what it is about, done
-- = did it go well (anger: did it explode) }.
function F.turn(state, content, i, rng)
  local ev, all = cfg(content).events, {}
  for _, m in ipairs(F.digimon(state, i)) do
    if not m.egg then all[#all + 1] = m end
  end
  local function deed(m, kind, level)
    local e = content.farm.goods[kind].levels[level or 1].effect
    local d = { m = m, farm = i, good = kind, level = level or 1, kind = e.what, outcome = 2, changes = {} }
    local r = race(content, m)
    local luck = lucky(e.chance, F.rate(state, content, i, r), rng)
    if e.kind == ev.anger then -- it goes off when the luck is out (0x0228FF00)
      d.kind, d.done = "anger", not luck
      if luck then return d end
      d.outcome = 1
      local own = require("src.state").baseStats(content, m)
      for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
        d.changes[#d.changes + 1] = change(
          state,
          content,
          m,
          { what = k, value = -math.floor(own[k] * e.value / 100), chance = 100, max = math.huge },
          100,
          rng
        )
      end
      return d
    end
    d.done = luck
    if e.what == "event" or not luck then return d end
    d.outcome = 3
    if e.what == "money" then
      Items.pay(state, e.value)
      d.changes[1] = { what = "money", value = e.value }
    elseif e.what == "food" then
      state.food = clamp((state.food or 0) + e.value, 0, Rules.maxMoney)
      d.changes[1] = { what = "food", value = e.value }
    elseif e.what == "rate" then -- counts until the end of the day
      local today = state.farms[i].spurt or {}
      for k = 0, 7 do
        if e.race == "all" or e.race == k then today[k] = (today[k] or 0) + e.value end
      end
      state.farms[i].spurt = today
      d.changes[1] = { what = "rate", race = e.race, value = e.value }
    else
      local e2 = setmetatable({ chance = 100 }, { __index = e })
      d.changes[1], d.levels = change(state, content, m, e2, 100, rng)
    end
    return d
  end
  for _, l in ipairs({ { ev.angry, ev.goods.angry }, { ev.unhappy, ev.goods.unhappy } }) do
    local cross = {}
    for _, m in ipairs(all) do
      -- once it has complained in a talk, only when its friendship has changed again (marks 4 and 8, 0x020A0908)
      local v = m.loyalty or Rules.loyalty
      if v < l[1] and m.told ~= v and not m.moody then cross[#cross + 1] = m end
    end
    if #cross > 0 then -- any of them (0x020B492C), once a day
      local m = cross[rng(#cross)]
      m.moody = true
      return deed(m, l[2])
    end
  end
  if #all == 0 then return nil end
  local m = all[rng(#all)]
  if not state.farms[i].warned and F.short(state, content) then
    state.farms[i].warned = true
    return deed(m, ev.goods.food)
  end
  local goods, rank = F.goods(state, i), state.rank or 0
  local row, roll = ev.chances[math.min(#goods, #ev.chances)], rng(100) - 1
  if roll < row[1] then
    local g = goods[rng(#goods)]
    return deed(m, g.kind, g.level)
  elseif roll < row[2] then
    return deed(m, rank < ev.thanks and ev.goods.bond or ev.goods.thanks)
  elseif roll < row[3] then
    return deed(m, rank < ev.thanks and ev.goods.nap or ev.goods.rest)
  elseif roll < row[4] then
    return deed(m, ev.goods.find + (rank < 2 and 0 or rank < 4 and 1 or 2))
  end
end

-- When the upper screen comes back, for example from the menu, it may show another farm, one with Digimon (0x0208D2D0).
-- Things happen on that one. Going to another place changes nothing (seen in melonDS, in World DS and Dawn).
function F.visit(state, content, rng)
  if not cfg(content) then return end
  local some = {}
  for i = 1, #(state.farms or {}) do
    if #F.digimon(state, i) > 0 then some[#some + 1] = i end
  end
  if #some == 0 then return end
  rng = rng or love.math.random
  local i = some[rng(#some)]
  if i == state.shown then i = some[rng(#some)] end -- it tries twice, no more
  state.shown = i
end

-- n more field steps (0x02287588). Every period one Digimon on the farm shown may do something, also at the very end of
-- the day (0x022872C0; seen in melonDS). Returns true when a day is over, then call F.day; and the deed, see F.turn.
-- After a deed at the end of the day it says so only with the next step: the scene comes before the report.
function F.pass(state, content, n, rng)
  if not (content.farm and state.farms and #state.farms > 0) then return false end
  local c, before, d = cfg(content), state.dayTime or 0, nil
  if before >= c.day then return true end
  local ev = c.events
  if not state.due then
    state.dayTime = math.min(c.day, before + n)
    local next_ = ev and (math.floor(before / ev.period) + 1) * ev.period
    if next_ and state.dayTime >= next_ then
      state.dayTime, state.due = next_, true
    end
  end
  if state.due then
    state.due = nil
    d = F.turn(state, content, clamp(state.shown or 1, 1, #state.farms), rng or love.math.random)
  end
  if d then
    state.deeds = state.deeds or {}
    state.deeds[#state.deeds + 1] = d
  end
  return state.dayTime >= c.day and not d, d
end

-- A battle takes a part of the day (0x02286198). It stops at the next period, what is left over is lost; the turn there
-- comes with the first field step after the battle (state.due), on the farm that is shown then. One that begins right at
-- a period, while a deed holds the clock, takes no time but brings another turn. When a battle ends the day nobody has
-- a turn. Returns the deed in games with other farms, where it comes at once.
function F.fought(state, content, rng)
  if not (content.farm and state.farms and #state.farms > 0) then return end
  local c, before = cfg(content), state.dayTime or 0
  if c.rules then return select(2, F.pass(state, content, c.battle, rng)) end
  if before >= c.day then return end
  local period = c.events and c.events.period or c.day
  if before % period == 0 then
    state.due = c.events and true or nil
    return
  end
  local next_ = (math.floor(before / period) + 1) * period
  state.dayTime = math.min(next_, before + c.battle)
  if before + c.battle > next_ and next_ < c.day then state.due = true end
end

-- The values of a Digimon as they are now, for the report
function F.snap(m)
  local s = { name = m.name, level = m.level, loyalty = m.loyalty or Rules.loyalty, aptitude = m.aptitude, stats = {} }
  for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
    s.stats[k] = m.stats and m.stats[k] or 0
  end
  return s
end

-- What farm i gives and takes on a day: { yield, eaten, stages = { [stage] = kg } }. needs: kg by stage
function F.fed(state, content, i, needs)
  local eaten, yield = F.food(state, content, i)
  local out = { yield = yield, eaten = eaten, stages = {} }
  for _, m in ipairs(F.digimon(state, i)) do
    local s = Quests.stage(content, m.id)
    out.stages[s] = (out.stages[s] or 0) + (needs[s] or 0)
  end
  return out
end

-- A day passes on every farm (0x0227D914). Returns the report about it: digimon = { { m, farm, was, now = values,
-- levels, exp, changes, rate }, ... }, goods = { { good, from }, ... } that rose, deeds (F.turn), farms[i] (F.fed),
-- before, yield, eaten, stored = kg of food, hungry, day = how many there were.
function F.day(state, content, rng)
  local c, report = cfg(content), { digimon = {}, goods = {}, deeds = state.deeds }
  state.dayTime, state.deeds = 0, nil
  local eat, yield = F.food(state, content, nil, rng)
  local before = state.food or 0
  state.food = clamp(before + yield - eat, 0, Rules.maxMoney)
  report.eaten, report.yield, report.stored, report.hungry = eat, yield, state.food, before + yield < eat
  report.before, report.farms = before, {}
  state.farmDays = (state.farmDays or 0) + 1
  report.day = state.farmDays
  state.flags[c.hungry] = nil -- the original only knows it while it reckons

  for i = 1, #state.farms do
    state.farms[i].warned = nil
    report.farms[i] = F.fed(state, content, i, content.farm.foodByStage)
    for _, m in ipairs(F.digimon(state, i)) do
      local r = race(content, m)
      local rate = F.rate(state, content, i, r)
      local row = { m = m, farm = i, was = F.snap(m), rate = rate, levels = 0, changes = {} }
      for _, g in ipairs(F.goods(state, i)) do
        local e = content.farm.goods[g.kind].levels[g.level].effect
        if e.what ~= "exp" and e.what ~= "rate" and e.what ~= "food" and e.what ~= "event" and e.what ~= "money" then
          row.changes[#row.changes + 1] = change(state, content, m, e, rate, rng)
        end
      end
      row.exp = F.exp(state, content, i, r)
      row.levels = F.grow(state, content, m, row.exp)
      if report.hungry then
        m.loyalty, m.told = math.max(0, (m.loyalty or Rules.loyalty) - c.hunger), nil
      else
        m.stress = math.max(0, (m.stress or 0) - c.rest)
      end
      if m.talked or m.trained then
        m.alone = nil
      else
        m.alone = (m.alone or 0) + 1
        if m.alone >= c.lonely.days then
          m.alone, m.loyalty = nil, math.max(0, (m.loyalty or Rules.loyalty) - c.lonely.friendship)
          m.told = nil
        end
      end
      m.talked, m.trained, m.moody = nil, nil, nil
      row.now = F.snap(m)
      report.digimon[#report.digimon + 1] = row
    end
    state.farms[i].spurt = nil
  end
  for _, g in ipairs(state.goods) do
    if g.farm then
      g.age = math.min(99, (g.age or 0) + 1)
      if g.left then
        g.left = g.left - 1
        if g.left <= 0 then
          report.goods[#report.goods + 1] = { good = g, from = g.level }
          g.level = math.min(3, g.level + 1)
          g.left = g.level < 3 and content.farm.goods[g.kind].levels[g.level].days or nil
        end
      end
    end
  end
  Quests.refresh(state, content)
  return report
end

-- Talking and training --------------------------------------------------------
-- The first talk of a day does it good (0x0228478C). Returns true for the first one.
function F.greet(state, content, m)
  if m.talked then return false end
  local t = cfg(content).talk
  m.talked, m.alone = true, nil
  if t.stress then m.stress = math.max(0, (m.stress or 0) - t.stress) end
  m.loyalty = math.min(100, (m.loyalty or Rules.loyalty) + t.friendship)
  return true
end

-- Trainings the goods of farm i offer: list of content.farm.trainings.
function F.trainings(state, content, i)
  local out, have = {}, {}
  for _, g in ipairs(F.goods(state, i)) do
    local t = content.farm.goods[g.kind].levels[g.level].training
    if t and not have[t] then
      have[t] = true
      out[#out + 1] = content.farm.trainings[t]
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Train m. Returns false and "farm", "none" (not offered here) or "stress" (too tired); else true, what changed (nil:
-- no luck; from = to: it was at its best already, which counts as a success, 0x022901DC), the levels gained and the
-- outcome, 2 = nothing, 3 = good.
function F.train(state, content, m, id, rng)
  if not m.farm then return false, "farm" end
  local t
  for _, o in ipairs(F.trainings(state, content, m.farm)) do
    if o.id == id then t = o end
  end
  if not t then return false, "none" end
  if (m.stress or 0) + t.stress > cfg(content).maxStress then return false, "stress" end
  m.stress = (m.stress or 0) + t.stress
  m.trained, m.alone = true, nil
  Items.points(state, math.ceil(t.stress / 3))
  local e = t.effect
  if not lucky(e.chance, F.rate(state, content, m.farm, race(content, m)), rng) then return true, nil, 0, 2 end
  local got, gained, was = change(state, content, m, setmetatable({ chance = 100 }, { __index = e }), 100, rng)
  Quests.trained(state, content, m)
  return true, got or { what = e.what, race = e.race, element = e.element, from = was, to = was }, gained or 0, 3
end

-- Goods -----------------------------------------------------------------------
-- Put one on a farm, at a free place (or the one asked for). Returns false and "room" when it is full.
function F.put(state, content, good, i, place)
  local taken = {}
  for _, g in ipairs(F.goods(state, i)) do
    if g ~= good then taken[g.place] = true end
  end
  local _, room = F.room(state, content, i)
  if good.farm ~= i and room < 1 or place and taken[place] then return false, "room" end
  place = place or good.farm == i and good.place or nil
  if not place then
    place = 1
    while taken[place] do
      place = place + 1
    end
  end
  if good.farm ~= i then require("src.chat").placed(state, content, good, i) end
  good.farm, good.place = i, place
  return true
end

function F.take(good)
  good.farm, good.place = nil, nil
end

-- Get a new one, not placed yet. Returns it, or nil when the player has as many as possible.
function F.gain(state, content, kind, level)
  if #state.goods >= cfg(content).carry then return nil end
  level = level or 1
  local g =
    { kind = kind, level = level, age = 0, left = level < 3 and content.farm.goods[kind].levels[level].days or nil }
  state.goods[#state.goods + 1] = g
  return g
end

function F.buyGood(state, content, kind)
  local l = content.farm.goods[kind].levels[1]
  if (state.money or 0) < l.price then return false, "money" end
  local g = F.gain(state, content, kind)
  if not g then return false, "room" end
  Items.pay(state, -l.price)
  return true, g
end

function F.sellGood(state, content, good)
  for k, g in ipairs(state.goods) do
    if g == good then
      table.remove(state.goods, k)
      Items.pay(state, content.farm.goods[g.kind].levels[g.level].sell)
      return true
    end
  end
  return false, "none"
end

-- What the goods shop has until its next change: 16 different kinds of those allowed at this rank. See Items.stock.
function F.draw(state, content, rng)
  local pool, out = {}, {}
  for rank = 0, clamp(state.rank or 0, 0, 5) do
    for _, k in ipairs(content.farm.pools[rank]) do
      pool[#pool + 1] = k
    end
  end
  for _ = 1, math.min(cfg(content).onSale, #pool) do
    out[#out + 1] = table.remove(pool, rng(#pool))
  end
  table.sort(out)
  return out
end

-- The farm service ------------------------------------------------------------
-- What it sells at this rank: { { type = farm type, price } or { food = kg, price }, ... } in the order of the
-- original.
function F.offers(state, content)
  local out = {}
  for _, id in ipairs(content.farm.offers[clamp(state.rank or 0, 0, 5)]) do
    local pack = content.farm.packs[id]
    out[#out + 1] = pack and { food = pack.kg, price = pack.price }
      or { type = id, price = content.farm.types[id].price }
  end
  return out
end

-- Buy one of F.offers. Returns true, or false and "money" or "room".
function F.buy(state, content, offer)
  if (state.money or 0) < offer.price then return false, "money" end
  if offer.food then
    if (state.food or 0) >= Rules.maxMoney then return false, "room" end
    state.food = math.min(Rules.maxMoney, (state.food or 0) + offer.food)
  elseif not F.add(state, content, offer.type) then
    return false, "room"
  end
  Items.pay(state, -offer.price)
  return true
end

-- What can be made better on farm i: { { kind = "size", "exp" or "food", level = now, price, now = {...}, next = {...}
-- }, ... }; without price when that is the best there is.
function F.renovations(state, content, i)
  local f, out = state.farms[i], {}
  local t = type_(content, f)
  for _, kind in ipairs({ "size", "exp", "food" }) do
    local level = kind == "size" and f.digimon or f[kind]
    local function at(l)
      if kind == "size" then return t.digimon[l] and { digimon = t.digimon[l], goods = t.goods[l] } end
      return t[kind][l] and { [kind] = t[kind][l] }
    end
    out[#out + 1] = {
      kind = kind,
      level = level,
      price = t.renovate and t.renovate[kind][level + 1],
      now = at(level),
      next = at(level + 1),
    }
  end
  return out
end

function F.renovate(state, content, i, kind)
  for _, o in ipairs(F.renovations(state, content, i)) do
    if o.kind == kind then
      if not o.price then return false, "best" end
      if (state.money or 0) < o.price then return false, "money" end
      local f, t = state.farms[i], type_(content, state.farms[i])
      Items.pay(state, -o.price)
      f.spent = f.spent + o.price
      if kind ~= "size" then
        f[kind] = f[kind] + 1
      else
        for _, k in ipairs({ "digimon", "goods", "picture" }) do
          f[k] = math.min(f[k] + 1, #t[k])
        end
      end
      F.prepare(state, content)
      return true
    end
  end
end

-- What farm i brings when sold: half of what went into it. nil: the first one stays, and the special one has no price.
function F.worth(state, content, i)
  local price = state.farms[i] and type_(content, state.farms[i]).price
  return i > 1 and price and math.floor((price + state.farms[i].spent) / 2) or nil
end

-- Sell it. Its goods go back to the store, its Digimon to other farms; "room" when those are full.
function F.sell(state, content, i)
  local worth = F.worth(state, content, i)
  if not worth then return false, "price" end
  local room, move = 0, F.digimon(state, i)
  for k = 1, #state.farms do
    if k ~= i then room = room + math.max(0, (F.room(state, content, k))) end
  end
  if room < #move then return false, "room" end
  for _, g in ipairs(F.goods(state, i)) do
    F.take(g)
  end
  for _, m in ipairs(move) do
    m.farm = nil
  end
  table.remove(state.farms, i)
  for _, l in ipairs({ state.farm, state.goods }) do
    for _, x in ipairs(l) do
      if x.farm and x.farm > i then x.farm = x.farm - 1 end
    end
  end
  F.prepare(state, content)
  Items.pay(state, worth)
  return true
end

F.change = change

-- Some games have other farms: content.game.farm.rules names a module that replaces some of the functions above.
for _, name in ipairs({
  "room",
  "places",
  "memory",
  "rate",
  "food",
  "exp",
  "pass",
  "day",
  "greet",
  "trainings",
  "train",
  "put",
  "gain",
  "offers",
  "buy",
  "renovations",
  "renovate",
  "worth",
  "add",
  "unnamed",
  "show",
  "visit",
  "workshop",
  "worker",
  "assign",
  "chance",
  "team",
  "send",
  "feed",
}) do
  local plain = F[name] or function() end
  F[name] = function(state, content, ...)
    local rules = content.game.farm and content.game.farm.rules
    local own = rules and require(rules)[name]
    return (own or plain)(state, content, ...)
  end
end

return F
