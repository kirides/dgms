-- The saved games of the player: any number for each game, with copies kept in backups/, and files to take elsewhere.
-- Slot 1 is save-<game>.lua, the others are save-<game>-<n>.lua. Writing and reading the state itself: src/state.lua
-- (content.slot is the one in use). A save here is { id = game, slot, file, name, time, place, saved = os.time, money,
-- seed, team = { { id = species, level, name }, ... } }.
local Log = require("src.log")
local T = require("src.lang").text
local St = require("src.state")
local Seed = require("src.seed")
local Play = require("src.playthrough")
local Archive = require("src.archive")
local Kept = require("src.modding.kept")
local Numbers = require("src.modding.numbers")
local S = {}
S.ENDING = "dwsave"
S.KEEP = 10 -- copies of each slot
local LARGEST = 4 * 1024 * 1024 -- bytes of a save in a packed file
local HEAD = "-- dwds-engine save: "
local function fs() return love.filesystem end

local function describe(id, file, slot)
  local ok, data = pcall(function() return fs().load(file)() end)
  if not ok or type(data) ~= "table" then
    Log.warn("saves", "%s is damaged: %s", file, tostring(data))
    return nil
  end
  local info = fs().getInfo(file)
  -- A damaged save must not stop the launcher: what is of the wrong kind is left out.
  local function kind(v, what)
    if type(v) == what and v == v then return v end
  end
  local save = {
    id = id,
    slot = slot,
    file = file,
    name = kind(data.name, "string") or T("tamer"),
    time = kind(data.time, "number") or 0,
    place = kind(data.place, "string"),
    money = kind(data.money, "number") or 0,
    saved = kind(data.saved, "number") or info and info.modtime,
    seed = Seed.saved(data),
    team = {},
  }
  for _, m in ipairs(kind(data.party, "table") or {}) do
    local species = type(m) == "table"
      and (Numbers.isName(m.id) and Numbers.of("species", m.id) or kind(m.id, "number"))
    if species then
      save.team[#save.team + 1] = { id = species, level = kind(m.level, "number") or 1, name = kind(m.nick, "string") }
    end
  end
  return save
end

local function escape(id) return (id:gsub("%p", "%%%0")) end

-- All saves of a game, by slot
function S.list(id)
  local out = {}
  for _, file in ipairs(fs().getDirectoryItems("")) do
    local n = file == St.file(id, 1) and 1 or tonumber(file:match("^save%-" .. escape(id) .. "%-(%d+)%.lua$"))
    if n and file == St.file(id, n) then out[#out + 1] = describe(id, file, n) end
  end
  table.sort(out, function(a, b) return a.slot < b.slot end)
  return out
end

-- The one that was written last
function S.newest(id)
  local best
  for _, s in ipairs(S.list(id)) do
    if not best or (s.saved or 0) > (best.saved or 0) then best = s end
  end
  return best
end

-- The first slot nothing is saved in. taken: slots to leave out as well
function S.free(id)
  local n = 1
  while fs().getInfo(St.file(id, n)) do
    n = n + 1
  end
  return n
end

-- Copies. Their names hold the game, the slot and when they were made.
local COPY = "%-(%d+)%-(%d%d%d%d)(%d%d)(%d%d)%-(%d%d)(%d%d)"
function S.backups(id)
  local out = {}
  for _, file in ipairs(fs().getDirectoryItems("backups")) do
    local slot, y, m, d, H, M = file:match("^" .. escape(id) .. COPY)
    local s = slot and describe(id, "backups/" .. file, tonumber(slot))
    if s then
      s.made, s.order = ("%s-%s-%s %s:%s"):format(y, m, d, H, M), file:match("^.-%-%d+%-(.*)$")
      out[#out + 1] = s
    end
  end
  table.sort(out, function(a, b) return a.order > b.order end)
  return out
end

-- Keeps a copy of what is in a slot now. The oldest ones beyond S.KEEP go. Returns true when it is there (or there was
-- nothing to keep).
function S.keep(id, slot)
  local file = St.file(id, slot)
  if not fs().getInfo(file) then return true end
  local text = fs().read(file)
  fs().createDirectory("backups")
  local mine = {} -- the newest first; only their names are looked at: reading ten saves takes seconds on a Vita
  for _, copy in ipairs(fs().getDirectoryItems("backups")) do
    if tonumber(copy:match("^" .. escape(id) .. COPY) or nil) == slot then mine[#mine + 1] = copy end
  end
  local function order(copy) return copy:match("^.-%-%d+%-(.*)$") end
  table.sort(mine, function(a, b) return order(a) > order(b) end)
  if mine[1] and fs().read("backups/" .. mine[1]) == text then return true end
  local base, n = ("backups/%s-%d-%s"):format(id, slot, os.date("%Y%m%d-%H%M%S")), 0
  local name = base .. ".lua"
  while fs().getInfo(name) do
    n = n + 1
    name = ("%s-%d.lua"):format(base, n)
  end
  if not (text and fs().write(name, text)) then return false end
  for i = S.KEEP, #mine do
    fs().remove("backups/" .. mine[i])
  end
  return true
end

-- Saves the game that is running; what was in its slot becomes a copy. Without that copy the slot stays as it is.
-- Returns true when it is saved.
function S.write(state, content)
  if not content.demo and not content.trial and not S.keep(content.game.id, content.slot or 1) then return false end
  return St.save(state, content)
end

-- A state that was read as a playthrough of its own, in a free slot. Returns the slot, or nil.
function S.add(id, data)
  local slot = S.free(id)
  data.play = { id = Play.unique(), by = {}, format = Play.saved(data).format }
  data.play.by[Play.device()] = 1
  return fs().write(St.file(id, slot), St.text(data)) and slot or nil
end

-- A copy (or another save) as a save of its own. Returns its slot.
function S.duplicate(save)
  local ok, data = pcall(function() return fs().load(save.file)() end)
  return ok and type(data) == "table" and S.add(save.id, data) or nil
end

-- Empties a slot; a copy stays.
function S.remove(save) return S.keep(save.id, save.slot) and fs().remove(save.file) end

-- To take elsewhere: the text of a file, and a name for it
local function named(save, ending)
  return ("%s-%s-%s.%s"):format(save.id, (save.name:gsub("[^%w]", "")), os.date("%Y%m%d"), ending)
end

function S.pack(id, text) return HEAD .. id .. "\n" .. text end
function S.export(save) return S.pack(save.id, fs().read(save.file)), named(save, S.ENDING) end
function S.isExport(bytes) return bytes:sub(1, #HEAD) == HEAD end

-- The same as a save of the original game, for flash cards and emulators such as melonDS, without anything a mod brought:
-- the original does not know it, and here it stays in the save. content: of its game. Returns
-- the bytes, a name and { sentences about what the original has no place for }; or nil and why not.
function S.exportSav(save, content)
  local ok, bytes, left = pcall(require("src.games").plain, content, function()
    local state = St.restore(fs().load(save.file)(), content)
    local missing = Kept.missing(state, content)
    local out, list = require("src.sav").write(state, content)
    for _, mod in ipairs(missing) do
      local names = {}
      for i, thing in ipairs(mod.things) do
        names[i] = thing.nick or thing.name
      end
      table.insert(list, T("mods.leftout", mod.title, table.concat(names, ", ")))
    end
    return out, list
  end)
  if not ok then
    Log.warn("saves", "no .sav: %s", tostring(bytes))
    return nil, tostring(bytes)
  end
  return bytes, named(save, "sav"), left
end

-- Both in one .zip. sav, savName: from S.exportSav
function S.exportZip(save, sav, savName)
  local own, ownName = S.export(save)
  return Archive.zip({ { ownName, own }, { savName, sav } }), named(save, "zip")
end

-- The save in a packed file, ours rather than one of the original as it holds more; nil when there is none.
-- strict: also nil when a ROM is in there, too
function S.unpack(bytes, strict)
  local ok, files = pcall(Archive.files, bytes)
  local best, rank
  for _, f in ipairs(ok and files or {}) do
    local ending = f.name:lower():match("%.(%w+)$")
    local r = ending == S.ENDING and 1 or ending == "sav" and 2 or ending == "dsv" and 3
    if strict and ending == "nds" then return nil end
    if r and f.size <= LARGEST and (not rank or r < rank) then
      best, rank = f, r
    end
  end
  if not best then return nil end
  local fine, data = pcall(best.read)
  return fine and data or nil
end

-- Reads such a file. It may come from anybody, so it is never run as a program: only tables, strings, numbers, true and
-- false are understood. Returns the game and the state, or nil and why not.
function S.parse(bytes)
  local id, at = bytes:match("^" .. escape(HEAD) .. "([%w_]+)\r?\n()")
  if not id then return nil, T("saves.foreign") end
  local data = S.read(bytes, at)
  if not data or type(data.party) ~= "table" then return nil, T("saves.damaged") end
  return id, data
end

-- The table in "return { ... }", from `at` on, in the same way; or nil
function S.read(bytes, at)
  at = bytes:match("^%s*return%s*()", at)
  if not at then return nil end
  local value
  local ESC =
    { n = "\n", r = "\r", t = "\t", a = "\a", b = "\b", f = "\f", v = "\v", ["\\"] = "\\", ['"'] = '"', ["\n"] = "\n" }
  local function skip() at = bytes:match("^%s*()", at) end
  local function text()
    local out = {}
    at = at + 1
    while true do
      local plain, to = bytes:match('^([^"\\]*)()', at)
      out[#out + 1], at = plain, to
      local c = bytes:sub(at, at)
      if c == '"' then
        at = at + 1
        return table.concat(out)
      end
      if c == "" then error("a text without an end", 0) end
      local digits = bytes:match("^%d%d?%d?", at + 1)
      if digits then
        if tonumber(digits) > 255 then error("a letter that does not exist", 0) end
        out[#out + 1], at = string.char(tonumber(digits)), at + 1 + #digits
      else
        local e = ESC[bytes:sub(at + 1, at + 1)] or error("an unknown letter", 0)
        out[#out + 1], at = e, at + 2
      end
    end
  end
  function value(depth)
    skip()
    local c = bytes:sub(at, at)
    if c == '"' then return text() end
    if c == "{" then
      if depth > 30 then error("too deep", 0) end
      local t = {}
      at = at + 1
      while true do
        skip()
        if bytes:sub(at, at) == "}" then
          at = at + 1
          return t
        end
        if bytes:sub(at, at) ~= "[" then error("something unexpected", 0) end
        at = at + 1
        local key = value(depth + 1)
        local to = bytes:match("^%s*%]%s*=()", at)
        if not to or type(key) == "table" or type(key) == "boolean" then error("something unexpected", 0) end
        at = to
        t[key] = value(depth + 1)
        at = bytes:match("^%s*,?()", at)
      end
    end
    local word, to = bytes:match("^([%w%.%+%-]+)()", at)
    if not word then error("something unexpected", 0) end
    at = to
    if word == "true" then
      return true
    elseif word == "false" then
      return false
    end
    local n = tonumber(word)
    if not n or n ~= n or n == math.huge or n == -math.huge then error("something unexpected", 0) end
    return n
  end
  local ok, data = pcall(value, 0)
  return ok and type(data) == "table" and bytes:match("^%s*$", at) and data or nil
end

-- Puts a state that was read into a free slot. content: the game's, to see whether it can be played. Returns the slot,
-- or nil and why not.
function S.import(data, content)
  local own = S.read(St.text(data), 1) -- as it is in the file
  local ok, why = pcall(function() assert(#St.restore(data, content).party > 0, "it has no team") end)
  if not ok then return nil, T("saves.unfit", tostring(why)) end
  return S.add(content.game.id, own), T("launch.notwritten")
end

return S
