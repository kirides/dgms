-- A scene on the farm as the first game plays it on the upper screen: the Digimon comes along the path to the goods,
-- uses them, says something, and the screen tells what came of it. The scripts: content.farm.scene, see
-- src/rom/farmscript.lua. Everybody else is away meanwhile, as in the original. This object is the host of the scripts,
-- like src/events.lua for those of a place.
local App = require("src.app")
local G = require("src.gfx")
local Events = require("src.events")
local Gaze = require("src.gaze")
local Picture = require("src.ui.farmpicture")
local Sprites = require("src.rom.fieldsprites")
local U = require("data.ui.field").farm

local S = setmetatable({}, { __index = Events })
S.__index = S
local GOODS = 100 -- slots of the goods: 100 + 2 * place, and the next one

-- deed: see Farm.turn. i: the farm, map: its picture, places: see src/rom/farm.lua. nil when there is no scene for it.
function S.new(deed, i, map, places)
  local farm = App.content.farm
  if not farm.scene then return nil end
  local self = setmetatable({
    moves = {},
    routes = {},
    emotes = {},
    effects = {},
    alpha = 1,
    dark = 0,
    darkTo = 0,
    busy = true,
    late = 0,
    talk = 100,
    scene = true,
    deed = deed,
    map = map,
    ticks_ = 0,
  }, S)
  self.field = {
    slots = {},
    triggers = {},
    groups = {},
    direction = require("src.scenes.field").direction,
    middle = Gaze.middle,
    corner = Gaze.corner,
    hurry = Gaze.hurry,
    ahead = Gaze.still(),
    map = map,
    events = self,
    dir = 7,
  }
  local kind, place, spot, slots
  for _, s in ipairs(Picture.spots(i, places)) do
    if s.good and s.at then
      local n = GOODS + 2 * s.good.place
      local level = farm.goods[s.good.kind].levels[s.good.level]
      for k = 1, 2 do
        if level.sprites[k] then
          self:place(n + k - 1, { sprite = level.sprites[k], x = s.at[1], y = s.at[2], dir = 0 })
        end
      end
      if s.good.kind == deed.good and not place then
        kind, place, spot, slots = s.good.kind, s.good.place, s.at, { n, n + 1 }
      end
    end
  end
  if not kind then -- what needs no goods happens at a place of its own
    place, spot, slots = 1, places.other or places.goods[1], { GOODS, -1 }
    self.field.slots[GOODS] = { x = spot[1], y = spot[2], dir = 0, hidden = true, depth = 0 }
  end
  self.spot, self.field.look = spot, { x = spot[1], y = spot[2], free = true }
  local walk, use = farm.scene(deed, App.state.farms[i].type, place, App.state, self, spot, slots)
  if not (walk and use) then return nil end
  self.scripts = { walk, use }
  self:next()
  return self
end

function S:next()
  self.script = table.remove(self.scripts, 1)
  if self.script then return self:go() end
  self.request, self.over = nil, true
end

function S:go(answer)
  local q = self.script:resume(answer)
  self.request, self.text = q, nil
  if q.type == "wait" then
    self.ticks = q.ticks
  elseif q.type == "say" then
    self.text = { text = q.text:gsub("\n+$", ""), name = q.name, slot = q.slot }
    self.text.all = U.read.least + #self.text.text * U.read.letter
    self.text.left = self.text.all
  elseif q.type == "stop" then
    self:next()
  end
end

-- One sixtieth of a second. Returns false when the scene is over.
function S:step()
  if self.over then return false end
  self.ticks_ = self.ticks_ + 1
  self:tick()
  if self.text then
    self.text.left = self.text.left - 1
    if self.text.left <= 0 then self:go() end
  end
  return not self.over
end

-- How many letters of the words are written by now
function S:written() return math.ceil((self.text.all - self.text.left) / U.read.letter) end

-- What the one who speaks covers of the screen when the picture is drawn from cx, cy on: { x, y, w, h }
function S:speaker(cx, cy)
  local o = self.field.slots[self.text.slot]
  if not (o and o.mon) then
    for _, p in pairs(self.field.slots) do
      if p.mon then o = p end
    end
  end
  if not o then return { 120, 100, 16, 32 } end
  local id = App.content.species[self.deed.m.id].walker
  local sp = id and App.content.fieldSprite and App.content.fieldSprite(id)
  local f = sp and Sprites.at(sp, o.dir, 0)
  local w, h = f and f.bw or 16, f and f.bh or 32
  return { math.floor(o.x) - cx - math.floor(w / 2), math.floor(o.y) - cy - h, w, h }
end

function S:place(slot, o)
  self.routes[slot], self.moves[slot] = nil, nil
  self.field.slots[slot] = o
      and { x = o.x, y = o.y, dir = o.dir or 7, id = o.sprite, mon = o.mon, depth = o.depth or 0 }
    or nil
end

function S:remove(slot) self:place(slot, nil) end
function S:image(slot, n)
  local o = self.field.slots[slot]
  if o then o.image = n end
end

function S:glow(slot, by)
  local o = self.field.slots[slot]
  if o then o.glow = by and { by = by, at = 0 } or nil end
end

-- Where the view looks: at the goods, or where the script wants it
function S:look()
  if not self.field.look then return self.spot[1], self.spot[2] end
  return self.field:middle()
end

function S:center(slot)
  if slot ~= 0 then Events.center(self, slot) end
end

local function figure(self, o)
  local content = App.content
  local id = o.id or o.mon and content.species[self.deed.m.id].walker
  return id and content.fieldSprite and content.fieldSprite(id) or nil
end

local function sprite(self, o, x, y, model)
  local sp = figure(self, o)
  if model and sp and o.mon and o.dir < 16 then
    local who = o.model or {}
    o.model = who
    who.number, who.sprite, who.glow = App.content.species[self.deed.m.id].walker, sp, o.glow
    who.dir, who.walking = o.dir % 8, o.walking and not o.fixed or o.dir >= 8
    if model(who, x, y, self.ticks_ / 60) then return end
  end
  G.lifted(o.glow)
  if sp then
    G.fieldSprite(sp, o.dir + (o.walking and not o.fixed and o.dir < 8 and 8 or 0), self.ticks_, x, y, nil, o.image)
  elseif o.mon then
    G.digimon(App.content, self.deed.m.id, x, y, 30)
  end
  if o.glow then G.lifted() end
end

-- Draws the picture from cx, cy on, and what is on the screen itself in the middle of a window of w x h
-- fine: see Picture.draw
function S:draw(cx, cy, w, h, fine)
  local list, bubbles = {}, App.content.emotes
  for _, o in pairs(self.field.slots) do
    if not o.hidden then
      list[#list + 1] = {
        at = { math.floor(o.x), math.floor(o.y) },
        depth = o.depth,
        o = o,
        draw = function(x, y, model) sprite(self, o, x, y, model) end,
      }
    end
  end
  Picture.draw(self.map, list, cx, cy, self.ticks_, nil, function(s, x, y)
    local e = self.emotes[s.o]
    local anim = e and bubbles and bubbles.anims[e.n]
    if not anim then return end
    local sp = figure(self, s.o)
    local across, up = Sprites.corner(sp, sp and Sprites.at(sp, s.o.dir % 8, 0))
    G.fieldSprite(bubbles, e.n, math.min(e.ticks, anim.length - 1), x + across, y + up)
  end, w, h, fine)
  for _, p in ipairs(self.effects) do
    G.fieldSprite(
      p.sprite,
      p.anim,
      self.effectTick(p),
      math.floor(p.x) + math.floor(w / 2) - 128,
      math.floor(p.y) + h - 192
    )
  end
end

return S
