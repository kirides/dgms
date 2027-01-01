-- Rules for the farm islands of Digimon World Dawn and Dusk, where they differ from src/farm.lua, which calls them.
--   state.farms = { { type = terrain board, music = music board or 0, digimon = most that can live there, memory = for
--     goods,
--     terrains, tunes = { [board] = true } bought for it }, ... }
--   state.shown = the island on the Digivice, drawn anew at every place: only there the Digimon do something while the
--     player walks and fights
--   state.deeds = what they did today: { { m, good = kind, outcome = 1 (bad) .. 4 (great), changes }, ... }
--   m.trained = trainings today; m.gained = { [race] = EXP } until the day ends; m.talked: today; m.alone = days
--     without either
-- There is no stress, and goods neither grow nor change; what happens to a Digimon is mostly up to its friendship and
-- the goods.
local T = require("src.lang").text
local Rules = require("data.rules")
local Items = require("src.items")
local Quests = require("src.quests")
local F = require("src.farm")
local I = {}

local function cfg(content) return content.game.farm end
local function land(content, f) return content.farm.types[f.type] end
local function good(content, g) return content.farm.goods[g.kind] end
local clamp = require("src.num").clamp
local function race(content, m)
  local sp = content.species[m.id]
  return sp.base and sp.base.race or 0
end

function I.unnamed(state, content, i) return T("farm.island", land(content, state.farms[i]).name) end
function I.shown(state) return clamp(state.shown or 1, 1, math.max(1, #state.farms)) end
function I.show(state, _, i) state.shown = i end
-- When the upper screen comes back (not at every place, see Farm.visit) a script opens the view of the Digivice with
-- script command 0xC7 and "any island" (14 times, never a number): one of all Digimon on the islands is drawn, its
-- island is shown; without Digimon any island (Dawn 0x02287334).
function I.visit(state, content, rng)
  if not content.farm or not state.farms or #state.farms == 0 then return end
  rng = rng or love.math.random
  local at = {}
  for _, m in pairs(state.farm or {}) do
    if m.farm and state.farms[m.farm] then at[#at + 1] = m.farm end
  end
  table.sort(at)
  if #state.farms == 1 then
    state.shown = 1
  elseif #at > 0 then
    state.shown = at[rng(#at)]
  else
    state.shown = rng(#state.farms)
  end
end

function I.add(state, content, t)
  local c = cfg(content)
  if #state.farms >= c.max then return nil end
  state.farms[#state.farms + 1] = F.new(t or 0, c.start)
  F.prepare(state, content)
  return #state.farms
end

local function used(state, content, i)
  local n = 0
  for _, g in ipairs(F.goods(state, i)) do
    n = n + good(content, g).size
  end
  return n
end
I.used = used
-- How much of its memory the goods on an island take, and how much it has
function I.memory(state, content, i) return used(state, content, i), state.farms[i].memory end

-- How many goods an island can have (0x020CD894). The number of its ground only says how many of them the picture shows
-- (0x0228E484).
function I.places(_, content) return cfg(content).spots end

-- Free places for Digimon and for goods; a good also needs memory (I.put).
function I.room(state, content, i)
  local f = state.farms[i]
  local places = I.places(state, content, i) - #F.goods(state, i)
  if used(state, content, i) >= f.memory then places = 0 end
  return math.min(f.digimon, land(content, f).digimon[1]) - #F.digimon(state, i), places
end

function I.put(state, content, g, i, at)
  if g.farm == i then return true end
  local _, places = I.room(state, content, i)
  if places < 1 or used(state, content, i) + good(content, g).size > state.farms[i].memory then return false, "room" end
  local taken, place = {}, at or 1
  for _, o in ipairs(F.goods(state, i)) do
    taken[o.place] = true
  end
  if at and taken[at] then return false, "room" end
  while taken[place] do
    place = place + 1
  end
  g.farm, g.place = i, place
  return true
end

function I.gain(state, content, kind)
  state.goods = state.goods or {}
  if #state.goods >= cfg(content).carry then return nil end
  local g = { kind = kind, level = 1 }
  state.goods[#state.goods + 1] = g
  return g
end

-- Food ------------------------------------------------------------------------
-- What the Digimon there need and what the goods there bring (0x020CE040, 0x020CDF4C). Nothing is kept from day to day.
function I.food(state, content, i)
  if not i then
    local need, have = 0, 0
    for k = 1, #state.farms do
      local a, b = I.food(state, content, k)
      need, have = need + a, have + b
    end
    return need, have
  end
  local need, have = 0, 0
  for _, m in ipairs(F.digimon(state, i)) do
    need = need + (not m.egg and content.farm.needs[Quests.stage(content, m.id)] or 0)
  end -- eggs eat nothing
  for _, g in ipairs(F.goods(state, i)) do
    local e = good(content, g).levels[1].effect
    if e.what == "food" then have = have + e.value end
  end
  return need, have
end

-- What that means for the growth, in percent (0x020CE180)
function I.mood(need, have)
  if need <= 0 or have == need then return 0 end
  local part = have / need
  return part > 2 and 30 or part > 1.5 and 20 or part > 1 and 10 or part > 0.5 and -10 or -20
end

function I.rate(state, content, i, r)
  local f = state.farms[i]
  return 100 + I.mood(I.food(state, content, i)) + (content.farm.music[f.music or 0].rate[r] or 0)
end

-- EXP of a day for a Digimon of race r (0x020CE3C0)
function I.exp(state, content, i, r)
  if r > 7 then return {} end -- those without a race learn nothing by living there
  local out, rate = {}, I.rate(state, content, i, r)
  for k = 0, 7 do
    out[k] = land(content, state.farms[i]).exp[k]
  end
  for _, g in ipairs(F.goods(state, i)) do
    local e = good(content, g).levels[1].effect
    if e.what == "exp" then
      for k = 0, 7 do
        if e.race == "all" or e.race == k then out[k] = out[k] + e.value end
      end
    end
  end
  for k = 0, 7 do
    out[k] = math.floor(out[k] * rate / 100)
    if out[k] == 0 then out[k] = nil end
  end
  return out
end

-- Deeds -----------------------------------------------------------------------
-- 1 bad, 2 nothing, 3 a success, 4 a great one (0x020CEC44)
function I.outcome(weights, rng)
  local n, sum = rng(100) - 1, 0
  for k = 1, 4 do
    sum = sum + weights[k]
    if n < sum then return k end
  end
  return 2
end

-- What a deed with this outcome does to m (0x02287C10). Returns the list of changes.
function I.apply(state, content, m, e, outcome)
  local out, v = {}, e.values[outcome]
  local function change(what, value, max, element)
    if value ~= 0 then
      out[#out + 1] =
        F.change(state, content, m, { what = what, value = value, max = max, element = element, chance = 100 }, 100)
    end
  end
  if e.what == "money" then
    if v > 0 then
      Items.pay(state, v)
      out[1] = { what = "money", value = v }
    end
  elseif e.what == "anger" then -- it breaks something: everything a tenth lower
    if outcome == 2 then
      local own = require("src.state").baseStats(content, m)
      for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
        change(k, math.floor(own[k] * 90 / 100) - own[k], math.huge)
      end
    end
  elseif e.what == "exp" then
    if v > 0 then
      m.gained = m.gained or {}
      for r = 0, 7 do
        if e.race == "all" or e.race == r then m.gained[r] = (m.gained[r] or 0) + v end
      end
      out[1] = { what = "exp", race = e.race, value = v }
    end
  elseif e.what == "resist" and e.element == "all" then
    for k = 1, #content.game.elements do
      change("resist", v, e.max, k)
    end
  elseif e.what ~= "food" and e.what ~= "event" then
    change(e.what, v, e.max, e.element)
  end
  return out
end

-- One of them does something (0x022878A8). Returns { m, good = kind, outcome, changes }, or nil when nobody does.
function I.turn(state, content, i, rng)
  local c, all = cfg(content), {}
  local ev = c.events
  for _, m in ipairs(F.digimon(state, i)) do
    if not m.egg then all[#all + 1] = m end
  end
  local function deed(m, kind)
    local e = content.farm.goods[kind].levels[1].effect
    local outcome = I.outcome(e.weights, rng)
    return { m = m, farm = i, good = kind, outcome = outcome, changes = I.apply(state, content, m, e, outcome) }
  end
  for _, l in ipairs({ { c.angry, ev.goods.angry }, { c.unhappy, ev.goods.unhappy } }) do
    local cross = {}
    for _, m in ipairs(all) do
      -- once it has complained in a talk, only when its friendship has changed again (0x022841D8)
      local v = m.loyalty or Rules.loyalty
      if v < l[1] and m.told ~= v and not m.moody then cross[#cross + 1] = m end
    end
    if #cross > 0 then -- any of them (0x02287734), once a day
      local m = cross[rng(#cross)]
      m.moody = true
      return deed(m, l[2])
    end
  end
  if #all == 0 then return nil end -- the unhappy ones go on like the others afterwards (0x022877F8)
  local m, roll, rank = all[rng(#all)], rng(100) - 1, state.rank or 0
  if roll < ev.find then
    local at, n = ev.finds[clamp(rank + 1, 1, #ev.finds)], rng(100) - 1
    return deed(m, ev.goods.find + (n < at[1] and 0 or n < at[2] and 1 or 2))
  elseif roll < ev.bond then
    return deed(m, rng(100) <= ev.bonds[clamp(rank + 1, 1, #ev.bonds)] and ev.goods.bond or ev.goods.thanks)
  elseif roll < ev.food and not state.farms[i].warned then
    local need, have = I.food(state, content, i)
    if have < need then
      state.farms[i].warned = true
      return deed(m, ev.goods.food)
    end
  end
  local goods = F.goods(state, i)
  if #goods == 0 then return nil end
  local g = goods[rng(#goods)]
  if rng(100) > good(content, g).levels[1].effect.chance then return nil end
  return deed(m, g.kind)
end

-- n steps of the clock. When a period is over somebody has a turn (state.due); what a battle has left over then is lost.
local function tick(state, c, n)
  local before = state.dayTime or 0
  state.dayTime = math.min(c.day, before + n)
  local turn = math.floor(state.dayTime / c.period)
  if turn > math.floor(before / c.period) then
    state.dayTime, state.due = turn * c.period, true
  end
end

-- Does the clock of Dawn and Dusk run? Only while somebody lives on an island, also an egg (0x02286D8C).
local function lived(state, content)
  if not (content.farm and state.farms and #state.farms > 0) then return false end
  for _, m in ipairs(state.farm or {}) do
    if m.farm then return true end
  end
  return false
end

-- n field steps. Every period one Digimon on the island shown has its turn, also at the very end of the day (0x02287498).
-- Returns true when the day is over, and the last deed. After a deed at the end of the day it says so only with the next
-- step: the scene comes before the report (seen in melonDS). deeds: another I.turn
function I.pass(state, content, n, rng, deeds)
  if not deeds and not lived(state, content) then return false end
  local c, d = cfg(content), nil
  if not state.due then
    if (state.dayTime or 0) >= c.day then return true end
    tick(state, c, n)
  end
  if state.due then
    state.due = nil
    d = (deeds or I.turn)(state, content, I.shown(state), rng or love.math.random)
  end
  if d then
    state.deeds = state.deeds or {}
    state.deeds[#state.deeds + 1] = d
  end
  return state.dayTime >= c.day and not d, d
end

-- A battle; whoever has a turn then has it with the first field step afterwards, on the island that is shown by then
function I.fought(state, content)
  if lived(state, content) and not state.due then tick(state, cfg(content), cfg(content).battle) end
end

-- A day ends on every island (0x020CE5BC). Returns a report in the form of src/farm.lua, with deeds.
function I.day(state, content)
  local c, report = cfg(content), { digimon = {}, goods = {}, deeds = state.deeds or {} }
  report.eaten, report.yield = F.food(state, content)
  report.stored, report.hungry, report.farms = 0, false, {}
  state.farmDays = (state.farmDays or 0) + 1
  report.day = state.farmDays
  for i = 1, #state.farms do
    local need, have = F.food(state, content, i)
    report.hungry = report.hungry or have < need
    report.farms[i] = F.fed(state, content, i, content.farm.needs)
    state.farms[i].warned = nil
  end
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      local exp = m.farm and l == state.farm and not m.egg and F.exp(state, content, m.farm, race(content, m)) or {}
      for r, n in pairs(not m.egg and m.gained or {}) do
        exp[r] = (exp[r] or 0) + n
      end
      local row = { m = m, farm = m.farm, was = F.snap(m), levels = 0, exp = exp, changes = {} }
      if next(exp) then row.levels = require("src.evolve").addExp(content, m, exp, nil, state) end
      if m.talked or m.trained or m.egg then
        m.alone = nil
      else
        m.alone = (m.alone or 0) + 1
        if m.alone >= c.quiet.days and c.quiet.friendship ~= 0 then
          m.alone = nil
          row.changes[1] =
            F.change(state, content, m, { what = "loyalty", value = c.quiet.friendship, chance = 100 }, 100)
        end
      end
      m.gained, m.talked, m.trained, m.moody = nil, nil, nil, nil
      for _, d in ipairs(report.deeds) do
        if d.m == m then
          for _, x in ipairs(d.changes) do
            row.changes[#row.changes + 1] = x
          end
        end
      end
      row.now = F.snap(m)
      if l == state.farm or #row.changes > 0 then report.digimon[#report.digimon + 1] = row end
    end
  end
  state.dayTime, state.deeds = 0, nil
  Quests.refresh(state, content)
  return report
end

-- Training: whatever the goods there offer, so many times a day (0x02293D34)
function I.trainings(state, content, i)
  local out, have = {}, {}
  for _, g in ipairs(F.goods(state, i)) do
    local t = good(content, g).levels[1].training
    if t and not have[t] then
      have[t] = true
      out[#out + 1] = content.farm.trainings[t]
    end
  end
  return out
end

function I.train(state, content, m, id, rng)
  if not m.farm then return false, "farm" end
  local t
  for _, o in ipairs(I.trainings(state, content, m.farm)) do
    if o.id == id then t = o end
  end
  if not t then return false, "none" end
  if (m.trained or 0) >= cfg(content).trainings_a_day then return false, "stress" end
  m.trained = (m.trained or 0) + 1
  local outcome = I.outcome(t.effect.weights, rng)
  local changes = I.apply(state, content, m, t.effect, outcome)
  return true, changes[1], 0, outcome
end

-- The farm shop ---------------------------------------------------------------
function I.offers(state, content)
  local n = #state.farms
  return n < cfg(content).max and { { type = 0, price = content.farm.prices.island[n + 1] } } or {}
end

function I.buy(state, content, offer)
  if (state.money or 0) < offer.price then return false, "money" end
  if not I.add(state, content, offer.type) then return false, "room" end
  Items.pay(state, -offer.price)
  return true
end

-- What can be done to island i: { { kind = "digimon", "memory", "terrain" or "music", id = board, name, price or nil =
-- the best,
--   now, next = { [kind] = n }, own = it is bought already, set = it is in use }, ... }
function I.renovations(state, content, i)
  local f, c, out = state.farms[i], cfg(content), {}
  for _, kind in ipairs({ "digimon", "memory" }) do
    local most = kind == "digimon" and math.min(c.best.digimon, land(content, f).digimon[1]) or c.best.memory
    local more = f[kind] < most
    out[#out + 1] = {
      kind = kind,
      now = { [kind] = f[kind] },
      next = more and { [kind] = f[kind] + c.step[kind] } or nil,
      price = more and content.farm.prices[kind][(f[kind] - c.start[kind]) / c.step[kind] + 1] or nil,
    }
  end
  for _, b in ipairs({
    { "terrain", content.farm.types, f.terrains or {}, f.type },
    { "music", content.farm.music, f.tunes or {}, f.music or 0 },
  }) do
    for id = 0, #b[2] do
      local o = b[2][id]
      if o.price or b[3][id] or id == 0 and next(b[3]) then
        local own = b[3][id] or id == 0
        out[#out + 1] =
          { kind = b[1], id = id, name = o.name, price = own and 0 or o.price, own = own, set = b[4] == id }
      end
    end
  end
  return out
end

function I.renovate(state, content, i, kind, id)
  for _, o in ipairs(I.renovations(state, content, i)) do
    if o.kind == kind and o.id == id then
      if not o.price or o.set then return false, "best" end
      if (state.money or 0) < o.price then return false, "money" end
      local f = state.farms[i]
      if kind == "terrain" then
        local b = content.farm.types[id]
        if b.digimon[1] < #F.digimon(state, i) then return false, "room" end
        f.terrains = f.terrains or {}
        f.type, f.terrains[id] = id, true
      elseif kind == "music" then
        f.tunes = f.tunes or {}
        f.music, f.tunes[id] = id, true
      else
        f[kind] = f[kind] + cfg(content).step[kind]
      end
      Items.pay(state, -o.price)
      F.prepare(state, content)
      return true
    end
  end
  return false, "best"
end

function I.worth() return nil end

return I
