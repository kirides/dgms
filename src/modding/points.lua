-- The functions of the rules that mods can take the place of (mod.override in docs/modding.md). As long as no mod does,
-- they are the plain functions of the engine. A function of a mod gets the one below it as its first argument, which is
-- that of the mod before it or the engine's own. When it fails or gives back something that cannot be, it is noted and
-- left out from then on, and the one below answers.
local Log = require("src.log")
local P = {}

local function finite(v) return type(v) == "number" and v == v and math.abs(v) < 2 ^ 31 end
local function number(v)
  if not finite(v) then return "a number expected, not " .. tostring(v) end
end
local function positive(v)
  if not finite(v) or v < 1 then return "a number from 1 on expected, not " .. tostring(v) end
end
local function yes(v)
  if type(v) ~= "boolean" then return "true or false expected, not " .. tostring(v) end
end
local function values(...)
  local keys = { ... }
  return function(t)
    if type(t) ~= "table" then return "a table expected, not " .. tostring(t) end
    for _, k in ipairs(keys) do
      if not finite(t[k]) then return ("a number expected for %s, not %s"):format(k, tostring(t[k])) end
    end
  end
end
local WHY = { confused = true, paralysed = true, asleep = true, disobeys = true, stunned = true }

-- name = { where it is: { module, key } ..., check = function(what it gave back ...) -> what is wrong, about }. The
-- texts are for docs/modding.md and the messages.
P.list = {
  damage = {
    { "data.rules", "damage" },
    { "src.lecombat", "damage" },
    check = function(v)
      if v ~= nil and (not finite(v) or v < 0) then return "nil or a number from 0 on expected, not " .. tostring(v) end
    end,
  },
  heal = { { "data.rules", "heal" }, check = number },
  stats = { { "data.rules", "stats" }, check = values("hp", "sp", "atk", "def", "spirit", "spd") },
  wild_stats = { { "data.rules", "wildStats" }, check = values("hp", "sp", "atk", "def", "spd") },
  wild_speed = { { "data.rules", "wildSpeed" }, check = positive },
  stat = { { "data.rules", "stat" }, check = number },
  resistance = { { "data.rules", "resistChange" }, check = number },
  exp_needed = { { "data.rules", "expPerLevel" }, check = positive },
  exp_reward = { { "data.rules", "expReward" }, check = number },
  level_gain = {
    { "data.rules", "gain" },
    check = function(t)
      if t ~= nil then return values("hp", "sp", "atk", "def", "spirit", "spd")(t) end
    end,
  },
  cost = { { "src.combat", "cost" }, { "src.lecombat", "cost" }, check = number },
  use_skill = {
    { "src.combat", "use" },
    { "src.lecombat", "use" },
    check = function(r)
      if type(r) ~= "table" then return "a list of results expected" end
      for _, one in ipairs(r) do
        if type(one) ~= "table" or type(one.who) ~= "table" then return "each result needs who" end
      end
    end,
  },
  choose = {
    { "src.combat", "choose" },
    { "src.lecombat", "choose" },
    check = function(skill)
      if skill ~= nil and (type(skill) ~= "table" or type(skill.effects) ~= "table") then return "a skill expected" end
    end,
  },
  next_turn = {
    { "src.combat", "next" },
    { "src.lecombat", "next" },
    check = function(m)
      if m ~= nil and (type(m) ~= "table" or not m.stats) then return "one of the fighters expected" end
    end,
  },
  begin_turn = {
    { "src.combat", "beginTurn" },
    { "src.lecombat", "beginTurn" },
    check = function(why)
      if why ~= nil and not WHY[why] then return "nil or a known reason expected, not " .. tostring(why) end
    end,
  },
  end_turn = {
    { "src.combat", "endTurn" },
    { "src.lecombat", "endTurn" },
    check = function(n)
      if n ~= nil then return number(n) end
    end,
  },
  can_run = { { "src.combat", "canRun" }, { "src.lecombat", "canRun" }, check = yes },
  bonus = {
    { "src.items", "bonus" },
    check = function(b)
      if type(b) ~= "table" then return "a table expected" end
      for _, k in ipairs({ "resist", "statusResist", "skills", "immune", "reduce", "shares" }) do
        if type(b[k]) ~= "table" then return "the table " .. k .. " is missing" end
      end
    end,
  },
  can_wear = { { "src.items", "canWear" }, check = yes },
  loot = { { "src.encounter", "loot" } },
  formation = {
    { "src.encounter", "formation" },
    check = function(f)
      if type(f) ~= "table" or type(f.members) ~= "table" or #f.members < 1 or #f.members > 5 then
        return "a formation with 1 to 5 members expected"
      end
    end,
  },
  scan_gain = { { "src.evolve", "scanGain" }, check = number },
  evolutions = {
    { "src.evolve", "options" },
    check = function(t)
      if type(t) ~= "table" then return "a list expected" end
    end,
  },
}

local wrapped = {} -- { [module .. key] = { raw = the engine's own, now = what is called } }
local owner -- the content whose mods are at work

local function modules()
  local out = {}
  for name, p in pairs(P.list) do
    for _, at in ipairs(p) do
      out[#out + 1] = { name = name, point = p, key = at[1] .. "." .. at[2], module = require(at[1]), field = at[2] }
    end
  end
  return out
end

-- One function of a mod around the one below. What that one has answered is remembered: when the function of the mod
-- fails after it has called it, nothing happens twice.
local function around(o, point, name, below)
  local off, ran, a, b, c, d = false, false, nil, nil, nil, nil
  local function inner(...)
    a, b, c, d = below(...)
    ran = true
    return a, b, c, d
  end
  return function(...)
    if off then return below(...) end
    ran = false
    local ok, w, x, y, z = pcall(o.call, inner, ...)
    local why = not ok and tostring(w) or point.check and point.check(w, x, y, z) or nil
    if not why then return w, x, y, z end
    off = true
    o.note(("override(%q): %s"):format(name, why))
    if ran then return a, b, c, d end
    return below(...)
  end
end

-- Lets the overrides of a content work, instead of those of another one
function P.use(content)
  owner = content
  if not content.overrides and not next(wrapped) then return end
  for _, m in ipairs(modules()) do
    local w = wrapped[m.key]
    if not w then
      local raw = m.module[m.field]
      w = { raw = raw, now = raw }
      wrapped[m.key] = w
      m.module[m.field] = function(...) return w.now(...) end
    end
    w.now = w.raw
    for _, o in ipairs(content.overrides and content.overrides[m.name] or {}) do
      w.now = around(o, m.point, m.name, w.now)
    end
  end
end

function P.drop(content)
  if owner ~= content then return end
  owner = nil
  for _, w in pairs(wrapped) do
    w.now = w.raw
  end
end

-- What a mod wants to take the place of: nil when it can, else why not
function P.wrong(name, f)
  if not P.list[name] then
    local names = {}
    for n in pairs(P.list) do
      names[#names + 1] = n
    end
    table.sort(names)
    return ("override: there is no %s; there are %s"):format(tostring(name), table.concat(names, ", "))
  end
  if type(f) ~= "function" then return "override: a function expected" end
end

-- Runs f of a mod, as for events; one that fails is noted and not called again
function P.guard(f, what, note)
  local off = false
  return function(...)
    if off then return nil end
    local ok, a = pcall(f, ...)
    if ok then return a end
    off = true
    note(("%s: %s"):format(what, tostring(a)))
    Log.warn("mod", "%s: %s", what, tostring(a))
  end
end

return P
