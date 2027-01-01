-- Rules for the farm islands of Digimon Story: Lost Evolution, where they differ from src/islands.lua (Dawn and Dusk).
-- There is no food and no memory; every island has room for eight Digimon and six goods. Its boards of ground and music
-- have levels: f.type and f.music are the ones in use, f.terrains and f.tunes those the player owns.
local Items = require("src.items")
local F = require("src.farm")
local Fixes = require("src.fixes")
local Islands = require("src.islands")
local Num = require("src.num")
local Rules = require("data.rules")
local I = setmetatable({}, { __index = Islands })

local function cfg(content) return content.game.farm end
function I.unnamed(_, content, i) return content.farm.suggested(i) end
local function board(content, id) return cfg(content).levels * id end

-- t: number of a board of the ground, as the script has it
function I.add(state, content, t)
  local c = cfg(content)
  if #state.farms >= c.max then return nil end
  local f = F.new(board(content, t or 0), c.start)
  f.terrains = { [f.type] = true }
  state.farms[#state.farms + 1] = f
  F.prepare(state, content)
  return #state.farms
end

function I.memory() return nil end
function I.places(_, content) return cfg(content).start.goods end
function I.room(state, content, i)
  local c = cfg(content).start
  return c.digimon - #F.digimon(state, i), c.goods - #F.goods(state, i)
end

function I.put(state, content, g, i, at)
  if g.farm == i then return true end
  local taken = {}
  for _, o in ipairs(F.goods(state, i)) do
    taken[o.place] = true
  end
  for place = at or 1, at or I.places(state, content) do
    if not taken[place] then
      g.farm, g.place = i, place
      return true
    end
  end
  return false, "room"
end

function I.food() return 0, 0 end
function I.rate() return 100 end

-- EXP of a day for a Digimon of race r: what the two boards give it. EXP has no kinds here, all is kind 0.
function I.exp(state, content, i, r)
  local f = state.farms[i]
  local music = f.music and content.farm.music[f.music]
  local n = (content.farm.types[f.type].exp[r] or 0) + (music and music.exp[r] or 0)
  return n > 0 and { [0] = n } or {}
end

-- EXP for the end of the day; there is a most (0x0224A1E0)
local function gain(m, n)
  m.gained = m.gained or {}
  m.gained[0] = math.min(30000, (m.gained[0] or 0) + n)
end

-- One of a list { value, percent up to here }
local function pick(list, rng)
  local n = rng(100)
  for _, o in ipairs(list) do
    if n <= o[2] then return o[1] end
  end
end

-- What a Digimon does: goods it uses, a picture of something else it does, or nil (0x021122A0)
local function deed(state, content, i, rng)
  local c, goods, use = cfg(content), F.goods(state, i), {}
  local chance, n = content.farm.turns[math.min(#goods, c.turns.most)], rng(100) - 1
  if n < chance.goods then
    for _, g in ipairs(goods) do
      if not I.workshop(state, content, g) then use[#use + 1] = g.kind end
    end
    local kind = use[1] and use[rng(#use)]
    return kind and rng(100) <= content.farm.goods[kind].levels[1].effect.chance and kind
  elseif n < chance.goods + chance.bond then
    return pick(c.bond, rng)
  elseif n < chance.goods + chance.bond + chance.find then
    return pick(c.find, rng)
  end
end

-- Somebody on one of the islands does something, nobody who works (0x02112094). The original forgets the islands behind
-- one without Digimon (src/fixes.lua "islands"). Returns { m, farm, good = kind, outcome, changes }, or nil.
function I.turn(state, content, _, rng)
  local islands, free = {}, {}
  local all = Fixes.on(content.game, "islands")
  for i = 1, #state.farms do
    if #F.digimon(state, i) > 0 then
      islands[#islands + 1] = i
    elseif not all then
      break
    end
  end
  local i = islands[1] and islands[rng(#islands)]
  local kind = i and deed(state, content, i, rng)
  for _, m in ipairs(kind and F.digimon(state, i) or {}) do
    if not m.egg and not m.job then free[#free + 1] = m end
  end
  if #free == 0 then return nil end
  local e = content.farm.goods[kind].levels[1].effect
  local outcome, m = Islands.outcome(e.weights, rng), free[rng(#free)]
  local v, changes = e.values[outcome], {}
  if e.what ~= "exp" then
    changes = Islands.apply(state, content, m, e, outcome)
  elseif v > 0 then
    if e.race == content.species[m.id].base.race then v = 2 * v end
    gain(m, v)
    changes[1] = { what = "exp", race = "all", value = v }
  end
  return { m = m, farm = i, good = kind, outcome = outcome, changes = changes }
end

-- When the Digivice is seen again it shows one of the islands with Digimon, each as likely (0x02113C5C)
function I.visit(state, content, rng)
  local n, some = #(state.farms or {}), {}
  if n == 0 then return end
  for i = 1, n do
    if #F.digimon(state, i) > 0 then some[#some + 1] = i end
  end
  rng = rng or love.math.random
  state.shown = #some > 0 and some[rng(#some)] or rng(n)
end

-- n ticks of the clock; somebody has a turn after each period. Returns true when the day is over, and the last deed;
-- after a deed at its very end only with the next call.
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

-- Training with goods, which a Digimon can stand so many times a day (0x02249D58). EXP is for everybody, twice as much
-- for the race the goods are made for. Some have a trait that helps with it.
function I.train(state, content, m, id, rng)
  if not m.farm then return false, "farm" end
  local t
  for _, o in ipairs(I.trainings(state, content, m.farm)) do
    if o.id == id then t = o end
  end
  if not t then return false, "none" end
  if (m.trained or 0) >= cfg(content).trainings_a_day then return false, "stress" end
  m.trained = (m.trained or 0) + 1
  rng = rng or love.math.random
  local e, help = t.effect, 0
  for _, k in ipairs(content.species[m.id].base.traits or {}) do
    help = help + (content.traits[k].bonus.training or 0)
  end
  local outcome = Islands.outcome(e.weights, function(n) return Num.clamp(rng(n) + help, 1, n) end)
  if outcome > 2 then I.befriend(m, cfg(content).trained) end
  local v = e.values[outcome]
  if v == 0 then return true, nil, 0, outcome end
  if e.what ~= "exp" then return true, Islands.apply(state, content, m, e, outcome)[1], 0, outcome end
  local race = not Fixes.on(content.game, "training") and e.asked or e.race
  if race == content.species[m.id].base.race then v = 2 * v end
  gain(m, v)
  return true, { what = "exp", race = "all", value = v }, 0, outcome
end

function I.befriend(m, n) m.loyalty = Num.clamp((m.loyalty or Rules.loyalty) + n, 1, 100) end

-- A meal, once a day: gives back strength for trainings, more to a friendly Digimon (0x02249524). Returns how good it was,
-- 1 to 3, or false and "egg", "fed" or "full".
function I.feed(_, content, m, rng)
  if m.egg or m.fed then return false, m.egg and "egg" or "fed" end
  if (m.trained or 0) <= 0 then return false, "full" end
  rng = rng or love.math.random
  local c, n, how = cfg(content).meal, rng(100), 3
  for _, mood in ipairs(c.moods) do
    if (m.loyalty or Rules.loyalty) >= mood[1] then
      how = n <= mood[2] and 1 or n <= mood[2] + mood[3] and 2 or 3
      break
    end
  end
  m.fed, m.trained = true, math.max(0, m.trained - c.gives[how])
  return how
end

-- Workshops: goods where one Digimon of the island works; when a day ends it may have made something ---------------------
function I.workshop(_, content, g)
  return content.farm.workshops and content.farm.workshops[content.farm.goods[g.kind].workshop]
end

-- Who works with these goods; m.job = place of the goods
function I.worker(state, _, g)
  for _, m in ipairs(g.farm and F.digimon(state, g.farm) or {}) do
    if m.job == g.place then return m end
  end
end

function I.assign(state, content, g, m)
  local before = I.worker(state, content, g)
  if before then before.job = nil end
  if m then m.job = g.place end
end

-- Percent that m makes something with g (0x02248368)
function I.chance(state, content, g, m)
  local w, list = I.workshop(state, content, g), content.farm.workshops
  local n = w.chance
    + (list.stages[content.species[m.id].base.stage] or 0)
    + (list.levels[math.floor(m.level / 10)] or 0)
  return Num.clamp(n, 0, 100)
end

-- What m made: quality 1 (best) to 3 and the thing, or nil (0x0210FFBC)
local function make(state, content, g, m, rng)
  if rng(100) - 1 > I.chance(state, content, g, m) then return nil end
  local w = I.workshop(state, content, g)
  local function can(need)
    if not need[1] then return true end
    if need[1] == "luck" then return rng(100) - 1 > need[2] end
    return (need[1] == "level" and m.level or need[1] == "loyalty" and (m.loyalty or 0) or m.stats[need[1]]) >= need[2]
  end
  for q = 1, 3 do
    if can(w.needs[q][1]) and can(w.needs[q][2]) then return q, w.makes[q][content.species[m.id].base.race] end
  end
end

-- The Expedition Team: m.away -----------------------------------------------------------------------------------------
function I.team(state)
  local out = {}
  for _, m in ipairs(state.farm) do
    if m.away then out[#out + 1] = m end
  end
  return out
end

-- Sends m of a farm out, or calls it back to farm `i`.
function I.send(state, content, m, away, i)
  if not away then return F.place(state, content, m, i) end
  if m.egg then return false, "egg" end
  if #I.team(state) >= cfg(content).expedition.team then return false, "room" end
  m.away, m.farm, m.job = true, nil, nil
  return true
end

-- What m brings home: a thing and EXP, or nil. The friendlier it is, the more often it finds something; the thing
-- depends on its stage and level (0x02110254, 0x02110318).
local function find(content, m, rng)
  local e, stage = cfg(content).expedition, content.species[m.id].base.stage
  if stage < 1 or stage > e.stages then return nil end
  if rng(e.of) - 1 > math.max(e.least, m.loyalty or 0) then return nil end
  local row = Num.clamp(math.floor(m.level / 3) - (rng(3) - 1), 0, e.count - 1)
  return content.farm.finds[row][stage], content.farm.finds[row].exp
end

-- report.made, report.found = { { m, item, farm }, ... }; item 0 is a thing like any other
function I.day(state, content, rng)
  rng = rng or love.math.random
  local made, found, before = {}, {}, {}
  for _, l in ipairs({ state.party, state.reserve, state.farm }) do
    for _, m in ipairs(l) do
      m.fed = nil
      if l == state.farm and not m.egg then
        before[m] = m.loyalty or Rules.loyalty
        I.befriend(m, cfg(content).daily or 0)
      end
    end
  end
  if content.farm.workshops then
    for _, g in ipairs(state.goods or {}) do
      local m = g.farm and I.workshop(state, content, g) and I.worker(state, content, g)
      if m then
        local q, item = make(state, content, g, m, rng)
        if item then
          Items.add(state, content, item)
          local w = I.workshop(state, content, g)
          F.change(state, content, m, { what = w.stat, value = w.gain[q], max = w.max, chance = 100 }, 100)
          made[#made + 1] = { m = m, item = item, farm = g.farm }
        end
      end
    end
    for _, m in ipairs(I.team(state)) do
      local item, exp = find(content, m, rng)
      if item then
        Items.add(state, content, item)
        m.gained = m.gained or {}
        m.gained[0] = (m.gained[0] or 0) + exp -- here without the most of `gain`
        found[#found + 1] = { m = m, item = item }
      end
    end
  end
  local report = Islands.day(state, content)
  for _, row in ipairs(report.digimon) do
    if before[row.m] then row.was.loyalty = before[row.m] end
  end
  report.made, report.found = made, found
  return report
end

function I.offers(state, content)
  local c, out = cfg(content), {}
  for b = 0, #state.farms < c.max and c.boards - 1 or -1 do
    out[#out + 1] = { type = board(content, b), board = b, price = c.price }
  end
  return out
end

function I.buy(state, content, offer)
  if (state.money or 0) < offer.price then return false, "money" end
  if not I.add(state, content, offer.board) then return false, "room" end
  Items.pay(state, -offer.price)
  return true
end

-- Of every board the best level the player owns for this island, and the next one
function I.renovations(state, content, i)
  local f, c, out = state.farms[i], cfg(content), {}
  for _, l in ipairs({
    { "terrain", content.farm.types, f.terrains or {}, f.type },
    { "music", content.farm.music, f.tunes or {}, f.music },
  }) do
    for b = 0, c.boards - 1 do
      local best = -1
      for level = 0, c.levels - 1 do
        if l[3][board(content, b) + level] then best = level end
      end
      for level = math.max(0, best), math.min(best + 1, c.levels - 1) do
        local o = l[2][board(content, b) + level]
        local own = level <= best
        out[#out + 1] = {
          kind = l[1],
          id = o.id,
          name = o.name,
          level = level + 1,
          price = own and 0 or o.price,
          own = own,
          set = l[4] == o.id,
        }
      end
    end
  end
  return out
end

function I.renovate(state, content, i, kind, id)
  for _, o in ipairs(I.renovations(state, content, i)) do
    if o.kind == kind and o.id == id then
      if o.set then return false, "best" end
      if (state.money or 0) < o.price then return false, "money" end
      local f = state.farms[i]
      local own, use = kind == "terrain" and "terrains" or "tunes", kind == "terrain" and "type" or "music"
      f[own] = f[own] or {}
      f[own][id], f[use] = true, id
      Items.pay(state, -o.price)
      F.prepare(state, content)
      return true
    end
  end
  return false, "best"
end

return I
