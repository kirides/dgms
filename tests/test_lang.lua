-- Languages: the reader of the files, and whether every word the engine asks for exists and every language fits
-- English. luajit tests/test_lang.lua
package.path = "./?.lua;" .. package.path
local Lang = require("src.lang")

local t = Lang.parse("\239\187\191# note\r\na.b = One {1}\\nTwo\r\n  c=x = y\nempty =\nd = a\\\\b # c")
assert(t["a.b"] == "One {1}\nTwo" and t.c == "x = y" and t.empty == nil and t.d == "a\\b # c")
assert(
  Lang.fill("{2} of {1}", 3, "x") == "x of 3"
    and Lang.fill("{1:+d} {2:.1f} {1|day|days} {3|a|b}", 2, 1.26, 1) == "+2 1.3 days a"
)
assert(Lang.fill("100%") == "100%" and Lang.fill("{1}", "50%1") == "50%1")

-- words of a game: bound ones change with the language and get their originals back; others are asked for when needed
local races, sp = { [0] = "Dragon", "Beast" }, { name = "Agumon" }
Lang.begin({ id = "dwds", races = races, playerName = "Tamer" })
Lang.bind(sp, "name", "species/1/name")
Lang.set(
  { yes = "Ja" },
  { yes = "Yes", no = "No" },
  { ["race/0"] = "Drache", ["species/1/name"] = "Agu", ["msg/3/17"] = "{player} hat {0}{FFEE}!" }
)
assert(
  Lang.text("yes") == "Ja"
    and Lang.text("no") == "No"
    and Lang.text("what") == "what"
    and Lang.has("no")
    and not Lang.has("what")
)
assert(races[0] == "Drache" and races[1] == "Beast" and sp.name == "Agu")
local insert = function(c) return ({ [0xFFED] = "Kim", [0xFFF0] = "3" })[c] end
assert(
  Lang.say("msg/3/17", "x", insert) == "Kim hat 3!"
    and Lang.say("msg/3/18", function() return "original" end) == "original"
)
Lang.set({}, {}, { ["msg/3/19"] = "Take {item}, {9}" })
assert(Lang.say("msg/3/19", "x", function(c) return c == "item" and "this" or nil end) == "Take this, ")
Lang.begin({ id = "dawn" })
assert(races[0] == "Dragon" and sp.name == "Agumon", "another game starts from the originals")

-- Digimon by their official names: whole names and those within a sentence, in every language and by id only
do
  local Names = require("src.names")
  local list = {
    ["species/1/name"] = "Dukemon",
    ["msg/3/17"] = "Gallantmon Crimson Mode > Dukemon Crimson Mode; Cherubimon (Good) > Cherubimon (Virtue); Gallantmon > Dukemon",
  }
  assert(Names.put(list, "msg/3/17", "Gallantmon, ChaosGallantmon") == "Dukemon, ChaosGallantmon", "whole words only")
  assert(Names.put(list, "msg/3/17", "Gallantmon\nCrimson Mode") == "Dukemon Crimson Mode")
  assert(Names.put(list, "msg/3/17", "Gallantmons Karte: Gallantmon-Karte") == "Dukemons Karte: Dukemon-Karte")
  assert(Names.put(list, "msg/3/17", "ein Cherubimon (Good)!") == "ein Cherubimon (Virtue)!")
  assert(Names.put(list, "msg/3/18", "Gallantmon") == "Gallantmon", "another text")

  local of, digimon = Names.of, { name = "Gallantmon" }
  Names.of = function() return list end
  Lang.begin({ id = "dwds" })
  Lang.bind(digimon, "name", "species/1/name")
  Lang.set({}, {}, { ["msg/3/17"] = "{player} ruft Gallantmon!" })
  Lang.names(true)
  assert(digimon.name == "Dukemon" and Lang.original(digimon, "name") == "Gallantmon")
  assert(Lang.say("msg/3/17", "x", function() return "Gallantmon" end) == "Gallantmon ruft Dukemon!", "not the player")
  Lang.names(false)
  assert(digimon.name == "Gallantmon" and Lang.say("msg/3/17", "x", insert) == "Kim ruft Gallantmon!")
  Names.of = of
end

-- packed files, and plain ones that count more
do
  local files = {
    ["lang/en/ui.txt"] = "a = 1",
    ["lang/xx/ui.txt.gz"] = "GZ:a = packed\nb = packed\nlanguage.name = X",
    ["lang/xx/ui.txt"] = "a = plain",
    ["lang/xx/dwds.txt.gz"] = "GZ:item/0/name = I",
    ["lang/xx/dawn-dusk-texts.txt"] = "item/0/name = Both\nitem/1/name = Both",
    ["lang/xx/dusk.txt"] = "item/1/name = Dusk",
  }
  local was = love
  love = {
    filesystem = {
      getDirectoryItems = function(d)
        local seen, out = {}, {}
        for f in pairs(files) do
          local n = f:match("^" .. d .. "/([^/]+)")
          if n and not seen[n] then
            seen[n] = true
            out[#out + 1] = n
          end
        end
        return out
      end,
      read = function(f) return files[f] end,
    },
    data = {
      decompress = function(_, _, s)
        assert(s:sub(1, 3) == "GZ:")
        return s:sub(4)
      end,
    },
  }
  Lang.use("xx")
  assert(Lang.text("a") == "plain" and Lang.text("b") == "packed" and Lang.list()[2][2] == "X")
  local it = { name = "Thing" }
  Lang.begin({ id = "dwds" })
  Lang.bind(it, "name", "item/0/name")
  assert(it.name == "I")
  Lang.use("en")
  assert(it.name == "Thing" and Lang.text("b") == "b")
  -- a file for two games, corrected for one of them
  for game, second in pairs({ dawn = "Both", dusk = "Dusk", dwds = "2" }) do
    local a, b = { name = "1" }, { name = "2" }
    Lang.use("xx")
    Lang.begin({ id = game })
    Lang.bind(a, "name", "item/0/name")
    Lang.bind(b, "name", "item/1/name")
    assert(a.name == (game == "dwds" and "I" or "Both") and b.name == second and not Lang.has("item/0/name"))
  end
  Lang.use("en")
  love = was
end

-- The words of the engine
local function file(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local en, wrong = Lang.parse(file("lang/en/ui.txt")), 0
local function complain(...)
  print(...)
  wrong = wrong + 1
end
local groups = {}
for id in pairs(en) do
  groups[id:match("^[^.]+")] = true
end
local list = io.popen("ls main.lua src/*.lua src/*/*.lua src/*/*/*.lua data/*.lua data/ui/*.lua")
for path in list:lines() do
  local code = file(path):gsub("%-%-[^\n]*", "")
  for id in code:gmatch('[^%w_.:][TW]%("([^"]+)"') do
    if not en[id] and id:sub(-1) ~= "." then complain(path, "no such word: " .. id) end
  end
  for id in code:gmatch('"([%l]+%.[%w_.]+)"') do -- ids in tables
    if
      groups[id:match("^[^.]+")]
      and not en[id]
      and not id:find("%.txt")
      and not id:find("%.bin$")
      and not path:find("lang%.lua")
    then
      complain(path, "no such word: " .. id)
    end
  end
  for args in code:gmatch("Skin%.keys(%b())") do
    local n = 0
    for word in args:gmatch('"([%w_]+)"') do
      n = n + 1
      if not en["key." .. word] and not ({ primary = 1, secondary = 1, right = 1, tab_next = 1 })[word] then
        complain(path, "no such word: key." .. word)
      end
    end
  end
end
list:close()
for _, id in ipairs({ "digimon", "items", "equip", "quests", "digifarm", "digidex", "system" }) do
  assert(en["menu." .. id])
end

-- The lists of official names say what words.txt says
do
  local folder = "data/names/official/"
  local words = {}
  for name, official in file(folder .. "words.txt"):gmatch("%f[^\n]([^#\n][^\n]-) = ([^\r\n]+)") do
    words[name] = official
  end
  assert(words.Gallantmon == "Dukemon")
  for _, name in ipairs({ "dwds", "dawn-dusk", "lostevo" }) do
    for id, value in pairs(Lang.parse(file(folder .. name .. ".txt"))) do
      for old, new in value:gmatch("([^;>]-) > ([^;]+)") do
        old = old:gsub("^%s+", "")
        if words[old] ~= new then complain(name, id .. ": not in words.txt: " .. old .. " > " .. new) end
      end
    end
  end
end

-- The other languages: only known ids, and the same values as in English
local function values(s)
  local out = {}
  for n in s:gmatch("{(%d)") do
    out[n] = true
  end
  local l = {}
  for n in pairs(out) do
    l[#l + 1] = n
  end
  table.sort(l)
  return table.concat(l)
end
local dirs = io.popen("ls lang")
for code in dirs:lines() do
  local f = code ~= "en" and io.open("lang/" .. code .. "/ui.txt", "rb")
  if f then
    local own, missing = Lang.parse(f:read("*a")), 0
    f:close()
    for id, s in pairs(own) do
      if not en[id] then
        complain(code, "unknown id: " .. id)
      elseif values(s) ~= values(en[id]) then
        complain(code, id .. ": other values than in English")
      end
    end
    for id in pairs(en) do
      if not own[id] then
        missing = missing + 1
        if arg and arg[1] == code then print("missing: " .. id .. " = " .. en[id]) end
      end
    end
    print(
      ("%s: %d words missing%s"):format(
        code,
        missing,
        missing > 0 and ", list them with: luajit tests/test_lang.lua " .. code or ""
      )
    )
  end
end

do -- how lines may look, and a long text in pieces (src/slice.lua): all as it was until the whole of it is there
  local t = Lang.parse("\239\187\191a=1 \r\n  b/c =  two  words\t\r\n\n# d = 4\n = 5\ne =\nf = x\\ny\\\\n = 6\ng =   ")
  assert(t.a == "1" and t["b/c"] == " two  words" and t.f == "x\ny\\n = 6" and t.g == nil and t.e == nil and not t["#"])
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  assert(n == 3)
  local Slice, was, now, steps = require("src.slice"), love, 0, 0
  love = { timer = { getTime = function()
    now = now + 1
    return now
  end } }
  local turn, co = Lang.turn, coroutine.create(function() Lang.parse(("a = b\n"):rep(500)) end)
  repeat
    assert(Slice.run(co, 0))
    steps = steps + 1
  until coroutine.status(co) == "dead"
  assert(steps > 5 and Lang.turn == turn)
  love = was
end

do -- what is said stays as it is in the file until it is needed: the same comes out of it
  local text = "a = 1\nmsg/3/1 = one\\n!\nmsg/3/17 = {0} two  \nmsg/3/2 =\r\nmsg/4/1=x\r\n"
    .. "menu/1 = m\nmsg/3/1 = later\nmsg/3/5 = ż"
  local lists = {}
  local t = Lang.parse(text, {}, lists)
  assert(t.a == "1" and t["menu/1"] == "m" and next(lists) and not t["msg/3/1"])
  local files = { ["lang/xx/dwds-texts.txt"] = text, ["lang/xx/dwds-words.txt"] = "msg/3/17 = own" }
  files["lang/en/dwds-texts.txt"] = "msg/3/2 = English\nb = c\nmsg/9/1 = e"
  local was, code = love, Lang.code
  love = {
    filesystem = {
      getDirectoryItems = function(dir)
        local out = {}
        for name in pairs(files) do
          out[#out + 1] = name:match("^" .. dir .. "/(.*)")
        end
        return out
      end,
      read = function(name) return files[name] end,
    },
  }
  Lang.use("xx")
  Lang.begin({ id = "dwds" })
  local function say(id) return Lang.say(id, "ROM") end
  assert(say("msg/3/1") == "later" and say("msg/3/17") == "own" and say("msg/4/1") == "x", say("msg/3/1"))
  assert(say("msg/3/2") == "English" and say("msg/9/1") == "e" and say("b") == "c")
  assert(say("msg/3/7") == "ROM" and say("msg/5/1") == "ROM" and say("msg/3/") == "ROM")
  assert(Lang.letters()[1] == "ż" and #Lang.letters() == 1)
  -- the letters may be written in the first line of the files, if it is there in all of them
  for name, s in pairs(files) do
    files[name] = "#letters ł ć\n" .. s
  end
  Lang.use("xx")
  Lang.begin({ id = "dwds" })
  assert(#Lang.letters() == 2 and say("msg/3/1") == "later" and say("b") == "c")
  files["lang/xx/dwds-words.txt"] = "msg/3/17 = own ż"
  Lang.use("xx")
  Lang.begin({ id = "dwds" })
  assert(#Lang.letters() == 3)

  -- packed in parts (tools/release.py): one is unpacked when its first text is needed, and a plain file counts more
  local unpacked = {}
  love.data = {
    decompress = function(_, how, s)
      assert(how == "zlib")
      unpacked[#unpacked + 1] = s
      return (assert(s:match("^Z:(.*)$"), "broken"))
    end,
  }
  local list = { "Z:# the rest\na = 1\n", "Z:msg/3/1 = one\nmsg/3/17 = two\nmsg/3/1 = later", "Z:msg/4/1 = x", "msg/5/1" }
  files["lang/xx/dwds-texts.txt"] = nil
  files["lang/xx/dwds-texts.txt.parts"] = ("#letters ł\n- %d\nmsg/3/ %d\nmsg/4/ %d\nmsg/5/ %d\n\n"):format(
    #list[1],
    #list[2],
    #list[3],
    #list[4]
  ) .. table.concat(list)
  Lang.use("xx")
  Lang.begin({ id = "dwds" })
  assert(say("a") == "1" and #Lang.letters() == 2)
  unpacked = {}
  assert(say("msg/3/17") == "own ż" and #unpacked == 0)
  assert(say("msg/3/1") == "later" and say("msg/3/2") == "English" and #unpacked == 1)
  assert(say("msg/4/1") == "x" and say("msg/5/1") == "ROM" and say("msg/5/1") == "ROM" and #unpacked == 3)
  love = was
  Lang.use(code)
end

-- The texts of the games: every line can be read, no id twice, only values the games know
local named = { player = true, digimon = true, item = true, n = true, b = true } -- the last three: Lost Evolution
local texts = io.popen("ls lang/*/*-texts.txt")
for path in texts:lines() do
  local seen, count = {}, 0
  for line in file(path):gmatch("[^\n]+") do
    if line:sub(1, 1) ~= "#" then
      local id, text = next(Lang.parse(line))
      if not id or not id:find("^%l+/") then
        complain(path, "not a text: " .. line)
      elseif seen[id] then
        complain(path, "twice: " .. id)
      else
        seen[id], count = true, count + 1
        for code in text:gmatch("{([^}]*)}?") do
          if not (code:find("^[0-8]$") or code:find("^FF[E-F]%x$") or named[code]) then
            complain(path, id .. ": unknown value {" .. code .. "}")
          end
        end
      end
    end
  end
  print(("%s: %d texts"):format(path, count))
end
texts:close()
assert(wrong == 0, wrong .. " wrong words")
print("language tests passed")
