-- Which playthrough a save belongs to, and which of two saves of it is the later one. Kept in the save as state.play:
--   { id = 32 hex digits, by = { [device] = how often that device has saved it }, format = Play.FORMAT }
-- Clocks are not asked: that of a Vita with an empty battery begins in 1970. A device only ever raises its own number, so
-- a save is later than another when none of its numbers is lower. When each has a higher one, both were played on.
-- A copy in another slot is a playthrough of its own.
local Play = {
  FORMAT = 1, -- of what is in a save; raise it when an older version of the game would damage or lose something
}
local MOST = 2147483647 -- see src/seed.lua
local STEPS = { 48271, 69621, 16807, 39373 }

-- 32 hex digits from any number of texts: next(add) calls add(text) for each
local function digits(each)
  local h = { 1, 2, 3, 4 }
  each(function(text)
    for k = 1, #text do
      local b = text:byte(k)
      for i = 1, 4 do
        h[i] = (h[i] * STEPS[i] + b * (i * 2 + 1) + k % 7) % MOST
      end
    end
  end)
  local out = {}
  for i = 1, 4 do -- the last letters have to reach all digits, too
    for _ = 1, 3 do
      h[i] = (h[i] * STEPS[i] + h[i % 4 + 1]) % MOST
    end
    out[i] = ("%08x"):format(h[i])
  end
  return table.concat(out)
end

-- A new id. The random numbers of the game are left alone: a run with a --seed has to stay the same.
local made = 0
function Play.unique()
  made = made + 1
  return digits(function(add)
    add(tostring(os.time()) .. "/" .. tostring(os.clock()) .. "/" .. made .. "/")
    for _ = 1, 4 do
      add(tostring({}) .. tostring(function() end)) -- where they lie in memory
    end
    if love and love.timer then add(("%.17g/"):format(love.timer.getTime())) end
    if love and love.filesystem and love.filesystem.getSaveDirectory then
      add(tostring(love.filesystem.getSaveDirectory()))
    end
  end)
end

function Play.isId(v) return type(v) == "string" and #v == 32 and v:match("^%x+$") ~= nil end

local function count(n) return type(n) == "number" and n >= 1 and n < 2 ^ 40 and n % 1 == 0 end

-- The same from a table that may come from anybody, or nil
function Play.read(v)
  if type(v) ~= "table" or not Play.isId(v.id) or type(v.by) ~= "table" then return nil end
  local by = {}
  for device, n in pairs(v.by) do
    if not Play.isId(device) or not count(n) then return nil end
    by[device] = n
  end
  return { id = v.id, by = by, format = type(v.format) == "number" and v.format or 1 }
end

function Play.new() return { id = Play.unique(), by = {}, format = Play.FORMAT } end

-- The id of this device, made once. The file is not to be taken to another device; src/sync.lua notices when it was.
local device
local FILE = "device.txt"
function Play.device(new)
  if device and not new then return device end
  local fs = love.filesystem
  device = not new and fs.getInfo(FILE) and tostring(fs.read(FILE)):match("^%x+") or nil
  if not Play.isId(device) then
    device = Play.unique()
    fs.write(FILE, device .. "\n")
  end
  return device
end

-- For tests: another device
function Play.reset() device = nil end

-- This device saves: raises its number. play: may be nil
function Play.count(play)
  play = play or Play.new()
  play.by[Play.device()] = (play.by[Play.device()] or 0) + 1
  play.format = Play.FORMAT
  return play
end

-- All that is in a save but the playthrough, in 32 digits: equal for equal saves
function Play.print(data)
  local function walk(v, add, depth)
    if type(v) ~= "table" then return add(type(v) == "number" and ("%.14g;"):format(v) or tostring(v) .. ";") end
    if depth > 30 then return end
    local keys = {}
    for k in pairs(v) do
      if depth > 0 or k ~= "play" then keys[#keys + 1] = k end
    end
    table.sort(keys, function(a, b)
      if type(a) ~= type(b) then return type(a) < type(b) end
      if type(a) == "boolean" then return a and not b end
      return a < b
    end)
    add("{")
    for _, k in ipairs(keys) do
      add(tostring(k) .. "=")
      walk(v[k], add, depth + 1)
    end
    add("}")
  end
  return digits(function(add) walk(data, add, 0) end)
end

-- Of a saved game. One without, from an older version or from the original, gets its id from all that is in it: the same
-- on each device the file was copied to. To be asked before anything in the data changes.
function Play.saved(data) return Play.read(data.play) or { id = Play.print(data), by = {}, format = Play.FORMAT } end

-- "same", "newer", "older" (a, seen from b), or "both" when each has something the other has not
function Play.compare(a, b)
  local more, less = false, false
  for device, n in pairs(a) do
    if n > (b[device] or 0) then more = true end
  end
  for device, n in pairs(b) do
    if n > (a[device] or 0) then less = true end
  end
  return more and less and "both" or more and "newer" or less and "older" or "same"
end

function Play.merge(a, b)
  local out = {}
  for device, n in pairs(a) do
    out[device] = n
  end
  for device, n in pairs(b) do
    out[device] = math.max(n, out[device] or 0)
  end
  return out
end

-- All saves together; it grows with each
function Play.sum(by)
  local n = 0
  for _, k in pairs(by) do
    n = n + k
  end
  return n
end

return Play
