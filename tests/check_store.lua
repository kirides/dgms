-- Compares the content that leaves the ROM in its file with the one that has all of it in memory, and measures both
-- (needs a ROM, so not part of the normal tests). ROM path: environment variable DWDS_ROM.
package.path = "./?.lua;" .. package.path
local path = assert(os.getenv("DWDS_ROM"), "set DWDS_ROM to the ROM path")
local Games, Romfile = require("src.games"), require("src.rom.romfile")
local now = love and love.timer and love.timer.getTime or os.clock
local function timed(label, f)
  collectgarbage()
  local t = now()
  local r = f()
  print(("  %-14s %7.1f ms"):format(label, (now() - t) * 1000))
  return r
end

-- What a start does: open, the first place with its people, a Digimon of a battle, a picture behind it, a tune
local function measure(name, open)
  print(name)
  local c = timed("start", open)
  local info
  for i = 0, 400 do
    local ok, d = pcall(c.maps.info, i)
    if ok and d and d.picture then info = info or i end
  end
  timed("first place", function()
    c.maps.load(info)
    for i = 1, 8 do
      c.fieldSprite(i)
    end
  end)
  timed("first battle", function()
    c.sprite(100)
    c.sprite(120)
    c.battlefield(1)
  end)
  timed("first tune", function()
    local s = c.sound()
    return require("src.synth").new(s, s.tune(4))
  end)
  return c
end

local function whole()
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return Games.load(s)
end

local function inFile() return Games.load(Romfile.file(assert(io.open(path, "rb")))) end
pcall(function()
  whole()
  inFile()
end) -- so that both find the file in the cache of the system and the code compiled
local a = measure("whole ROM in memory", whole)
local b = measure("ROM stays in its file", inFile)

local compared = 0
local function same(x, y, where, seen)
  if type(x) ~= type(y) then error(where .. ": " .. type(x) .. " and " .. type(y)) end
  if type(x) ~= "table" then
    if type(x) ~= "function" and type(x) ~= "userdata" and x ~= y and not (x ~= x and y ~= y) then
      error(where .. ": " .. tostring(x):sub(1, 40) .. " and " .. tostring(y):sub(1, 40))
    end
    compared = compared + 1
    return
  end
  seen = seen or {}
  if seen[x] then return end
  seen[x] = true
  if getmetatable(x) == require("src.rom.bytes") then return same(x.s, y.s, where) end
  for k, v in pairs(x) do
    same(v, y[k], where .. "." .. tostring(k), seen)
  end
  for k in pairs(y) do
    if x[k] == nil then error(where .. "." .. tostring(k) .. " is only in one") end
  end
end
local close = b.close
b.close = nil
same(a, b, "content")
print(compared .. " values of the tables")

local function both(what, from, to, call)
  local n = 0
  for i = from, to do
    local ok, x = pcall(call, a, i)
    local ok2, y = pcall(call, b, i)
    assert(ok == ok2, what .. " " .. i .. ": " .. tostring(ok and y or x))
    if ok then
      same(x, y, what .. " " .. i)
      if x ~= nil and x ~= false then n = n + 1 end
    end
  end
  print(("%-22s %d"):format(what, n))
  assert(n > 0, "nothing to compare: " .. what)
end
both("places", 0, 400, function(c, i) return c.maps.load(i) end)
if a.maps.objects then pcall(both, "things in places", 0, 400, function(c, i) return c.maps.objects(i) end) end
both("scripts", 0, 400, function(c, i)
  local code, start = c.maps.code(i)
  return start and { code, start }
end)
local state = { flags = {}, vars = {}, items = {}, party = {}, reserve = {}, name = "A", rank = 0 }
local function env(c)
  for i = 0, 400 do
    local s = c.maps.script(i, state, {})
    if s then return s.env end
  end
end
local ea, eb = env(a), env(b)
local function words(c) return c == a and ea or eb end
local dwds = a.game.id == "dwds" -- its texts have a file and a number, those of the others one number; 138 files
both("texts", 0, dwds and 30000 or 100 * (138 - a.game.texts.maps) - 1, function(c, i)
  if dwds then return words(c).text(math.floor(i / 300), i % 300, {}) end
  return words(c).text(i, {})
end)
both("names", 0, 1600, function(c, i) return words(c).names(i) end)
both("battle pictures", 0, a.count + 100, function(c, i) return c.sprite(i) end)
both("people", 0, 1200, function(c, i) return c.fieldSprite(i) end)
both("menu pictures", 0, 900, function(c, i) return c.menuSprite(i) end)
both("battlefields", 0, 60, function(c, i) return c.battlefield(i) end)
both("skill texts", 0, 520, function(c, i) return c.skillText and c.skillText(i) end)
both("films", 0, 5, function(c, i)
  local f = c.film(i)
  return f and { f.count, f.w, f.h, f.picture(0), f.picture(f.count - 1) }
end)
both("tunes", 0, a.sound().tunes, function(c, i) return c.sound().tune(i) end)
both("effects", 0, a.sound().effects, function(c, i) return c.sound().effect(i) end)
both("instruments", 0, 60 * 128, function(c, i) return c.sound().instrument(math.floor(i / 128), i % 128, 60) end)
both("words of skills", 0, 1000, function(c, i) return c.skillFx.words(i) end)
both("skill lines", 0, 500, function(c, i) return c.skillFx.timeline(i) end)
both(
  "skill films",
  0,
  400,
  function(c, i) return c.skillFx.sequence(i) and { c.skillFx.picture(i, 0), c.skillFx.picture(i, 3) } end
)
close()
print("store checks passed")
