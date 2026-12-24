-- Turns the translation of digital-world-patcher (whole English texts of a ROM and what they become) into a language of
-- the engine, where every text has the id of its place:
--   lovec tools lang_import <ROM> <translations/ds or translations/dawn> [--lang=de] [--gz] [--report=<file>]
--     [--identity=<save folder>]
-- writes lang/<lang>/<game>.txt, with --gz the packed <game>.txt.gz, into the save folder of the engine. The result
-- holds the texts of the game: it does not belong into the repo. The report lists what has no translation, short names
-- and English words that have one translation for several meanings.
local M = {}

-- JSON as far as the patcher uses it: objects, lists, strings, numbers, true, false, null
local ESCAPE = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
local function utf8(n)
  if n < 0x80 then return string.char(n) end
  if n < 0x800 then return string.char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
  return string.char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
end

function M.json(s)
  local at = (s:find("%S", s:sub(1, 3) == "\239\187\191" and 4 or 1))
  local function skip() at = s:find("%S", at) or #s + 1 end
  local value
  local function text()
    local out = {}
    at = at + 1
    while true do
      local e = assert(s:find('["\\]', at), "a string without an end")
      out[#out + 1] = s:sub(at, e - 1)
      if s:byte(e) == 34 then
        at = e + 1
        return table.concat(out)
      end
      local c = s:sub(e + 1, e + 1)
      if c == "u" then
        out[#out + 1] = utf8(tonumber(s:sub(e + 2, e + 5), 16))
        at = e + 6
      else
        out[#out + 1] = ESCAPE[c] or c
        at = e + 2
      end
    end
  end
  local function group(close, item)
    local out = {}
    at = at + 1
    skip()
    while s:sub(at, at) ~= close do
      item(out)
      skip()
      if s:sub(at, at) == "," then
        at = at + 1
        skip()
      else
        assert(s:sub(at, at) == close, "broken at byte " .. at)
      end
    end
    at = at + 1
    return out
  end
  function value()
    local c = s:sub(at, at)
    if c == '"' then return text() end
    if c == "{" then
      return group("}", function(out)
        local k = text()
        skip()
        assert(s:sub(at, at) == ":", "broken at byte " .. at)
        at = at + 1
        skip()
        out[k] = value()
      end)
    end
    if c == "[" then
      return group("]", function(out) out[#out + 1] = value() end)
    end
    local w = assert(s:match("^[%w%.%+%-]+", at), "broken at byte " .. at)
    at = at + #w
    if w == "true" then
      return true
    elseif w == "false" then
      return false
    elseif w == "null" then
      return nil
    end
    return tonumber(w)
  end
  return value()
end

-- A text of the patcher as src/rom/text.lua reads it from the ROM, up to the end of its page, with a space for every
-- control code. "{2E}" is a sign the patcher has no letter for, cs: the charset.
function M.plain(s, cs)
  return (
    (s:gsub("{FFF[EF]}.*", "")):gsub("{(%x+)}", function(c)
      local u = tonumber(c, 16)
      if u >= 0xFFE0 then return u == 0xFFFD and "\n" or " " end
      return cs[u] or ""
    end)
  )
end

-- The same for a language file: it ends with the page, inserts have names, other control codes stay.
function M.convert(s, cs)
  return (
    (s:gsub("{FFF[EF]}.*", "")):gsub("{(%x+)}", function(c)
      local u = tonumber(c, 16)
      if u == 0xFFFD then
        return "\n"
      elseif u == 0xFFED then
        return "{player}"
      elseif u == 0xFFEC then
        return "{digimon}"
      end
      if u >= 0xFFF0 and u <= 0xFFF7 then return "{" .. u - 0xFFF0 .. "}" end
      return u >= 0xFFE0 and "{" .. c .. "}" or cs[u] or ""
    end)
  )
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function letters(s) return s:gsub("{%w+}", ""):find("%a%a") ~= nil end

-- words: { { id, English of the ROM }, ... } of the tables; messages: { { name, count, read(i) }, ... }
-- catalog, translation, single (or nil): the files of the patcher. Returns { [id] = text }, report.
function M.build(words, messages, catalog, translation, single, cs)
  local out, r = {}, { gaps = {}, other = {}, short = {}, shared = {}, unclear = {}, same = 0, done = 0 }
  local function add(id, english, text)
    if trim(text) == trim(english) then
      r.same = r.same + 1
    else
      out[id] = text
      r.done = r.done + 1
    end
  end

  -- Messages: the catalog has them at the same place
  for _, m in ipairs(messages) do
    local file, name
    for _, f in ipairs({ "dat/msg/" .. m[1] .. ".sdb", ("dat/MSG.PAK#%03d"):format(tonumber(m[1]) or -1) }) do
      if catalog.files[f] then
        file, name = catalog.files[f], f
      end
    end
    for i = 0, m[2] - 1 do
      local id, english = "msg/" .. m[1] .. "/" .. i, m[3](i)
      local source = file and file.src[i + 1]
      if not source or M.plain(source, cs) ~= english then
        if letters(english) then r.other[#r.other + 1] = { id, english } end
      else
        local text = single and single[name .. ":" .. i] or translation[source]
        if text then
          add(id, M.convert(source, cs), M.convert(text, cs))
        elseif letters(english) then
          r.gaps[#r.gaps + 1] = { id, english }
        end
      end
    end
  end

  -- Tables: the whole text, as the engine reads it. A text can stand there with and without a space behind it.
  local by, keys = {}, {}
  for source in pairs(translation) do
    keys[#keys + 1] = source
  end
  table.sort(keys)
  for _, source in ipairs(keys) do
    local p = trim(M.plain(source, cs))
    by[p] = by[p] or {}
    table.insert(by[p], source)
  end
  local uses, seen = {}, {}
  for _, w in ipairs(words) do
    local id, english = w[1], trim(w[2])
    if english ~= "" and not seen[id] and not id:find("^msg/") then
      seen[id] = true
      local list = by[english]
      if not list then
        if letters(english) then r.gaps[#r.gaps + 1] = { id, english } end
      else
        local source = list[1]
        for _, s in ipairs(list) do
          if s == english .. "{FFFF}" then source = s end
        end
        local text = trim(M.convert(translation[source], cs))
        for _, s in ipairs(list) do -- "Norm. Tamer" and "Normaler Tamer": the whole word
          local t = trim(M.convert(translation[s], cs))
          if text:find("%a%.") and not english:find("%a%.") and not t:find("%a%.") then text = t end
        end
        for _, s in ipairs(list) do
          if trim(M.convert(translation[s], cs)) ~= text then
            r.unclear[#r.unclear + 1] = { id, english, text, trim(M.convert(translation[s], cs)) }
          end
        end
        add(id, english, text)
        local kind = id:match("^%a+")
        uses[english] = uses[english] or { text = text }
        if not uses[english][kind] then
          uses[english][kind] = id
          table.insert(uses[english], id)
        end
        if text:find("%.$") and not english:find("%.$") then r.short[#r.short + 1] = { id, english, text } end
      end
    end
  end
  for english, u in pairs(uses) do
    if #u > 1 and u.text ~= english then r.shared[#r.shared + 1] = { table.concat(u, ", "), english, u.text } end
  end
  table.sort(r.shared, function(a, b) return a[2] < b[2] end)
  return out, r
end

-- Words the engine brings along for each game; their translations are in the repo, lang/<lang>/<game>-words.txt
local OURS = {}
for k in
  ("player farm gate lift race element growth stattype personality rank condition eggcondition shop"):gmatch("%a+")
do
  OURS[k] = true
end

-- "msg/3/9" before "msg/3/10"
local function order(a, b)
  local function key(id)
    return (id:gsub("%d+", function(n) return ("%06d"):format(tonumber(n)) end))
  end
  return key(a) < key(b)
end

function M.write(texts)
  local ids, out = {}, {}
  for id in pairs(texts) do
    ids[#ids + 1] = id
  end
  table.sort(ids, order)
  for i, id in ipairs(ids) do
    out[i] = id .. " = " .. texts[id]:gsub("\\", "\\\\"):gsub("\n", "\\n")
  end
  return table.concat(out, "\n") .. "\n"
end

function M.report(r)
  local out = { ("%d translated, %d the same as in English"):format(r.done, r.same) }
  for _, p in ipairs({
    { "gaps", "Without a translation" },
    { "other", "Another text in the ROM than in the catalog" },
    { "short", "Short forms: there may be room for the whole word" },
    { "shared", "One word for several meanings" },
    { "unclear", "Two translations fit, the first is taken" },
  }) do
    out[#out + 1] = ("\n== %s: %d"):format(p[2], #r[p[1]])
    for _, e in ipairs(r[p[1]]) do
      out[#out + 1] = (table.concat(e, " | "):gsub("\n", "\\n"))
    end
  end
  return table.concat(out, "\n") .. "\n"
end

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

function M.main(args)
  local o, plain = { lang = "de" }, {}
  for _, a in ipairs(args) do
    local k, v = a:match("^%-%-(%w+)=(.*)$")
    if a == "--gz" then
      o.gz = true
    elseif k then
      o[k] = v
    else
      plain[#plain + 1] = a
    end
  end
  assert(
    #plain == 2,
    "lovec tools lang_import <ROM> <folder of the translation> [--lang=de] [--gz] [--report=<file>] [--identity=<save folder>]"
  )
  local Lang, Games = require("src.lang"), require("src.games")
  local words, bind = {}, Lang.bind
  function Lang.bind(t, key, id, shape)
    if type(t) == "table" and type(t[key]) == "string" and not OURS[id:match("^%a+")] then
      words[#words + 1] = { id, t[key] }
    end
    return bind(t, key, id, shape)
  end
  local rom = require("src.rom.romfile").file(assert(io.open(plain[1], "rb")))
  local content = Games.load(rom)
  if content.maps then
    for i = 0, 2000 do
      pcall(content.maps.info, i)
    end
  end -- places are read one by one
  for _, w in ipairs(content.words) do
    for i = 0, w[2] - 1 do
      words[#words + 1] = { w[1]:format(i + (w[4] or 0)), w[3](i) }
    end
  end
  local dir, single = plain[2] .. "/", io.open(plain[2] .. "/" .. o.lang .. ".overrides.json", "rb")
  if single then single = M.json(single:read("*a")) end
  local texts, r = M.build(
    words,
    content.words.messages(),
    M.json(read(dir .. "catalog.json")),
    M.json(read(dir .. o.lang .. ".json")),
    single,
    content.game.charset
  )
  if o.identity then love.filesystem.setIdentity(o.identity) end
  local path = "lang/" .. o.lang .. "/" .. content.game.id .. ".txt" .. (o.gz and ".gz" or "")
  local bytes = "# Made by tools/lang_import.lua. Holds texts of the game: do not pass on.\n" .. M.write(texts)
  if o.gz then bytes = love.data.compress("string", "gzip", bytes, 9) end
  assert(love.filesystem.createDirectory("lang/" .. o.lang))
  assert(love.filesystem.write(path, bytes))
  if o.gz and love.filesystem.getInfo((path:gsub("%.gz$", ""))) then
    print("There is also a plain file, which counts more than the packed one: " .. path:gsub("%.gz$", ""))
  end
  if o.report then
    local f = assert(io.open(o.report, "wb"))
    f:write(M.report(r))
    f:close()
  end
  print(
    ("%s: %d translated, %d the same, %d without, %d other than in the catalog, %d short forms, %d shared, %d unclear"):format(
      love.filesystem.getSaveDirectory() .. "/" .. path,
      r.done,
      r.same,
      #r.gaps,
      #r.other,
      #r.short,
      #r.shared,
      #r.unclear
    )
  )
end

return M
