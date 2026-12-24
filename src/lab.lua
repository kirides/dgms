-- The DigiLab of Digimon World Dawn and Dusk: DNA digivolution and armor digivolution. Data: content.lab, see
-- src/rom/dwlab.lua; the numbers are in the program (overlay 8, addresses of Dawn). Everything else a lab does is in
-- src/evolve.lua.
local Evolve = require("src.evolve")
local Quests = require("src.quests")
local St = require("src.state")
local L = {}

local STATS = { "hp", "sp", "atk", "def", "spirit", "spd" }
local MOST = { hp = 9999, sp = 9999, atk = 999, def = 999, spirit = 999, spd = 999 }
local MAIN, ADDED = { hp = 80, sp = 80 }, 30 -- percent of both that the new one gets; other values 70 (0x022852FC)
local LEVELS, RESIST, APTITUDE = 12, 1400, 99

local function lists(state) return { state.party, state.reserve, state.farm } end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function race(content, m) return content.species[m.id].base.race end

-- DNA -------------------------------------------------------------------------
-- What m becomes with `other`, a record of content.lab.dna, or nil. When the result is of a lower generation than m,
-- both have to meet the conditions, else only m (0x02285148).
function L.fuse(state, content, m, other)
  for _, e in ipairs(content.lab.dna[m.id] or {}) do
    if e.with == other.id then
      local ok = Evolve.check(state, content, m, e.needs).ok
      if ok and Quests.stage(content, m.id) > Quests.stage(content, e.id) then
        ok = Evolve.check(state, content, other, e.needs).ok
      end
      if ok then return e end
    end
  end
end

-- Two that give no new form in either order can still be joined: m keeps its form and changes a little (0x02284188).
function L.trains(state, content, m, other)
  return math.abs(m.level - other.level) <= LEVELS
    and not L.fuse(state, content, m, other)
    and not L.fuse(state, content, other, m)
end

-- Whom m can be joined with: { { m = other, id = the result or nil when m keeps its form }, ... }, new forms first. The
-- other one is gone afterwards, so nobody may be used who is the last one in the team, or is waiting for a favour.
function L.partners(state, content, m)
  local out, rest = {}, {}
  if m.favorQuest or m.egg then return out end
  for i, l in ipairs(lists(state)) do
    for _, o in ipairs(l) do
      local last = i < 3 and #state.party + #state.reserve < 2
      if o ~= m and not last and not o.favorQuest and not o.egg then
        local e = L.fuse(state, content, m, o)
        if e then
          out[#out + 1] = { m = o, id = e.id }
        elseif L.trains(state, content, m, o) then
          rest[#rest + 1] = { m = o }
        end
      end
    end
  end
  for _, r in ipairs(rest) do
    out[#out + 1] = r
  end
  return out
end

local function remove(state, m)
  local had = #state.party
  for _, l in ipairs(lists(state)) do
    for i = #l, 1, -1 do
      if l[i] == m then table.remove(l, i) end
    end
  end
  -- a team that has fewer than three after losing one gets the first of the reserve (0x020309B4)
  if #state.party < had and #state.party < 3 and state.reserve[1] then
    state.party[#state.party + 1] = table.remove(state.reserve, 1)
  end
  St.arrange(state.party)
end

local function resist(content, m, e)
  local base = content.species[m.id].base.resist
  return (base and base[e] or 500) + (m.resistOwn and m.resistOwn[e] or 0)
end

-- What can change when m keeps its form (0x02284288): the kinds in the order in which they are tried, at most three
-- hit. chance: percent without the partner; by its race (0 Holy, 1 Dark, 2 Dragon, ...) more for a few and less for the
-- opposite; less only when the two are of different groups (even and odd races).
-- numbers: resistance to that element
local WHAT = { "hp", "sp", "atk", "def", "spirit", "spd", 1, 3, 7, 5, 2, 4, 6, 8 }
local CHANCE = { 30, 30, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20, 20 }
local ORDER =
  { [0] = { 3, 4, 1, 2, 5, 6, 7, 8, 9, 10, 14, 13, 12, 11 }, { 3, 4, 1, 2, 5, 6, 11, 12, 13, 14, 10, 9, 8, 7 } }
local BY = {
  [0] = {
    same = { 0, 20, 0, 0, 20, 0, 30, 0, 0, 0, 0, 0, 0, 0 },
    other = { 0, 20, -10, 0, 10, 0, 15, 0, 0, 0, -10, -10, -10, -10 },
  },
  {
    same = { 0, 0, 20, 0, 20, 0, 0, 0, 0, 0, 30, 0, 0, 0 },
    other = { 0, -15, 20, 0, 10, 0, -10, -10, -10, -10, 15, 0, 0, 0 },
  },
  {
    same = { 20, 0, 20, 0, 0, 0, 0, 30, 0, 0, 0, 0, 0, 0 },
    other = { 20, 0, 10, 0, 0, -10, 0, 15, 0, 0, -10, -10, -10, -10 },
  },
  {
    same = { 0, 0, 20, 0, 0, 20, 0, 0, 0, 0, 0, 30, 0, 0 },
    other = { -15, 0, 10, 0, 0, 20, -10, -10, -10, -10, 0, 15, 0, 0 },
  },
  {
    same = { 0, 0, 0, 0, 20, 20, 0, 0, 0, 30, 0, 0, 0, 0 },
    other = { -15, -15, 0, 0, 20, 20, 0, 0, 0, 15, -10, -10, -10, -10 },
  },
  {
    same = { 20, 0, 0, 20, 0, 0, 0, 0, 0, 0, 0, 0, 30, 0 },
    other = { 20, -15, 0, 5, 0, 0, -10, -10, -10, -10, 0, 0, 15, 0 },
  },
  {
    same = { 0, 20, 0, 20, 0, 0, 0, 0, 30, 0, 0, 0, 0, 0 },
    other = { -15, 20, 0, 10, 0, 0, 0, 0, 15, 0, -10, -10, -10, -10 },
  },
  {
    same = { 20, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 30 },
    other = { 20, 20, 0, 0, -10, -10, -10, -10, -10, -10, 0, 0, 0, 15 },
  },
}
local STEPS = { big = { 120, 70, 20, -10, -30 }, stat = { 12, 7, 2, -1, -3 }, resist = { 8, 4, 2, -1, -3 } }

-- How likely each of the five steps is, by how many levels m is above the other.
function L.odds(above)
  local c = { 10, 50, 20, 15, 5 }
  local function add(a, b, d, e, f) c = { c[1] + a, c[2] + b, c[3] + d, c[4] + e, c[5] + f } end
  if above >= 10 then
    add(-10, -10, 0, 15, 5)
  elseif above > 0 then
    add(-10, -5, 0, 10, 5)
  elseif above == 0 then
    add(5, 0, 0, 0, -5)
  elseif above >= -5 then
    add(0, 0, 5, -5, 0)
  elseif above > -10 then
    add(0, 10, 0, -10, 0)
  else
    add(5, 10, 0, -10, -5)
  end
  return c
end

-- rng(n): 1 to n. Returns what changed: { { what = stat, "aptitude" or element number, by }, ... }
local function train(content, m, other, rng)
  local changes = {}
  if rng(100) <= 10 and m.aptitude < APTITUDE then
    m.aptitude = m.aptitude + 1
    changes[1] = { what = "aptitude", by = 1 }
  end
  local mine, its = race(content, m), race(content, other)
  local more = (BY[its] or BY[0])[mine % 2 == its % 2 and "same" or "other"]
  local kinds = {}
  for _, k in ipairs(ORDER[mine % 2]) do
    if #kinds == 3 then break end
    if rng(100) <= CHANCE[k] + more[k] then kinds[#kinds + 1] = k end
  end
  local odds, stats = L.odds(m.level - other.level), St.baseStats(content, m)
  m.extra = m.extra or {}
  for _, k in ipairs(kinds) do
    local roll, step = rng(100) - 1, 1
    while step < 5 and roll >= odds[step] do
      roll, step = roll - odds[step], step + 1
    end
    local what = WHAT[k]
    local by = STEPS[k <= 2 and "big" or k <= 6 and "stat" or "resist"][step]
    if type(what) == "number" then
      local now = resist(content, m, what)
      by = clamp(now + by, -500, RESIST) - now
      m.resistOwn = m.resistOwn or {}
      m.resistOwn[what] = (m.resistOwn[what] or 0) + by
    else
      by = clamp(stats[what] + by, 1, MOST[what]) - stats[what]
      m.extra[what] = (m.extra[what] or 0) + by
    end
    changes[#changes + 1] = { what = what, by = by }
  end
  St.refresh(content, m)
  m.hp, m.sp = m.stats.hp, m.stats.sp
  return changes
end

-- Join m and other. Returns nil when they do not fit, else what m became, or false and the changes when it kept its
-- form.
function L.join(state, content, m, other, rng)
  local e = L.fuse(state, content, m, other)
  if not e and not L.trains(state, content, m, other) then return nil end
  m.equip, other.equip = nil, nil -- both take off what they wear (0x02289C5C)
  St.refresh(content, m)
  if not e then
    local changes = train(content, m, other, rng)
    remove(state, other)
    return false, changes
  end
  local a, b, made = St.baseStats(content, m), St.baseStats(content, other), {}
  for _, k in ipairs(STATS) do
    made[k] = math.min(MOST[k], math.floor(a[k] * (MAIN[k] or 70) / 100) + math.floor(b[k] * ADDED / 100))
  end
  local own, base = {}, content.species[e.id].base.resist
  for i = 1, #content.game.elements do
    local new = base and base[i] or 500
    own[i] = math.min(RESIST, new + math.floor(resist(content, m, i) / 10)) - new
  end
  m.aptitude = math.min(APTITUDE, m.aptitude + math.floor(other.aptitude / 10))
  m.raceExp = m.raceExp or {}
  for r, n in pairs(other.raceExp or {}) do
    m.raceExp[r] = math.min(content.game.evolve.maxAll, (m.raceExp[r] or 0) + math.floor(n / 10))
  end
  state.owned = state.owned or {}
  state.owned[m.id] = true
  m.forms, m.sees = nil, nil -- its way starts anew (0x02030F78)
  Evolve.become(state, content, m, e.id, nil, made)
  m.resistOwn = own
  St.refresh(content, m)
  remove(state, other)
  return e.id
end

-- Armor -----------------------------------------------------------------------
-- What m can become with the DigiEggs in the bag: rows like those of Evolve.options, with item. An egg is not used up.
function L.armors(state, content, m)
  local out = {}
  for _, e in ipairs(content.lab.armor[m.id] or {}) do
    if (state.items[e.item] or 0) > 0 then
      local row = Evolve.check(state, content, m, e.needs)
      row.id, row.item, row.known = e.id, e.item, Evolve.known(state, e.id)
      out[#out + 1] = row
    end
  end
  return out
end

function L.arm(state, content, m, id)
  for _, o in ipairs(L.armors(state, content, m)) do
    if o.id == id and o.ok then return Evolve.turn(state, content, m, id) end
  end
  return false
end

-- What m was before it put on its armor, as a list of at most one row.
function L.disarms(state, content, m)
  local e = (content.lab.disarm[m.id] or {})[1]
  if not e then return {} end
  local row = Evolve.check(state, content, m, { e.need })
  row.id, row.aptitude = e.id, Evolve.backAptitude(content, m, e.id)
  return { row }
end

function L.disarm(state, content, m, id)
  local o = L.disarms(state, content, m)[1]
  if not (o and o.id == id and o.ok) then return false end
  return Evolve.back(state, content, m, id)
end

return L
