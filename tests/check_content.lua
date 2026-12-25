-- Writes a checksum of everything a reader makes of a ROM, one line each, so that two versions of the readers can be
-- compared (needs a ROM, so not part of the normal tests). In the folder of each version:
--   luajit check_content.lua game.nds > version.txt
package.path = "./?.lua;" .. package.path
local file = assert(io.open(assert(arg[1], "give the path of a ROM"), "rb"))
local bytes = file:read("*a")
file:close()

-- What people say is handed only to the maps: { names, text, ... } for one player
local say
for _, name in ipairs({ "src.rom.maps", "src.rom.dwmaps" }) do
  local Maps = require(name)
  local new = Maps.new
  Maps.new = function(r, files, cfg)
    say = cfg.say
    return new(r, files, cfg)
  end
end
local LeMaps = require("src.rom.lemaps") -- Lost Evolution: only { person, text, itemName }
local leNew = LeMaps.new
function LeMaps.new(cfg)
  say = cfg.say
  return leNew(cfg)
end
local content = require("src.games").load(bytes)

local function add(sum, text)
  for i = 1, #text do
    sum = (sum * 31 + text:byte(i)) % 4294967291
  end
  return sum
end

local function byName(a, b)
  if type(a) ~= type(b) then return type(a) < type(b) end -- one order for tables with numbers and texts as keys
  if type(a) == "number" then return a < b end
  return tostring(a) < tostring(b)
end

-- The checksum of any value; `open`: the tables one is in, which may point back to themselves
local function sumOf(value, sum, open)
  if type(value) == "function" then return add(sum, "function") end
  if type(value) ~= "table" then return add(sum, tostring(value)) end
  if open[value] then return add(sum, "above") end
  open[value] = true
  local keys = {}
  for k in pairs(value) do
    keys[#keys + 1] = k
  end
  table.sort(keys, byName)
  for _, k in ipairs(keys) do
    sum = sumOf(value[k], add(sum, tostring(k)), open)
  end
  open[value] = nil
  return sum
end

local function line(name, value) print(("%-28s %s"):format(name, sumOf(value, 7, {}))) end

-- What call(first) to call(last) give, an error counted as its text without the place in the code
local function each(name, call, first, last)
  if not call then return print(name, "none") end
  local sum, given = 7, 0
  for i = first, last do
    local ok, value = pcall(call, i)
    if not ok then value = tostring(value):gsub("^.-:%d+: ", "") end
    if ok and value ~= nil then given = given + 1 end
    sum = sumOf(value, sum, {})
  end
  print(("%-28s %s, %d of %d"):format(name, sum, given, last - first + 1))
end

local names = {}
for k in pairs(content) do
  names[#names + 1] = k
end
table.sort(names)
for _, k in ipairs(names) do
  if k ~= "game" then line(k, content[k]) end
end

each("sprite", content.sprite, 0, 600)
each("fieldSprite", content.fieldSprite, 0, 1200)
each("menuSprite", content.menuSprite, 0, 700)
each("itemIcon", content.itemIcon, 0, 700)
each("goodIcon", content.goodIcon, 0, 100)
each("itemName", content.itemName, 0, 700)
each("itemText", content.itemText, 0, 700)
each("skillText", content.skillText, 0, 700)
each("film", content.film, 0, 5)
each("battlefield", content.battlefield, 0, 60)
if content.skillFx then
  each("skill of the party", function(i) return { content.skillFx.timeline(i, true) } end, 0, 500)
  each("skill of the enemy", function(i) return { content.skillFx.timeline(i, false) } end, 0, 500)
end
local texts = content.words.messages()
for _, t in ipairs(texts) do
  each("messages " .. t[1], t[3], 0, t[2] - 1)
end
for _, w in ipairs(content.words) do
  each("words " .. w[1], w[3], w[4] or 0, (w[4] or 0) + w[2] - 1)
end
if content.game.menu then
  local parts = {}
  for name in pairs(content.game.menu) do
    parts[#parts + 1] = name
  end
  table.sort(parts, byName)
  each("menuPart", function(i) return content.menuPart(parts[i]) end, 1, #parts)
end
local member = { name = "Somebody", id = 3 }
local talk = say({ name = "Player", party = { member }, flags = {} })
local slots = { [0] = "a", "b", "c", "d", "e", "f", "g", "h" }
each("talk.names", talk.names, 0, 1600)
each("talk.face", talk.face, 0, 1600)
each("talk.member", talk.member, 0, 3)
each("talk.person", talk.person, 0, 1600)
if talk.menu then
  for style = 0, 3 do
    each("talk.menu " .. style, function(i) return talk.menu(style, i) end, 0, 300)
  end
  for _, t in ipairs(texts) do
    each("talk.text " .. t[1], function(i) return talk.text(t[1], i, slots, true) end, 0, t[2] - 1)
  end
else
  each("talk.text", function(i) return talk.text(i, slots, true) end, 0, 60000)
end

local maps, last = content.maps, content.maps.count - 1
each("maps.info", maps.info, 0, last)
each("maps.groups", maps.groups, 0, last)
each("maps.person", maps.person, 0, 1400) -- behind the last one stands garbage
each("maps.sheet", maps.sheet, 0, 130)
each("maps.load", maps.load, 0, last)
