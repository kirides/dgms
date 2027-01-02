-- All words by the id of their place, never by what they say. How to write a language: lang/README.md.
--   Lang.text("farm.moved", name)            our own words, from lang/<code>/*.txt
--   Lang.bind(table, key, "species/12/name") a word of the game that sits in a table (its original comes from the ROM
--     or data/games)
--   Lang.say("msg/3/17", original, insert)   a text of the game when it is needed; original: a function that reads it
--     from the ROM
-- What a language does not have is shown in English, for words of the game as the ROM has them.
local Log = require("src.log")
local Names = require("src.names")
local Slice = require("src.slice")
-- official: Digimon have their official names; turn: another number whenever the words have changed
local L = { code = "en", game = nil, official = false, turn = 0 }
local own, base = {}, {} -- our words in the language and in English
-- The words of the games in the language, by game: the one that is played, and those a mod takes something from
-- (Lang.guest). now: the one that Lang.bind and Lang.say mean
local words, now = {}, ""
local bound = {} -- { table, key, id, original, shape, game } of Lang.bind
local heard -- see L.hear
local index = setmetatable({}, { __mode = "k" }) -- the same: [table][key]

-- Files. In LÖVE those of the game and of the save folder together, so a language can be added or completed without
-- touching the game.
local listed = {} -- until the language changes: a list takes a PS Vita 30 ms
local function names(dir)
  if not (love and love.filesystem and love.filesystem.getDirectoryItems) then -- in tests
    local f = io.open(dir .. "/ui.txt")
    if f then f:close() end
    return f and { "ui.txt" } or {}
  end
  if not listed[dir] then
    listed[dir] = love.filesystem.getDirectoryItems(dir)
    table.sort(listed[dir])
  end
  return listed[dir]
end

local function read(path)
  if love and love.filesystem and love.filesystem.read then return (love.filesystem.read(path)) end
  local f = io.open(path, "rb")
  local s = f and f:read("*a")
  if f then f:close() end
  return s
end

local EVERY = 32 -- lines or texts, then a rest (src/slice.lua): those of a game are 2 MB, three seconds on a PS Vita
local function plain(c) return c == "n" and "\n" or c end

local function read1(line, into)
  local id, words = line:match("^%s*([^%s#=][^%s=]*)%s*=%s?(.*)$")
  if not id then return end
  if words:find("%s", -1) then words = words:match("^(.-)%s*$") end -- slow, and most have nothing at their end
  if words:find("\\", 1, true) then words = words:gsub("\\(.)", plain) end
  if words ~= "" then into[id] = words end
end

-- Lines "id = text"; "#" starts a comment line. In the text: \n a new line, \\ a backslash.
-- later: a table that gets the lines of what is said, msg/<file>/<number>, as they are: { ["msg/3/"] = { piece, ... } }
-- They are 19 of 20 lines of a game, and few of them are ever needed: L.later finds one of them.
function L.parse(text, into, later)
  into = into or {}
  text = text:gsub("^\239\187\191", "")
  local n, at, last = 0, 1, #text
  local open, from -- the piece that goes on: how its lines begin, and where it does
  local function close(to)
    if not open then return end
    later[open] = later[open] or {}
    table.insert(later[open], 1, "\n" .. text:sub(from, to)) -- of two with the same id the last one counts
    open = nil
  end
  while at <= last do
    local to = text:find("\n", at, true) or last + 1
    n = n + 1
    if n % EVERY == 0 then Slice.rest() end
    if not (open and text:sub(at, at + #open - 1) == open) then
      close(at - 1)
      open, from = later and text:byte(at) == 109 and text:match("^msg/[^%s/=]+/", at) or nil, at
      if not open then read1(text:sub(at, to - 1), into) end
    end
    at = to + 1
  end
  close(last)
  return into
end

local function later(lists, id)
  local pieces = lists[id:match("^msg/[^%s/=]+/")]
  for i, piece in ipairs(pieces or {}) do
    if type(piece) == "table" then -- of a packed file: { its bytes, from, to }
      local ok, text = pcall(love.data.decompress, "string", "zlib", piece[1]:sub(piece[2], piece[3]))
      if not ok then Log.warn("lang", "%s is damaged: %s", id, tostring(text)) end
      piece = "\n" .. (ok and text or "")
      pieces[i] = piece
    end
    local from, to = piece:find("\n" .. id, 1, true)
    local out = {}
    while from do -- of two with the same id the last one counts
      if piece:find("^%s*=", to + 1) then read1(piece:sub(from + 1, (piece:find("\n", to, true) or 0) - 1), out) end
      from, to = piece:find("\n" .. id, to, true)
    end
    if out[id] then return out[id] end
  end
end

-- texts[id] also finds those in the pieces of L.parse, and else what `rest` has
local pieces = setmetatable({}, { __mode = "k" }) -- by the list of texts
local function whole(texts, lists, rest)
  pieces[texts] = lists
  return setmetatable(texts, {
    __index = function(_, id)
      local s = type(id) == "string" and id:byte() == 109 and later(lists, id)
      if s then
        texts[id] = s
        return s
      end
      return rest and rest[id]
    end,
  })
end

-- game: nil reads the files with our own words, else those named after it (dwds.txt, dwds-quests.txt). Files can be
-- packed with gzip (dwds.txt.gz), or in parts (dwds.txt.parts, see tools/release.py). The packed ones are read first, so
-- that what stands in a plain one counts. A name can begin with several games (dawn-dusk-texts.txt).
local GAMES = { dwds = true, dawn = true, dusk = true, lostevo = true, xrosblue = true, xrosred = true }
local function belongs(name, game)
  local any = false
  for word in name:gmatch("%w+") do
    if not GAMES[word] then break end
    any = true
    if word == game then return true end
  end
  return not game and not any
end

-- The letters in a text that not every font has, into a set. tools/release.py writes them into the first line of each
-- file, "#letters ż ó"; only where that is missing they are looked for.
local seen = setmetatable({}, { __mode = "k" }) -- the sets, by the lists of texts
local function look(text, set)
  local line = text:match("^#letters([^\r\n]*)")
  if line then
    for c in line:gmatch("%S+") do
      set[c] = true
    end
    return
  end
  local at = 1
  while at <= #text do
    Slice.rest()
    local to = text:find("\n", at + 4096, true) or #text
    for c in text:sub(at, to):gmatch("[\196-\225\227-\237][\128-\191]+") do
      set[c] = true
    end
    at = to + 1
  end
end

-- A file of tools/release.py's parts(): the lines that are not said, and into `lists` where the others are
local function unpackParts(s, lists)
  local at = s:find("\n\n", 1, true) + 2
  local texts
  for name, size in s:sub(1, at - 1):gmatch("\n(%S+) (%d+)") do
    local to = at + size - 1
    if name == "-" then
      texts = love.data.decompress("string", "zlib", s:sub(at, to))
    elseif lists then
      lists[name] = lists[name] or {}
      table.insert(lists[name], 1, { s, at, to })
    end
    at = to + 1
  end
  return texts
end

-- only: the id of the one text that is wanted
local function load(code, game, only)
  local out, all, lists = {}, names("lang/" .. code), game and not only and {} or nil
  local set = {}
  for _, ending in ipairs({ "%.txt%.parts$", "%.txt%.gz$", "%.txt$" }) do
    for _, name in ipairs(all) do
      local stem = name:match("^(%w[%w_%-]*)" .. ending)
      if stem and belongs(stem, game) then
        local text, first = read("lang/" .. code .. "/" .. name), nil
        if text and ending:find("parts", 1, true) then
          first = text:match("^[^\n]*")
          local ok, plain = pcall(unpackParts, text, lists)
          if not ok then Log.warn("lang", "lang/%s/%s is damaged: %s", code, name, tostring(plain)) end
          text = ok and plain or nil
        end
        if text and ending:find("gz", 1, true) then
          local ok, plain = pcall(love.data.decompress, "string", "gzip", text)
          if not ok then Log.warn("lang", "lang/%s/%s is damaged: %s", code, name, tostring(plain)) end
          text = ok and plain or nil
        end
        if text and not only then look(first or text, set) end
        if text and only then
          local at = ("\n" .. text):find("\n%s*" .. only:gsub("%p", "%%%0") .. "%s*=")
          text = at and text:sub(at):match("^[^\n]*")
        end
        if text then L.parse(text, out, lists) end
      end
    end
  end
  seen[out] = set
  return lists and whole(out, lists) or out
end

-- The words of a game. What the language lacks is there in English, if the engine has it: not every ROM is English.
-- Only that stays in memory of the English ones.
local function ofGame(code, game)
  local out = load(code, game)
  if code == "en" then return out end
  local rest, all = {}, load("en", game)
  for id, text in pairs(all) do
    if rawget(out, id) == nil then rest[id] = text end
  end
  return whole(out, pieces[out], whole(rest, pieces[all]))
end

-- The bytes of a packed file with something else than words, lang/<code>/<name>: that of the language or the English
-- one, nil when there is none
function L.file(name)
  if not (love and love.data) then return nil end
  local s = read("lang/" .. L.code .. "/" .. name) or read("lang/en/" .. name)
  if not s then return nil end -- LÖVE never comes back from unpacking nothing
  local ok, plain = pcall(love.data.decompress, "string", "gzip", s)
  return ok and plain or nil
end

-- A long text of our own that is not kept in memory, lang/<code>/<name>.txt, plain or packed: that of the language or the
-- English one, nil when there is none
function L.page(name)
  for _, code in ipairs({ L.code, "en" }) do
    local path = "lang/" .. code .. "/" .. name .. ".txt"
    local text = read(path)
    if text then return text end
    local pack = love and love.data and read(path .. ".gz")
    if pack then
      local ok, plain = pcall(love.data.decompress, "string", "gzip", pack)
      if ok then return plain end
      Log.warn("lang", "%s.gz is damaged: %s", path, tostring(plain))
    end
  end
end

-- { { code, name }, ... } of all languages there are, English first. The name is the word "language.name" in it.
function L.list()
  listed = {}
  local out = { { "en", "English" } }
  for _, code in ipairs(names("lang")) do
    if code ~= "en" and code:match("^[%w_%-]+$") and #names("lang/" .. code) > 0 then
      out[#out + 1] = { code, load(code, nil, "language.name")["language.name"] or code }
    end
  end
  return out
end

-- "{1}" is the first value, "{2:+d}" the second with a format of string.format, "{1|day|days}" the one word for 1 and
-- the other for the rest.
-- Every screen asks for its texts in each picture, so this makes no tables: the values stand in one that is reused.
local values = {}
local function value(n, how, rest)
  local v = values[tonumber(n)]
  if how == ":" then return ("%" .. rest):format(v) end
  if how == "|" then
    local one, more = rest:match("^(.-)|(.*)$")
    return v == 1 and one or more
  end
  return tostring(v)
end

local function fill(text, ...)
  if not text:find("{", 1, true) then return text end
  for i = 1, 9 do
    values[i] = (select(i, ...))
  end
  return (text:gsub("{(%d)([:|]?)([^}]*)}", value))
end
L.fill = fill

function L.text(id, ...) return fill(own[id] or base[id] or id, ...) end
function L.has(id) return (own[id] or base[id]) ~= nil end

local function word(id, game) return (words[game or now] or {})[id] end

-- A text of the game with the names of Digimon the player wants
function L.named(id, text, game)
  if not L.official or not text then return text end
  return Names.put(Names.of(game or now, read, L.parse), id, text)
end

-- shape: a function for what becomes of a translation before it is stored, when only a part of the text is wanted.
-- Control codes are left out.
local function put(b)
  local s = word(b[3], b[6])
  if s then
    s = s:gsub("{%w+}", "")
    if b[5] then s = b[5](s) end
  end
  b[1][b[2]] = L.named(b[3], s or b[4], b[6])
end

function L.bind(t, key, id, shape)
  if type(t) ~= "table" or type(t[key]) ~= "string" then return end
  if heard then return heard(id, t[key], shape) end
  local b = { t, key, id, t[key], shape, now }
  bound[#bound + 1] = b
  index[t] = index[t] or {}
  index[t][key] = index[t][key] or b
  put(b)
end

-- f() with nothing bound: hear(id, text of the ROM, shape) gets it instead (src/langrom.lua)
function L.hear(hear, f)
  heard = hear
  local out = { pcall(f) }
  heard = nil
  if not out[1] then error(out[2], 0) end
  return out[2]
end

-- t[key] says what from[name] says, now and in every other language
function L.follow(t, key, from, name)
  local b = index[from] and index[from][name]
  t[key] = b and b[4] or from[name]
  if b then L.guest(b[6], L.bind, t, key, b[3], b[5]) end
end

-- f(...) with the words of another game than the one that is played: for reading it, and for what it says later
function L.guest(game, f, ...)
  local was = now
  words[game], now = words[game] or ofGame(L.code, game), game
  local out = { pcall(f, ...) }
  now = was
  if not out[1] then error(out[2], 0) end
  return out[2], out[3]
end

-- The text of the ROM itself in t[key], whatever the language is
function L.original(t, key)
  local b = index[t] and index[t][key]
  return b and b[4] or t[key]
end

-- One text of the game now. insert(code): what stands for a control code of the ROM. A translation writes {player},
-- {digimon} (the first of the team), {0} to {8} (what the script puts in), and any other code by its number, {FFEE}, or
-- by a name that only insert knows, {item}.
local CODES = { player = 0xFFED, digimon = 0xFFEC }
function L.say(id, original, insert)
  local s = word(id)
  if not s then return L.named(id, type(original) == "function" and original() or original) end
  s = L.named(id, s)
  return (
    s:gsub("{(%w+)}", function(c)
      local code = CODES[c] or #c == 1 and tonumber(c) and 0xFFF0 + tonumber(c) or tonumber(c, 16) or c
      return code and insert and insert(code) or ""
    end)
  )
end

local function apply()
  for _, b in ipairs(bound) do
    put(b)
  end
end

-- Words of data/games/<id>/ that are not in the ROM: { path of the list in game, id, key in its entries or nil }
local TABLES = {
  { "races", "race" },
  { "elements", "element" },
  { "growths", "growth" },
  { "statTypes", "stattype" },
  { "quests.personalities", "personality" },
  { "progress.ranks", "rank" },
  { "conditions", "condition", "text" },
  { "eggs.conditions", "eggcondition", "text" },
  { "shops.shops", "shop", "name" },
  { "farm", "farm", "gate" },
}

local function rare(list)
  if not seen[list] then -- given as a table (L.set)
    seen[list] = {}
    for _, text in pairs(list) do
      look(text, seen[list])
    end
  end
  return seen[list]
end

-- A game is being read: from now on Lang.bind and Lang.say mean this one. Call it before its reader starts.
function L.begin(game)
  -- First what takes long. In between other frames may be shown, with all as it was, and the language may change.
  local new, code
  repeat
    code = L.code
    new = ofGame(code, game.id)
  until code == L.code
  for _, b in ipairs(bound) do
    b[1][b[2]] = b[4]
  end -- lists of data/games are shared by the games, so they get their originals back
  bound, L.game, now, L.turn = {}, game.id, game.id, L.turn + 1
  index, words = setmetatable({}, { __mode = "k" }), { [now] = new }
  L.bind(game, "playerName", "player")
  if game.heroNames then L.bind(game.heroNames, "girl", "player/girl") end
  for _, e in ipairs(TABLES) do
    local t = game
    for k in e[1]:gmatch("%w+") do
      t = type(t) == "table" and t[k] or nil
    end
    if e[2] == "farm" then
      L.bind(t, e[3], "farm/" .. e[3])
    elseif type(t) == "table" then
      for k, v in pairs(t) do
        if e[3] then
          L.bind(v, e[3], e[2] .. "/" .. k)
        else
          L.bind(t, k, e[2] .. "/" .. k)
        end
      end
    end
  end
end

-- Another language, at once
function L.use(code)
  L.code, L.turn, listed = code, L.turn + 1, {}
  base = load("en")
  own = code == "en" and base or load(code)
  for game in pairs(words) do
    words[game] = game ~= "" and ofGame(code, game) or {}
  end
  apply()
end

-- All letters of the language's words, ours and of the game, that not every font has: { "ą", "ж", ... }. Neither signs nor
-- those of Western Europe.
function L.letters()
  local all, out = {}, {}
  for _, list in ipairs({ own, words[now] or {} }) do
    for c in pairs(rare(list)) do
      if not all[c] then
        all[c], out[#out + 1] = true, c
      end
    end
  end
  table.sort(out)
  return out
end

-- Digimon by their official names (Dukemon) or by those the language has (Gallantmon), at once
function L.names(official)
  L.official = official
  apply()
end

-- For tests: words given as tables
function L.set(mine, english, game)
  own, base, words[now] = mine, english or mine, game or {}
  apply()
end

L.use(L.code)
return L
