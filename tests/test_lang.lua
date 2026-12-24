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
Lang.begin({ id = "dawn" })
assert(races[0] == "Dragon" and sp.name == "Agumon", "another game starts from the originals")

-- packed files, and plain ones that count more
do
  local files = {
    ["lang/en/ui.txt"] = "a = 1",
    ["lang/xx/ui.txt.gz"] = "GZ:a = packed\nb = packed\nlanguage.name = X",
    ["lang/xx/ui.txt"] = "a = plain",
    ["lang/xx/dwds.txt.gz"] = "GZ:item/0/name = I",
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
    if groups[id:match("^[^.]+")] and not en[id] and not id:find("%.txt") and not path:find("lang%.lua") then
      complain(path, "no such word: " .. id)
    end
  end
  for args in code:gmatch("Skin%.keys(%b())") do
    local n = 0
    for word in args:gmatch('"([%w_]+)"') do
      n = n + 1
      if not en["key." .. word] and not ({ primary = 1, secondary = 1 })[word] then
        complain(path, "no such word: key." .. word)
      end
    end
  end
end
list:close()
for _, id in ipairs({ "digimon", "items", "equip", "quests", "digifarm", "digidex", "system" }) do
  assert(en["menu." .. id])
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
assert(wrong == 0, wrong .. " wrong words")
print("language tests passed")
