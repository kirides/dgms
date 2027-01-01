-- A copy of a playthrough that nobody sees: scripts of places run on it without showing anything and change nothing of the
-- real one. Host is what a script talks to (see src/events.lua); it only knows who stands where.
-- Used by src/mods/rematch.lua and by the player of the tests (tests/storyplan.lua). Needs no LÖVE.
local M = {}

local function copy(t)
  local c = {}
  for k, v in pairs(t or {}) do
    c[k] = v
  end
  return c
end

local function silent() end
local Host = {}
Host.__index = function(_, name) return Host[name] or silent end
function Host:hero() return true end
function Host:trigger(k, rect) self.triggers[k] = rect end
function Host:place(slot, o) self.slots[slot] = o and copy(o) or nil end
function Host:face(slot, dir)
  if self.slots[slot] then self.slots[slot].dir = dir end
end
function Host:depth(slot, n)
  if self.slots[slot] then self.slots[slot].depth = n end
end
function Host:remove(slot) self.slots[slot] = nil end
function Host:clear() self.slots = {} end
function Host:show(slot, on)
  if self.slots[slot] then self.slots[slot].hidden = not on end
end
function Host:move(slot, x, y)
  local o = self.slots[slot]
  if o then
    o.x, o.y = x, y
  end
end
function Host:enter(slot, k)
  local t = self.triggers[k]
  if t then self:move(slot, (t.x1 + t.x2 + 1) * 4, (t.y1 + t.y2 + 1) * 4) end
end
function Host:follow(slot, to)
  local o = self.slots[to]
  if o then self:move(slot, o.x, o.y) end
end
function Host:shift(slot, dx, dy)
  local o = self.slots[slot]
  if o then
    o.x, o.y = o.x + dx, o.y + dy
  end
end
function Host:at(slot)
  local o = self.slots[slot]
  if o then return o.x, o.y end
  return 0, 0
end
function Host:item(id, _, n)
  local it = self.content.items and self.content.items[id]
  self.state.items[id] = (self.state.items[id] or 0) + (n or 1)
  if it and it.flag then self.state.flags[it.flag] = true end
end
function Host:lose(id) require("src.items").lose(self.state, self.content, id) end
function Host:carries(id) return self.state.items[id] or 0 end
function Host:room() return true end
function Host:promote()
  self.state.rank = math.min(5, (self.state.rank or 0) + 1)
  return self.state.rank
end
function Host:join(id) self.joined = id end
function Host:farm(kind) self.state.given = kind end
function Host:points(n) self.state.points = math.max(0, (self.state.points or 0) + n) end
function Host:goods() return "" end
function Host:looks(slot) -- some things are only for who comes from one side: other ways are tried then
  if slot ~= 0 then return 7 end
  self.looked = true
  return rawget(self, "toward") or 7
end
function Host:soundLeft() return 0 end
function Host:blending() return 0 end
function Host:effectOver() return true end
function Host:arrived() return true end
function Host:count(what, of)
  return require("src.state").count(setmetatable(self.state, { __index = self.real }), self.content, what, of)
end
-- Digimon Story: Lost Evolution asks more. New Digimon belong to the real game: only that one joins is noted.
-- Super Xros Wars takes some away for a while and renames them as well.
local JOINS = { fresh = true, join = true, settle = true, friendship = true, called = true }
JOINS.leave, JOINS.back, JOINS.rename = true, true, true
function Host:own(what, ...)
  if JOINS[what] then return nil end
  return require(self.content.game.special)[what](self.state, self.content, ...)
end
function Host:quest(n)
  local rules = self.content.union and require("src.union").of(self.content)
  if not rules then return end
  if n then
    rules.begin(self.state, self.content, n)
  else
    rules.finish(self.state, self.content)
  end
end

-- The state of the copy
function M.world(state)
  return setmetatable({
    flags = copy(state.flags),
    vars = copy(state.vars),
    items = copy(state.items),
    scan = copy(state.scan or {}),
    heard = state.heard and copy(state.heard),
    rank = state.rank,
    points = state.points,
  }, { __index = state })
end

-- Lets a place begin that the player enters at `trigger`: the script, which waits for its first resume(), and its host.
-- state: from M.world. nil when the place has no script.
function M.begin(content, state, map, trigger)
  local maps = content.maps
  state.vars[4] = trigger
  local host = setmetatable({ triggers = copy(maps.info(map).triggers), slots = {}, state = state }, Host)
  local x, y = maps.arrival(map, trigger, state.flags)
  host.slots[0] = { x = x or 0, y = y or 0 } -- the player
  host.real, host.content = getmetatable(state).__index, content
  local script = maps.script(map, state, host)
  if script then return script, host end
end

return M
