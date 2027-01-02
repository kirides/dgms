-- Everything a setting needs is there, on every kind of device: luajit tests/test_settings.lua
package.path = "./?.lua;" .. package.path
local wrote
love = {
  filesystem = {
    write = function(_, s) wrote = s end,
    getInfo = function() return wrote end,
    load = function() return loadstring(wrote) end,
  },
  window = { getFullscreen = function() return false end, setFullscreen = function() end },
}
local Lang = require("src.lang")
local Web, Cores, Draw = require("src.web"), require("src.cores"), require("src.core.cdraw")

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end
local words = {}
for _, code in ipairs({ "en", "de" }) do
  words[code] = {}
  Lang.parse(read("lang/" .. code .. "/ui.txt"), words[code])
end
local function named(id, what)
  for code, list in pairs(words) do
    assert(list[id], ("lang/%s/ui.txt lacks %s (%s)"):format(code, id, what))
  end
end

-- The groups of the page with the settings, as they stand in its file
local placed = {}
local page = read("src/ui/systempage.lua")
for _, part in ipairs({ "GENERAL", "VIDEO", "SPACE", "PERFORMANCE" }) do
  local groups = assert(loadstring("return " .. assert(page:match("\nlocal " .. part .. " = (%b{})"), part)))()
  for _, group in ipairs(groups) do
    named(group[1], "heading in " .. part)
    for i = 2, #group do
      assert(not placed[group[i]], group[i] .. " stands on the page twice")
      placed[group[i]] = part
    end
  end
end

local known, labels = {}, {}
for _, device in ipairs({ "Windows", "Linux", "Android", "iOS", "Vita", "web" }) do
  love._os = device ~= "web" and device or "Linux"
  Web.on, Draw.there = device == "web", device ~= "web" and device ~= "iOS"
  Cores.mixed = function() return device == "Android" end
  package.loaded["src.settings"], wrote = nil, nil
  local S = require("src.settings")
  local seen = {}
  for _, item in ipairs(S.list) do
    local key = item.key
    assert(not seen[key], key .. " is in Settings.list twice")
    seen[key], known[key], labels[item.label] = true, true, true
    assert(S[key] ~= nil, ("%s has no default on %s"):format(key, device))
    named(item.label, key)
    if item.restart then
      named(item.label .. ".text", key)
      labels[item.label .. ".text"] = true
    else
      assert(placed[key], key .. " stands in no group of src/ui/systempage.lua")
    end
    local fits = false
    for _, c in ipairs(item.choices) do
      fits = fits or c[1] == S[key]
      if not c.name and key ~= "language" then named(c[2], key) end
    end
    assert(fits, ("the default of %s on %s, %s, is none of its choices"):format(key, device, tostring(S[key])))
  end

  -- each choice is kept, and still there after a start
  for _, item in ipairs(S.list) do
    local key, before = item.key, S[item.key]
    for _, c in ipairs(item.choices) do
      S.set(key, c[1])
      S[key] = before
      S.load()
      assert(S[key] == c[1], ("%s = %s is lost on %s"):format(key, tostring(c[1]), device))
    end
    S.set(key, before)
  end
end

-- What is left of a setting that is gone
for key, part in pairs(placed) do
  assert(known[key], ("%s in %s of src/ui/systempage.lua is no setting"):format(key, part))
end
for code, list in pairs(words) do
  for id in pairs(list) do
    assert(not id:find("^setting%.") or labels[id], ("nothing uses %s of lang/%s/ui.txt"):format(id, code))
  end
end
print("settings ok")
