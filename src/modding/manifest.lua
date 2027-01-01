-- Reads mod.lua of a mod made by somebody else: what it is called, for which games it is, and what it needs. The file is
-- data in the form of a Lua table, and it is read as data: nothing in it is ever run, also when the mod is off.
--   return {
--     id = "my_mod",                    a to z and _; the name of its folder and in front of all it adds
--     title = "My mod",                 a text, or one for each language: { en = "...", de = "..." }
--     description = "...", author = "...", version = "1.0",
--     api = 1,                          the version of docs/modding.md it was written for
--     game = "dwds",                    or a list; nothing: all games
--     requires = { "other", another = "1.2" },   mods that have to be on, with the lowest version
--     after = { "other" }, before = { "other" }, conflicts = { "other" },
--     options = { { id = "wild", title = "...", description = "...", on = true },
--                 { id = "how", title = "...", choices = { { id = "a", title = "..." }, ... } } },
--   }
local Lang = require("src.lang")
local M = { API = 1 }
local GAMES = { dwds = true, dawn = true, dusk = true, lostevo = true }
local LONGEST = 64 * 1024 -- bytes of the file
M.IDS = "^[a-z][a-z_]*$"
M.LONGEST = 40 -- letters of an id

local ESC = { n = "\n", t = "\t", r = "\r", ["\\"] = "\\", ['"'] = '"', ["'"] = "'", ["\n"] = "\n" }

-- The same as M.data by Lua's own reader, four times as fast where nothing is compiled: the list of an area in 3D has thousands of
-- numbers. Only for a text that can't do anything: nothing may follow a return, so there are no loops; without ( and : nothing
-- in it is a function or calls one, and every name but those before a = is an error. nil for all others, also for a wrong one:
-- M.data knows what to say about those.
local NONE = setmetatable({}, { __index = function() error("a name", 0) end })
local NOT = { "(", ":", "/", "^", "*", "%", "==", "nil" } -- the others could make numbers that are none
local function quick(text)
  if #text < 2000 or not text:find("^%s*return%s*{") then return nil end
  for _, sign in ipairs(NOT) do
    if text:find(sign, 1, true) then return nil end
  end
  if text:find("%d[eEiIlLuU]") then return nil end
  local chunk
  if setfenv then
    chunk = loadstring(text, "data")
    if chunk then setfenv(chunk, NONE) end
  else
    chunk = load(text, "data", "t", NONE)
  end
  if not chunk then return nil end
  local ok, value = pcall(chunk)
  return ok and type(value) == "table" and value or nil
end

-- The value a text of the form "return { ... }" stands for: tables, texts, numbers, true and false. Raises an error
-- with the line.
function M.data(text)
  local fast = quick(text)
  if fast then return fast end
  local at = 1
  local value
  local function fail(what)
    local _, line = text:sub(1, at):gsub("\n", "\n")
    error(("line %d: %s"):format(line + 1, what), 0)
  end
  local function skip()
    while true do
      at = text:match("^%s*()", at)
      if text:sub(at, at + 1) ~= "--" then return end
      local level = text:match("^%-%-%[(=*)%[", at)
      local close = level and select(2, text:find("]" .. level .. "]", at, true))
      if level and not close then fail("a comment without an end") end
      at = close and close + 1 or text:match("^[^\n]*()", at)
    end
  end
  local function quoted(q)
    local out = {}
    at = at + 1
    while true do
      local plain, to = text:match("^([^\\\n" .. q .. "]*)()", at)
      out[#out + 1], at = plain, to
      local c = text:sub(at, at)
      if c == q then
        at = at + 1
        return table.concat(out)
      end
      if c ~= "\\" then fail("a text without an end") end
      local digits = text:match("^%d%d?%d?", at + 1)
      if digits and tonumber(digits) < 256 then
        out[#out + 1], at = string.char(tonumber(digits)), at + 1 + #digits
      else
        out[#out + 1] = ESC[text:sub(at + 1, at + 1)] or fail("an unknown sign after \\")
        at = at + 2
      end
    end
  end
  local function list(depth)
    if depth > 12 then fail("tables too deep in each other") end
    local out, n = {}, 0
    at = at + 1
    while true do
      skip()
      if text:sub(at, at) == "}" then
        at = at + 1
        return out
      end
      local name, to = text:match("^([%a_][%w_]*)%s*=()", at)
      if name and text:sub(to, to) ~= "=" then
        at = to
        out[name] = value(depth + 1)
      elseif text:match("^%[[^%[=]", at) then
        at = at + 1
        local key = value(depth + 1)
        skip()
        to = text:match("^%]%s*=()", at)
        if not to or type(key) == "table" then fail("] = expected") end
        at = to
        out[key] = value(depth + 1)
      else
        n = n + 1
        out[n] = value(depth + 1)
      end
      skip()
      if text:match("^[,;]", at) then
        at = at + 1
      elseif text:sub(at, at) ~= "}" then
        fail("a comma or } expected")
      end
    end
  end
  function value(depth)
    skip()
    local c = text:sub(at, at)
    if c == "{" then return list(depth) end
    if c == '"' or c == "'" then return quoted(c) end
    local level = text:match("^%[(=*)%[", at)
    if level then
      local from = at + #level + 2
      local to = text:find("]" .. level .. "]", from, true) or fail("a text without an end")
      at = to + #level + 2
      return (text:sub(from, to - 1):gsub("^\r?\n", ""))
    end
    local word, to = text:match("^([%w%.%-_]+)()", at)
    if word == "true" or word == "false" then
      at = to
      return word == "true"
    end
    local n = word and tonumber(word)
    if not n or n ~= n or math.abs(n) == math.huge then
      fail("only tables, texts, numbers, true and false can be here")
    end
    at = to
    return n
  end
  text = text:gsub("^\239\187\191", ""):gsub("\r\n", "\n")
  skip()
  at = text:match("^return()", at) or fail("it has to begin with return")
  local out = value(0)
  skip()
  if at <= #text then fail("something after the end") end
  return out
end

-- A text that an author writes once or for each language: the one for the language that is on, else the English one,
-- else any
function M.words(t)
  if type(t) ~= "table" then return t end
  return t[Lang.code] or t.en or select(2, next(t))
end

function M.isWords(t)
  if type(t) == "string" then return true end
  if type(t) ~= "table" or not next(t) then return false end
  for k, v in pairs(t) do
    if type(k) ~= "string" or type(v) ~= "string" then return false end
  end
  return true
end

-- { "a", b = "1.2" } -> { { id = "a" }, { id = "b", version = "1.2" } }, the named ones by name
local function others(t, key, problem)
  local out = {}
  if t == nil then return out end
  if type(t) == "string" then t = { t } end
  if type(t) ~= "table" then
    problem("%s: a list of mods expected", key)
    return out
  end
  for _, id in ipairs(t) do
    if type(id) == "string" then out[#out + 1] = { id = id } end
  end
  local named = {}
  for id, version in pairs(t) do
    if type(id) == "string" then named[#named + 1] = { id = id, version = tostring(version) } end
  end
  table.sort(named, function(a, b) return a.id < b.id end)
  for _, o in ipairs(named) do
    out[#out + 1] = o
  end
  return out
end

local function options(t, problem)
  local out, seen = {}, {}
  if t ~= nil and type(t) ~= "table" then
    problem("options: a list expected")
    return out
  end
  for i, o in ipairs(t or {}) do
    local id = type(o) == "table" and o.id
    if type(id) ~= "string" or not id:match("^[a-z][a-z0-9_]*$") or seen[id] then
      problem("options: number %d needs an id of its own from a to z, 0 to 9 and _", i)
    else
      local new = { id = id, title = M.isWords(o.title) and o.title or id, on = o.on == true }
      new.text = M.isWords(o.description) and o.description or nil
      if type(o.choices) == "table" and #o.choices > 0 then
        new.choices, new.names = {}, {}
        for k, c in ipairs(o.choices) do
          local own = type(c) == "table" and c or { id = c }
          new.choices[k] = tostring(own.id or k)
          new.names[new.choices[k]] = M.isWords(own.title) and own.title or new.choices[k]
        end
      end
      out[#out + 1], seen[id] = new, true
    end
  end
  return out
end

-- The mod as src/mods.lua has it. folder: its name has to be the id. A mod with `broken` can only be shown and deleted.
-- problems: { sentences for the author }, which stop nothing
function M.read(text, folder)
  local mod = { id = folder, external = true, title = folder, broken = nil, problems = {}, options = {}, game = {} }
  mod.requires, mod.after, mod.before, mod.conflicts = {}, {}, {}, {}
  local function problem(...) mod.problems[#mod.problems + 1] = "mod.lua: " .. select(1, ...):format(select(2, ...)) end
  local function broken(...)
    mod.broken = "mod.lua: " .. select(1, ...):format(select(2, ...))
    return mod
  end
  if #text > LONGEST then return broken("larger than 64 KB") end
  local ok, t = pcall(M.data, text)
  if not ok then return broken("%s", (tostring(t):gsub("%%", "%%%%"))) end
  if type(t) ~= "table" then return broken("a table expected") end
  if M.isWords(t.title) then mod.title = t.title end
  if type(t.id) ~= "string" or not t.id:match(M.IDS) or #t.id > M.LONGEST then
    return broken("the id has to be made of a to z and _, at most %d letters", M.LONGEST)
  end
  if folder and t.id ~= folder then return broken("the id is %s, but the folder is called %s", t.id, folder) end
  mod.id = t.id
  mod.text = M.isWords(t.description) and t.description or nil
  mod.author = type(t.author) == "string" and t.author or nil
  if t.version ~= nil then mod.version = tostring(t.version) end
  if not mod.version then problem("version is missing, so other mods and saves cannot name it") end
  if type(t.api) ~= "number" then
    problem("api is missing; %d is the version now", M.API)
  elseif t.api > M.API then
    mod.tooNew = true
  end
  for _, id in ipairs(type(t.game) == "table" and t.game or t.game ~= nil and { t.game } or {}) do
    if GAMES[id] then
      mod.game[#mod.game + 1] = id
    else
      problem("no game is called %s; there are dwds, dawn, dusk and lostevo", tostring(id))
    end
  end
  mod.uses = {} -- games it borrows pictures from; all of them have to be imported
  for _, id in ipairs(type(t.uses) == "table" and t.uses or t.uses ~= nil and { t.uses } or {}) do
    if not GAMES[id] then return broken("uses: no game is called %s", tostring(id)) end
    mod.uses[#mod.uses + 1] = id
  end
  if t.game == nil then mod.game = { "dwds", "dawn", "dusk", "lostevo" } end
  if #mod.game == 0 then return broken("it is for no game that there is") end
  for _, key in ipairs({ "requires", "after", "before", "conflicts" }) do
    mod[key] = others(t[key], key, problem)
  end
  mod.options = options(t.options, problem)
  local KNOWN = { id = 1, title = 1, description = 1, author = 1, version = 1, api = 1, game = 1, requires = 1 }
  KNOWN.uses = 1
  KNOWN.after, KNOWN.before, KNOWN.conflicts, KNOWN.options = 1, 1, 1, 1
  for k in pairs(t) do
    if not KNOWN[k] then problem("%s is not known here", tostring(k)) end
  end
  table.sort(mod.problems)
  return mod
end

-- Is version a lower than b? Numbers are compared one by one: 1.10 is above 1.9
function M.older(a, b)
  local x, y = {}, {}
  for n in tostring(a or "0"):gmatch("%d+") do
    x[#x + 1] = tonumber(n)
  end
  for n in tostring(b or "0"):gmatch("%d+") do
    y[#y + 1] = tonumber(n)
  end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p < q end
  end
  return false
end

return M
