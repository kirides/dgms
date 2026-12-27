-- Enemies that have digivolved: which forms lie ahead of a species, and an enemy in one of them. Used by mods.
local Quests = require("src.quests")
local Rules = require("data.rules")
local St = require("src.state")
local M = {}
local STATS = { "hp", "sp", "atk", "def", "spirit", "spd" }

local function listed(sp)
  if sp.listed ~= nil then return sp.listed end
  return sp.base ~= nil and sp.base.listed ~= false
end

-- Bosses often have a record of their own. The species it is one of: { [walker] = species } of those in the DigiDex
local kinds = setmetatable({}, { __mode = "k" })
function M.kind(content, id)
  local sp = content.species[id]
  if sp.of then return sp.of end
  if listed(sp) and not sp.boss then return id end
  if not kinds[content] then
    local own = {}
    for i = content.count - 1, 0, -1 do
      local s = content.species[i]
      if s and s.walker and listed(s) then own[s.walker] = i end
    end
    kinds[content] = own
  end
  return sp.walker and kinds[content][sp.walker] or id
end

-- 0 to 4, in Lost Evolution as it counts itself. Armor forms count as Ultimate.
function M.stage(content, id)
  local s = Quests.stage(content, id)
  return s == 5 and not content.game.ownStages and 3 or s
end

-- Can it stand in a battle as an ordinary enemy? No parts of giants, no bosses, nobody without a figure or skills
local function fights(content, id, giants)
  local sp = content.species[id]
  if not sp or not sp.base or sp.boss or sp.partOf or giants[id] or not listed(sp) then return false end
  local figure = sp.from or sp.sprite and sp.sprite >= 0 and sp.sprite ~= 0xFFFF
  local skills = sp.wild and sp.wild.skills or sp.base.skills
  return figure and #(skills or {}) > 0 or false
end

-- What a species can still become, over any number of steps: { { id, stage, steps }, ... } by id. most: no stage above
-- it. Lines that a mod added count as well.
function M.later(content, id, most)
  local giants = {}
  for _, sp in pairs(content.species) do
    if sp.partOf then giants[sp.partOf] = true end
  end
  local from = M.kind(content, id)
  local seen, at, out = { [from] = true }, { from }, {}
  local steps = 0
  while #at > 0 do
    local ahead = {}
    steps = steps + 1
    for _, i in ipairs(at) do
      for _, e in ipairs(content.species[i] and content.species[i].evolutions or {}) do
        if not seen[e.target] and content.species[e.target] then
          seen[e.target] = true
          ahead[#ahead + 1] = e.target
          local stage = M.stage(content, e.target)
          if stage > M.stage(content, from) and stage <= (most or 99) and fights(content, e.target, giants) then
            out[#out + 1] = { id = e.target, stage = stage, steps = steps }
          end
        end
      end
    end
    at = ahead
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

local function copy(t)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  return out
end

-- The record of an enemy, as species[id].wild, with all stats times `share`
function M.stronger(wild, share)
  local w = copy(wild)
  for _, k in ipairs(STATS) do
    if w[k] and w[k] > 0 then w[k] = math.floor(w[k] * share + 0.5) end
  end
  return w
end

-- The record of enemy `id` that has become `to`: skills, traits and resistances of the new form; level, EXP, money and
-- what it leaves stay. Its stats grow as much as one of the player's of that level would by the change, never less.
function M.record(content, id, to)
  local old, form = content.species[id].wild, content.species[to]
  local own = form.wild
  local w = copy(old)
  local was = Rules.stats(content.species[M.kind(content, id)], old.level, content.growth)
  local is = Rules.stats(form, old.level, content.growth)
  for _, k in ipairs(STATS) do
    if w[k] and w[k] > 0 then w[k] = math.floor(w[k] * math.max(1, is[k] / math.max(1, was[k])) + 0.5) end
  end
  w.species, w.race = to, form.race or form.base.race
  w.resist = own and own.resist or form.base.resist
  if own then
    w.skills, w.weights, w.healSkill, w.traits, w.eva = own.skills, own.weights, own.healSkill, own.traits, own.eva
  else -- Lost Evolution: only its enemies have such records
    w.skills, w.weights, w.healSkill = {}, {}, nil
    for i, s in ipairs(form.base.skills) do
      if i == 1 or (s.level or 0) <= old.level then w.skills[#w.skills + 1] = { id = s.id } end
    end
  end
  return w
end

-- The fighter: enemy `id` as `to`
function M.wild(content, id, to, rng) return St.newWild(content, to, Rules.wildLevels, rng, M.record(content, id, to)) end

return M
