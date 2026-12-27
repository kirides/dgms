-- A save may be damaged, changed by hand or come from anybody. This takes out of a state what can't be, so that the
-- game does not stop at it later: things of the wrong kind, numbers without sense, species, items and goods the game
-- does not know. A sound state stays as it is.
--   Heal.state(data, content)   changes data; returns { what was wrong, ... }
local Num = require("src.num")
local T = require("src.lang").text
local Mods = require("src.mods")
local H = {}
local MOST = 2 ^ 31

local function whole(v) return type(v) == "number" and v == v and v == math.floor(v) and math.abs(v) < MOST end
local function finite(v) return type(v) == "number" and v == v and math.abs(v) < MOST end

-- One healing: the notes, and the functions that check a field t[k] and write them. Each returns the value that stays.
local Case = {}
Case.__index = Case

function Case:note(where, k) self.notes[#self.notes + 1] = where .. "." .. tostring(k) end

-- Kind of a Lua value, or it goes
function Case:kind(t, k, kind, where)
  if t[k] ~= nil and type(t[k]) ~= kind then
    self:note(where, k)
    t[k] = nil
  end
  return t[k]
end

-- A number from least to most, or it goes. fraction: need not be whole
function Case:number(t, k, where, least, most, fraction)
  local v = t[k]
  if v == nil then return nil end
  if not (fraction and finite or whole)(v) then
    self:note(where, k)
    t[k] = nil
  elseif v < least or v > (most or MOST) then
    self:note(where, k)
    t[k] = Num.clamp(v, least, most or MOST)
  end
  return t[k]
end

-- Of a table the entries that pass good(value, key); a list also closes its gaps.
function Case:only(t, k, where, good, list)
  local old = self:kind(t, k, "table", where)
  if not old then return nil end
  local bad = {}
  for key, v in pairs(old) do
    if not good(v, key) or list and not (whole(key) and key >= 1) then bad[#bad + 1] = key end
  end
  for _, key in ipairs(bad) do
    self:note(where .. "." .. k, key)
    old[key] = nil
  end
  if not list then return old end
  local keys = {}
  for key in pairs(old) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  if (keys[#keys] or 0) == #keys then return old end
  self:note(where, k)
  local new = {}
  for i, key in ipairs(keys) do
    new[i] = old[key]
  end
  t[k] = new
  return new
end

local function isNumber(v) return finite(v) end
local function isNumbered(v, k) return whole(v) and whole(k) end
local function isFlag(v, k) return v == true and k ~= nil end

-- One Digimon. foreign: one of a mod that is off, of which nothing is known
function Case:digimon(m, content, where, foreign)
  local sp = content.species[m.id]
  for _, k in ipairs({ "nick", "name" }) do
    self:kind(m, k, "string", where)
  end
  if self:number(m, "level", where, 1, 99) == nil then m.level = sp and sp.base and sp.base.level or 1 end
  m.exp = self:number(m, "exp", where, 0, nil, true) or 0
  m.hp = self:number(m, "hp", where, 0, nil, true) or 1
  self:number(m, "sp", where, 0, nil, true)
  self:number(m, "place", where, 1, 5)
  for _, k in ipairs({ "loyalty", "stress", "aptitude", "degree", "degreeMost", "highest", "alone", "told" }) do
    self:number(m, k, where, 0, nil, true)
  end
  self:number(m, "personality", where, 0, 7)
  self:number(m, "sees", where, 0)
  self:number(m, "farm", where, 1)
  self:number(m, "job", where, 0)
  for _, k in ipairs({ "extra", "raceExp", "resistOwn", "gained" }) do
    self:only(m, k, where, isNumber)
  end
  self:only(m, "parents", where, isNumbered)
  self:kind(m, "news", "table", where)
  if foreign then return end
  local known = function(v) return content.species[v] ~= nil end
  self:only(m, "forms", where, function(v, k) return whole(k) and (known(v) or whole(v)) end) -- also those of a mod
  self:kind(m, "lost", "table", where)
  local skills, traits, items = content.skills, content.traits, content.items
  self:only(m, "moves", where, function(v) return whole(v) and (not skills or skills[v] ~= nil) end, true)
  self:only(m, "wants", where, function(v) return whole(v) and (not skills or skills[v] ~= nil) end, true)
  self:only(m, "traits", where, function(v) return whole(v) and (not traits or traits[v] ~= nil) end, true)
  self:only(m, "equip", where, function(v) return whole(v) and (not items or items[v] ~= nil) end)
end

local function count(data)
  local n = 0
  for _, l in ipairs({ "party", "reserve", "farm", "away" }) do
    for _ in pairs(type(data[l]) == "table" and data[l] or {}) do
      n = n + 1
    end
  end
  return n
end

function Case:team(data, content)
  local before = count(data)
  for _, l in ipairs({ "party", "reserve", "farm", "away" }) do
    -- a species that is not known may be one of a mod: src/mods.lua keeps it aside
    local list = self:only(data, l, "state", function(m) return type(m) == "table" and whole(m.id) end, true)
    for i, m in ipairs(list or {}) do
      self:digimon(m, content, l .. "." .. i, not content.species[m.id])
    end
  end
  if before > 0 and count(data) == 0 then error(T("saves.damaged"), 0) end -- nobody left: not a new game
end

function Case:farms(data, content)
  local farm = content.farm
  self:only(data, "farms", "state", function(f) return type(f) == "table" end, true)
  self:only(data, "goods", "state", function(g) return type(g) == "table" end, true)
  if not farm then return end
  for i, f in ipairs(data.farms or {}) do
    local where = "farms." .. i
    self:kind(f, "name", "string", where)
    if farm.types[f.type] == nil then
      self:note(where, "type")
      local first
      for t in pairs(farm.types) do
        first = math.min(first or t, t)
      end
      f.type = first
    end
    local kind = farm.types[f.type] or {}
    -- World DS keeps the level of each renovation, the farms with rules of their own how many may be there
    local own = content.game and content.game.farm or {}
    for _, k in ipairs({ "digimon", "goods", "exp", "food", "picture" }) do
      f[k] = self:number(f, k, where, 0) or own.rules and own.start and own.start[k] or 1
      local levels = (not own.rules or k == "picture") and kind[k]
      if type(levels) == "table" and levels[f[k]] == nil and levels[1] ~= nil then
        self:note(where, k)
        f[k] = 1
      end
    end
    if own.rules then
      f.memory = self:number(f, "memory", where, 0) or own.start and own.start.memory
      if self:number(f, "music", where, 0) and not (farm.music and farm.music[f.music]) then
        self:note(where, "music")
        f.music = nil
      end
      self:kind(f, "tunes", "table", where)
      self:kind(f, "terrains", "table", where)
    end
    f.spent = self:number(f, "spent", where, 0) or 0
    self:only(f, "spurt", where, isNumber)
  end
  self:only(data, "goods", "state", function(g)
    local kind = farm.goods[g.kind]
    return kind and (not kind.levels or kind.levels[g.level] ~= nil) or false
  end, true)
  for i, g in ipairs(data.goods or {}) do
    self:number(g, "age", "goods." .. i, 0)
    self:number(g, "left", "goods." .. i, 0)
    self:number(g, "place", "goods." .. i, 0)
    self:number(g, "farm", "goods." .. i, 1)
    if g.farm and not (data.farms and data.farms[g.farm]) then
      self:note("goods." .. i, "farm")
      g.farm, g.place = nil, nil
    end
  end
end

function Case:place(data)
  self:number(data, "map", "state", 0)
  local function point(p) return type(p) == "table" and finite(p[1]) and finite(p[2]) end
  if data.pos ~= nil and not point(data.pos) then
    self:note("state", "pos")
    data.pos = nil
  end
  self:only(data, "behind", "state", point, true)
end

function H.state(data, content)
  local case = setmetatable({ notes = {} }, Case)
  for _, k in ipairs({ "money", "food", "points", "rank", "farmDays", "shown", "newFarm", "matches", "saved" }) do
    case:number(data, k, "state", 0, nil, true)
  end
  case:number(data, "time", "state", 0, nil, true)
  case:number(data, "dayTime", "state", 0, nil, true)
  case:kind(data, "name", "string", "state")
  case:kind(data, "place", "string", "state")
  case:only(data, "scan", "state", isNumber)
  case:only(data, "seen", "state", isNumber)
  case:only(data, "beaten", "state", isNumber)
  case:only(data, "flags", "state", isFlag)
  case:only(data, "owned", "state", isFlag)
  case:only(data, "met", "state", isFlag)
  local items = content.items
  -- an item that is not known may be one of a mod: it stays in the bag unseen until the mod is on again
  local function item(v, k)
    return whole(v) and v >= 0 and (not items or items[k] ~= nil or whole(k) and k >= Mods.FIRST)
  end
  case:only(data, "items", "state", item)
  case:number(data, "repel", "state", 1)
  case:kind(data, "vars", "table", "state")
  case:kind(data, "eggs", "table", "state")
  local best = case:kind(data, "best", "table", "state")
  if best and not (finite(best.level) and finite(best.owned)) then
    case:note("state", "best")
    data.best = nil
  end
  -- what a shop has on sale is only drawn again
  local function drawn(s)
    for _, list in pairs(type(s) == "table" and s or { 0 }) do
      if type(list) ~= "table" then return false end
      for _, id in pairs(list) do
        if not whole(id) then return false end
      end
    end
    return true
  end
  for _, s in pairs(case:kind(data, "shops", "table", "state") or {}) do
    if not drawn(s) then
      case:note("state", "shops")
      data.shops = nil
      break
    end
  end
  case:team(data, content)
  case:farms(data, content)
  if data.shown and not (data.farms and data.farms[data.shown]) then data.shown = nil end
  case:place(data)
  return case.notes
end

return H
