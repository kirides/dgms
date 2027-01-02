-- Mods and saves. A save has the names of what mods have added instead of their numbers (src/modding/
-- numbers.lua), so it does not matter which mods are on when it is read, or in which order.
--   Kept.out(copy, state, content)   what goes into a file: names for numbers, and data.mods, see below
--   Kept.back(data)                  the other way, right after reading
--   Kept.park(data, content)         what does not exist now waits in the save, and what waited comes back
--   Kept.missing(data, content)      what waits, by the mod it comes from, for the player
-- In a save: data.mods = { list = { [mod] = { title, version } }, names = { ["items/mod:potion"] = "Potion" } } of all
-- things in it that come from mods, to tell the player what is missing when the mod is gone; data.modded = { [mod] =
-- what the mod itself keeps }. A Digimon has m.waiting = { moves = { skill, ... }, wants, traits, equip = { [slot] =
-- item } }; Digimon and forms of theirs wait in data.away and m.lost (src/mods.lua), items stay in the bag unseen.
local Numbers = require("src.modding.numbers")
local T = require("src.lang").text
local K = {}
local LISTS = { "party", "reserve", "farm", "away" }

local BY = { scan = "species", seen = "species", beaten = "species", owned = "species", met = "species" }
BY.items = "items" -- tables of a state with such numbers as keys
local ONE = { id = "species", called = "species" } -- of a Digimon: one number, and tables with them as values
local MANY = { forms = "species", lost = "species", moves = "skills", wants = "skills", equip = "items" }
MANY.traits, MANY.parents = "traits", "species"

-- t with each key or value changed by change(v, kind); the same table when nothing is other
local function keys(t, kind, change)
  if type(t) ~= "table" then return t end
  local out
  for k, v in pairs(t) do
    local new = change(k, kind)
    if new ~= k then
      if not out then
        out = {}
        for a, b in pairs(t) do
          out[a] = b
        end
      end
      out[k] = nil
      out[new] = v
    end
  end
  return out or t
end
local function values(t, kind, change)
  if type(t) ~= "table" then return t end
  local out
  for k, v in pairs(t) do
    local new = change(v, kind)
    if new ~= v then
      if not out then
        out = {}
        for a, b in pairs(t) do
          out[a] = b
        end
      end
      out[k] = new
    end
  end
  return out or t
end

local function digimon(m, change)
  for k, kind in pairs(ONE) do
    m[k] = change(m[k], kind)
  end
  for k, kind in pairs(MANY) do
    m[k] = values(m[k], kind, change)
  end
  if type(m.waiting) == "table" then
    local w = {}
    for k, v in pairs(m.waiting) do
      w[k] = MANY[k] and values(v, MANY[k], change) or nil
    end
    m.waiting = w
  end
end

-- change is called for every number in data that may be one of a mod
local function each(data, change)
  for k, kind in pairs(BY) do
    data[k] = keys(data[k], kind, change)
  end
  for _, l in ipairs(LISTS) do
    for _, m in ipairs(type(data[l]) == "table" and data[l] or {}) do
      if type(m) == "table" then digimon(m, change) end
    end
  end
  for shop, stock in pairs(type(data.shops) == "table" and data.shops or {}) do
    local out = {}
    for k, list in pairs(type(stock) == "table" and stock or {}) do
      out[k] = values(list, k == "goods" and "goods" or "items", change)
    end
    if type(stock) == "table" then data.shops[shop] = out end
  end
end

-- How the game calls it now, nil when it does not exist
local function called(content, kind, n)
  local t = content and content[kind] and content[kind][n]
  return t and t.name
end

-- What a mod keeps may be anything; only what a file can hold gets into it
local function plain(v, depth)
  local kind = type(v)
  if kind == "string" or kind == "boolean" or kind == "number" and v == v and math.abs(v) < math.huge then return v end
  if kind ~= "table" or depth > 20 then return nil end
  local out = {}
  for k, x in pairs(v) do
    if type(k) == "string" or type(k) == "number" then out[k] = plain(x, depth + 1) end
  end
  return out
end

function K.out(copy, state, content)
  local Mods = require("src.mods")
  local before = type(state.mods) == "table" and state.mods or {}
  local list, names = {}, {}
  if copy.away then -- these are the Digimon of the state themselves
    local away = {}
    for i, m in ipairs(copy.away) do
      away[i] = {}
      for k, v in pairs(m) do
        away[i][k] = v
      end
    end
    copy.away = away
  end
  if copy.shops then
    local shops = {}
    for k, v in pairs(copy.shops) do
      shops[k] = v
    end
    copy.shops = shops
  end
  each(copy, function(n, kind)
    if type(n) ~= "number" or n < Mods.FIRST then return n end
    local id = Mods.owner(n)
    if not id then return n end
    local name = Numbers.name(n)
    local mod, old, key = Mods.find(id), type(before.list) == "table" and before.list[id], kind .. "/" .. name
    list[id] = mod and { title = Mods.title(mod), version = mod.version } or old or { title = id }
    names[key] = called(content, kind, n) or type(before.names) == "table" and before.names[key] or nil
    return name
  end)
  local modded = plain(state.modded, 0)
  copy.modded = modded and next(modded) and modded or nil
  copy.mods = next(list) and { list = list, names = names } or nil
  return copy
end

function K.back(data)
  local function number(v, kind) return Numbers.isName(v) and Numbers.of(kind, v) or v end
  each(data, number)
  if data.modded ~= nil and type(data.modded) ~= "table" then data.modded = nil end
  if data.mods ~= nil and type(data.mods) ~= "table" then data.mods = nil end
end

local function take(m, k)
  local w = type(m.waiting) == "table" and m.waiting or {}
  local t = type(w[k]) == "table" and w[k] or {}
  m.waiting = w
  return t
end

-- first: the lowest number of a mod. Runs before src/heal.lua, which takes out what does not exist
function K.park(data, content, first)
  if type(data) ~= "table" then return end
  local evolve = content.game and content.game.evolve or {}
  local function gone(kind, v)
    return type(v) == "number" and v >= first and content[kind] ~= nil and content[kind][v] == nil
  end
  -- a list: what waits comes to its end while there is room for `most`, what does not exist leaves it
  local function list(m, k, kind, most, over)
    local waits, stays, out = {}, type(m[k]) == "table" and {} or nil, take(m, k)
    for _, v in ipairs(stays and m[k] or {}) do
      table.insert(gone(kind, v) and waits or stays, v)
    end
    for _, v in ipairs(out) do
      if gone(kind, v) then
        waits[#waits + 1] = v
      elseif type(v) == "number" and content[kind] and content[kind][v] then
        stays = stays or {}
        local has = false
        for _, o in ipairs(stays) do
          has = has or o == v
        end
        if has then -- learned again
        elseif #stays < (most or math.huge) then
          stays[#stays + 1] = v
        elseif over then
          m[over] = type(m[over]) == "table" and m[over] or {}
          table.insert(m[over], v)
        end
      end
    end
    m[k], m.waiting[k] = stays, #waits > 0 and waits or nil
  end
  local worn = {} -- { [item] = how many wear it }
  local function all(f)
    for _, l in ipairs(LISTS) do
      for _, m in ipairs(type(data[l]) == "table" and data[l] or {}) do
        if type(m) == "table" and content.species[m.id] then f(m) end
      end
    end
  end
  all(function(m)
    list(m, "moves", "skills", content.game and content.game.maxMoves or evolve.maxMoves, "wants")
    list(m, "wants", "skills")
    list(m, "traits", "traits", evolve.maxTraits)
    if m.wants and #m.wants == 0 then m.wants = nil end
    for _, id in pairs(type(m.equip) == "table" and m.equip or {}) do
      worn[id] = (worn[id] or 0) + 1
    end
  end)
  all(function(m)
    local waits, out = {}, take(m, "equip")
    for slot, id in pairs(type(m.equip) == "table" and m.equip or {}) do
      if gone("items", id) then waits[slot] = id end
    end
    for slot in pairs(waits) do
      m.equip[slot] = nil
    end
    for slot, id in pairs(out) do -- it puts it on again when it wears nothing else, and nobody else wears it
      if gone("items", id) then
        waits[slot] = waits[slot] or id
      elseif not (m.equip and m.equip[slot]) and type(data.items) == "table" then
        if type(data.items[id]) == "number" and data.items[id] > (worn[id] or 0) then
          m.equip = m.equip or {}
          m.equip[slot], worn[id] = id, (worn[id] or 0) + 1
        end
      end
    end
    m.waiting.equip = next(waits) and waits or nil
    m.waiting = next(m.waiting) and m.waiting or nil
  end)
end

-- { { id, title, version, state = why (see Mods.state), things = { { kind, name, n, level }, ... } }, ... } by title;
-- empty when everything is there. A Digimon has the name of its species, and `nick` when it has one of its own.
function K.missing(data, content)
  local Mods = require("src.mods")
  local kept = type(data.mods) == "table" and data.mods or {}
  local known = type(kept.names) == "table" and kept.names or {}
  local by, out = {}, {}
  local function put(kind, n, more)
    if type(n) ~= "number" or n < Mods.FIRST or not content[kind] or content[kind][n] then return end
    local id = Mods.owner(n) or "?"
    local name = Numbers.isOurs(n) and Numbers.name(n) or n
    if not by[id] then
      local mod, old = Mods.find(id), type(kept.list) == "table" and type(kept.list[id]) == "table" and kept.list[id]
      by[id] = { id = id, things = {}, state = Mods.state(id, content), seen = {} }
      by[id].title = mod and Mods.title(mod) or old and tostring(old.title) or id ~= "?" and id or T("mods.unknown")
      by[id].version = old and old.version and tostring(old.version) or nil
      out[#out + 1] = by[id]
    end
    local thing = { kind = kind, name = tostring(known[kind .. "/" .. name] or more and more.name or name) }
    for k, v in pairs(more or {}) do
      thing[k] = thing[k] or v
    end
    local key = kind .. "/" .. name
    if by[id].seen[key] and kind ~= "species" then return end
    by[id].seen[key] = true
    table.insert(by[id].things, thing)
  end
  for _, m in ipairs(data.away or {}) do
    put("species", m.id, { level = m.level, nick = m.nick, name = m.name })
  end
  for id, n in pairs(data.items or {}) do
    put("items", id, { n = n })
  end
  for _, l in ipairs(LISTS) do
    for _, m in ipairs(data[l] or {}) do
      for k, list in pairs(m.waiting or {}) do
        for _, id in pairs(list) do
          put(MANY[k], id)
        end
      end
      for _, id in pairs(m.lost or {}) do
        put("species", id, { form = true })
      end
    end
  end
  table.sort(out, function(a, b) return a.title < b.title end)
  for _, o in ipairs(out) do
    o.seen = nil
    table.sort(o.things, function(a, b)
      if a.kind ~= b.kind then return a.kind > b.kind end -- species, skills, items
      return a.name < b.name
    end)
  end
  return out
end

return K
