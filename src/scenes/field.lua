-- Walks the maps of content.maps: draws the picture layers, checks the collision mask, follows exits and
-- starts wild battles. Wild groups come from the zone the player stands in.
local Log = require("src.log")
local T = require("src.lang").text
local Fold = require("src.fold")
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local G = require("src.gfx")
local Water = require("src.ui.water")
local Layers = require("src.ui.layers")
local Hud = require("src.ui.hud")
local FarmView = require("src.ui.farmview")
local Settings = require("src.settings")
local Theme = require("src.ui.theme")
local Walk = require("src.walk")
local App = require("src.app")
local Rules = require("data.rules")
local St = require("src.state")
local Items = require("src.items")
local U = require("data.ui.field")
local Sprites = require("src.rom.fieldsprites")
local Events = require("src.events")
local Dialog = require("src.ui.dialog")
local Farm = require("src.farm")
local Fixes = require("src.fixes")
local Evolve = require("src.evolve")
local Sound = require("src.sound")
local Layout = require("src.ui.layout")
local Gaze = require("src.gaze")
local Reuse = require("src.reuse")
local Rest = require("src.rest")
local Mods = require("src.mods")
local Ahead = require("src.ahead")
local Places = require("src.places")
local Disk = require("src.diskcache")
local RomFile = require("src.rom.romfile")
local Seamless = require("src.seamless")
local Land = require("src.land")
local LandView = require("src.ui.landview")

local Field = {}
Field.__index = Field
local BLACK = { 0, 0, 0 }
local TICKS = 60 -- sprite animations count sixtieths of a second

-- Direction 0..7 of a movement or of a { up, left, down, right } table, for the field sprites.
local function direction(x, y)
  local name = (y < 0 and "up" or y > 0 and "down" or "") .. (x < 0 and "left" or x > 0 and "right" or "")
  return Sprites.DIRS[name]
end

-- The direction someone looks who goes by (dx, dy); in a straight line, one axis counts from 0.4 of the other on.
function Field.direction(dx, dy, straight)
  local ax, ay = math.abs(dx), math.abs(dy)
  if straight then
    dx, dy = ax > 0.4 * ay and dx or 0, ay > 0.4 * ax and dy or 0
  end
  return direction(dx, dy)
end

local function fieldSprite(id) return id and App.content.fieldSprite and App.content.fieldSprite(id) end

local VEC = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

-- Continues where App.state says, or at the game's start map.
function Field.new()
  local self = setmetatable({ t = 0, face = "down", dir = 7, right = false, farm = FarmView.new() }, Field)
  local st, start = App.state, App.content.maps.start or App.content.game.maps.start
  local at = App.opts and App.opts.map -- --map=place:entrance, for tests
  if at then
    App.opts.map = nil
    self:arrive(at[1], at[2])
  elseif st.begin then
    local b = st.begin
    st.begin = nil
    self:arrive(b.map, b.trigger)
  elseif st.map and st.pos and App.content.maps.info(st.map) then
    local behind = st.behind
    self:load(st.map, st.pos[1], st.pos[2], -1)
    self:regroup(behind)
    self.events:go()
  else
    self:arrive(start.map, start.trigger)
  end
  return self
end

-- Another picture with people on it but without the player, for scenes that play elsewhere
function Field:scene(map, events)
  return setmetatable({
    t = 0,
    face = "down",
    dir = 7,
    map = Layers.prepare(map),
    p = { x = map.w / 2, y = map.h / 2, hidden = true },
    raise = 0,
    raised = 0,
    ahead = Gaze.still(),
    triggers = {},
    groups = {},
    objects = {},
    slots = {},
    cast = Reuse.list(),
    mirrored = Reuse.list(),
    events = events,
  }, Field)
end

-- trigger: the rectangle the player arrives in, -1 when a saved game continues
-- on: the player walks on from the place before, see Field:pass
function Field:load(index, x, y, trigger, on)
  Log.info("place", "%s, trigger %s", tostring(index), tostring(trigger))
  local map = self:ground(index, x, y, on ~= nil)
  self.warm = false
  self.cast, self.mirrored = Reuse.list(), Reuse.list() -- who is drawn, and who in the water
  local maps = App.content.maps
  self.triggers = {}
  for k, t in pairs(map.info.triggers) do
    self.triggers[k] = t
  end
  self.groups = maps.script and {} or maps.groups(index, App.state.flags)
  self.p = { x = x, y = y }
  self.look, self.trail, self.beside, self.back = nil, nil, nil, map.back or map.info.back
  self.glide, self.ahead, self.swipe = nil, on and self.ahead or Gaze.still(), nil
  self.team = on and on.team or nil
  self.raise, self.raised = 0, 0
  self.objects, self.slots = {}, {}
  -- A script places people itself; without one, take what the map lists.
  for _, o in ipairs(maps.objects and maps.objects(index, not maps.script and App.state.flags or nil) or {}) do
    self:put(o.slot, o)
  end
  self.target, self.sheets, self.slides, self.mixes, self.patches, self.pair = nil, nil, nil, nil, nil, nil
  self.cycles = nil
  self.counter, self.ticks, self.late = 0, 0, 0
  self.inside = Walk.trigger(self.triggers, x, y) -- the rectangle we arrive in must be left before it fires
  -- the button is silent there for as long
  self.arrived = App.content.game.maps and App.content.game.maps.quietArrival and trigger ~= -1 and self.inside or nil
  self:remember()
  App.state.vars[4] = trigger -- the script asks where the player came from
  self.events = Events.new(self, index, self.events)
  Ahead.place(self)
  self:surround()
end

-- What the place looks like: its picture, or as a part of a world of several, or of an area in 3D. x, y: where the player
-- is; on: he has walked there and did not just appear
function Field:ground(index, x, y, on)
  local land = Land.find(App.content, index)
  if land and not LandView.ready(land, index, x, y, on) then land = nil end
  if not land then LandView.leave(index) end
  self.land = land
  local region
  if land then
    region = Seamless.landscape(App.content, land)
  else
    region = Seamless.region(App.content, index)
  end
  if not region then Seamless.leave() end
  self.world = region and Seamless.enter(App.content, region, index) or nil
  self.map, self.index = self.world and self.world.map or Places.load(App.content, index), index
  return self.map
end

-- The same place in 3D or as its picture, also in the middle of a talk
local REACH = 64 -- px: so far from a wall somebody is put
function Field:switchLand()
  if not Land.has(App.content, self.index, "places") then
    self.toast = { text = T("field.no3d"), t = 3 }
    return
  end
  Settings.flat()
  self:anew()
end

function Field:anew()
  local p, before = self.p, (self.world or self.map).blocked
  local function stuck(wall, x, y) return Walk.corners(wall, math.floor(x), math.floor(y), U.body) end
  before = stuck(before, p.x, p.y)
  self:ground(self.index, p.x, p.y, true)
  self:surround()
  -- one may walk where several places are one world, and then stand in a wall of this place alone
  local wall = (self.world or self.map).blocked
  if stuck(wall, p.x, p.y) <= before then return end
  for far = 2, REACH, 2 do
    for i = 0, 15 do
      local x, y = p.x + far * math.cos(i * math.pi / 8), p.y + far * math.sin(i * math.pi / 8)
      if stuck(wall, x, y) == 0 then
        p.x, p.y = math.floor(x), math.floor(y)
        return
      end
    end
  end
  local x, y = self:nearest()
  if x then p.x, p.y = x, y end
end

-- Where several places are one world: who and what stands in the others
function Field:surround()
  if not self.world then return end
  for i = #self.objects, 1, -1 do
    if self.objects[i].beyond then table.remove(self.objects, i) end
  end
  for _, o in ipairs(self.world:neighbours(App.state)) do
    local n = #self.objects
    self:put(nil, o)
    local new = self.objects[n + 1]
    for i = 1, new and n or 0 do -- in the picture of both places
      local x = self.objects[i]
      if x.sprite == new.sprite and x.x == new.x and x.y == new.y then
        table.remove(self.objects)
        break
      end
    end
  end
end

-- Exit k, and the place it leads to belongs to the same world: the scripts of both run as ever, but nothing goes dark,
-- nobody waits, and the player walks on. A script that has something else to say stops that.
local HUSH = 16 -- ticks: the scripts wait so long at most while it is dark
function Field:cross(k, to)
  local from = self.index
  self.crossing, self.events.quiet = to, true
  if not self.events:fire(k) then
    self.events.quiet, self.crossing = nil, nil
    return false
  end
  for _ = 1, 100 do
    local e = self.events
    local q = e.request
    if not (e.quiet and e.busy and q.type == "wait" and q.ticks <= HUSH) then break end
    e:go()
  end
  self.events.quiet, self.crossing = nil, nil
  -- the way is still closed: the other place has walls again
  if self.index == from and self.world then self.world.shut[to] = true end
  return true
end

-- The player is in the next place now, on the same spot of the world
function Field:pass(index, trigger)
  local dx, dy = self.world:shift(self.index, index)
  local team = {}
  for i = 1, 3 do
    local o = self.slots[i]
    if o and o.behind and not o.away then team[i] = { o.x + dx, o.y + dy, o.dir } end
  end
  for _, at in ipairs(self.trail or {}) do
    at[1], at[2] = at[1] + dx, at[2] + dy
  end
  team.trail = self.trail
  self:load(index, self.p.x + dx, self.p.y + dy, trigger, { team = team })
  self.events.quiet = true
  self.events:go()
end

-- Where the map begins and how large it is, in px of the place
function Field:bounds()
  if self.world then return self.world:bounds() end
  return 0, 0, self.map.w, self.map.h
end

-- Objects and people of the map. slot: the number scripts know it by, nil for fixed ones. o = nil removes it.
-- Those with a body or an outline block the way.
function Field:put(slot, o)
  if o and self.world and not o.beyond and self.world:arrow(self.index, o) then o = nil end
  if slot and self.slots[slot] then
    for i, x in ipairs(self.objects) do
      if x == self.slots[slot] then
        table.remove(self.objects, i)
        break
      end
    end
    self.slots[slot] = nil
  end
  local sp = o and fieldSprite(o.sprite)
  local f = sp and Sprites.at(sp, o.dir or 7, 0)
  if not f then return end
  local e = {
    x = o.x,
    y = o.y,
    dir = o.dir or 7,
    sprite = sp,
    number = o.sprite,
    over = o.over,
    layer = o.layer,
    depth = o.depth or 0,
    slot = slot,
    beyond = o.beyond,
    w = math.floor(f.bw / 2),
    h = f.bh,
    pose = o.pose and { anim = o.pose, at = 0 },
  }
  local body = sp.body
  if body then
    e.w, e.h = body.w / 2, body.h
  end
  e.block = sp.outline and function(x, y) return sp.outline(x - math.floor(e.x) + f.ax, y - math.floor(e.y) + f.ay) end
    or e.h > 0 and not o.open and function(x, y) return x >= e.x - e.w and x < e.x + e.w and y >= e.y - e.h and y < e.y end
    or nil
  local outline = sp.outline and Walk.whole[sp.outline]
  if outline then
    Walk.whole[e.block] = function(x1, y1, x2, y2)
      local x, y = f.ax - math.floor(e.x), f.ay - math.floor(e.y)
      return outline(x1 + x, y1 + y, x2 + x, y2 + y)
    end
  elseif e.block and not sp.outline then
    Walk.whole[e.block] = function(x1, y1, x2, y2) return Walk.box(e.x - e.w, e.y - e.h, e.x + e.w, e.y, x1, y1, x2, y2) end
  end
  self.objects[#self.objects + 1] = e
  if slot then self.slots[slot] = e end
end

-- Who was put into slot i follows the player, and is in nobody's way
function Field:behind(i, walker)
  local o = self.slots[i]
  if o then
    o.behind, o.block, o.walker = i * U.follow, nil, walker
  end
  return o
end

-- The fighting Digimon walk behind the player, in slots 1 to 3 (script opcode 0x2B).
function Field:followers()
  self.trail = {}
  for i = 1, 3 do
    local m = App.state.party[i]
    self:put(i, m and { sprite = App.content.species[m.id].walker, x = self.p.x, y = self.p.y - 1, dir = self.dir })
    if m then self:behind(i, App.content.species[m.id].walker) end
  end
  local team = self.team -- they walk on, too
  self.team = nil
  if not (team and team.trail) then return end
  self.trail = team.trail
  for i = 1, 3 do
    local o, at = self.slots[i], team[i]
    if o and at then
      o.x, o.y, o.dir = at[1], at[2], at[3]
    end
  end
end

-- The team may be another one after a battle or in the Digivice: whoever is new there walks on in the place of the one
-- before, and at the end of the line if there was none. When a scene has sent the team away or uses their slots for
-- others, it stays like that.
function Field:relieve()
  if not self.trail then return end -- nobody follows there
  local last -- of those who follow
  for i = 1, 3 do
    local m, o = App.state.party[i], self.slots[i]
    local walker = m and App.content.species[m.id].walker
    if o and not o.behind then return end
    local at = o or last
    if at and (not o or not m or o.walker ~= walker) then
      self:put(i, m and { sprite = walker, x = at.x, y = at.y, dir = at.dir })
      o = self:behind(i, walker)
      if o then
        o.away, o.hidden = at.away, at.hidden
      end
    end
    last = o
  end
end

-- A saved game continues: the scripts leave the team alone then, because it stands where it stood, as in the original.
-- places: { { x, y }, ... } behind the player; {} when nobody followed; nil in a save that does not say so.
-- Until 2026-12-24 a scene that moved the team left it behind for good, and saves say {} since then. Where the script
-- of the place always calls the team (info.team), {} can only come from that.
function Field:regroup(places)
  if places and #places == 0 then
    if not self.map.info.team then return end
    places = nil
  end
  local p, wall, last = self.p, (self.world or self.map).blocked, U.follow * U.speed
  if not places then
    for _, d in ipairs({ { 0, -1 }, { -1, 0 }, { 1, 0 }, { 0, 1 } }) do -- where there is room
      local free = true
      for i = 1, 3 * last do
        free = free and not wall(p.x + d[1] * i, p.y + d[2] * i)
      end
      if free then
        places = {}
        for i = 1, 3 do
          places[i] = { p.x + d[1] * i * last, p.y + d[2] * i * last }
        end
        break
      end
    end
    places = places or { { p.x, p.y - 1 } }
  end
  self:followers()
  -- the way they came, from the last one to the player
  local x, y = p.x, p.y
  local back = { { x, y, self.dir } }
  for i = 1, 3 do
    local to = places[i] or { x, y }
    local dx, dy = x - to[1], y - to[2]
    local dir = (dx ~= 0 or dy ~= 0) and Field.direction(dx, dy, true) or back[#back][3]
    for k = 1, U.follow do
      back[#back + 1] = { x - dx * k / U.follow, y - dy * k / U.follow, dir }
    end
    x, y = to[1], to[2]
    local o = self.slots[i]
    if o then
      o.x, o.y, o.dir = x, (x == p.x and y == p.y) and y - 1 or y, dir
    end -- never in front of the player on one spot
  end
  for i = #back, 1, -1 do
    self.trail[#self.trail + 1] = back[i]
  end
end

-- Whom a scene has moved follows again after it, from where the player stands: a walk of the script only interrupts
-- following, and the trail begins anew where the player's own ends (World DS 0x020C3D28, 0x020C52DC).
function Field:gather()
  local back = false
  for i = 1, 3 do
    local o = self.slots[i]
    if o and o.away and not self.events.moves[i] and not self.events.routes[i] then
      o.away, back = nil, true
    end
  end
  if not back then return end
  local x, y = self.p.x, self.p.y
  self.trail = {}
  for i = 1, 3 * U.follow do
    self.trail[i] = { x, y - 1, self.dir } -- never in front of the player on one spot
  end
  self.trail[#self.trail + 1] = { x, y, self.dir }
end

Field.AROUND = 4 -- steps before the last of the team that are still known, for its way in 3D (src/ui/landview.lua)
function Field:follow()
  local trail, p = self.trail, self.p
  if not trail then return end
  local last = trail[#trail]
  local moved = not last or last[1] ~= p.x or last[2] ~= p.y
  if moved then
    trail[#trail + 1] = { p.x, p.y, self.dir }
    if #trail > 3 * U.follow + 1 + self.AROUND then table.remove(trail, 1) end
  end
  for i = 1, 3 do
    local o = self.slots[i]
    if o and o.behind and not o.away then
      local at = trail[#trail - o.behind]
      o.walking = moved and at ~= nil
      if at then
        o.x, o.y, o.dir = at[1], at[2], at[3]
      end
    end
  end
end

-- What stops the player now, see Walk.solid. A scene can leave the player at something that must stop him, like the beam
-- in the Junk Factory of World DS, or in the middle of somebody.
-- at: who walks there, if it is not the player
function Field:walls(at)
  local p = at or self.p
  local wall, near = (self.world or self.map).blocked, {}
  for _, o in ipairs(self.objects) do
    if o.block and not o.hidden and math.abs(o.x - p.x) < 80 and math.abs(o.y - p.y) < 80 then near[#near + 1] = o end
  end
  local solid = Walk.solid(wall, near, p.x, p.y, U.body, U.speed)
  return #solid == 0 and wall or Walk.join(wall, solid)
end

-- Slot of the person the player looks at, or nil: the first one whose box with U.reach around it holds the player, and
-- who is not behind (DS 0x020C5120, Dawn 0x02063DC0).
function Field:facing()
  local v = VEC[self.face]
  for s = 4, 47 do
    local o = self.slots[s]
    if o and not o.hidden then
      local dx, dy = o.x - self.p.x, o.y - self.p.y
      local more = o.reach or 0 -- of those a mod has put there
      local near = math.abs(dx) <= 2 * o.w + U.reach.x + more and math.abs(dy) <= o.h + U.reach.y + more
      if near and dx * v[1] + dy * v[2] > 0 then return s end
    end
  end
end

-- What a change of place spends its time with, for the log: on a Vita it took seconds
local function spent()
  return {
    love.timer.getTime(),
    Disk.reads,
    Disk.reading,
    Disk.writes,
    Disk.writing,
    RomFile.times,
    RomFile.reading,
    Sound.spent,
    Disk.unpacking,
  }
end

-- With the camera behind him he looks into the place he comes to: away from the way out, or to the middle if that is none
function Field:into(t)
  local dirs = t and t.dirs or {}
  local dx, dy = (dirs.left and 1 or 0) - (dirs.right and 1 or 0), (dirs.up and 1 or 0) - (dirs.down and 1 or 0)
  if dx == 0 and dy == 0 then dx, dy = self.map.w / 2 - self.p.x, self.map.h / 2 - self.p.y end
  if dx == 0 and dy == 0 then return end
  self.dir = Field.direction(dx, dy, true)
  self.way, self.wayDir = math.deg(math.atan2(dx, 2 * dy)), self.dir
  LandView.close = nil -- starts behind him
end

function Field:arrive(index, trigger)
  local before = spent()
  Disk.slowest, Disk.slowSize = 0, 0
  if App.content.maps.instead then
    index, trigger = App.content.maps.instead(index, trigger, App.state.flags)
  end
  if self.crossing and self.crossing == index then return self:pass(index, trigger) end
  if self.events then self.events.quiet = nil end
  if not App.content.maps.arrival(index, trigger) then -- unknown entrance: take the first one there is
    local list = {}
    for k in pairs(App.content.maps.info(index).triggers) do
      list[#list + 1] = k
    end
    table.sort(list)
    trigger = list[1]
  end
  local x, y = App.content.maps.arrival(index, trigger, App.state.flags)
  if not x then
    x, y = App.content.maps.arrival(index, trigger)
  end
  if not (self.events and self.events.busy) then Rest.mark(self, { map = index, trigger = trigger }) end
  self:load(index, x, y, trigger)
  self.face, self.dir = "down", 7 -- everybody arrives facing the viewer, in all three games (0x021EEC76, 0x02176A8A)
  if LandView.behind(self) then self:into(self.triggers[trigger]) end
  self.events:go()
  local d = spent()
  for i, v in ipairs(before) do
    d[i] = d[i] - v
  end
  if d[1] < 0.2 then return end
  Log.info(
    "place",
    "took %.0f ms: %d pictures read %.0f (unpacking %.0f), %d written %.0f, ROM read %d times %.0f, sound %.0f, slowest picture %.0f for %.1f KB",
    d[1] * 1000,
    d[2],
    d[3] * 1000,
    d[9] * 1000,
    d[4],
    d[5] * 1000,
    d[6],
    d[7] * 1000,
    d[8] * 1000,
    Disk.slowest * 1000,
    Disk.slowSize / 1024
  )
end

function Field:remember()
  App.state.place = self.map.info.name
  App.state.map, App.state.pos = self.map.info.index or self.index, { math.floor(self.p.x), math.floor(self.p.y) }
  local behind = {}
  for i = 1, 3 do
    local o = self.slots[i]
    if o and o.behind then behind[#behind + 1] = { math.floor(o.x), math.floor(o.y) } end
  end
  App.state.behind = behind
  if self.world then self:stand() end
end

-- A save has to be good without the world, too: who stands on what is a wall in the picture of this place alone is put to
-- the nearest entrance.
function Field:stand()
  local wall, p = self.map.blocked, self.p
  if Walk.corners(wall, math.floor(p.x), math.floor(p.y), U.body) == 0 then return end
  local x, y = self:nearest()
  if x then
    App.state.pos, App.state.behind = { x, y }, nil
  end
end

-- The nearest entrance from another place
function Field:nearest()
  local p, best, far = self.p, nil, math.huge
  for k, e in pairs(self.map.info.exits) do
    local info = not (self.world and not self.world:join(k)) and App.content.maps.info(e.map)
    for _, back in pairs(info and info.exits or {}) do
      local x, y = nil, nil
      if back.map == self.index then x, y = App.content.maps.arrival(self.index, back.trigger, App.state.flags) end
      local d = x and math.abs(x - p.x) + math.abs(y - p.y)
      if d and d < far then
        best, far = { x, y }, d
      end
    end
  end
  if best then return best[1], best[2] end
end

function Field:enter()
  Input.padVisible = true
  Farm.visit(App.state, App.content)
  local fight = App.opts and App.opts.fight -- --fight=0,335,333,334,0@68, for tests
  if fight then
    App.opts.fight = nil
    local ids, picture = fight:match("^([%d,]+)@?(%d*)$")
    local f, i = { members = {}, places = {}, background = tonumber(picture) }, 0
    for id in (ids or ""):gmatch("%d+") do
      i = i + 1
      if id ~= "0" then
        f.members[#f.members + 1], f.places[#f.places + 1] = tonumber(id), i
      end
    end
    return self.events:battle(f)
  end
  if App.opts and App.opts.battle then
    App.opts.battle = nil
    self:battle(true)
  end
end

function Field:resume()
  Input.padVisible, self.swipe = true, nil
  Sound.music(self.tune)
  Farm.visit(App.state, App.content) -- the Digivice may show another farm now
  if self.index and Land.find(App.content, self.index) ~= self.land or self.land and not LandView.ready(self.land, self.index, self.p.x, self.p.y, true) then
    self:anew() -- the setting is another one
  end
  self:relieve()
  if Evolve.undecided(App.state) then Scenes.push(require("src.scenes.learn").new()) end
end

-- Walking about makes no sound, talk does; a direction only where there is something to choose
function Field:quiet(a)
  local d = self.events.dialog
  return not d or not d.options and a ~= "primary" and a ~= "secondary"
end

-- The wild ones that live where the player is, or at x, y
function Field:group(x, y)
  local z = self.map.zone(x or self.p.x, y or self.p.y)
  local id = z and self.groups[z]
  return id and App.content.groups[id]
end

-- Where a lost battle leads: { map, trigger or nil, flag that is set }
local function defeatRule()
  local game = App.content.game
  return game.defeat or game.progress and game.progress.defeat
end

-- force: for --battle, use any group of the map when the start spot has none
function Field:battle(force)
  local g = self.met and self.met.group or self:group()
  if not g and force then
    local _, id = next(self.groups)
    g = id and App.content.groups[id]
  end
  if not g or #(g.pick or g.slots) == 0 or #App.state.party == 0 then return end
  self:wild(defeatRule() and App.content.maps.script and function(won)
    if not won then self:defeat() end
  end)
end

-- A battle against certain wild ones, whom a mod has let walk about: met = { group, enemies = as Battle.enemies has drawn
-- them, first = "team" or "enemies" when one side begins }. Returns true when it comes to that.
function Field:meet(met)
  self.met = met
  local script = met.group.script
  if script then
    self.counter, self.ticks = 0, 0
    return self.events:fire(script)
  end
  self:battle()
  return true
end

-- done(won): who wants to know how it ended
function Field:wild(done)
  local met = self.met
  local g = met and met.group or self:group()
  if not g then return done and done(true) end
  self.counter, self.target = 0, nil
  if not self.events.busy then Rest.mark(self) end
  self.walking = false
  for _, o in pairs(self.slots) do
    if o.behind then o.walking = false end
  end
  self:remember()
  self:fought()
  local background = self:battlefield(g)
  if met then
    self.met = nil
    g = setmetatable({ drawn = met.enemies, first = met.first }, { __index = g })
  end
  Scenes.push(require("src.scenes.battle").new(g, done, self.map.info and self.map.info.music, background))
end

-- The number of the picture behind battles here: of the place, or of the wild ones that live here.
function Field:battlefield(g)
  local info = self.map.info
  g = g or self:group()
  return info and info.background or g and g.background
end

-- Every battle takes a part of a farm day; the day itself ends back in the field.
function Field:fought()
  self.ahead = Gaze.still()
  local f = App.content.game.farm
  if f and f.holds then self.farm:stop() end -- the battle needs the upper screen
  if f and f.battle then Farm.fought(App.state, App.content) end
end

-- The clock of the farm, once each field step (farm.holds). It runs during talks and scenes as well, unless the script has
-- put the farm view away. It stands while the view shows a deed, and until the question about the report is answered
-- (World DS 0x02287588, Dawn 0x02286EC4, Lost Evolution 0x02111E98; all measured in melonDS). The end of a day waits for
-- the end of a talk. Lost Evolution needs no view for its clock and has turns on all islands: what happens on another one
-- than that on the view, or while there is none, is only in the report.
local AWAY = 30 -- a clock that went on by more than this did so in a menu or a battle
function Field:farmClock()
  local farm, busy = App.content.game.farm, self.events.busy
  if farm and farm.holds then
    local report = App.farmReport
    local away = busy and self.farm.away and not farm.clock
    if self.farm:telling() or away or report and report.unread then
      local now = App.state.time or 0 -- a clock that runs in menus as well loses this step only
      if farm.clock then App.state.clock = math.min(now, (App.state.clock or now) + 1 / 60) end
      return
    end
  elseif busy then
    return
  end
  local n, shown = Field.passed(App.state, farm), App.state.shown or 1
  local over, deed = Farm.pass(App.state, App.content, n)
  if deed and (deed.farm or shown) == shown and n <= AWAY then self.farm:notify(deed) end
  if over and not busy then self:day() end
end

-- Ticks for the clock of the farm since the last call: a field step is one. Where the clock runs all the time, the
-- menu and the battle that lay over the map since then count as well.
function Field.passed(state, farm)
  if not (farm and farm.clock) then return 1 end
  local now = state.time or 0
  local from = math.min(state.clock or now, now)
  local n = math.floor((now - from) * 60 + 1e-6)
  state.clock = from + n / 60
  return n
end

-- Does a Gate Disk work here? In the towns of Dawn and Dusk it does not. World DS has one without any use, which nobody
-- gives or sells.
function Field:canGate()
  local g, info = App.content.game.gate, self.map.info
  return g ~= nil and not self.events.busy and self.events.script ~= nil and (info and info.picture or 0) >= g.towns
end

-- Uses one up and goes back to the terminal of the city. Returns false when it does not work here.
function Field:gate(id)
  if not self:canGate() or (App.state.items[id] or 0) < 1 then return false end
  Items.remove(App.state, id)
  return self.events:jump(App.content.game.gate.at)
end

-- After a lost battle. Returns false when the game has no rule for it.
function Field:defeat()
  local d = defeatRule()
  if not (d and App.content.maps.script and App.content.maps.info(d.map)) then return false end
  App.state.flags[d.flag] = true
  self.events = nil -- its script is over
  self:arrive(d.map, d.trigger or -1)
  return true
end

-- A day has passed on the farms. App.farmReport is what happened, for a screen to show; see Farm.day.
function Field:day()
  if not App.content.farm then return end
  local r = Farm.day(App.state, App.content, love.math.random)
  App.farmReport, r.unread = r, true
  Mods.tell(App.content, "day", App.state, App.content)
  local levels, wide = 0, r.hungry and T("field.hungry") or T("field.day")
  for _, d in ipairs(r.digimon) do
    levels = levels + d.levels
    if d.levels > 0 then
      self.farm:notify({ m = d.m, outcome = 4, lines = { d.m.name, T("field.nowlevel", d.m.level) } })
    end
  end
  if levels > 0 then wide = wide .. " " .. T("field.levels", levels) end
  self.toast = { text = wide, t = 5 }
  if Evolve.undecided(App.state) then Scenes.push(require("src.scenes.learn").new()) end
end

-- Asks whether to read the report of the last day, once no scene plays; false when there is nothing to ask. Either answer
-- is one: the sign on the farm view stops calling, and the report can still be read on the farm.
function Field:call()
  local report, farm = App.farmReport, App.content.game.farm
  if not (report and report.unread and farm and farm.call) then return false end
  self.events:ask(T(farm.call), { T("report.view"), T("report.later") }, function(i)
    report.unread = nil
    if i == 0 then Scenes.push(require("src.scenes.report").new(report)) end
  end)
  return true
end

-- Direction of travel in map pixels per step: input first, then the point that was clicked or tapped.
function Field:heading()
  if self.swipe then return 0, 0 end
  local dx, dy = Input.move()
  if dx == 0 and dy == 0 and self.nudge then
    dx, dy = VEC[self.nudge][1], VEC[self.nudge][2]
  end
  if dx ~= 0 or dy ~= 0 then
    self.target = nil
    local mx, my = LandView.heading(self, dx, dy)
    if mx then return mx * U.speed, my * U.speed end
    -- a stick pushed halfway walks slower
    return Walk.velocity(dx, dy, U.speed * math.min(1, math.sqrt(dx * dx + dy * dy)))
  end
  if self.target then
    dx, dy = self.target.x - self.p.x, self.target.y - self.p.y
    local far = math.max(math.abs(dx), math.abs(dy))
    if far > U.speed then return dx * U.speed / far, dy * U.speed / far end
    self.target = nil
  end
  return 0, 0
end

-- One step of the original's field loop. Returns true when the map or the scene changed.
function Field:step()
  if not self.events.busy then self.raise = 0 end
  local rest = self.raise - self.raised
  self.raised = math.abs(rest) < 0.25 and self.raise or self.raised + rest * U.raise
  if self.toast then
    self.toast.t = self.toast.t - U.tick
    if self.toast.t <= 0 then self.toast = nil end
  end
  self.events:tick()
  if not App.content then return true end -- the story is over: back at the list of games
  if not self.events.busy then
    self.met = nil
    self:gather()
  end
  self:lookAround()
  self:follow()
  self.farm:step(self.events.busy)
  self.calm = self.calm or Mods.tell(App.content, "calm", App.state, App.content, self) -- also before the first step
  if Mods.tell(App.content, "tick", App.state, App.content, self) then return true end
  local holds = App.content.game.farm and App.content.game.farm.holds
  if holds then self:farmClock() end
  if self.events.busy then
    self.walking = false
    return false
  end
  if self:call() then
    self.walking = false
    return false
  end
  if App.canDigivolve and not self.toast then -- since the last battle
    local names = App.canDigivolve
    self.toast, App.canDigivolve = { text = T("field.candigivolve", table.concat(names, ", "), #names), t = 5 }, nil
  end
  if not holds then self:farmClock() end
  local vx, vy = self:heading()
  if not self.look then self:hurry(vx, vy) end
  if vx == 0 and vy == 0 then
    self.walking = false
    return false
  end
  if math.abs(vx) > math.abs(vy) then
    self.face = vx < 0 and "left" or "right"
  else
    self.face = vy < 0 and "up" or "down"
  end
  if vx ~= 0 then self.right = vx > 0 end
  self.dir = Field.direction(vx, vy, true)
  self.way, self.wayDir = math.deg(math.atan2(vx, 2 * vy)), self.dir -- in 3D, see src/ui/figures.lua
  local ox, oy = self.p.x, self.p.y
  self.walking = Walk.step(self:walls(), self.p, vx, vy, U.body)
  local k
  k, self.inside = Walk.fire(self.triggers, self.p.x, self.p.y, vx, vy, self.inside)
  if self.inside ~= self.arrived then self.arrived = nil end
  if self.world then
    local to = k and self.world:join(k)
    if to and not self.world:free(k, self.p.x, self.p.y) then -- not there yet
      to, k = nil, nil
    end
    if not k then
      to, k = self.world:other(self.p.x, self.p.y)
    end
    if to and self:cross(k, to) then return true end
  end
  if k and self.events:fire(k) then
    self.target = nil
    return true
  end
  local exit = k and self.map.info.exits[k]
  if exit then
    self:arrive(exit.map, exit.trigger)
    return true
  end
  if not self.walking then
    if self.p.x == ox and self.p.y == oy then self.target = nil end
    return false
  end
  self.calm = Mods.tell(App.content, "walk", App.state, App.content, self) -- nobody attacks
  if self.calm then return false end
  return self:encounter()
end

-- The counter grows by a number that is rolled again every encounterRoll steps (0x02201594; Dawn 0x022049C4;
-- Lost Evolution 0x020AA4CC, where the battle is a script).
function Field:encounter()
  local g = self:group()
  if not (g and g.step) then return false end
  if Mods.tell(App.content, "seen", App.state, App.content, self) then return false end
  local game = App.content.game
  for _ = 1, game.encounterSteps or 1 do -- Dawn and Dusk count each pixel, two in a field step
    if self.ticks == 0 then self.roll = g.step[1] + love.math.random(0, math.max(0, g.step[2] - g.step[1] - 1)) end
    self.ticks = (self.ticks + 1) % (game.encounterRoll or Rules.encounterRoll)
    if self.counter >= Rules.encounterLimit then
      if g.script then
        self.counter, self.ticks = 0, 0
        return self.events:fire(g.script)
      end
      self:battle()
      return true
    end
    self.counter = self.counter + (self.roll or 0)
  end
  return false
end

function Field:update(dt)
  Ahead.step()
  self.t = self.t + dt
  LandView.steer(self, dt)
  if self.nudge then
    self.nudgeT = self.nudgeT - dt
    if self.nudgeT <= 0 then self.nudge = nil end
  end
  self.late = self.late + dt
  while self.late >= U.tick do
    self.late = self.late - U.tick
    if self:step() then
      self.late = 0
      return
    end
  end
end

-- Size of what it is drawn on, and px there for one of the map. pane: a window of { w, h } px of the map, for scenes on
-- the upper screen
function Field:frame()
  if self.pane then return self.pane.w, self.pane.h, 1, 1 end
  local zoom = View.fillZoom(U.view.w, U.view.h, (select(3, self:bounds())))
  return View.w, View.h, zoom, zoom * View.density()
end

-- How large someone is on the map: width, and height up to the top of the head. The box of a picture (bh) is often
-- lower.
function Field:size(o)
  local hero = St.hero(App.state, App.content)
  local sp = o == self.p and hero and fieldSprite(hero) or o ~= self.p and o.sprite
  local f = type(sp) == "table" and Sprites.at(sp, (o == self.p and self.dir or o.dir or 0) % 8, 0)
  return f and f.bw or 16, f and (Fold.has(sp) and Sprites.height(sp, f) or f.bh) or 24
end

-- While someone in the lower half speaks, the view moves up a little (self.raise, in map pixels) where his head would
-- otherwise be under the balloon. need: how far down the head has to be, in px of the view, nil: no balloon
function Field:makeRoom(o, h, need)
  self.raise = 0
  if not need or self.pane then return end
  local _, cy, zoom = self:camera(true)
  local _, high = self:frame()
  local y, by
  if self.land then
    y, by = select(2, LandView.at(self, o))
  end
  local head = y and y - h * by or (o.y - cy - h) * zoom
  if head + h * zoom / 2 > high / 2 then self.raise = math.max(0, math.ceil((need - head) / zoom)) end
end

local axis = Gaze.axis
local function snap(v, fine) return math.floor(v * fine + 0.5) / fine end

-- Where the view looks, see src/gaze.lua
Field.middle, Field.corner, Field.hurry = Gaze.middle, Gaze.corner, Gaze.hurry

-- A finger or the mouse moves the view, see M.grab in src/gaze.lua
function Field:grabs()
  return (Settings.minimap == "swipe" or LandView.free(self) and self.land ~= nil) and not self.events.busy
end

-- In 3D they turn the free camera; two fingers bring it nearer
local TURN = { 0.4, 0.25 } -- degrees for a px of the view
function Field:turned(kind, x, y)
  local at, wide = self.turning, Input.pinch()
  if kind == "end" then
    self.turning = nil
  elseif kind == "start" or not at then
    self.turning = { x, y, wide }
  elseif wide or at[3] then
    if wide and at[3] then LandView.swing(0, 0, wide / math.max(1, at[3])) end
    self.turning = { x, y, wide }
  else
    LandView.swing((at[1] - x) * TURN[1], (y - at[2]) * TURN[2])
    self.turning = { x, y }
  end
end

function Field:wheel(y)
  if LandView.free(self) then LandView.swing(0, 0, 1.12 ^ y) end
end

function Field:dragged(kind, x, y)
  if LandView.free(self) then
    if not self:grabs() then return false end
    return self:turned(kind, x, y)
  end
  if kind == "start" then
    if not self:grabs() then return false end
    if self.swipe then return end -- not until the view is back
    self.swipe, self.target, self.nudge = Gaze.grab(), nil, nil
    self.swipe.from = { x, y }
  elseif not (self.swipe and self.swipe.to) then
    return self:grabs()
  elseif kind == "move" then
    local _, _, zoom = self:frame()
    self.swipe.to = { (self.swipe.from[1] - x) / zoom, (self.swipe.from[2] - y) / zoom }
  else
    Gaze.release(self.swipe)
  end
end

function Field:lookAround()
  local s = self.swipe
  if not s then return end
  if s.to and not (Input.dragging() and self:grabs()) then Gaze.release(s) end
  local w, h, zoom = self:frame()
  local x, y = self:home()
  local bx, by, bw, bh = self:bounds()
  if Gaze.swipe(s, x - bx, y - by, { bw - w / zoom, bh - h / zoom }) then self.swipe = nil end
end

-- Top left corner of the view in map pixels, and px of the view for one of the map; small maps are centred. goal: where
-- it will be once it has made room for a balloon
-- exact: not at a whole px, for the view with depth: what is near would move in uneven steps there
function Field:camera(goal, exact)
  local x, y, zoom, fine = self:home(goal)
  local s = not self.pane and self.swipe
  if s then
    x, y = x + s.x, y + s.y
  end
  if exact then return x, y, zoom end
  return snap(x, fine), snap(y, fine), zoom
end

-- The same without what a finger does to it
function Field:home(goal)
  local w, h, zoom, fine = self:frame()
  local vw, vh = w / zoom, h / zoom
  local cx, cy = self:middle()
  local bx, by, bw, bh = self:bounds()
  local x = axis(cx, vw, bw, bx)
  if self.beside then -- the player must not be behind that window
    x = math.min(x, self.p.x - (self.beside + U.upper.clear) / zoom)
  end
  local y, raise = axis(cy, vh, bh, by), goal and self.raise or self.raised
  if raise > 0 then y = math.max(math.min(y, by), y - raise) end -- not beyond the upper edge of the map
  return x, y, zoom, fine
end

-- An arrow at the outer corner of every exit one can walk through, for maps without arrows of their own.
function Field:drawExits(cx, cy)
  if App.content.maps.hasArrows or self.t % 1 > 0.7 then return end
  for k in pairs(self.map.info.exits) do
    local t = not (self.world and self.world:join(k)) and self.triggers[k]
    local dx = t and (t.dirs.right and 1 or 0) - (t.dirs.left and 1 or 0)
    local dy = t and (t.dirs.down and 1 or 0) - (t.dirs.up and 1 or 0)
    if t and (t.x2 > t.x1 or t.y2 > t.y1) and (dx ~= 0 or dy ~= 0) then
      local x = (dx > 0 and t.x2 or dx < 0 and t.x1 or (t.x1 + t.x2) / 2) * 8 + 4 - cx
      local y = (dy > 0 and t.y2 or dy < 0 and t.y1 or (t.y1 + t.y2) / 2) * 8 + 4 - cy
      local lg = love.graphics
      lg.push()
      lg.translate(x, y)
      lg.scale(1, 0.6)
      lg.rotate(math.atan2(dy, dx))
      local shape = { -11, -4, 1, -4, 1, -10, 12, 0, 1, 10, 1, 4, -11, 4 }
      lg.setColor(0.25, 0.85, 0.95)
      for _, tri in ipairs(love.math.triangulate(shape)) do
        lg.polygon("fill", tri)
      end
      lg.setColor(0.05, 0.35, 0.5)
      lg.polygon("line", shape)
      lg.pop()
    end
  end
end

local function loadAgain(field)
  local maps = App.content.maps
  local again = maps.load(field.index)
  if field.map.things then maps.things = field.map.things end -- those of the map one walks on
  return again
end

-- o seen in the water
local function mirror(list, o, s, pose, ticks)
  if s and not o.hidden and not o.ghost then
    local r = Reuse.add(list)
    r.x, r.y, r.sprite, r.pose, r.ticks = o.x, o.y, s, pose, ticks
  end
end

-- The player and the team in the water
function Field:reflect(cx, cy, hero, walking)
  Water.switch(self.map, loadAgain, self)
  if not self.map.water then return end
  if not Settings.reflections then return end
  local list = Reuse.clear(self.mirrored)
  local ticks = self.t * TICKS
  for i = 3, 1, -1 do
    local o = self.slots[i]
    if o and o.behind then mirror(list, o, o.sprite, o.dir + (o.walking and o.dir < 8 and 8 or 0), ticks) end
  end
  mirror(list, self.p, fieldSprite(hero), self.dir + (walking and self.dir < 8 and 8 or 0), ticks)
  Water.draw(self.map, list, cx, cy, self.t)
end

function Field:heroNumber() return self.p.look or St.hero(App.state, App.content) end
function Field:heroSprite() return fieldSprite(self:heroNumber()) end

-- The animation of someone: a movement of its own (E:pose), else the usual ones; then its tick
function Field:motion(o, usual)
  local p, list = o.pose, o.pose and o.sprite and o.sprite.anims[o.pose.anim]
  if not p then return usual, self.t * TICKS end
  if not p.times then return p.anim, p.at end
  local all = 0
  for _, f in ipairs(list or {}) do
    all = all + math.max(1, f.ticks)
  end
  return p.anim, math.min(p.at, math.max(0, all * p.times - 1))
end

-- Does the tamer have animation n? There are 16 for standing and walking, those above are poses for scenes.
function Field:poses(n) -- luacheck: no self
  local sp = fieldSprite(St.hero(App.state, App.content))
  return sp and sp.anims and sp.anims[n] ~= nil
end

-- The player: the figure of the ROM, else the first Digimon of the party
function Field:drawPlayer(x, y, walking)
  if self.p.hidden then return end
  local lg = love.graphics
  local lead, hero = App.state.party[1], St.hero(App.state, App.content)
  local sp = fieldSprite(self.p.look or hero or lead and App.content.species[lead.id].walker)
  if sp then
    local anim, tick = self:motion(
      { pose = self.p.pose, sprite = sp },
      self.dir + (walking and self.dir < 8 and not self.p.fixed and 8 or 0)
    )
    return G.fieldSprite(sp, anim, tick, x, y, self.p.ghost and self.events.alpha)
  end
  if not lead then return end
  lg.setColor(0, 0, 0, 0.3)
  lg.ellipse("fill", x, y, 9, 4)
  local bob = self.walking and math.abs(math.sin(self.t * 10)) * 2 or 0
  G.digimon(App.content, lead.id, x, y - bob, U.character, self.right)
end

function Field:drawObject(o, cx, cy)
  if o.glow then G.lifted(o.glow) end
  local anim = o.dir + (o.walking and not o.fixed and o.dir < 8 and 8 or 0)
  local tick
  anim, tick = self:motion(o, anim)
  G.fieldSprite(o.sprite, anim, tick, o.x - cx, o.y - cy, o.ghost and self.events.alpha)
  if o.glow then G.lifted() end
end

-- The bubbles over the heads of those at such a level, see Field:level
function Field:drawBubbles(cx, cy, level)
  local bubbles = App.content.emotes
  for o, e in pairs(bubbles and self.events.emotes or {}) do
    local list = bubbles.anims[e.n]
    if list and not o.hidden and self:level(o) == level then
      local sp = o == self.p and self:heroSprite() or o ~= self.p and o.sprite or nil
      local x, y = Sprites.corner(sp, sp and Sprites.at(sp, (o == self.p and self.dir or o.dir) % 8, 0))
      G.fieldSprite(bubbles, e.n, math.min(e.ticks, list.length - 1), o.x + x - cx, o.y + y - cy)
    end
  end
end

-- Pictures that a script shows: at a place of the map, or on the screen of the DS, which is in the middle of ours
function Field:drawEffects(cx, cy, zoom)
  local W, H = self:frame()
  local mx, my = math.floor(W / zoom / 2) - 128, math.floor(H / zoom / 2) - 96
  for _, p in ipairs(self.events.effects or {}) do
    local x, y = math.floor(p.x) + (p.map and -cx or mx), math.floor(p.y) + (p.map and -cy or my)
    if not p.hidden then
      G.fieldSprite(p.sprite, p.anim, self.events.effectTick(p), x, y, p.ghost and self.events.alpha)
    end
  end
end

-- Is it outside of what the DS would show? There it goes dark with the place: the sprites that a scene leaves lit are
-- only those one sees there (128 to each side, less half a sprite).
function Field:beyond(o)
  local x, y = self:middle()
  return math.abs(o.x - x) > 112 or math.abs(o.y - 24 - y) > 96
end

-- Where someone is among the layers: "over" all of them, "between" the ground and the rest, or like the player (nil).
-- layer: 0 or 1 of Lost Evolution, whose things and people may differ from the player
function Field:level(o)
  if o.over then return "over" end
  if o.layer == 0 and not self.map.spriteOver then return "over" end
  return o.layer == 1 and self.map.spriteOver and "between" or nil
end

local function deeper(a, b)
  if a.depth ~= b.depth then return a.depth < b.depth end
  return a.nr < b.nr
end

-- Those at such a level, from back to front
function Field:drawLevel(level, cx, cy)
  local list = Reuse.clear(self.cast)
  for i, o in ipairs(self.objects) do
    if not o.hidden and self:level(o) == level then
      local e = Reuse.add(list)
      e.o, e.depth, e.nr = o, o.depth, i
    end
  end
  table.sort(list, deeper)
  for _, e in ipairs(list) do
    self:drawObject(e.o, cx, cy)
  end
end

-- On one spot, as behind a door: the player in front, then the first Digimon
local function inFront(a, b)
  if a.depth ~= b.depth then return a.depth < b.depth end
  if a.y ~= b.y then return a.y < b.y end
  return a.nr > b.nr
end

-- Everyone on the map, from back to front, and what belongs to them
function Field:drawCharacters(cx, cy, zoom)
  local lg = love.graphics
  if self.target then
    lg.setColor(1, 1, 1, 0.6)
    lg.ellipse("line", self.target.x - cx, self.target.y - cy, 6, 3)
  end
  self:drawExits(cx, cy)
  local walking = self.walking or self.p.walking
  self:reflect(cx, cy, St.hero(App.state, App.content), walking)
  local all = Reuse.clear(self.cast)
  local me = Reuse.add(all)
  me.y, me.depth, me.nr, me.o = self.p.y, self.p.depth or 0, 1, nil
  for _, o in ipairs(self.objects) do
    if not o.hidden and not self:level(o) then
      local c = Reuse.add(all)
      c.y, c.depth, c.nr, c.o = o.y, o.depth, #all, o
    end
  end
  table.sort(all, inFront)
  for _, c in ipairs(all) do
    local apart = c.o and self.events.shades and self:beyond(c.o)
    if apart then Layers.dim(self.events:shaded("back")) end
    if c.o then
      self:drawObject(c.o, cx, cy)
    else
      self:drawPlayer(self.p.x - cx, self.p.y - cy, walking)
    end
    if apart then Layers.dim(self.events:shaded("people")) end
  end
  self:drawBubbles(cx, cy)
  self:drawEffects(cx, cy, zoom)
end

-- dim: how dark the map around them is
local function characters(self, cx, cy, zoom, dim)
  if self.events.shades then Layers.dim(self.events:shaded("people")) end
  self:drawCharacters(cx, cy, zoom)
  if self.events.shades then Layers.dim(dim) end
end

-- Layer l of a picture of the size of a screen, the one with the number `slot`, where a script has put it: it begins
-- again after its edge, as on the console, where layer 1 has 256 x 512 px and the others 512 x 256
function Field:drawSlid(l, slot, x, y, zoom, part)
  local s = self.slides and self.slides[slot]
  if not s then return Layers.draw(l, x, y, zoom, 1, part) end
  local w, h = slot == 1 and 256 or 512, slot == 1 and 512 or 256
  for i = -1, 1 do
    for k = -1, 1 do
      local px, py = math.floor(s.x + 0.5) + i * w, math.floor(s.y + 0.5) + k * h
      if px > -l.w and py > -l.h and px < 256 and py < 192 then Layers.draw(l, x + px * zoom, y + py * zoom, zoom) end
    end
  end
end

-- The layers of the map, the characters among them
function Field:drawMap()
  if self.land and not self.pane and LandView.show() then return end
  local lg = love.graphics
  local cx, cy, zoom = self:camera()
  local world = self.world and not self.world.region.land and self.world
  lg.push()
  lg.scale(zoom)
  if world then
    world:turn(self.t * TICKS)
  else
    Layers.turn(self.map, self.t * TICKS)
  end
  local drawn, dim = false, self.events.shades and self.events:shaded("back") or 0
  if dim > 0 then Layers.dim(dim) end
  for _, d in ipairs(world and world:layers() or {}) do
    if not drawn and not d.below then
      characters(self, cx, cy, zoom, dim)
      drawn = true
    end
    Layers.draw(d[1], d[2] - cx, d[3] - cy)
  end
  for i, l in ipairs(world and {} or self.map.layers) do
    if i == 2 then
      self:drawLevel("between", cx, cy)
      self:drawBubbles(cx, cy, "between")
    end
    if not drawn and not Layers.below(self.map, l) then
      characters(self, cx, cy, zoom, dim)
      drawn = true
    end
    self:drawSlid(l, l.slot, -cx, -cy, 1)
  end
  if self.pane and self.sheets then self:drawSheets(self.pane.w, self.pane.h, 3, 2) end
  if not drawn then characters(self, cx, cy, zoom, dim) end
  for i, p in pairs(self.patches or {}) do
    p.layer.blend = self.mixes and self.mixes[i]
    Layers.draw(p.layer, p.x - cx, p.y - cy, 1, 1, p.part)
  end
  if dim > 0 then Layers.dim() end
  self:drawLevel("over", cx, cy) -- signs and the like, in front of every layer
  self:drawBubbles(cx, cy, "over")
  lg.pop()
end

-- Some themes show the name of a place for a while when one gets there
function Field:drawPlaceName()
  local lg, look = love.graphics, Theme.look()
  if look and look.placeName and not Settings.partyCards then -- the cards stand at the same place
    local name, now, S = self.map.info.name or "", self.t, Theme.get().placeName
    if name ~= self.named then
      self.named, self.namedAt = name, now
    end
    local k = math.min(1, (now - self.namedAt) / S.fade, (S.stay + S.fade - now + self.namedAt) / S.fade)
    if k > 0 and name ~= "" then
      lg.push()
      lg.translate(0, Hud.menuShown() and 46 or 0) -- the menu button is above it
      look.placeName(name, k)
      lg.pop()
    end
  end
end

-- What lies over the map: a scene with talk, or party, minimap, farm and buttons
function Field:drawDisplay()
  self.events.window:draw(self.t)
  if self.events.busy then -- a scene plays: only the talk box
    if self.events.dialog then self.events.dialog:draw() end
    return
  end
  if self.toast then Hud.toast(self.toast.text, math.min(1, self.toast.t)) end
  if Settings.partyCards then
    local farm = self.farm:shown() or self.farm.alpha > 0
    local small = Settings.minimap == "on" and U.minimap * Settings.mapScale or 0
    Hud.party((farm and select(3, FarmView.rect()) or small) + 20)
  end
  if Settings.minimap == "on" then
    local map, x, y = self.map, 0, 0
    if self.world and not self.world.region.land then
      map, x, y = self.world:overview()
    end
    local name = self.map.info.name or ""
    Hud.minimap(name, map, self.back, self.p.x + x, self.p.y + y, U.minimap, 1 - self.farm.alpha)
  end
  self:drawPlaceName()
  self.farm:draw(Scenes.top() ~= self)
  Hud.menuButton()
  local note = App.content.demo and T("field.demo")
  if note then G.text(note, 8, View.h - 18, { 1, 0.85, 0.4 }, App.fonts.small) end
  Input.drawPad()
end

-- Pictures over the map that a scene shows, in the middle of the view, layer 0 in front; from, to: which of them
function Field:drawSheets(W, H, from, to)
  local zoom = math.min(W / 256, H / 192)
  for i = from, to, -1 do
    local l = self.sheets[i]
    if l then
      local part = love.graphics.newQuad(0, 0, 256, 192, l.w, l.h)
      l.blend = self.mixes and self.mixes[i]
      if self.cycles then
        local moving = {}
        for _, c in pairs(self.cycles) do
          moving[#moving + 1] = c
        end
        l.map.cycles, l.moves = moving, l.strip ~= nil
        Layers.turn(l.map, self.t * TICKS)
      end
      self:drawSlid(l, i, (W - 256 * zoom) / 2, (H - 192 * zoom) / 2, zoom, part)
    end
  end
end

function Field:prepare()
  if self.pane or self.backdrop then return end
  if self.land and not LandView.paint(self) then
    self:anew()
  end
  self.events.window:prepare(self.t)
  if not self.events.busy then self.farm:prepare() end
  if not self.warm then self.warm = Dialog.warm() end -- one picture at a time
end

-- Both screens as large as they fit, the lower one as the console shows it (the credits of Lost Evolution)
local SCREEN = { w = 256, h = 192 }
function Field:drawPair()
  local lg = love.graphics
  local at, k = Layout.screens(View.w, View.h, View.density())
  self.canvas = self.canvas or lg.newCanvas(SCREEN.w, SCREEN.h, { dpiscale = 1 })
  self.canvas:setFilter("nearest", "nearest")
  local old = lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(self.canvas)
  lg.clear(0, 0, 0, 1)
  self.pane = SCREEN
  self:draw()
  self.pane = nil
  lg.setCanvas(old)
  lg.pop()
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, View.w, View.h)
  lg.setColor(1, 1, 1)
  lg.draw(self.canvas, at[2][1], at[2][2], 0, k)
  self.events.window.pair = { at[1][1], at[1][2], k }
  self:drawDisplay()
  self.events.window.pair = nil
end

function Field:draw()
  if self.pair and not self.pane and not self.backdrop then return self:drawPair() end
  local lg = love.graphics
  local W, H = self:frame()
  if self.back then
    local k, b = self.events.shades and self.events:shaded("back") or 0, self.back
    lg.setColor(math.max(0, b[1] - k), math.max(0, b[2] - k), math.max(0, b[3] - k))
    lg.rectangle("fill", 0, 0, W, H)
  end
  self:drawMap()
  if self.sheets and next(self.sheets) then self:drawSheets(W, H, self.pane and 1 or 3, 0) end
  if self.events.dark > 0 then
    local c = self.events.shade or BLACK
    lg.setColor(c[1], c[2], c[3], self.events.dark)
    lg.rectangle("fill", 0, 0, W, H)
  end
  if self.pane or self.backdrop then return end -- backdrop: it is the picture behind a menu
  self:drawDisplay()
end

-- how: "turn" for the button, "toggle" for a tap on the minimap or on the farm
function Field:switchFarm(how)
  if not self.farm[how](self.farm) then self.toast = { text = T("field.nofarm"), t = 3 } end
end

function Field:menu()
  self:remember()
  Scenes.push(require("src.scenes.menu").new(self.map.info.name, self))
end

function Field:pressed(a, isRepeat)
  if a == "flat" then return not isRepeat and self:switchLand() or nil end
  if self.events.busy then return self.events:pressed(a) end
  if isRepeat or self.swipe then return end
  if a == "menu" then
    self:menu()
  elseif a == "farm" then
    self:switchFarm("turn")
  elseif VEC[a] then
    self.nudge, self.nudgeT = a, 0.12 -- so a short tap (or a scripted press) still moves
  elseif a == "primary" then
    local exits = self.map.info.exits
    local k = Walk.trigger(self.triggers, self.p.x, self.p.y)
    local someone = self:facing()
    if someone and self.slots[someone].talk then return self.slots[someone].talk() end -- put there by a mod
    if someone and self.events:fire(self.events.talk + someone) then return end
    if k and k == self.arrived then return end
    k = k and Fixes.pad(App.content.game, self.index, k, App.state.flags)
    if k and self.triggers[k].button and self.events:fire(k) then return end
    if k and exits[k] and self.triggers[k].button then self:arrive(exits[k].map, exits[k].trigger) end
  end
end

function Field:pointer(x, y)
  if self.events.busy then return self.events:pointer(x, y) end
  if self.swipe and self.swipe.to then return end
  if Hud.onMenu(x, y) then return self:menu() end
  local onMap = Settings.minimap == "on" and Hud.onMap(x, y)
  if self.farm:shown() and FarmView.onto(x, y) or not self.farm:shown() and onMap then
    return self:switchFarm("toggle")
  end
  local cx, cy, zoom = self:camera()
  local tx, ty = x / zoom + cx, y / zoom + cy
  if self.land then
    local lx, ly = LandView.under(self, x, y)
    tx, ty = lx or tx, ly or ty
  end
  self.target = { x = tx, y = ty }
end

return Field
