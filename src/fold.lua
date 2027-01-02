-- The pixels of pictures the readers have made, { w, h, rgba, ... }: once there is a texture of them hardly anybody reads them
-- again, and they took 6 to 10 MB. Here they are packed after a while, to a tenth or less. Whoever reads p.rgba gets
-- them all the same: they are unpacked, and packed away again when nobody has for a while.
--   Fold.add(p) -> p   also its pieces (src/rom/nitro.lua), and the layers and changing parts of a picture behind battles
--   Fold.has(p)        whether p has pixels, without unpacking them
--   Fold.update()      once for each frame
-- While they are packed p has a metatable, and pairs(p) does not see them. Who never calls Fold.update() has them as they are.
local Fold = {}
local WAIT, EVERY = 180, 3 -- frames until pixels are packed; one picture in so many frames, as it takes some ms on a Vita
local LEAST = 8 * 1024 -- bytes, smaller ones stay
-- { [table] = { [key] = { s = packed or nil, v = the pixels while they are there, last = frame } } }; a table that goes takes its own with it
local known = setmetatable({}, { __mode = "k" })
local queue = setmetatable({}, { __mode = "v" }) -- tables with pixels that are there, in turns
local first, last, now = 1, 0, 0

local function wait(t)
  last = last + 1
  queue[last] = t
end

local mt = {}
function mt.__index(t, key)
  local e = known[t] and known[t][key]
  if not e or not e.s or e.v then return nil end
  local v = love.data.decompress("string", "lz4", e.s)
  e.v, e.last = v, now
  rawset(t, key, v)
  wait(t)
  return v
end

local function one(t, key)
  local v = rawget(t, key)
  if type(v) ~= "string" or #v < LEAST then return end
  local m = getmetatable(t)
  if m and m ~= mt then return end
  local all = known[t]
  if not all then
    all = {}
    known[t] = all
  end
  if all[key] then return end
  all[key] = { v = v, last = now }
  wait(t)
end

function Fold.add(p)
  if type(p) ~= "table" or not (love and love.data and love.data.compress) then return p end
  one(p, "rgba")
  local pieces = rawget(p, "pieces")
  for w in pairs(type(pieces) == "table" and pieces or {}) do
    one(pieces, w)
  end
  if rawget(p, "front") then Fold.add(p.front) end
  for _, c in ipairs(rawget(p, "changes") or {}) do
    for _, picture in pairs(c.pictures or {}) do
      Fold.add(picture)
    end
  end
  return p
end

function Fold.has(p)
  if rawget(p, "rgba") or rawget(p, "pieces") then return true end
  local e = known[p] and known[p].rgba
  return e ~= nil and e.s ~= nil
end

-- Packs what has been there for long enough. true: all of this table is done
local function fold(t)
  local all, done = known[t], true
  for key, e in pairs(all or {}) do
    if e.v then
      local v = rawget(t, key)
      local m = getmetatable(t)
      if v ~= e.v or m and m ~= mt then -- it has got other pixels, or none
        all[key] = nil
      elseif now - e.last < WAIT then
        done = false
      elseif not pcall(setmetatable, t, mt) then -- it belongs to the state of the native engine by now, which takes none
        all[key] = nil
      else
        e.s = e.s or love.data.compress("string", "lz4", v, 1)
        e.v = nil
        rawset(t, key, nil)
      end
    end
  end
  return done
end

function Fold.update()
  now = now + 1
  if now % EVERY ~= 0 or first > last then return end
  local t = queue[first]
  queue[first], first = nil, first + 1
  if t and not fold(t) then wait(t) end
end

return Fold
