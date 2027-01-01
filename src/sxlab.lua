-- The DigiLab of Digimon Story: Super Xros Wars. Nobody digivolves there. A Digimon is made from the parts of its
-- melody, takes in others (Jogress Up), or comes out of several of them by a DigiScore (DigiFusion). state.scan counts
-- the parts of a melody, see src/sxworld.lua. Screens: src/scenes/sxlab.lua.
local Evolve = require("src.evolve")
local Rules = require("data.rules")
local St = require("src.state")
local L = {}

local KEYS = { "hp", "sp", "atk", "spirit", "spd", "def" } -- in this order in every table
local MAIN = { atk = true, spirit = true, spd = true, def = true }
local LIMIT = { hp = 9999, sp = 9999, atk = 1000, spirit = 1000, spd = 1000, def = 1000 }
L.PARTS = 10 -- of a melody at once: as many levels the new one has (0x0207D464)
L.SUBS = 4 -- as many can be taken in at once
L.MOVES = 4

local cut = math.floor

local function full(state) return #state.party + #state.reserve + #state.farm >= Rules.partySize.all end

local function lists(state) return { state.party, state.reserve, state.farm } end

-- The list a Digimon is in, and its number there
local function where(state, m)
  for _, l in ipairs(lists(state)) do
    for i, o in ipairs(l) do
      if o == m then return l, i end
    end
  end
end

-- All one has: those in front, those behind, the rest
function L.own(state)
  local out = {}
  for _, l in ipairs(lists(state)) do
    for _, m in ipairs(l) do
      if not m.egg then out[#out + 1] = m end
    end
  end
  return out
end

local function gone(state, m)
  local l, i = where(state, m)
  if l then table.remove(l, i) end
end

-- Somebody has to go on in front (0x0205F94C)
local function lead(state)
  if #state.party == 0 then
    local from = #state.reserve > 0 and state.reserve or state.farm
    state.party[1] = table.remove(from, 1)
  end
  St.arrange(state.party)
end

local function met(state, id)
  state.owned = state.owned or {}
  state.owned[id] = true
end

-- Melodies ----------------------------------------------------------------------------------------------------------

-- { { id, n }, ... } in the order of the list of Digimon
function L.melodies(state, content)
  local out = {}
  for id, n in pairs(state.scan) do
    if n > 0 and content.species[id] then out[#out + 1] = { id = id, n = n } end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Makes one from n parts of its melody, which is then on level n (0x0204805C). nil and "full" or "none" if not
function L.make(state, content, id, n, rng)
  if full(state) then return nil, "full" end
  n = math.min(n, L.PARTS, state.scan[id] or 0)
  if n < 1 then return nil, "none" end
  local m = St.newMon(content, id, 1)
  m.loyalty = St.friendship(content)
  m.aptitude = math.max(m.aptitude or 99, n)
  for level = 1, n - 1 do
    Evolve.addExp(content, m, { [0] = Rules.expPerLevel(level, content.species[id], content.growth) }, rng, state)
  end
  m.hp, m.sp = m.stats.hp, m.stats.sp
  state.scan[id] = state.scan[id] - n
  met(state, id)
  state.farm[#state.farm + 1] = m
  return m
end

-- Turns one back into one part of its melody: false while it is the only one
function L.unmake(state, m)
  if #L.own(state) < 2 then return false end
  m.equip = nil
  gone(state, m)
  lead(state)
  state.scan[m.id] = math.min(99, (state.scan[m.id] or 0) + 1)
  return true
end

-- Several become one ------------------------------------------------------------------------------------------------

-- The order in which they count (0x020B34A8): level, friendship, the four stats, HP and MP; then the order of choice
local function strongest(content, list)
  local rows = {}
  for i, m in ipairs(list) do
    local s = St.baseStats(content, m)
    rows[i] = { m = m, s = s, m.level, m.loyalty or 0, s.atk + s.spirit + s.spd + s.def, s.hp + s.sp, -i }
  end
  table.sort(rows, function(a, b)
    for k = 1, 5 do
      if a[k] ~= b[k] then return a[k] > b[k] end
    end
    return false
  end)
  return rows
end

-- What comes out of it: a percentage of the stats of the strongest, by the kind of growth of the new one, and a part
-- of those of the others. how: "jogress" (0x020B2C5C) or "fusion" (0x020B3050); list: everybody, in the order of choice
local KIND = {
  jogress = { level = 11, points = 20, top = 5 },
  fusion = { level = 8, points = 40, top = 8 },
}
function L.sum(content, how, id, list)
  local k, rows = KIND[how], strongest(content, list)
  local first = rows[1]
  local percent = content.fuse[how][content.species[id].base.statType]
  local out = { points = (first.m.loyalty or 0) + k.points, top = (first.m.aptitude or 99) + k.top, first = first.m }
  for i, key in ipairs(KEYS) do
    out[key] = cut(first.s[key] * (percent[i] + cut(first.m.level / k.level)) / 100)
  end
  for i = 2, #rows do
    local r, level = rows[i], rows[i].m.level
    for _, key in ipairs(KEYS) do
      out[key] = out[key] + (MAIN[key] and cut(r.s[key] / 25) + cut(level / 6) or cut(r.s[key] / 20) + 2 * level)
    end
    out.points = out.points + cut(level / 24) + 1 + cut((r.m.loyalty or 0) / 2)
    out.top = out.top + cut(level / 33) + 1
  end
  for _, key in ipairs(KEYS) do
    out[key] = math.max(1, math.min(LIMIT[key], out[key]))
  end
  out.points, out.top = math.min(1000, out.points), math.min(99, out.top)
  return out
end

-- m gets these values on level 1
local function set(content, m, sum)
  m.level, m.exp, m.raceExp = 1, 0, nil
  m.aptitude, m.loyalty = sum.top, sum.points
  m.extra = nil
  local usual = St.baseStats(content, m)
  m.extra = {}
  for _, k in ipairs(KEYS) do
    m.extra[k] = sum[k] - usual[k]
  end
  St.refresh(content, m)
  m.hp, m.sp = m.stats.hp, m.stats.sp
end

-- What main could know after taking in those: { id, ... }, its own first
function L.moves(main, subs)
  local out, seen = {}, {}
  for _, m in ipairs({ main, unpack(subs) }) do
    for _, id in ipairs(m.moves or {}) do
      if not seen[id] then
        out[#out + 1], seen[id] = id, true
      end
    end
  end
  return out
end

-- main stays who it is, on level 1, and the others are gone (0x0205B9BC). moves: what it knows then
function L.jogress(state, content, main, subs, moves, rng)
  local sum = L.sum(content, "jogress", main.id, { main, unpack(subs) })
  for _, m in ipairs(subs) do
    m.equip = nil
    gone(state, m)
  end
  lead(state)
  if rng(1000) > 500 then main.personality = sum.first.personality end -- else its own
  main.moves = {}
  for i = 1, math.min(L.MOVES, #moves) do
    main.moves[i] = moves[i]
  end
  main.equip, main.wants = nil, nil
  set(content, main, sum)
  return main
end

-- DigiScores --------------------------------------------------------------------------------------------------------

-- Those one has: { { id, item }, ... }
function L.scores(state, content)
  local out = {}
  for id, n in pairs(state.items) do
    local it = content.items[id]
    if n > 0 and it and it.makes then out[#out + 1] = { id = id, item = it } end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

-- Can m take part? It has to have the level and the values (0x0207AD4C)
function L.fits(state, content, score, m)
  if m.job or m.level < score.level then return false end -- nobody who is at work on the farm
  local s = St.baseStats(content, m)
  for _, c in ipairs(score.wants) do
    if c.what == "known" then
      if not (state.owned or {})[c.value] then return false end
    elseif c.what == "owned" then
      local is = false
      for _, o in ipairs(L.own(state)) do
        is = is or o.id == c.value
      end
      if not is then return false end
    elseif c.what == "loyalty" then
      if (m.loyalty or 0) < c.value then return false end
    elseif s[c.what] < c.value then
      return false
    end
  end
  return true
end

-- For each one the score asks for: those who could be it
function L.choices(state, content, score)
  local out = {}
  for i, id in ipairs(score.from) do
    out[i] = {}
    for _, m in ipairs(L.own(state)) do
      if m.id == id and L.fits(state, content, score, m) then table.insert(out[i], m) end
    end
  end
  return out
end

-- The new one stands where the first of them stood. Its nature is that of one of them.
function L.fuse(state, content, score, list, rng)
  local sum, natures, seen = L.sum(content, "fusion", score.makes, list), {}, {}
  for _, m in ipairs(list) do
    if m.personality and not seen[m.personality] then
      natures[#natures + 1], seen[m.personality] = m.personality, true
    end
  end
  table.sort(natures)
  local l, i = where(state, list[1])
  local place = list[1].place
  for _, m in ipairs(list) do
    m.equip = nil
    gone(state, m)
  end
  local m = St.newMon(content, score.makes, 1)
  m.personality = natures[1] and natures[rng(#natures)] or m.personality
  set(content, m, sum)
  m.place = place
  table.insert(l, math.min(i, #l + 1), m)
  lead(state)
  met(state, m.id)
  return m
end

return L
