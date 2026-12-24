-- Finds where the texts of a game name Digimon and writes the lists of src/names.lua:
--   luajit tools/official_names.lua dwds <ROM of World DS> lang/de/dwds-texts.txt
--   luajit tools/official_names.lua dawn-dusk <ROM of Dawn> <ROM of Dusk> lang/de/dawn-dusk-texts.txt
--   luajit tools/official_names.lua lostevo lang/en/lostevo-texts.txt
-- from data/names/official/words.txt, the names and what they are officially. A source that ends in .txt is a file of
-- lang/: a translation can name a Digimon in another message of a sentence than the ROM. The lists hold only ids and
-- names, none of the games' texts.
package.path = "./?.lua;" .. package.path
local Lang = require("src.lang")
local pattern = require("src.names").pattern
local FOLDER = "data/names/official/"

local function file(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- Longer names first, so that "Chaos Gallantmon" is not taken for "Gallantmon"
local words, order = {}, {}
for line in file(FOLDER .. "words.txt"):gmatch("[^\r\n]+") do
  local name, official = line:match("^([^#].-) = (.+)$")
  if name then
    assert(not words[name], name .. " is there twice")
    words[name], order[#order + 1] = official, name
  end
end
table.sort(order, function(a, b)
  if #a ~= #b then return #a > #b end
  return a < b
end)

local texts = {} -- { id, text }
local function add(id, text)
  if id and text and text ~= "" then texts[#texts + 1] = { id, text } end
end

local function rom(path)
  local bind = Lang.bind
  function Lang.bind(t, key, id, shape)
    if type(t) == "table" and type(t[key]) == "string" then add(id, t[key]) end
    return bind(t, key, id, shape)
  end
  local content = require("src.games").load(require("src.rom.romfile").file(assert(io.open(path, "rb"))))
  Lang.bind = bind
  for _, l in ipairs(content.words) do
    for i = 0, l[2] - 1 do
      add(l[1]:format(i + (l[4] or 0)), l[3](i))
    end
  end
  for _, m in ipairs(content.words.messages()) do
    for i = 0, m[2] - 1 do
      add("msg/" .. m[1] .. "/" .. i, m[3](i))
    end
  end
  content.close()
end

local target = assert(arg[1], "which list? see the head of this file")
for i = 2, #arg do
  if arg[i]:match("%.txt$") then
    for id, text in pairs(Lang.parse(file(arg[i]))) do
      add(id, text)
    end
  else
    rom(arg[i])
  end
end

-- The names in a text, each taken out once it is found: { name, ... }
local function find(text)
  local found = {}
  for _, name in ipairs(order) do
    local n
    text, n = text:gsub(pattern(name), "\1")
    if n > 0 then found[#found + 1] = name end
  end
  return found
end

local whole, within, sentence = {}, {}, {} -- sentence[id]: in one of the sources it is more than the name
for _, t in ipairs(texts) do
  local id, text = t[1], t[2]
  local official = words[text]
  if not official and id:match("^species/%d+/name$") then
    official = text -- a longer name with one in it: "Gallantmon Crimson Mode"
    for _, name in ipairs(find(text)) do
      official = official:gsub(name:gsub("%p", "%%%0"), (words[name]:gsub("%%", "%%%%")))
    end
    if official == text then official = nil end
  end
  if official then
    whole[id] = official
  else
    sentence[id] = true
  end
  for _, name in ipairs(find(text)) do
    within[id] = within[id] or {}
    within[id][name] = true
  end
end

local ids = {}
for id in pairs(within) do
  ids[#ids + 1] = id
end
local function key(id)
  return (id:gsub("%d+", function(n) return ("%06d"):format(n) end))
end
table.sort(ids, function(a, b) return key(a) < key(b) end)

local out = {
  "# Official names of Digimon by the ids of the texts, made by tools/official_names.lua from words.txt.",
  "# What the lines mean: src/names.lua",
}
for _, id in ipairs(ids) do
  local line = not sentence[id] and whole[id]
  if not line then
    line = {}
    for _, name in ipairs(order) do
      if within[id][name] then line[#line + 1] = name .. " > " .. words[name] end
    end
    line = table.concat(line, "; ")
  end
  out[#out + 1] = id .. " = " .. line
end
local f = assert(io.open(FOLDER .. target .. ".txt", "wb"))
f:write(table.concat(out, "\n"), "\n")
f:close()
print(("%s: %d texts with names, of %d"):format(target, #ids, #texts))
