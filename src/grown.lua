-- Enemies that have digivolved: which forms lie ahead of a species, and an enemy in one of them. Used by mods.
local Numbers = require("src.modding.numbers")
local Quests = require("src.quests")
local Rules = require("data.rules")
local Scale = require("data.scale")
local St = require("src.state")
local M = {}
local STATS = { "hp", "sp", "atk", "def", "spirit", "spd" }

local function listed(sp)
  if sp.listed ~= nil then return sp.listed end
  return sp.base ~= nil and sp.base.listed ~= false
end

-- Bosses often have a record of their own. The species it is one of: { [walker] = species } of those in the DigiDex; a
-- mod that brings that species says so itself (species[id].kind)
local kinds = setmetatable({}, { __mode = "k" })
function M.kind(content, id)
  local sp = content.species[id]
  if sp.of then return sp.of end
  if sp.kind and content.species[sp.kind] then return sp.kind end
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

-- What a species can still become, over any number of steps: { { id, stage, steps }, ... }, in the same order in
-- every run of the game. most: no stage above it. Lines that a mod added count as well.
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
  table.sort(out, function(a, b) return Numbers.before(a.id, b.id) end)
  return out
end

local function copy(t)
  local out = {}
  for k, v in pairs(t) do
    out[k] = v
  end
  return out
end

-- Changes the rewards of a record that is a copy already. by: { exp, money, food = times as much }
local function enrich(w, by)
  local function more(n, share) return n > 0 and math.floor(n * share + 0.5) or n end
  if w.exp then
    local old = w.exp
    w.exp, w.expTotal = {}, 0
    for race, n in pairs(old) do
      w.exp[race] = more(n, by.exp)
      w.expTotal = w.expTotal + w.exp[race]
    end
  end
  w.money = w.money and more(w.money, by.money)
  w.food = w.food and more(w.food, by.food)
end

-- The record of an enemy, as species[id].wild, with all stats times `share`; rewards: EXP, money and food, too
function M.stronger(wild, share, rewards)
  local w = copy(wild)
  for _, k in ipairs(STATS) do
    if w[k] and w[k] > 0 then w[k] = math.floor(w[k] * share + 0.5) end
  end
  if rewards then enrich(w, { exp = share, money = share, food = share }) end
  return w
end

-- What data/scale.lua says of this game; one that is not in it is taken for World DS
local function scale(content) return Scale[content.game.id] or Scale.dwds end

-- The record with its rewards for another level and stage: EXP, money, food, and in Dawn and Dusk the bits found in a
-- place, w.bits times as many
local function richer(content, w, was, is)
  local rules = scale(content).rewards
  local function share(key)
    local r = rules[key]
    if not r then return 1 end
    local function worth(at) return (at.level * (r.a * at.level ^ r.p + 1) + (r.e or 0)) * (r.c and at.stage + r.c or 1) end
    return worth(is) / worth(was)
  end
  enrich(w, { exp = share("exp"), money = share("money"), food = share("food") })
  if rules.bits then w.bits = (w.bits or 1) * share("bits") end
end

-- The record of an enemy on a higher level, at most 99: stats and rewards rise as they do among the wild ones of the
-- game. It needs nothing but the record, so it is good for bosses and parts of giants, too. A level that is not higher
-- changes nothing, unless `down` is true.
function M.level(content, wild, level, down)
  local w, from = copy(wild), math.max(1, wild.level)
  level = math.min(99, math.floor(level))
  if level == wild.level or level < wild.level and not down then return w end
  level = math.max(1, level)
  for k, r in pairs(scale(content).stats) do
    local function at(l) return 1 + r.a * l + r.b * l * l end
    if w[k] and w[k] > 0 then w[k] = math.floor(w[k] * at(level) / at(from) + 0.5) end
  end
  if w.sp and w.sp > 0 then w.sp = math.floor(w.sp * level / from + 0.5) end
  richer(content, w, { level = from, stage = 0 }, { level = level, stage = 0 })
  w.level = level
  return w
end

-- The lowest level at which anybody digivolves into this form, or nil
function M.needs(content, to)
  local least
  for _, sp in pairs(content.species) do
    for _, e in ipairs(sp.evolutions or {}) do
      if e.target == to and e.level then least = math.min(least or e.level, e.level) end
    end
  end
  return least
end

-- The record of enemy `id` that has become `to`: skills, traits and resistances of the new form; what it leaves stays.
-- Its stats grow as much as one of the player's of that level would by the change, never less, and its rewards as the
-- game gives more for a higher stage. level: it is raised to that first (M.level).
function M.record(content, id, to, level)
  local form, kind = content.species[to], M.kind(content, id)
  local own = form.wild
  local w = M.level(content, content.species[id].wild, level or 0)
  local was, is =
    Rules.stats(content.species[kind], w.level, content.growth), Rules.stats(form, w.level, content.growth)
  for _, k in ipairs(STATS) do
    if w[k] and w[k] > 0 then w[k] = math.floor(w[k] * math.max(1, is[k] / math.max(1, was[k])) + 0.5) end
  end
  local at = math.max(1, w.level)
  richer(
    content,
    w,
    { level = at, stage = M.stage(content, kind) },
    { level = at, stage = math.max(M.stage(content, kind), M.stage(content, to)) }
  )
  w.species, w.race = to, form.race or form.base.race
  w.resist = own and own.resist or form.base.resist
  if own then
    w.skills, w.weights, w.healSkill, w.traits, w.eva = own.skills, own.weights, own.healSkill, own.traits, own.eva
  else -- Lost Evolution: only its enemies have such records
    w.skills, w.weights, w.healSkill = {}, {}, nil
    for i, s in ipairs(form.base.skills) do
      if i == 1 or (s.level or 0) <= w.level then w.skills[#w.skills + 1] = { id = s.id } end
    end
  end
  return w
end

-- The fighter: enemy `id` as `to`, raised to a level if one is given
function M.wild(content, id, to, rng, level)
  return St.newWild(content, to, Rules.wildLevels, rng, M.record(content, id, to, level))
end

return M
