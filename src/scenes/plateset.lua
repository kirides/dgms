-- A DigiPlate is put into an evolution tree, in the DigiLab of Digimon Story: Lost Evolution (0x02106F00 to 0x02108760).
-- The stylus takes it out of a box and carries it to its place; it is only found out there whether that is the right one.
-- Then what has a way to other Digimon now begins to shine. Numbers: data/games/lostevo/digilab.lua.
--   With keys or a controller, where the original has nothing: "yes" takes the plate, the view goes from place to place
--   under it, "yes" lets it go, "no" puts it back.
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local App = require("src.app")
local Sound = require("src.sound")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local Tree = require("src.ui.treeview")
local Ground = require("src.ui.treeground")

local S = Page.kind()
local MIDDLE, HALF = Two.W / 2, Two.H / 2
local NEAR = 24 -- px: only then a plate falls onto a place
local ABOVE = 8 -- it drops from so high
local WAITS = 30
local FLASH, CYCLE, BY = 16, 8, 10 -- what shines first gets white twice, 10 of 31 brighter in each step
local COLOUR = 4 -- steps for each of its 16 colours after that
local LEAST = 2 -- the ground only follows a stylus that moved further
local BOTH, SECOND = 4, 5 -- movements of the picture: the plate alone, its first half (and then its second)

-- id: the DigiPlate; done(): it is set
function S.new(tree, id, done)
  local content = App.content
  local self = Page.begin(S, {
    tree = tree,
    id = id,
    done = done,
    law = require(content.game.special),
    ground = Ground.new(tree),
    state = "waits",
    box = "shut",
  })
  local species = self.law.owner(content, id)
  self.species = species
  self.sprite = species and content.species[species].medal or content.items[id].medal
  local parts = species and content.plates[species] or { id }
  self.half = parts[2] and (parts[1] == id and 1 or 2) or nil
  self.anim = self.half and SECOND + self.half - 1 or BOTH
  self.grip = content.treepage.grip(self.sprite, self.half)
  for _, p in ipairs(tree.places) do
    if p.id == (p.kind == 0 and species or p.kind ~= 0 and id) then self.place = p end
  end
  self.boxX = self.look.set.box.shut
  self:stow(true)
  return self
end

function S:enter()
  Page.enter(self)
  Sound.music(App.content.treepage.cfg.tune)
end

-- The plate goes to x, y of the lower screen
function S:send(x, y)
  self.toX, self.toY = x, y
end
-- ... to its place in the box
function S:stow(now)
  local p = self.look.set.plates
  self:send(p[self.box] - self.grip.x, p.y - self.grip.y)
  if now then
    self.x, self.y = self.toX, self.toY
  end
end

function S:still() return self.x == self.toX and self.y == self.toY end
function S:boxStill() return self.boxX == self.look.set.box[self.box] end

function S:turnBox(way)
  self.box = way
  self:sound("slide")
  self:stow()
end

-- What happens, in the order of the original --------------------------------------------------------------------------

function S:start()
  self:sound("begin")
  self:turnBox("open")
  self.state = "opens"
end

function S:leave()
  self:sound("no")
  self:darken(0, function() Scenes.pop() end)
end

function S:take(keys)
  self:sound("take")
  self.box, self.state, self.keys = "shut", "held", keys
end

-- Lets it go: does it fall onto its place?
function S:drop()
  local column, row
  if self.keys then
    column, row = self.ground.column, self.ground.row
  else
    local x, y = self.ground:ground(self.x + self.grip.x, self.y + self.grip.y)
    column, row = Ground.nearest(x, y, NEAR)
  end
  if self.place and column == self.place.x and row == self.place.y then
    self.ground:choose(column, row)
    self:send(MIDDLE, HALF - ABOVE)
    self.state = "glides"
  else
    self:putBack()
  end
end

function S:putBack()
  self:sound("wrong")
  self:stow()
  self.state = "returns"
end

-- What shines now and did not before
function S:kindle()
  local state, content = App.state, App.content
  local lines, bright = Tree.lines(state, content, self.tree)
  local fresh, found = { lines = {}, places = {}, t = 0 }, false
  local had = {}
  for _, l in ipairs(lines) do
    had[l[1]] = l[2]
  end
  local now, shines = Tree.lines(state, content, self.tree, self.id)
  for _, l in ipairs(now) do
    if l[2] and not had[l[1]] then
      fresh.lines[l[1]], found = true, true
    end
  end
  for p in pairs(shines) do
    fresh.places[p] = not bright[p]
  end
  if not found then return end
  function fresh.part(n, rect) return self:part(n, rect) end
  self.fresh = fresh
  return true
end

-- Colours of what begins to shine, so many steps after that
function S:tones(n, t)
  local lit, dark = App.content.treepage.tones(n)
  if t >= FLASH then
    local left = 16 - math.floor((t - FLASH) / COLOUR) -- so many of the 16 are still dark
    for i = left, 15 do
      dark[i] = lit[i]
    end
    return dark
  end
  local k = t % CYCLE
  for i = 1, 15 do
    for c = 1, 3 do
      local v = dark[i][c]
      dark[i][c] = k < CYCLE / 2 and math.min(31, v + BY * (k + 1)) or math.max(v, 31 - BY * (k - CYCLE / 2 + 1))
    end
  end
  return dark
end

-- A part of picture n in these colours; those of one step are kept
function S:part(n, rect)
  local f = self.fresh
  local t = f.t < FLASH and f.t % CYCLE or FLASH + math.floor((f.t - FLASH) / COLOUR) * COLOUR
  if f.step ~= t then
    f.step, f.made, f.inks = t, {}, {}
  end
  f.inks[n] = f.inks[n] or self:tones(n, t)
  f.made[rect] = f.made[rect] or App.content.treepage.part(n, rect, f.inks[n])
  return f.made[rect]
end

local NEXT = {}
function NEXT.opens(self)
  if self:boxStill() and self:still() then self.state = "free" end
end
function NEXT.returns(self)
  if self:still() then self.state = "free" end
end
function NEXT.glides(self)
  if self.ground:still() and self:still() then self:wait(WAITS, "drops") end
end
function NEXT.drops(self)
  self:sound("lands")
  self:send(MIDDLE, HALF)
  self.state = "falls"
end
function NEXT.falls(self)
  if not self:still() then return end
  self.sits = true
  self:wait(WAITS, "shines")
end
function NEXT.shines(self)
  self.lit = true
  if not self:kindle() then
    self.state = "counts"
    return
  end
  self:sound("shines")
  self.state = "flashes"
end
function NEXT.flashes(self)
  local f = self.fresh
  f.t = f.t + 1
  if f.t == FLASH then self:sound("runs") end
  if f.t < FLASH + 16 * COLOUR then return end
  Sound.stop(self.look.sounds.runs)
  self.fresh, self.state = nil, "counts"
end
function NEXT.counts(self)
  local own, all = Tree.plates(App.state, App.content, self.place, self.id)
  if own < all then return self:wait(WAITS, "tells") end
  self:sound("complete")
  self.burst, self.state = 0, "bursts"
end
function NEXT.bursts(self)
  self.burst = self.burst + 1
  if self.burst < Two.length(self.look.set.burst, 0) then return end
  self.burst = nil
  self:wait(WAITS, "tells")
end
function NEXT.tells(self)
  local look = self.look.set.done
  local own, all = Tree.plates(App.state, App.content, self.place, self.id)
  local species = self.species and own == all and self.species
  local kind = species and look.species or look.thing
  local name = species and App.content.species[species].name or App.content.items[self.id].name
  self.note = { kind = kind, species = species, text = Page.text("lab", kind.text, name), t = 0 }
  Sound.fade(look.quiet)
  Sound.effect(kind.sound)
  self.state = "told"
end
function NEXT.told(self)
  local n = self.note
  n.t = n.t + 1
  if not n.over and Sound.left(n.kind.sound) <= 0 then
    n.over = n.t
    Sound.fade(1)
  end
end

function S:wait(steps, state)
  self.state, self.left, self.follows = "pause", steps, state
end
function NEXT.pause(self)
  self.left = self.left - 1
  if self.left <= 0 then self.state = self.follows end
end

function S:finish()
  self:sound("yes")
  self.note, self.state = nil, "over"
  self.law.set(App.state, App.content, self.id)
  self.done()
  self:darken(0, function() Scenes.pop() end)
end

function S:move()
  self:stylus()
  local next = NEXT[self.state]
  if next then next(self) end
  self.ground:move()
  local box = self.look.set.box
  self.boxX = Ground.nearer(self.boxX, box[self.box])
  if self.state == "held" and self.keys then self:send(MIDDLE - self.grip.x, HALF - ABOVE - self.grip.y) end
  if self.state ~= "held" or self.keys then
    self.x, self.y = Ground.nearer(self.x, self.toX), Ground.nearer(self.y, self.toY)
  end
end

-- The stylus ----------------------------------------------------------------------------------------------------------

local function inside(r, x, y, bx, by)
  return x >= bx + r.x and y >= by + r.y and (not r.w or x < bx + r.x + r.w and y < by + r.y + r.h)
end

function S:down(x, y)
  local look = self.look
  local set = look.set
  if self.state == "waits" then
    self.skip = true
    return self:start()
  elseif self.state == "told" then
    self.skip = true
    return self.note.over and self:finish()
  elseif self.state ~= "free" then
    self.skip = true
    return
  end
  self.skip = false
  local gx, gy = self.x + self.grip.x, self.y + self.grip.y
  if (x - gx) ^ 2 + (y - gy) ^ 2 <= self.grip.r ^ 2 then
    self:take()
  elseif Page.on(look.back, x, y) then
    self.skip = true
    self:leave()
  elseif inside(set.handle, x, y, self.boxX, set.box.y) then
    self.skip = true
    self:turnBox(self.box == "open" and "shut" or "open")
  elseif inside(set.inside, x, y, self.boxX, set.box.y) then
    self.skip = true
  else
    self.fromX, self.fromY = x, y
  end
end

function S:held(x, y)
  if self.state == "held" and not self.keys then
    self.x, self.y = x - self.grip.x, y - self.grip.y
  elseif self.state == "free" and not self.skip and self.fromX then
    local dx, dy = self.fromX - x, self.fromY - y
    dx, dy = math.abs(dx) > LEAST and dx or 0, math.abs(dy) > LEAST and dy or 0
    if dx ~= 0 or dy ~= 0 then
      self.ground:drag(dx, dy)
      self.fromX, self.fromY = x, y
    end
  end
end

function S:up(x, y)
  if self.state == "held" and not self.keys then
    self:drop()
  elseif self.state == "free" and not self.skip and self.fromX then
    if self.ground:lift(x, y) then self:sound("place") end
  end
  self.fromX, self.skip = nil, nil
end

-- What it does in this step. A tap that began and ended between two steps is known from pointer() only
function S:stylus()
  local px, py, held = Input.stylus()
  if self.busy then
    self.presses, self.tapped = held, nil
    return
  end
  local _, lower = Two.place()
  local x, y
  if px then
    x, y = Two.at(lower, px, py)
    x, y = math.floor(x), math.floor(y)
  end
  if px and held then
    self.tapped, self.seen = nil, self.t
    if not self.presses then
      if not Two.holds(x, y) then return end
      self.presses = true
      self:down(x, y)
    end
    self.lastX, self.lastY = x, y
    self:held(x, y)
  elseif self.presses then
    self.presses = false
    if self.lastX then self:up(self.lastX, self.lastY) end
  elseif self.tapped then
    local tap = self.tapped
    self.tapped = nil
    self:down(tap[1], tap[2])
    self:up(tap[1], tap[2])
  end
end

local LATE = 3
function S:pointer(px, py)
  if self.busy or self.presses or self.seen and self.t - self.seen <= LATE then return end
  local _, lower = Two.place()
  local x, y = Two.at(lower, px, py)
  if Two.holds(x, y) then self.tapped = { math.floor(x), math.floor(y) } end
end
function S:dragged() end

local STEP = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function S:act(a)
  local d, held = STEP[a], self.state == "held" and self.keys
  if self.state == "told" then
    if self.note.over and (a == "primary" or a == "secondary") then self:finish() end
  elseif self.state == "waits" then
    if a == "primary" then self:start() end
  elseif d and (self.state == "free" or held) then
    if self.ground:step(d[1], d[2]) then self:sound("place") end
  elseif held then
    if a == "primary" then
      self:drop()
    elseif a == "secondary" then
      self:putBack()
    end
  elseif self.state == "free" then
    if a == "primary" then
      self:take(true)
    elseif a == "secondary" then
      self:leave()
    end
  end
end

-- Drawing -------------------------------------------------------------------------------------------------------------

-- The tree, and the plate as soon as it sits there
function S:drawTree(upper) self.ground:draw(upper, { also = self.sits and self.id, lit = self.lit, fresh = self.fresh }) end

function S:drawPlate(down)
  if self.sits then return end
  local colours = App.content.species[self.tree.sign].medal
  local sprite = App.content.menuSprite(self.sprite, colours) or self.sprite
  Two.sprite(sprite, self.anim, self.t, math.floor(self.x), math.floor(self.y) + down)
end

function S:upper()
  local look, inks = self.look.set, Page.inks
  self:drawTree(true)
  Two.sheet(look.band.sheet, look.band.x, look.band.y, look.band.part)
  local content, t, p = App.content, look.tree, look.plate
  Two.sprite(self.look.list.icon.sprite, content.species[self.tree.sign].race, 0, t.icon[1], t.icon[2])
  Two.text(0, self.tree.title, { x = t.x, y = t.y, w = 256 - t.x, ink = inks.plain })
  Two.text(0, content.items[self.id].name, { x = 0, y = p.y, w = p.right, align = "right", ink = inks.plain })
  self:drawPlate(Two.H)
end

function S:drawNote()
  local n, look = self.note, self.look.set.done
  Two.sheet(look.sheet, 0, look.top, n.kind.part)
  Two.text(0, n.text, { x = look.x, y = look.y, w = 240, ink = Page.inks.answer })
  if n.species then
    local s = look.stands
    Two.sprite(App.content.species[n.species].walker, s.anim, n.t, s.x, s.y)
  end
  if n.over then Two.sprite(look.arrow.sprite, 0, n.t - n.over, look.arrow.x, n.kind.arrow) end
end

function S:lower()
  local look = self.look.set
  self:drawTree(false)
  local box, x = look.box, math.floor(self.boxX)
  local free = self.state == "free" or self.state == "opens" or self.state == "waits"
  Two.sprite(box.sprite, box.all, self.t, x, box.y)
  Two.sprite(box.sprite, free and box.free or box.held, self.t, x, box.y)
  if self.state == "free" then self:put(self.look.back) end
  self:drawPlate(0)
  if self.state == "waits" then self:put(look.touch) end
  if self.burst then Two.sprite(look.burst, 0, self.burst, MIDDLE, HALF, true) end
  if self.note then self:drawNote() end
end

return S
