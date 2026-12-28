-- What stays in memory has a limit, also with pictures of mods for every Digimon:  luajit tests/test_limits.lua
package.path = "./?.lua;" .. package.path
local Cache = require("src.cache")
local function pass(n)
  for _ = 1, n do
    Cache.tick()
  end
end
local function alive(list)
  collectgarbage()
  collectgarbage()
  local n = 0
  for _ in pairs(list) do
    n = n + 1
  end
  return n
end
local function weak() return setmetatable({}, { __mode = "k" }) end

-- By size, and told of each that goes
local gone = {}
local c = Cache.sized(100, 1000, function(v) return #v end, function(v) gone[#gone + 1] = v end)
for i = 1, 20 do
  c:put(i, ("x"):rep(100 + i))
  pass(200)
end
assert(c.bytes <= 1100 and #gone + c.count == 20 and #gone[1] == 101 and c:get(20))
c:put("none", false)
c:clear()
assert(c.count == 0 and c.bytes == 0 and #gone == 20, "what is not there is not let go")

-- Pictures of mods
local Art = require("src.modding.art")
require("src.rom.nitro")
local made, count = weak(), 0
local content = { modArt = {} }
for _, kind in ipairs({ "figures", "walkers", "faces", "icons", "pictures", "looks", "items" }) do
  content.modArt[kind] = {}
end
for i = 1, 300 do
  content.modArt.figures[i] = {
    make = function()
      count = count + 1
      local sp = { w = 1, h = 1, rgba = ("%05d"):format(count):rep(2 ^ 20 / 5) }
      made[sp] = true
      return sp
    end,
  }
end
Art.join(content, function(t, k, v) t[k] = v end)
local shown = {}
for i = 1, 30 do
  shown[i] = content.sprite(i)
end
for _ = 1, 300 do
  pass(1)
  for i = 1, 30 do
    assert(content.sprite(i) == shown[i], "on the screen: the same each time, also above the limit")
  end
end
assert(count == 30)
shown = nil
for i = 31, 300 do
  assert(content.sprite(i) == content.sprite(i))
  pass(200)
end
assert(count == 300 and alive(made) <= 17, alive(made))

-- A battle figure cuts out each pose when it is asked for; the sheet is read again when it is not there any more
local sheet = { w = 2, h = 1, rgba = "\1\1\1\255\2\2\2\255" }
local reads = 0
local figure = Art.figure(sheet, { width = 1, height = 1, animations = { stand = { 1, 2 } } }, function()
  reads = reads + 1
  return sheet
end)
assert(reads == 0 and figure.picture(2).rgba == "\2\2\2\255" and reads == 1)

figure = Art.figure({ w = 2, h = 1, rgba = "\1\1\1\255\2\2\2\255" }, { width = 1, height = 1, animations = { stand = { 1, 2 } } })
assert(figure.picture(1).rgba == "\1\1\1\255", "without a file it keeps the sheet")

-- Panels of the battle screens
package.loaded["src.rom.nitro"].screen = function()
  local p = {}
  made[p] = true
  return p
end
made = weak()
local parts = require("src.rom.battleparts").new(function() return "file" end)
for i = 1, 200 do
  local p = parts.panel("p" .. i)
  assert(p and parts.panel("p" .. i) == p)
  pass(200)
end
assert(alive(made) <= 40)
print("limits ok")
