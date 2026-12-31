-- Several places as one world, for the mod "Seamless World" (data/mods/seamless/). The pictures stay those of the places,
-- each with its own colours; this says which part of which one is seen where. For the field nothing changes: it is in one
-- place as ever, counts in px of that place and plays its script. The others lie around it, and going over to one of them
-- only changes from which place it counts.
--   region: as tools/seamless.lua writes it, in content.seamless
--   S.region(content, place) -> the region the place belongs to, or nil
--   S.enter(content, region, place) -> world, made or gone on with;   S.leave() frees its pictures
--   world.map                    the map of the place one is in
--   world:shift(from, to)        what to add to px of the one place for those of the other
--   world:bounds()               x, y, w, h of the whole world in px of the place one is in
--   world.blocked(x, y)          like map.blocked, for the whole world
--   world:join(k)                the place that exit k leads to without a break, or nil
--   world:free(k, x, y)          is this the ground of the place that exit k leads to?
--   world:other(x, y)            a joined place whose ground this is, when it is none of the place one is in; and its exit
--   world:layers()               { { layer, x, y, below = drawn before the people }, ... } in the order they are drawn
--   world:arrow(place, o)        is this object an arrow at an exit that is none any more?
local Ghost = require("src.ghost")
local Layers = require("src.ui.layers")
local Places = require("src.places")
local floor = math.floor

local S = {}
local W = {}
W.__index = W
local CELL = 8
local here -- the world one is in

function S.region(content, index)
  for _, r in ipairs(content.seamless or {}) do
    for _, p in ipairs(r.places) do
      if p.place == index then return r end
    end
  end
end

-- A picture layer that shows only its parts of the world: everything else is asked of the layer itself
local function only(l, parts)
  local image = l.numbers or l.image
  local batch = love.graphics.newSpriteBatch(image, #parts / 6, "static")
  local quad = love.graphics.newQuad(0, 0, CELL, CELL, l.w, l.h)
  for i = 1, #parts, 6 do
    local x, y, w, h, sx, sy = unpack(parts, i, i + 5)
    quad:setViewport(sx * CELL, sy * CELL, w * CELL, h * CELL, l.w, l.h)
    batch:add(quad, x * CELL, y * CELL)
  end
  return setmetatable(
    { numbers = l.numbers and batch or false, image = l.image and batch or false, batch = batch },
    { __index = l }
  )
end

function W:add(content, p)
  local map = Places.make(content, p.place)
  local place = { data = p, map = map, layers = {}, behind = {}, x = p.x, y = p.y }
  for i, l in ipairs(map.layers) do
    if #p.parts > 0 then place.layers[i] = only(l, p.parts) end
    if p.behind then place.behind[i] = only(l, p.behind) end
  end
  self.at[p.place], self.list[#self.list + 1] = place, place
end

function S.enter(content, region, index)
  if not (here and here.region == region and here.content == content) then
    S.leave()
    here = setmetatable({ region = region, content = content, at = {}, list = {}, shut = {} }, W)
    for _, p in ipairs(region.places) do
      here:add(content, p)
    end
    here:order()
    here.open = {}
    for i = 1, #region.open, 4 do
      local x, y, w, h = unpack(region.open, i, i + 3)
      for cy = y, y + h - 1 do
        for cx = x, x + w - 1 do
          here.open[cy * region.w + cx] = true
        end
      end
    end
  end
  here.shut = {}
  here.index, here.place, here.map = index, here.at[index], here.at[index].map
  local world = here
  world.blocked = function(x, y) return world:wall(x, y) end
  return world
end

function S.leave()
  if not here then return end
  for _, p in ipairs(here.list) do
    for _, list in ipairs({ p.layers, p.behind }) do
      for _, l in pairs(list) do
        l.batch:release()
      end
    end
    Places.free(p.map)
  end
  if here.little and here.little.small then here.little.small:release() end
  here = nil
end

-- What is seen behind an edge comes first, then the layers below the people, those of all places, then the others
function W:order()
  self.drawn = {}
  for i = 1, 3 do
    for _, p in ipairs(self.list) do
      if p.behind[i] then self.drawn[#self.drawn + 1] = { p.behind[i], 0, 0, below = true } end
    end
  end
  for _, below in ipairs({ true, false }) do
    for i = 1, 3 do
      for _, p in ipairs(self.list) do
        local l = p.layers[i]
        if l and Layers.below(p.map, l) == below then self.drawn[#self.drawn + 1] = { l, 0, 0, below = below } end
      end
    end
  end
end

function W:layers()
  for _, d in ipairs(self.drawn) do
    d[2], d[3] = -self.place.x, -self.place.y
  end
  return self.drawn
end

function W:turn(frames)
  for _, p in ipairs(self.list) do
    Layers.turn(p.map, frames)
  end
end

function W:shift(from, to) return self.at[from].x - self.at[to].x, self.at[from].y - self.at[to].y end
function W:bounds() return -self.place.x, -self.place.y, self.region.w, self.region.h end

-- One may walk where any of the places lets one: the walls of a place that lie on the ground of the next are none
function W:wall(x, y)
  if not self.map.blocked(x, y) then return false end
  local px, py = x + self.place.x, y + self.place.y
  for _, p in ipairs(self.list) do
    if p ~= self.place and not self.shut[p.data.place] and not p.map.blocked(px - p.x, py - p.y) then return false end
  end
  return not self:opened(px, py)
end

-- Ground that was opened between two places. It is made of cells, so a way that runs across has steps. They are filled up to
-- the line that such ways follow (2 px to the side for 1 down), or one would get caught on them.
function W:opened(px, py)
  local open, w = self.open, self.region.w
  local cx, cy = floor(px / CELL), floor(py / CELL)
  local c = cy * w + cx
  if open[c] then return true end
  local x, y = px - cx * CELL, py - cy * CELL
  local down = math.min(open[c - w] and y or CELL, open[c + w] and CELL - 1 - y or CELL)
  if down == CELL then return false end
  local side = math.min(
    open[c - 1] and x or open[c - 2] and x + CELL or 2 * CELL,
    open[c + 1] and CELL - 1 - x or open[c + 2] and 2 * CELL - 1 - x or 2 * CELL
  )
  return side + 2 * down < 2 * CELL
end

-- How far x, y is from the middle of a rectangle
local function away(t, x, y)
  return math.abs((t.x1 + t.x2 + 1) * CELL / 2 - x) + math.abs((t.y1 + t.y2 + 1) * CELL / 2 - y)
end

function W:join(k)
  local to = self.place.data.joins[k]
  return to and self.at[to] and to or nil
end

function W:free(k, x, y)
  local p = self.at[self.place.data.joins[k]]
  return p ~= nil and not p.map.blocked(x + self.place.x - p.x, y + self.place.y - p.y)
end

function W:other(x, y)
  if not self.map.blocked(x, y) then return nil end
  local place, exit, best = nil, nil, math.huge
  for k, to in pairs(self.place.data.joins) do
    local t = self.map.info.triggers[k]
    if t and not self.shut[to] and self:free(k, x, y) then
      -- There may be two ways to it, and the scripts ask which: the one with an end close by, here or there
      local e, dx, dy = self.map.info.exits[k], self:shift(self.index, to)
      local there = e and self.at[to].map.info.triggers[e.trigger]
      local far = math.min(away(t, x, y), there and away(there, x + dx, y + dy) or math.huge)
      if far < best or far == best and k < exit then
        place, exit, best = to, k, far
      end
    end
  end
  return place, exit
end

-- Arrows stand beside the exit they belong to
function W:arrow(index, o)
  local is = false
  for _, sprite in ipairs(self.region.arrows) do
    is = is or o.sprite == sprite
  end
  if not is then return false end
  local place, best, joined = self.at[index], math.huge, false
  for k in pairs(place.map.info.exits) do
    local t = place.map.info.triggers[k]
    if t and not t.button then
      local far = away(t, o.x, o.y)
      if far < best then
        best, joined = far, place.data.joins[k] ~= nil
      end
    end
  end
  return joined
end

-- Who stands in a place nobody is in: its script runs for a copy of the game until the player could walk. nil while a
-- scene would play there.
local ENOUGH = 200 -- answers
local function people(content, state, index)
  local place, trigger = content.maps.info(index), nil
  for _, e in pairs(place.exits) do
    trigger = trigger or e.trigger
  end
  local script, host = Ghost.begin(content, Ghost.world(state), index, trigger or 0)
  if not script then return nil end
  for _ = 1, ENOUGH do
    local q = script:resume()
    if q.type == "idle" then return host.slots end
    if q.type ~= "wait" and q.type ~= "arrive" then return nil end
  end
end

-- Things and people of the other places, in px of the one the player is in
function W:neighbours(state)
  local out, maps = {}, self.content.maps
  local function add(index, o)
    if o.hidden or self:arrow(index, o) then return end
    local dx, dy = self:shift(index, self.index)
    local c = {}
    for k, v in pairs(o) do
      c[k] = v
    end
    c.x, c.y, c.slot, c.beyond = o.x + dx, o.y + dy, nil, true
    out[#out + 1] = c
  end
  for _, p in ipairs(self.list) do
    local index = p.data.place
    if index ~= self.index then
      for _, o in ipairs(maps.objects and maps.objects(index) or {}) do
        add(index, o)
      end
      local ok, slots = pcall(people, self.content, state, index)
      for slot, o in pairs(ok and slots or {}) do
        if slot > 3 and o.sprite then add(index, o) end -- 0 is the player, 1 to 3 the team
      end
    end
  end
  return out
end

-- The whole world for the small map
function W:overview()
  self.little = self.little or { w = self.region.w, h = self.region.h, layers = {} }
  for i, d in ipairs(self.drawn) do
    self.little.layers[i] = d[1]
  end
  return self.little, self.place.x, self.place.y
end

return S
