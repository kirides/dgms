-- Pauses for the log: what a picture spent its time with that took much longer than it should. Measured on the devices
-- of players, which behave unlike the computer this is written on.
--   Slow.install()   once, when love.graphics is ready
--   Slow.begin()   Slow.lap("rules")   Slow.lap("drawing")   for each picture; Slow.skip() when the game was out of sight
local App = require("src.app")
local Log = require("src.log")
local Native = require("src.native")
local S = { LEAST = 0.12, NAMED = 0.008, MOST = 200, TITLE = 40 } -- s of a pause; of what is named in it; lines in a run: of a game, and before one
-- is played, where an import makes each picture take long
local begun, mark
local parts, sums, times, inside = {}, {}, {}, {}
local lines, before = 0, 0

local function clock() return love.timer.getTime() end

local function done(name, start, ...)
  inside[name] = nil
  sums[name], times[name] = (sums[name] or 0) + clock() - start, (times[name] or 0) + 1
  return ...
end

-- Counts the time of t[key] under `name`, with everything it calls; when(...) false: this call is not counted. Nor are
-- those of tasks, which others go on beside
function S.watch(t, key, name, when)
  local f = t and t[key]
  if type(f) ~= "function" then return end
  name = name or key
  t[key] = function(...)
    if inside[name] or Native.apart() or when and not when(...) then return f(...) end
    inside[name] = true
    return done(name, clock(), f(...))
  end
end

function S.install()
  local lg = love.graphics
  for _, key in ipairs({ "newCanvas", "setCanvas", "newImage", "newFont", "newShader", "newMesh" }) do
    S.watch(lg, key)
  end
  S.watch(love.data, "decompress")
  for _, key in ipairs({ "read", "write", "append", "getInfo", "getDirectoryItems", "newFileData" }) do
    S.watch(love.filesystem, key, "file " .. key)
  end
  S.watch(require("src.modding.packs"), "read", "packs") -- out of a .zip that is not counted above
  S.watch(_G, "collectgarbage", "cleaning up", function(what) return what == nil or what == "collect" end)
  -- Only what makes a picture, not what draws it: these are called some hundred times for each picture of the game, and
  -- asking for the time twice would cost a slow device more than many of them take
  S.watch(require("src.ui.paint"), "made", "painted pictures")
  S.watch(require("src.ui.paint"), "ground", "grounds")
  S.watch(require("src.gfx"), "made", "Digimon")
  S.watch(require("src.gfx"), "compact", "images")
  S.watch(require("src.rom.fieldsprites"), "piece", "figures")
  S.watch(require("src.rom.fieldsprites"), "box", "figures")
  S.watch(require("src.saves"), "write", "saving")
end

-- The readers of a game, when it is opened
function S.game(content)
  S.watch(content, "menuSprite", "menu pictures")
  S.watch(content, "fieldSprite", "walkers")
  S.watch(content, "sprite", "fighters")
  S.watch(content, "battlefield", "backgrounds")
end

function S.skip()
  begun, mark = nil, nil
end

local function report(all)
  local list, known = {}, 0
  for name, s in pairs(sums) do
    if s >= S.NAMED then list[#list + 1] = name end
  end
  table.sort(list, function(a, b) return sums[a] > sums[b] end)
  for i, name in ipairs(list) do
    list[i] = ("%s %dx %.0f"):format(name, times[name], sums[name] * 1000)
  end
  for _, s in pairs(parts) do
    known = known + s
  end
  local Disk, Rom = require("src.diskcache"), require("src.rom.romfile")
  Log.info(
    "pause",
    "%.0f ms: rules %.0f, drawing %.0f, rest %.0f. %s; prepared pictures: read %.0f, written %.0f; ROM %.0f",
    all * 1000,
    (parts.rules or 0) * 1000,
    (parts.drawing or 0) * 1000,
    (all - known) * 1000,
    #list > 0 and table.concat(list, ", ") or "-",
    (Disk.reading - S.disk[1]) * 1000,
    (Disk.writing - S.disk[2]) * 1000,
    (Rom.reading - S.disk[3]) * 1000
  )
end

function S.begin()
  local t = clock()
  if begun and t - begun >= S.LEAST then
    if App.content then
      lines = lines + 1
      if lines <= S.MOST then report(t - begun) end
      if lines == S.MOST then Log.info("pause", "more of them are not written down") end
    else
      before = before + 1
      if before <= S.TITLE then report(t - begun) end
    end
  end
  local Disk, Rom = require("src.diskcache"), require("src.rom.romfile")
  S.disk = S.disk or {}
  S.disk[1], S.disk[2], S.disk[3] = Disk.reading, Disk.writing, Rom.reading
  for name in pairs(sums) do
    sums[name], times[name] = nil, nil
  end
  parts.rules, parts.drawing = 0, 0
  for name in pairs(inside) do -- an error went through it
    inside[name] = nil
  end
  begun, mark = clock(), clock()
end

function S.lap(part)
  if not mark then return end
  local t = clock()
  parts[part], mark = parts[part] + t - mark, t
end

return S
