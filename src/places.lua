-- The pictures of the places one walks through, ready to be drawn. That of the place one is in always stays. Those left
-- behind wait in case one comes back, the latest first (LRU), as long as they fit into Settings.places MB of graphics
-- memory; what no longer fits is freed at once and not when Lua gets to it.
--   Places.load(content, index) -> map, as content.maps.load gives it, with its images   Places.clear()
-- Those one may come to next can wait there as well, see src/ahead.lua. In a task of src/native.lua:
--   Places.ahead(content, index) -> false when there is no room for it beside the others that were made so since the last load
--   Places.fill(content, index)   only for src/diskcache.lua   Places.drop()   the task is given up
local Settings = require("src.settings")
local Layers = require("src.ui.layers")
local Native = require("src.native")
local Water = require("src.ui.water")
local P = {}
local here -- { key, map, bytes } of the place one is in
local past = {} -- the same of those before, the latest first
local making -- a map that P.ahead has begun with
P.loads, P.hits, P.ready = 0, 0, 0 -- ready: hits that nobody had been to

-- Every image of a map, once
local function images(map)
  local out, seen = {}, {}
  local function add(image)
    if image and not seen[image] then
      seen[image], out[#out + 1] = true, image
    end
  end
  for _, l in ipairs(map.layers) do
    add(l.image)
    add(l.numbers)
    add(l.strip)
  end
  add(map.small)
  add(map.water and map.water.mask)
  return out
end

-- Bytes on the graphics card: four for each px, but one for numbers of colours and for the mask of the water
local function size(map)
  local n = 0
  for _, image in ipairs(images(map)) do
    local w, h = image:getDimensions()
    local single = image.getFormat and image:getFormat() == "r8"
    n = n + w * h * (single and 1 or 4)
  end
  return n
end

local function free(entry)
  for _, image in ipairs(images(entry.map)) do
    image:release()
  end
end
function P.free(map) free({ map = map }) end

-- The picture for the map in the corner, where a theme wants one, is large and quickly drawn anew: it does not wait with
-- the rest.
local function forgetSmall(map)
  if map.small then map.small:release() end
  map.small = nil
end

-- MB that the places left behind may take
local function most() return Settings.places * 2 ^ 20 end

local function trim()
  local sum = 0
  for i, e in ipairs(past) do
    sum = sum + e.bytes
    if sum > most() then
      for k = #past, i, -1 do
        free(past[k])
        past[k] = nil
      end
      return
    end
  end
end

local function take(key)
  if here and here.key == key then
    local e = here
    here = nil
    return e
  end
  for i, e in ipairs(past) do
    if e.key == key then return table.remove(past, i) end
  end
end

local function keyOf(content, index)
  local info = content.maps.info(index)
  return tostring(content) .. ":" .. tostring(info and info.picture or index), info -- places may share a picture
end

local function make(content, index, map)
  local maps = content.maps
  local water = maps.water or content.game.maps and content.game.maps.water
  map = Water.prepare(map, water and water[map.info.picture or index])
  Layers.prepare(map)
  return map
end

-- One that nobody keeps here: who asks for it frees it with P.free(map)
function P.make(content, index) return make(content, index, content.maps.load(index)) end

function P.load(content, index)
  local maps = content.maps
  local key, info = keyOf(content, index)
  local e = take(key)
  for _, o in ipairs(past) do
    o.near = nil
  end
  if here then
    forgetSmall(here.map)
    here.bytes = size(here.map)
    table.insert(past, 1, here)
    here = nil
    trim() -- before the next one is made, so that both together are the most there is
  end
  P.loads = P.loads + 1
  if e then
    P.hits, P.ready = P.hits + 1, P.ready + (e.new and 1 or 0)
    e.new = nil
    local map = e.map
    forgetSmall(map) -- another place with this picture may have another ground
    map.info = info
    if map.things then maps.things = map.things end -- as maps.load does
    if map.water then
      map.water.last, map.water.t = {}, nil
    end
  else
    e = { key = key, map = make(content, index, maps.load(index)), bytes = 0 }
  end
  here = e
  return e.map
end

function P.ahead(content, index)
  local key, info = keyOf(content, index)
  if here and here.key == key then return true end
  local sum, e = 0, nil
  for _, o in ipairs(past) do
    if o.key == key then e = o end
    if o.near then sum = sum + o.bytes end
  end
  if not e then
    if sum >= most() then return false end
    making = content.maps.picture(info.picture)
    making.info = info
    Native.pause()
    e = { key = key, map = make(content, index, making), new = true }
    making = nil
    e.bytes = size(e.map)
    if sum + e.bytes > most() then
      free(e)
      return false
    end
  elseif sum + e.bytes > most() then
    return false
  else
    take(key)
  end
  e.near = true
  table.insert(past, 1, e)
  trim()
  return true
end

function P.fill(content, index)
  local info = content.maps.info(index)
  local water = content.maps.water or content.game.maps and content.game.maps.water
  local map = content.maps.picture(info.picture)
  map.fill = true
  Water.prepare(map, water and water[info.picture])
end

function P.drop()
  if making then free({ map = making }) end
  making = nil
end

-- Bytes of all that is kept here; then those of the places left behind alone, and how many these are
function P.held()
  local old = 0
  for _, e in ipairs(past) do
    old = old + e.bytes
  end
  return (here and size(here.map) or 0) + old, old, #past
end

-- After a change of the setting
P.trim = trim

-- When a game is left
function P.clear()
  P.drop()
  if here then free(here) end
  for _, e in ipairs(past) do
    free(e)
  end
  here, past = nil, {}
end

return P
