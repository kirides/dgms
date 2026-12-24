-- DigiEggs: two Digimon make one, it grows on a farm and hatches when its conditions are met. No LÖVE here. Rules from
-- the program of Dawn: which egg 0x02034AF8, its size 0x02035818, hatching 0x02034D00 and 0x02034E2C. The original
-- pairs one's own Digimon only with that of a friend over link play. Here both may be one's own. An egg is a Digimon
-- record like the others: m.id is its kind (0 to 63), m.egg = { size =, of = { species, species } }.
local Evolve = require("src.evolve")
local Rules = require("data.rules")
local St = require("src.state")
local M = {}

local function cfg(content) return content.game.eggs end

local function meets(state, content, m, needs)
  for _, n in ipairs(needs) do
    local c = cfg(content).conditions[n.type]
    local ok
    if c and c.what == "race" then
      ok = content.species[m.id].base.race == c.of
    elseif c and c.what == "personality" then
      ok = m.personality == c.of
    elseif c and c.what == "species" then
      ok = m.id == c.of
    else
      ok = Evolve.need(state, content, m, n, cfg(content).conditions)
    end
    if not ok then return false end
  end
  return true
end

-- What is kept of each kind of egg (0x02035970): how many, the biggest with its parents, and which of its forms
-- hatched. A Digimon keeps its parents as { species, species, both parents of the first, both of the second }, unknown
-- ones nil (0x020341F4).
function M.remember(state, m)
  state.eggs = state.eggs or {}
  local r = state.eggs[m.id] or { count = 0, size = 0, forms = {} }
  state.eggs[m.id], r.count = r, math.min(99, r.count + 1)
  if r.size < m.egg.size then
    r.size, r.of = m.egg.size, m.egg.of
  end
end

-- The kinds laid so far, the biggest first: { { id, record }, ... }
function M.records(state)
  local list = {}
  for id, r in pairs(state.eggs or {}) do
    list[#list + 1] = { id = id, record = r }
  end
  table.sort(list, function(a, b)
    if a.record.size ~= b.record.size then return a.record.size > b.record.size end
    return a.id < b.id
  end)
  return list
end

-- The kind of egg two would lay; rng(n) from 1 to n
function M.kind(state, content, a, b, rng)
  local best, list = math.huge, {}
  for i = 0, #content.eggs.kinds do
    local e = content.eggs.kinds[i]
    local n = e.needs
    if
      meets(state, content, a, n[1]) and meets(state, content, b, n[2])
      or meets(state, content, b, n[1]) and meets(state, content, a, n[2])
    then
      if e.order < best then
        best, list = e.order, {}
      end
      if e.order == best then list[#list + 1] = i end
    end
  end
  if best == cfg(content).usual and rng(100) <= cfg(content).rare.chance then return cfg(content).rare.kind end
  return list[rng(#list)] or 0
end

local function points(content, m)
  local s, n = St.baseStats(content, m), 0
  local function add(v, low, high) n = n + (v >= high and 3 or v >= low and 2 or 1) end
  add(s.hp, 300, 1200)
  add(s.sp, 300, 1200)
  for _, k in ipairs({ "atk", "def", "spirit", "spd" }) do
    add(s[k], 90, 300)
  end
  add(m.loyalty or Rules.loyalty, 60, 90)
  return n
end

-- 2243 for two weak ones up to 27946 for two strong ones after a thousand eggs
function M.size(state, content, a, b, rng)
  return math.floor(
    (points(content, a) + points(content, b) + math.floor(math.min(999, state.matches or 0) / 10))
      * 178
      * (89 + rng(21))
      / 100
  )
end

function M.pairs(content, a, b) return a ~= b and not a.egg and not b.egg and not a.favor and not b.favor end

-- Lays one: into the reserve or onto a farm. Returns it, or nil when there is no room. Nobody is used up.
function M.lay(state, content, a, b, rng)
  if #state.party + #state.reserve + #state.farm >= Rules.partySize.all then return nil end
  local m = St.newMon(content, M.kind(state, content, a, b, rng))
  local home = state.farm
  if not (state.farms and content.farm and require("src.farm").place(state, content, m)) then
    if #state.reserve >= Rules.partySize.reserve then return nil end
    home = state.reserve
  end
  m.egg, m.nick = { size = M.size(state, content, a, b, rng), of = { a.id, b.id } }, "DigiEgg"
  local old, young = a.parents or {}, b.parents or {}
  m.parents = { a.id, b.id, old[1], old[2], young[1], young[2] }
  M.remember(state, m)
  St.refresh(content, m)
  home[#home + 1] = m
  state.matches = (state.matches or 0) + 1
  return m
end

-- The animations of the sprite of numbers for a size, left to right, and how far apart: { { anim, x }, ... }. A size
-- counts tenths; 10 is the point, 11 "cm". The places are those of the original (0x0211DA50), more digits go on to the
-- left.
function M.digits(size)
  local list, x = { { 10, 120 }, { size % 10, 128 }, { 11, 144 } }, 104
  local rest = math.floor(size / 10)
  repeat
    table.insert(list, 1, { rest % 10, x })
    rest, x = math.floor(rest / 10), x - 16
  until rest == 0
  return list
end

-- What it takes to hatch: { ok, needs = { { type, value, ok, have, want } } }
function M.ready(state, content, m)
  return Evolve.check(state, content, m, content.eggs.kinds[m.id].hatch, cfg(content).conditions)
end

-- Returns true. m becomes a new Digimon that gets a part of what the egg had, more from a big one.
function M.hatch(state, content, m, rng)
  if not m.egg or not M.ready(state, content, m).ok then return false end
  local draw, id = rng(100) - 1, nil
  for _, h in ipairs(content.eggs.kinds[m.id].into) do
    if draw < h.below then
      id = h.id
      break
    end
  end
  if not id then return false end
  local record = state.eggs and state.eggs[m.id]
  if record then record.forms[id] = true end
  local more = math.floor(m.egg.size / 2) + 2500
  local function part(v) return math.floor(v / 5) + math.floor(4 * more * v / 100000) end
  local old, new, made =
    St.baseStats(content, m), Rules.stats(content.species[id], content.species[id].base.level, content.growth), {}
  for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
    made[k] = new[k] + part(old[k])
  end
  local aptitude = math.min(99, content.species[id].base.aptitude + part(m.aptitude or 0))
  m.egg, m.nick, m.moves, m.forms, m.traits, m.raceExp, m.sees = nil, nil, nil, nil, nil, nil, nil
  Evolve.become(state, content, m, id, nil, made)
  m.aptitude, m.loyalty, m.personality = aptitude, Rules.loyalty, St.personality(content.species[id])
  Evolve.prepare(content, m)
  St.refresh(content, m)
  if cfg(content).shell then require("src.items").add(state, content, cfg(content).shell) end
  return true
end

return M
