-- Repairing a Bug Plate, by hand or by Lopmon, on both screens of Digimon Story: Lost Evolution: from the closed doors to
-- the Tamer Rating, in its pictures, words and times, 60 steps a second (measured in melonDS, 2026-12-27). The rules are in
-- src/restore.lua, the picture of the plate in src/restorepicture.lua, all numbers in data/games/lostevo/restore.lua. A
-- finger or the mouse is the stylus; with a controller or keys a cross moves over the plate, and the button for "yes"
-- presses.
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local Sound = require("src.sound")
local App = require("src.app")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Items = require("src.items")
local Rules = require("src.restore")
local Picture = require("src.ui.platepicture")
local Lang = require("src.lang")
local Two = require("src.ui.twoscreens")
local G = require("src.gfx")

local S = {}
S.__index = S
local MIDDLE, HALF = 128, 96 -- of a screen
local TOUCH = 124 -- "Touch the screen to start!" stands a little further to the left
local FIELD_Y, ASIDE = 16, 32 -- where the field begins; further to the right while the tools are on the left
local MOST = 6 -- steps in one picture: a slow device gets more time instead of jumps
local SLOW, QUICK, SPEEDUP = 42, 150, 0.45 -- px a second of the cross, at first and after so many seconds
local HURRY = 10 -- seconds: from there on each one is heard
local STEPS = { 2 / 3, 1 / 3 } -- shares of the time: above them clock and viruses are blue, then yellow, then red
local OPENS = 60 -- steps until the eye of a virus is open
local HEARTS = { { 0.6, 0 }, { 0.3, 1 }, { 0.1, 2 }, { 0, 4 } } -- above this share of its strength the heart has this movement
local BROKEN = 5
local TALK = 120 -- steps that a sentence stays while one plays
local SENTENCE = 53 -- the first one of the list of looks has the next number
-- The panel with the tools: where it stands, its arrow, the buttons (24 x 28 px) and the way it comes in from
local PANELS = {
  right = { anim = 0, x = 216, arrow = { 15, 223, 151 }, tools = 223, from = 30 },
  left = { anim = 1, x = 8, arrow = { 17, 18, 151 }, tools = 14, from = -30 },
}
local ROWS, BUTTON_W, BUTTON_H, TURNS = { 35, 75, 115 }, 24, 28, 16
local SHUT, OPEN, ACROSS = 129, -7, 255 -- the left edge of the doors; the right one is at ACROSS - x
local EXPLOSIONS = -- x, y, movement
  {
    { 128, 96, 0 },
    { 108, 110, 1 },
    { 151, 126, 1 },
    { 128, 118, 0 },
    { 118, 66, 1 },
    { 151, 126, 1 },
    { 128, 118, 0 },
  }
local EXPLODES = { 0, 11, 22, 32, 43, 54, 65 } -- steps
local VERDICTS = { { 100, 82 }, { 90, 83 }, { 80, 84 }, { 70, 85 }, { 50, 86 }, { 0, 87 } }
local DENSE = 48 -- steps until the green band behind what is said has its full strength; with Lopmon it has it at once
local MISSED = { "crystals", "holes", "putty", "dust" }
local COMMENT = { font = 4, x = 80, y = 144, across = 176, ink = { { 1, 1, 1 } } }

-- What comes from the right ends slowly: how far it still is after t steps
local COMING = 30
local function coming(t) return math.floor(math.max(0, COMING + 1 - math.max(0, t)) ^ 2 / 4) end

local function shuffled(n)
  local list = {}
  for i = 1, n do
    local k = love.math.random(i)
    list[i] = list[k]
    list[k] = i
  end
  return list
end

-- id: the Bug Plate, which has been taken out of the bag; auto: Lopmon does it; done(outcome, percent), see
-- src/leworld.lua
function S.new(id, auto, done)
  local content = App.content
  local data = content.restoration
  local tools, from = Rules.best(data.tools, function(k) return Items.count(App.state, k) > 0 end)
  local self = setmetatable({
    id = id,
    done = done,
    data = data,
    look = data.look,
    from = from,
    auto = auto,
    plans = {},
    bits = {},
    strokes = {},
    signs = {},
    frame = 0,
    glow = 0, -- steps of what glows in the holes
    rest = 0,
    door = SHUT,
    dark = 1,
    side = "right",
    x = Picture.W / 2,
    y = Picture.H / 2,
  }, S)
  self.law = require(content.game.special)
  self.game = Rules.new(data.plates[id], data, tools, { times = data.times, random = love.math.random })
  self.order = shuffled(#self.look.virus / 2)
  self.picture = Picture.new(self.game, data)
  self:fade(0, 30)
  if auto then
    self:lopmon()
  else
    self:begin()
  end
  return self
end

function S:enter()
  Input.padVisible = false
  self.before = Sound.playing()
end
function S:quiet() return true end

function S:paint() self.picture:paint() end

-- What happens when ---------------------------------------------------------------------------------------------------

-- list: { step from now on, name of a function of S, what it gets }, ... in their order
function S:plan(list) self.plans[#self.plans + 1] = { t = 0, i = 1, list = list } end

function S:follow()
  local plans = self.plans
  for k = 1, #plans do -- those that are added meanwhile begin in the next step
    local p = plans[k]
    while p.list[p.i] and p.list[p.i][1] <= p.t do
      local e = p.list[p.i]
      p.i = p.i + 1
      self[e[2]](self, unpack(e, 3))
    end
    p.t = p.t + 1
  end
  for k = #plans, 1, -1 do
    if not plans[k].list[plans[k].i] then table.remove(plans, k) end
  end
end

function S:sound(name) Sound.effect(self.look.sounds[name]) end
function S:call(f) f() end
function S:set(key, value) self[key] = value end

-- Terriermon says sentence i, for so many steps or until something else is said
function S:say(i, steps)
  self.talk = { i = i, left = steps, text = self.data.text("says", i, self:owner()) }
  self.trembles, self.words = nil, 0
  self:sound("says")
end
function S:hush() self.talk = nil end
-- The same while one plays: what does not matter more does not interrupt, nor stay longer when said again (0x0225C4D8)
function S:remark(i)
  local function rank(n)
    for k, v in ipairs(self.look.order) do
      if v == n then return k end
    end
    return #self.look.order + 1
  end
  if self.talk and (self.talk.i == i or rank(self.talk.i) <= rank(i)) then return end
  self:say(i, TALK)
end

function S:owner()
  local plate = App.content.items[self.id].plate
  local species = self.law.owner(App.content, plate)
  return species and App.content.species[species].name or App.content.items[self.id].name
end

-- A sign in the middle of the lower screen: its movement begins; comes: from the right
function S:sign(name, comes) self.signs[name] = { sprite = self.look.sprites[name], anim = 0, t = 0, comes = comes } end
function S:turn(name, anim, leaves)
  local s = self.signs[name]
  if s then
    s.anim, s.t, s.leaves = anim, 0, leaves
  end
end
function S:unsign(name) self.signs[name] = nil end

function S:fade(to, steps) self.fading = { from = self.dark, to = to, t = 0, n = steps } end

local DARKEST, STILL = 38, 10 -- the holes are darkest so many steps after the doors begin to open; still before one works
function S:open()
  self.glow = -DARKEST
  self:sound("doors")
  self.moving = { t = -1, list = self.look.moves.opening, last = "open", i = 0 }
end
function S:close()
  self:sound("doors")
  self.shut = true -- the heart is not heard behind them
  self:beat()
  self.moving = { t = -1, list = self.look.moves.closing, last = "closed", i = 0 }
end
function S:moveDoors()
  local d = self.moving
  if not d then return end
  d.t = d.t + 1
  if d.t == d.list.heard then self:sound(d.last) end
  while d.list[d.i + 1] and d.list[d.i + 1][1] <= d.t do
    d.i = d.i + 1
    self.door = d.list[d.i][2]
  end
  if d.i == #d.list then
    self.moving = nil
    if d.last == "open" then self.shut = nil end
  end
end

-- The panel with the tools goes out and comes in again on the other side; `side` alone: it comes in
function S:swap()
  if self.panel ~= "in" then return end
  self:sound("out")
  self.panel, self.panelT = "out", 0
end
function S:showPanel()
  self.panel, self.panelT = "into", 0
end
function S:movePanel()
  if self.panel == "in" or not self.panel then return end
  self.panelT = self.panelT + 1
  if self.panel == "out" and self.panelT > TURNS then
    self.side = self.side == "right" and "left" or "right"
    self:sound("into")
    self.panel, self.panelT = "into", 1
  elseif self.panel == "into" and self.panelT >= TURNS - 1 then
    self.panel = "in"
  end
end
-- How far it is from its place
function S:panelOff()
  if not self.panel then return nil end
  local from = PANELS[self.side].from
  if self.panel == "out" then return from * math.min(1, self.panelT / (TURNS - 1)) end
  if self.panel == "into" then return from * (1 - self.panelT / (TURNS - 1)) end
  return 0
end

-- Before one plays ----------------------------------------------------------------------------------------------------

local LIGHTS_ON = 30

-- "Touch the screen to start!"
function S:invite()
  self:sound("sign")
  self:sign("touch", true)
  self.waits = true
end

function S:begin()
  if #self.game.crystals == 0 then self:say(68) end
  self:plan({ { LIGHTS_ON, "invite" } })
end

function S:touched()
  self.waits = false
  self:turn("touch", 1, true)
  local crystals = #self.game.crystals > 0
  local list = {
    { 0, "sound", "ok" },
    { 0, "sound", "sign" },
    { 35, "unsign", "touch" },
  }
  if self.game.phase == 2 and crystals then -- the second time
    for _, e in ipairs({
      { 36, "open" },
      { 71, "sound", "sign" },
      { 71, "sign", "start" },
      { 111, "sound", "gone" },
      { 111, "turn", "start", 2 },
      { 158 - STILL, "set", "still", true },
      { 151, "unsign", "start" },
      { 151, "hush" },
      { 151, "set", "runs", true },
      { 158, "sound", "tool" },
      { 158, "set", "still", nil },
      { 158, "set", "works", true },
    }) do
      list[#list + 1] = e
    end
    return self:plan(list)
  end
  local d = crystals and 64 or 0 -- with crystals there is more to say
  if crystals then list[#list + 1] = { 39, "say", 54 } end
  for _, e in ipairs({
    { 37 + (crystals and 63 or 0), "open" },
    { 72 + d, "music", "play" },
    { 73 + d, "sound", "sign" },
    { 73 + d, "sign", "start" },
    { 113 + d, "sound", "gone" },
    { 113 + d, "turn", "start", 2 },
    { 153 + d, "unsign", "start" },
    { 153 + d, "hush" },
    { 155 + d, "showPanel" },
    { 184 + d - STILL, "set", "still", true },
    { 182 + d, "set", "runs", true },
    { 184 + d, "sound", "tool" },
    { 184 + d, "set", "still", nil },
    { 184 + d, "set", "works", true },
  }) do
    if crystals and e[1] == 72 + d then list[#list + 1] = { 135, "say", 55 } end
    list[#list + 1] = e
  end
  self:plan(list)
end

function S:music(name) Sound.music(self.look.tunes[name]) end

-- While one plays -----------------------------------------------------------------------------------------------------

function S:shift() return self.side == "left" and self.panel ~= "out" and ASIDE or 0 end

local function onField(x, y) return x >= 0 and y >= 0 and x < Picture.W and y < Picture.H end
function S:toField(x, y)
  local _, lower = Two.place()
  local lx, ly = Two.at(lower, x, y)
  return lx - self:shift(), ly - FIELD_Y, lx, ly
end

-- What lies at a place of the lower screen: the kind of a tool, "arrow", or nil
function S:button(lx, ly)
  if self.panel ~= "in" then return nil end
  local p = PANELS[self.side]
  for i, kind in ipairs(self.game:kinds()) do
    if lx >= p.tools and lx < p.tools + BUTTON_W and ly >= ROWS[i] and ly < ROWS[i] + BUTTON_H then return kind end
  end
  if lx >= p.arrow[2] - 2 and lx < p.arrow[2] + 18 and ly >= p.arrow[3] - 2 and ly < p.arrow[3] + 18 then
    return "arrow"
  end
  -- between them nothing is worked at, either
  return lx >= p.x and lx < p.x + ASIDE and "panel" or nil
end

-- The place of the tool in px of the field and whether it presses
function S:stylus(dt)
  local mx, my = Input.move()
  local px, py, held, fromX, fromY = Input.stylus()
  if px then
    local x, y, lx, ly = self:toField(px, py)
    -- the mouse counts when it moves or presses, so that it does not hold the cross of the keys
    if held or px ~= self.mouseX or py ~= self.mouseY then self.pointing = true end
    self.mouseX, self.mouseY = px, py
    if self.pointing then
      if fromX then -- a finger that came down on a button does not work on the plate
        local fx, fy, flx, fly = self:toField(fromX, fromY)
        held = held and onField(fx, fy) and not self:button(flx, fly)
      end
      if mx == 0 and my == 0 and not Input.isDown("primary") then
        if not onField(x, y) or self:button(lx, ly) then return nil, nil, false end
        self.x, self.y = x, y
        return x, y, held
      end
    end
  elseif Input.device == "touch" then
    return nil, nil, false
  end
  self.pointing = false
  if mx ~= 0 or my ~= 0 then
    self.moved = math.min(1, (self.moved or 0) + dt / SPEEDUP)
    local v = (SLOW + (QUICK - SLOW) * self.moved) * dt
    self.x = Layout.clamp(self.x + mx * v, 0, Picture.W - 1)
    self.y = Layout.clamp(self.y + my * v, 0, Picture.H - 1)
  else
    self.moved = 0
  end
  return self.x, self.y, Input.isDown("primary")
end

-- What flies off: n = how many, 0 to that; least; sprite in game.restoration.look.sprites, "bits" by the kind of the
-- plate, "putty" by the putty in use; from = px beside the place of the cell; wide: so far around that it begins; high:
-- how high it bounces, times: how often at most (0x02254F7C and 0x02254FF0)
local FLIES = {
  crystal = { n = 1, least = 0, sprite = "bits", from = { 5, 4 }, wide = 8, high = 6, times = 4 },
  burnt = { n = 2, least = 1, sprite = "bits", from = { -5, -5 }, wide = 11, high = 6, times = 4, looks = 2 },
  scorched = { n = 2, least = 1, sprite = "dust", from = { -5, -5 }, wide = 11, high = 6, times = 4, looks = 2 },
  plate = { n = 2, least = 1, sprite = "dust", from = { 5, 4 }, wide = 8, high = 6, times = 4 },
  putty = { n = 1, least = 0, sprite = "putty", from = { 5, 4 }, wide = 8, high = 1, times = 4 },
  dust = { n = 1, least = 0, sprite = "dust", from = { 5, 4 }, wide = 8, high = 1, times = 4 },
  foam = { n = 3, least = 1, sprite = "foam", from = { 5, 4 }, wide = 8, high = 6, times = 1 },
}
local BITS, FLIGHT = 48, 16 -- at most so many at once, then the oldest goes; steps from one bounce to the next
function S:splinters(what, x, y)
  local o, random, look = FLIES[what], love.math.random, self.look
  local sprite = look.sprites[o.sprite]
  if o.sprite == "bits" then sprite = look.bits[self.game.plate.class] or look.bits[0] end
  if o.sprite == "putty" then sprite = look.putty[self.game.tools[3].picture] end
  local px, py = Rules.place(x, y)
  for _ = 1, random(o.least, o.n) do
    local dx, dy = 2 * random(-o.wide, o.wide - 1), random(-o.wide, o.wide - 1)
    self.bit = (self.bit or 0) % BITS + 1
    self.bits[self.bit] = {
      sprite = sprite,
      anim = random(0, (o.looks or 4) - 1),
      x = px + o.from[1] + dx,
      y = py + o.from[2] + dy,
      dx = dx,
      dy = dy,
      high = o.high,
      left = random(1, o.times),
      hidden = random(0, 7),
      i = 0,
      t = 0,
    }
  end
end

-- One step of its way: in an arc from bounce to bounce, each lower than the one before (0x0225537C)
local function fly(b)
  b.t = b.t + 1
  if b.hidden then
    b.hidden = b.hidden - 1
    if b.hidden < 1 then b.hidden = nil end
    return true
  end
  b.i = b.i + 1
  if b.i >= FLIGHT then
    b.x, b.y, b.i, b.left = b.x + 2 * b.dx, b.y + 2 * b.dy, 0, b.left - 1
  end
  return b.left > 0
end
local function flown(b)
  local s = b.i / FLIGHT
  local up = 2 * s * (1 - s) * b.left * b.high * math.abs(b.dy)
  return math.floor(b.x + 2 * b.dx * s), math.floor(b.y + 2 * b.dy * s - up)
end

-- Sounds that go on as long as one works: one of them at a time, and it does not begin anew (0x02255660)
function S:goesOn(list, n)
  if Sound.heard(n) then return end
  for _, k in ipairs(list) do
    if k ~= n then Sound.stop(k) end
  end
  Sound.effect(n)
  self.noise = list
end
function S:silence()
  for _, k in ipairs(self.noise or {}) do
    Sound.stop(k)
  end
  self.noise = nil
end

-- The heart is heard when it gets weaker, and the last tenth all the time (0x0225C68C), but
-- not behind closed doors
local WEAK = { 60, 30, 10, 0 } -- percent of its strength
function S:beat()
  local percent, level = math.floor(100 * self.game.hp / self.game.most), 0
  for i, least in ipairs(WEAK) do
    if percent <= least then level = i end
  end
  local e = self.look.effects.heart
  if level > (self.weak or 0) and level < 3 then Sound.effect(e[level]) end
  if level == 3 and not self.shut then
    if not Sound.heard(e[3]) then Sound.effect(e[3]) end
  elseif self.beats then
    Sound.stop(e[3])
  end
  self.beats = level == 3 and not self.shut
  self.weak = level
end

-- A plate that is hurt shakes from side to side, less and less (0x02254E04, 0x022554F8), and so do the words
local QUAKE, EACH, TREMBLES = 8, 3, 20
function S:tremble()
  local q = self.quake
  if q then
    q.wait = q.wait - 1
    if q.wait < 1 then
      q.wide, q.wait = q.wide - 1, EACH
    end
    q.x = q.wide > 0 and love.math.random(0, q.wide - 1) - math.floor(q.wide / 2) or 0
    if q.wide < 1 then self.quake = nil end
  end
  if self.trembles then
    self.trembles = self.trembles - 1
    self.words = self.trembles > 0 and 2 - love.math.random(0, 7) or 0
    if self.trembles < 1 then self.trembles = nil end
  end
end

-- What was heard in one step of the rules: effects, pictures of the blows, and what Terriermon has to say
local HOLES = { 70, 71 }
function S:react(x, y, held)
  local g, heard, look = self.game, self.game.heard, self.look
  local e = look.effects
  if not held then self:silence() end
  local tool = (heard.hammer and "hammer") or (heard.pick and "pick") or "laser"
  local what
  for _, k in ipairs({ "plate", "crystals", "nothing" }) do
    if not what and heard[tool .. "." .. k] then what = k end
  end
  if heard.hurt then
    Sound.effect(e.hurt)
  elseif what and tool == "laser" then
    self:goesOn(e.laser, e.laser[what == "nothing" and 1 or what == "crystals" and 2 or 3])
  elseif what then
    Sound.effect(e[tool][what])
  end
  if heard.crystal then Sound.effect(e.crystal) end
  if heard.putty then
    Sound.effect(e.putty)
  elseif heard.smooth then
    Sound.effect(e.smooth)
  elseif heard.file then
    Sound.effect(e.file)
  elseif heard.beside and g.kind == 4 then
    Sound.effect(e.beside)
  end
  for _, k in ipairs({ "wipe", "wipe.deep" }) do
    if heard[k] or heard[k .. ".nothing"] then self:goesOn(e[k], e[k][heard[k] and 1 or 2]) end
  end
  for _, d in ipairs(g.debris or {}) do
    self:splinters(unpack(d))
  end
  g.debris = nil
  -- each tool has one picture, which begins anew with each blow; those of pick and putty lie in their cell, and go as
  -- soon as the stylus does
  if not held and (g.kind == 1 or g.kind == 3) then self.strokes = {} end
  if x and (heard.hammer or heard.pick or g.kind == 3 and g.use.on == "first") then
    local cx, cy = Rules.cell(x, y)
    if cx and g.kind ~= 2 then
      x, y = Rules.place(cx, cy)
      x, y = x + (g.kind == 1 and 5 or 4), y + 4
    end
    self.strokes = { { kind = g.kind, x = x, y = y, t = 0 } }
  end
  if what == "crystals" and not heard.hurt then return self:hush() end
  local says = {}
  if heard.hammer or heard.pick then says[1] = 57 end
  if heard["laser.nothing"] then says[1] = 69 end
  if heard.beside then says[1] = 58 + g.kind end
  if what == "plate" then
    -- the original asks twice for the laser, and 70 goes before 71
    local i = HOLES[love.math.random(2)]
    if tool == "laser" then i = math.min(i, HOLES[love.math.random(2)]) end
    says[#says + 1] = i
  end
  if heard.hurt then
    self.quake, self.trembles = { wide = QUAKE, wait = 0, x = 0 }, TREMBLES
    says[#says + 1] = 72
  end
  if says[1] then self:remark(says[#says]) end -- the later ones matter more
end

function S:play(x, y, held)
  local g = self.game
  local second = g:seconds()
  if x and held and not self.pointing and (g.kind == 4 or g.kind == 5) then
    self.odd = not self.odd -- buttons cannot rub: the tool trembles in the hand
    x = x + (self.odd and 1.5 or -1.5)
  end
  g:step(x, y, held)
  self:react(x, y, held)
  local landed = self:covered(OPENS - 1)
  if landed ~= (self.landed or 0) then Sound.effect(self.look.effects.virus[1]) end
  self.landed = landed
  local now = g:seconds()
  if now < second then
    if now <= HURRY and now > 0 then Sound.effect(self.look.effects.hurry[1]) end
    local w = self.look.warnings[g.plate.seconds]
    if w and w[now / self.data.times] then self:remark(w[now / self.data.times]) end
  end
  if g.result then
    self.runs, self.works = false, false
    self:paint()
    if g.result == "phase" then
      self:cleared()
    else
      self:finish(g.result)
    end
  end
end

-- How many viruses there are by now, or were so many steps ago
function S:covered(before)
  local g = self.game
  local past = g.all - g.ticks - (before or 0)
  if self.vanished or not self.started or past < 0 then return 0 end
  return math.min(#self.order, math.floor(#self.order * past / g.all) + 1)
end

-- After it ------------------------------------------------------------------------------------------------------------

-- The crystals are gone: other tools, and the doors open once more
function S:cleared()
  self:silence()
  self:plan({
    { 0, "sound", "done" },
    { 122, "sound", "finish" },
    { 122, "sign", "finish" },
    { 162, "turn", "finish", 2 },
    { 201, "unsign", "finish" },
    { 203, "close" },
    { 221, "clean" },
    { 224, "say", 58 },
    { 284, "say", 68 },
    { 344, "say", 55 },
    { 405, "hush" },
    { 405, "invite" },
  })
end
function S:clean()
  self.game:clean()
  self:paint()
end

function S:finish(how)
  self:silence()
  local g = self.game
  self.percent = how == "broken" and 0 or g:percent()
  self.time = how == "broken" and 0 or g:rest(self.data.times)
  self.missed = g:missed()
  if how ~= "done" then self.panel = nil end
  if how == "broken" then return self:lost(6) end
  if how == "late" then
    self:plan({
      { 0, "sound", "late" },
      { 0, "sign", "late" },
      { 40, "sound", "sign" },
      { 40, "turn", "late", 2 },
      { 80, "unsign", "late" },
      { 80, "hush" },
    })
    if self.percent < 1 then return self:lost(87) end
    self:plan({
      { 87, "close" },
      { 109, "say", 67 },
      { 110, "sound", "sign" },
      { 110, "sign", "saved" },
      { 201, "turn", "saved", 2 },
      { 241, "unsign", "saved" },
      { 243, "set", "band", nil }, -- here it gets denser once more
      { 243, "say", 100 },
      { 277, "success" },
    })
    return
  end
  self:plan({
    { 0, "sound", "done" },
    { 0, "say", 64 },
    { 0, "sign", "whole" },
    { 62, "unsign", "whole" },
    { 120, "close" },
    { 173, "success" },
  })
end

-- Nothing is left of it. at: when the doors close
local BLOWS, SPEAKS, SIGNS, FADES = 22, 150, 221, 249 -- steps after that; the last one after the sign
function S:lost(at)
  local list = { { at, "close" } }
  for i = 1, #EXPLOSIONS do
    list[#list + 1] = { at + BLOWS + EXPLODES[i], "explode", i }
  end
  local sign = at + SIGNS
  for _, e in ipairs({
    { at + SPEAKS, "say", 66 },
    { sign - 66, "big", "failed", 64 },
    { sign, "sound", "failed" },
    { sign + 3, "sign", "failed" },
    { sign + FADES, "fade", 1, 60 },
    { sign + FADES + 60, "leave", "broken" },
  }) do
    list[#list + 1] = e
  end
  self:plan(list)
end
function S:explode(i)
  self.exploded = true
  self:sound("explosion")
  self.blasts = self.blasts or {}
  self.blasts[#self.blasts + 1] = { at = EXPLOSIONS[i], t = 0 }
end

-- One of the large pictures comes from below in n steps, slower and slower, and goes up again, faster and faster
function S:big(name, n) self.large = { image = self.look.large[name], t = 0, n = n } end
function S:lift()
  self.large.t, self.large.goes = 0, true
end

-- "Repairing Success!"
function S:success()
  local list = {
    { 0, "sound", "success" },
    { 6, "big", "success", 32 },
    { 38, "sign", "success" },
    { 207, "turn", "success", 1 },
    { 211, "lift" },
    { 268, "unsign", "success" },
    { 270, "say", 102 },
    { 271, "shine" },
    { 425, "shine" },
    { 520, "hush" },
    { 522, "set", "pale", 0 },
  }
  self:vanish(list, 552)
  self:plan(list)
end
function S:shine()
  self:sound("shines")
  self.shining = 0
end

-- The viruses go, one in each step, the last one first, every fourth is heard; the heart gets its colour back, and after
-- that the results come
local HEARD, GREEN, RESULTS = 4, 4, 32
function S:vanish(list, at)
  local n = math.max(1, self:covered())
  for i = 1, n do
    if i % HEARD == 1 then list[#list + 1] = { at + i - 1, "sound", "vanish" } end
    list[#list + 1] = { at + i - 1, "set", "gone", i }
  end
  list[#list + 1] = { at + n, "set", "vanished", true }
  list[#list + 1] = { at + n + GREEN, "set", "greens", 0 }
  list[#list + 1] = { at + n + RESULTS, "report" }
end

-- What was missed, the stamp with the percentage, and what becomes of the plate
function S:report()
  local before = self.law.quality(App.state, App.content, App.content.items[self.id].plate)
  local set = self.law.isSet(App.state, App.content.items[self.id].plate)
  local outcome, more = self.law.repaired(App.state, App.content, self.id, self.percent)
  self.outcome = outcome
  local verdict
  for _, v in ipairs(VERDICTS) do
    if not verdict and self.percent >= v[1] then verdict = v[2] end
  end
  local about = before == 0 and { 93, 94 }
    or outcome == "better" and (set and { 96, 97 } or { 91, 92 })
    or { set and 95 or 89, 90 }
  local d = more and 120 or 0
  local list = {
    { 0, "say", 79 },
    { 0, "sign", "results" },
    { 54, "turn", "results", 2 },
    { 112, "set", "rows", 0 },
  }
  for i = 0, 3 do
    list[#list + 1] = { 112 + 7 * i, "sound", "sign" }
  end
  for i = 0, 3 do
    list[#list + 1] = { 171 + 7 * i, "sound", "arrives" }
  end
  for _, e in ipairs({
    { 253, "say", 80 },
    { 374, "say", 81 },
    { 494, "sound", "stamped" },
    { 494, "sound", "stamp" },
    { 494, "set", "stamped", true },
    { 496, "say", verdict },
    { 620, "say", 88 },
    { 743, "say", about[1] },
    { 863, "say", about[2] },
  }) do
    list[#list + 1] = e
  end
  if more then list[#list + 1] = { 984, "say", 101 } end
  list[#list + 1] = { 984 + d, "say", 98 }
  list[#list + 1] = { 1105 + d, "set", "away", 0 }
  for i = 0, 3 do
    list[#list + 1] = { 1105 + d + 7 * i, "sound", "sign" }
  end
  list[#list + 1] = { 984 + d + 203, "rate" }
  self:plan(list)
end

-- "Tamer Rating": the points go up in about thirty portions, one every third step (0x02259B04)
function S:rate()
  self.rows = nil
  local total = App.state.points or 0
  local gain = self.percent + self.time
  self.rating = { t = 0, points = total }
  Items.points(App.state, gain)
  local list = {
    { 21, "sound", "sign" },
    { 80, "sound", "arrives" },
    { 140, "sound", "stamp" },
    { 140, "rated", "grade", self.percent },
    { 200, "sound", "stamp" },
    { 200, "rated", "time", self.time },
  }
  local at, sum = 260, 0
  local portion = math.max(1, math.min(10, math.floor(gain / 30)))
  while sum < gain do
    sum = math.min(gain, sum + portion)
    list[#list + 1] = { at, "sound", "count" }
    list[#list + 1] = { at, "rated", "points", math.min(App.state.points, total + sum) }
    at = at + 3
  end
  list[#list + 1] = { at, "sound", "counted" }
  list[#list + 1] = { at, "rated", "over", at }
  list[#list + 1] = { at + 37, "hush" }
  list[#list + 1] = { at + 78, "fade", 1, 60 }
  list[#list + 1] = { at + 138, "leave", self.outcome }
  self:plan(list)
end
function S:rated(key, value) self.rating[key] = value end

function S:leave(outcome)
  self.shut = true
  self:beat()
  Scenes.pop()
  if Sound.playing() ~= self.before then Sound.music(self.before) end
  self.done(outcome, self.percent)
end

-- Lopmon does it ------------------------------------------------------------------------------------------------------

local WORK = -- each of his pictures: what he says (100 and more), how long it stays, effects by the steps after it came
  {
    { 4, stays = 124, { 36, "laser" }, { 111, "laser" } },
    { 5, stays = 124, { 36, "hammer" }, { 66, "hammer" }, { 96, "hammer" }, { 126, "hammer" }, { 156, "hammer" } },
    {
      6,
      stays = 242,
      { 36, "putty" },
      { 74, "putty" },
      { 112, "putty" },
      { 150, "file" },
      { 176, "file" },
      { 202, "file" },
      { 228, "filed" },
    },
    { 7, stays = 124, { 36, "wipe" } },
  }

-- What the results say was missed at so many percent (0x0225B168): the percentage is spread over dirt, cracks and
-- crystals, in this order. The cracks are counted wrongly there, more than there are; so they are here.
local function spread(g, percent)
  local last = g.crystals[#g.crystals]
  local c, h, d = last and last.first or 0, g.holes.first, g.dust.first
  local all = c + 2 * h + d
  local function part(n) return math.floor(percent * n / 100) end
  local out = { crystals = 0, holes = 0, putty = 0, dust = 0 }
  if percent >= 100 or all == 0 then return out end
  if percent > math.floor(100 * (c + 2 * h) / all) then
    out.dust = d - (part(all) - (c + 2 * h))
  elseif percent > math.floor(100 * c / all) then
    out.dust, out.holes = d, d - (part(c + 2 * h) - (h + c + d))
  else
    out.dust, out.holes, out.crystals = d, h, c - part(all)
  end
  for key, n in pairs(out) do
    out[key] = math.max(0, math.min(999, n))
  end
  return out
end

function S:lopmon()
  local old = self.law.quality(App.state, App.content, App.content.items[self.id].plate)
  self.percent = self.law.lopmon(App.state, App.content, old, love.math.random)
  local seconds, g = self.game.plate.seconds, self.game
  self.time = 0
  if self.percent == 100 then
    self.time = seconds - math.floor(seconds * 80 / 100) + love.math.random(0, 10) - 5
    self.time = math.max(0, math.min(seconds, self.time))
  end
  self.missed = spread(g, self.percent)
  local at = #g.crystals > 0 and { 152, 342, 533, 841, 1032, 1091, 1187, 1494 }
    or { false, false, 152, 460, 651, 710, 806, 1113 }
  local list = {
    { 0, "music", "play" },
    { 0, "say", 103 },
    { 63, "blink", 9 },
    { 72, "hush" },
    { 72, "set", "working", 0 },
    { 84, "sound", "sign" },
    { 84, "sign", "working" },
    { 124, "turn", "working", 1 },
  }
  for i, w in ipairs(WORK) do
    if at[i] then
      list[#list + 1] = { at[i], "show", i }
      list[#list + 1] = { at[i] + 2, "say", 100 + w[1] }
      for k = 2, #w do
        list[#list + 1] = { at[i] + w[k][1], "sound", w[k][2] }
      end
    end
  end
  -- the clock shows what is said later, and there are as many viruses as belong to that
  local before = g.ticks
  g.ticks, self.started = 60 * self.time, true
  local ends = {
    { at[5] + 1, "hush" },
    { at[5] + 1, "blink", 8, 2 },
    { at[5] + 10, "worked" },
    { at[5] + 21, "turn", "working", 2 },
    { at[6], "say", 108 },
    { at[6] + 3, "unsign", "working" },
    { at[7] - 32, "big", "complete", 32 },
    { at[7], "sound", "success" },
    { at[7] + 3, "sign", "complete" },
    { at[7] + 216, "turn", "complete", 1 },
    { at[7] + 220, "lift" },
    { at[7] + 262, "unsign", "complete" },
    { at[8], "say", 109 },
    { at[8] + 125, "set", "pale", 0 },
  }
  self:vanish(ends, at[8] + 155)
  g.ticks, self.started = before, nil
  for _, e in ipairs(ends) do
    list[#list + 1] = e
  end
  table.sort(list, function(a, b) return a[1] < b[1] end)
  self:plan(list)
end
function S:worked()
  self.working, self.shown = nil, nil
  self.game.ticks, self.started = 60 * self.time, true
end
function S:show(i) self.shown = { sprite = self.look.sprites.pictures[i], t = 0, stays = WORK[i].stays } end
function S:blink(n, stays) self.blinks = { t = 0, n = n, stays = stays or 0 } end

-- Input ---------------------------------------------------------------------------------------------------------------

function S:choose(kind)
  if kind == self.game.kind or not self.works then return end
  if self.game:choose(kind) then self:sound("tool") end
end

function S:nextTool(by)
  local kinds, now = self.game:kinds(), 1
  for i, k in ipairs(kinds) do
    if k == self.game.kind then now = i end
  end
  for i = 1, #kinds do -- the next one that is at hand
    local k = kinds[(now - 1 + by * i) % #kinds + 1]
    if self.game.tools[k] then return self:choose(k) end
  end
end

function S:pressed(a, isRepeat)
  if isRepeat then return end
  if self.waits then
    if a == "primary" then self:touched() end
  elseif not self.works then
    return
  elseif a == "tab_prev" or a == "tab_next" then
    self:nextTool(a == "tab_next" and 1 or -1)
  elseif a == "secondary" then
    self:swap()
  elseif a == "primary" then
    self.tap = true
  end
end

function S:pointer(px, py)
  if self.waits then return self:touched() end
  if not self.works then return end
  local x, y, lx, ly = self:toField(px, py)
  local what = self:button(lx, ly)
  if what == "arrow" then return self:swap() end
  if type(what) == "number" then return self:choose(what) end
  -- a mouse is reported as it goes down, a finger as it goes up, when it has struck already
  if not what and not self.worked and onField(x, y) then
    self.x, self.y, self.tap = x, y, true
  end
end
function S:dragged() end

function S:update(dt)
  local x, y, held
  if self.works then
    x, y, held = self:stylus(dt)
    if self.tap and x then held = true end -- a click shorter than a picture
    self.worked = held
  end
  self.rest = math.min(MOST, self.rest + dt * 60)
  local n = math.floor(self.rest)
  self.rest = self.rest - n
  if n < 1 then
    self.tap = self.tap or held or nil
    return
  end
  self.tap = nil
  local fromX, fromY = self.lastX or x, self.lastY or y
  for i = 1, n do
    self.frame = self.frame + 1
    if not self.still then self.glow = self.glow + 1 end
    self:follow()
    self:animate()
    if self.runs then
      self.started = true
      local sx, sy = x, y
      if x and held and self.pointing then -- drawn from where it was, however few pictures there are
        sx, sy = fromX + (x - fromX) * i / n, fromY + (y - fromY) * i / n
      end
      self:play(sx, sy, (held and self.works) or false)
    end
  end
  self.drawing = held and self.works and { x, y } or nil
  self.lastX, self.lastY = held and x or nil, held and y or nil
  if Scenes.top() == self then self:paint() end
end

-- Everything that moves by itself, one step
function S:animate()
  self:moveDoors()
  self:movePanel()
  for _, s in pairs(self.signs) do
    s.t = s.t + 1
  end
  self:tremble()
  self:beat()
  for i, b in pairs(self.bits) do
    if not fly(b) then self.bits[i] = nil end
  end
  for _, list in ipairs({ self.strokes, self.blasts or {} }) do
    for k = #list, 1, -1 do
      local b = list[k]
      b.t = b.t + 1
      if b.t > 28 then table.remove(list, k) end
    end
  end
  for _, key in ipairs({ "rows", "away", "shining", "working", "pale", "greens", "band" }) do
    if self[key] then self[key] = self[key] + 1 end
  end
  if self.rating then self.rating.t = self.rating.t + 1 end
  if self.large then self.large.t = self.large.t + 1 end
  if self.talk and not self.band then self.band = self.auto and DENSE or 0 end
  if not self.talk then self.band = nil end
  if self.shown then self.shown.t = self.shown.t + 1 end
  if self.blinks then
    self.blinks.t = self.blinks.t + 1
    if self.blinks.t > 2 * self.blinks.n + self.blinks.stays then self.blinks = nil end
  end
  local f, t = self.fading, self.talk
  if f then
    f.t = f.t + 1
    self.dark = f.from + (f.to - f.from) * math.min(1, f.t / f.n)
    if f.t >= f.n then self.fading = nil end
  end
  if t and t.left then
    t.left = t.left - 1
    if t.left < 1 then self.talk = nil end
  end
end

-- The lower screen ----------------------------------------------------------------------------------------------------

function S:drawTools()
  local off = self:panelOff()
  if not off then return end
  local p, sprite, g = PANELS[self.side], self.look.sprites.panel, self.game
  Two.sprite(sprite, p.anim, 0, p.x + off, HALF)
  Two.sprite(sprite, p.arrow[1], 0, p.arrow[2] + off, p.arrow[3])
  for i, kind in ipairs(g:kinds()) do
    local at = self.look.buttons[self.from[kind]]
    if at then
      local on = kind == g.kind and self.works
      Two.sprite(sprite, at[on and 1 or 2], 0, p.tools + off, ROWS[i])
    end
  end
end

function S:drawStroke()
  local look, held = self.look, self.look.held
  local shift, g = self:shift(), self.game
  for _, s in ipairs(self.strokes) do
    if s.t < Two.length(held[s.kind], 0) then Two.sprite(held[s.kind], 0, s.t, s.x + shift, s.y + FIELD_Y, true) end
  end
  local at, kind = self.drawing, g.kind
  if at and at[1] and (kind == 0 or kind == 4 and (g.use.fast or g.use.first) or kind == 5) then
    Two.sprite(held[kind], 0, self.frame, at[1] + shift, at[2] + FIELD_Y)
  end
  for _, b in pairs(self.bits) do
    if not b.hidden then
      local bx, by = flown(b)
      Two.sprite(b.sprite, b.sprite == look.sprites.foam and b.anim % 3 or b.anim, b.t, bx + shift, by + FIELD_Y)
    end
  end
end

-- Where keys and controllers aim
function S:drawCross()
  if Input.device == "touch" or not self.works then return end
  local lg, x, y = love.graphics, self.x + self:shift(), self.y + FIELD_Y
  for i, c in ipairs({ { 0, 0, 0 }, { 1, 1, 1 } }) do
    lg.setColor(c)
    lg.setLineWidth(i == 1 and 2 or 1)
    lg.line(x - 6, y, x - 2, y)
    lg.line(x + 2, y, x + 6, y)
    lg.line(x, y - 6, x, y - 2)
    lg.line(x, y + 2, x, y + 6)
  end
  lg.setLineWidth(1)
end

local quads = {}
function S:drawDoors()
  local left, right = self.door, ACROSS - self.door
  if left <= OPEN then return end
  local lg, image = love.graphics, G.picture(App.content.battleParts.panel(self.look.sheets.doors))
  lg.setColor(1, 1, 1)
  for i = 1, 2 do -- the picture on a door moves with it
    quads[i] = quads[i] or lg.newQuad(MIDDLE * (i - 1), 0, MIDDLE, Two.H, image:getDimensions())
    lg.draw(image, quads[i], i == 1 and left - SHUT or right + 2, 0)
  end
  if left == SHUT then return end
  Two.sprite(self.look.sprites.door, 0, 0, left, HALF)
  Two.sprite(self.look.sprites.door, 1, 0, right, HALF)
end

-- Digits of a number, the last one at x[#x]; a sprite has them as its movements
local function digits(sprite, value, x, y, all)
  for i = #x, 1, -1 do
    if value > 0 or i == #x or all then Two.sprite(sprite, value % 10, 0, x[i], y) end
    value = math.floor(value / 10)
  end
end

local BEHIND, ROW_GAP = 256, 7 -- px beside its place, where it is not seen; steps between two rows
local ROW = 32 -- its height; the first one begins at half of it
function S:drawReport()
  local sprites = self.look.sprites
  if not self.rows then return end
  local moves = self.look.moves
  for i, key in ipairs(MISSED) do
    local t = self.rows - ROW_GAP * (i - 1) + 1
    local x = t < 1 and BEHIND or moves.comes[t] or 0
    local out = (self.away or 0) - ROW_GAP * (i - 1)
    if out > 0 then x = moves.goes[out] or -BEHIND end
    local y = ROW * (i - 0.5)
    self.strips = self.strips or {}
    self.strips[i] = self.strips[i] or { 0, y / 8, 32, ROW / 8 }
    Two.sheet(self.look.sheets.results, x, y, self.strips[i])
    digits(sprites.missed, self.missed[key], { x + 160, x + 168, x + 176 }, y + 9)
  end
  if self.stamped and not self.away then
    local n = self.percent
    if n >= 80 then
      Two.sprite(sprites.ring, 1, 0, 128, 16)
    else
      Two.sprite(sprites.ring, 0, 0, 160, 32)
    end
    Two.sprite(sprites.digits, 10, 0, 152, 64)
    if n >= 100 then Two.sprite(sprites.digits, 1, 0, 152, 44) end
    if n >= 10 then Two.sprite(sprites.digits, math.floor(n / 10) % 10, 0, 168, 44) end
    Two.sprite(sprites.digits, n % 10, 0, 186, 44)
  end
end

-- So many steps after the last point four stars fly up, and rays burst out around the points
local STARS, RAYS = { from = 2, x = 192, y = 160, anim = 8 }, { from = 3, x = MIDDLE, y = 125, anim = 0 }
function S:drawRating()
  local r, sprites = self.rating, self.look.sprites
  if not r then return end
  local x = r.t < 21 and BEHIND or self.look.moves.comes[r.t - 20] or 0
  Two.sheet(self.look.sheets.rating, x, 0)
  if r.grade then digits(sprites.points, r.grade, { x + 193, x + 209, x + 225 }, 52) end
  if r.time then digits(sprites.points, r.time, { x + 193, x + 209, x + 225 }, 92) end
  local places = {}
  for i = 1, 6 do
    places[i] = x + 129 + 16 * i
  end
  digits(sprites.points, r.points, places, 140)
  if r.over then
    local t = r.t - r.over
    for i, o in ipairs({ STARS, RAYS }) do
      local sprite, since = i == 1 and sprites.stars or sprites.burst, t - o.from
      if since > 0 and since < Two.length(sprite, o.anim) then Two.sprite(sprite, o.anim, since, o.x, o.y) end
    end
  end
end

local SEEN = 27 / 32 -- of its way; further away it is not shown
function S:drawLarge()
  local l = self.large
  if not l then return end
  local share = math.min(1, l.t / l.n)
  if l.goes and share > SEEN or not l.goes and 1 - share > SEEN then return end
  self.larges = self.larges or {}
  self.larges[l.image] = self.larges[l.image] or self.data.large(l.image)
  local image = G.picture(self.larges[l.image])
  image:setFilter("nearest", "nearest")
  love.graphics.setColor(1, 1, 1)
  local y = l.goes and -math.floor(Two.H * share ^ 2) or math.floor(Two.H * (1 - share) ^ 2)
  love.graphics.draw(image, 0, y)
end

function S:drawLower()
  local sheets = self.look.sheets
  Two.sheet(sheets.ground)
  self.picture:draw(self:shift() + (self.quake and self.quake.x or 0), FIELD_Y, self.glow)
  self:drawTools()
  self:drawStroke()
  self:drawCross()
  self:drawDoors()
  Two.sheet(sheets.frame)
  self:drawReport()
  self:drawRating()
  self:drawLarge()
  for _, s in pairs(self.signs) do
    local x = s.sprite == self.look.sprites.touch and TOUCH or MIDDLE
    if s.comes and not s.leaves then x = x + coming(s.t) end
    if s.leaves then x = x - math.floor(math.max(0, s.t - 2) ^ 2 / 2) end
    Two.sprite(s.sprite, s.anim, s.t, x, HALF, s.sprite ~= self.look.sprites.working or s.anim ~= 1)
  end
end

-- The upper screen ----------------------------------------------------------------------------------------------------

-- The colour of clock and viruses: 0 blue, 1 yellow, 2 red
function S:hue()
  local share = self.game.ticks / self.game.all
  return share > STEPS[1] and 0 or share > STEPS[2] and 1 or 2
end

function S:drawViruses()
  local look, g, hue = self.look, self.game, self:hue()
  local virus = App.content.menuSprite(look.sprites.virus)
  if not virus then return end
  self.viruses = self.viruses or {}
  self.viruses[hue] = self.viruses[hue] or self.data.coloured(virus, look.sprites.virus, hue)
  for i = 1, self:covered() - (self.gone or 0) do
    local n = self.order[i]
    local since = g.all - g.ticks - math.floor(g.all * (i - 1) / #self.order)
    local opens = since < OPENS -- once; then the eye stays
    Two.sprite(
      self.viruses[hue],
      opens and 0 or 1,
      opens and since or 0,
      8 * look.virus[2 * n - 1],
      8 * look.virus[2 * n]
    )
  end
end

function S:drawHeart()
  local sprites, g = self.look.sprites, self.game
  local share, anim = g.hp / g.most, BROKEN
  for i = #HEARTS, 1, -1 do
    if share > HEARTS[i][1] then anim = HEARTS[i][2] end
  end
  if self.exploded or g.result == "broken" then anim = BROKEN end
  Two.sprite(sprites.heart, 0, 0, 72, 57)
  Two.sprite(sprites.hearts, anim, self.frame, 80, 64)
  if anim == HEARTS[4][2] then Two.sprite(sprites.lightning, 0, self.frame, 72, 57) end
  self:drawShine(anim)
end

-- The heart gets white and green again: first all colours up by 0 to 31 (of 31) in 48 steps, then none is below 31 to 0
-- for as long. Before the viruses go it gets pale: every colour goes to 27, one of 31 in each step, and later back.
local SHINES, PALE, LIGHT, BACK = 48, 27, 31, 23
function S:drawShine(anim)
  local up, least = 0, 0
  if self.shining and self.shining < SHINES then
    up = math.floor(self.shining * (LIGHT + 1) / SHINES)
  elseif self.shining and self.shining < 2 * SHINES then
    least = LIGHT - math.floor((self.shining - SHINES) * (LIGHT + 1) / SHINES)
  end
  local pale, top = self.pale and math.min(PALE, self.pale), nil
  if pale then
    top = math.max(PALE, LIGHT - 1 - pale)
    if self.greens then
      pale, top = math.max(0, BACK - self.greens), math.min(LIGHT, PALE + self.greens)
    end
    up = pale
  end
  if up == 0 and least == 0 then return end
  local lg, sprite = love.graphics, App.content.menuSprite(self.look.sprites.hearts)
  self.shapes = self.shapes or { white = self.data.flat(sprite, "\255\255\255\255", "\0\0\0\0"), tops = {} }
  G.shade = (up + least) / LIGHT -- one of them is 0
  if up > 0 then
    lg.setBlendMode("add")
  else
    lg.setBlendMode("lighten", "premultiplied")
  end
  Two.sprite(self.shapes.white, anim, self.frame, 80, 64)
  G.shade = 1
  if top and top < LIGHT then
    local tops = self.shapes.tops
    tops[top] = tops[top]
      or self.data.flat(sprite, string.char(math.floor(255 * top / LIGHT + 0.5)):rep(3) .. "\255", "\255\255\255\255")
    lg.setBlendMode("darken", "premultiplied")
    Two.sprite(tops[top], anim, self.frame, 80, 64)
  end
  lg.setBlendMode("alpha")
end

function S:drawClock()
  local sprites, hue = self.look.sprites, self:hue()
  Two.sprite(sprites.time, 0, 0, 160, 0)
  local seconds, x = math.max(0, self.game:seconds()), { 228, 204, 184, 164 }
  for i = 1, #x do
    if i == 1 or seconds > 0 then Two.sprite(sprites.seconds, seconds % 10 + 10 * hue, 0, x[i], 8) end
    seconds = math.floor(seconds / 10)
  end
end

-- Behind what is said there is a green band, through which only the background and the viruses are seen, no other
-- picture. It gets denser every three steps: 16ths of its own colours, and of those behind.
local BAND = { y = 144, part = { 0, 18, 32, 5 }, own = 8, behind = 3, from = 15 }
function S:drawBand(sheet)
  local i = math.floor((self.band or 0) / 3)
  local lg = love.graphics
  local h = 8 * BAND.part[4]
  G.shade = 1
  Two.sheet(sheet, 0, BAND.y, BAND.part)
  if not self.working then
    local x, y, w, all = lg.getScissor()
    local left, top = lg.transformPoint(0, BAND.y)
    local right, under = lg.transformPoint(Two.W, BAND.y + h)
    lg.intersectScissor(left, top, right - left, under - top)
    self:drawViruses()
    lg.setScissor(x, y, w, all)
  end
  lg.setColor(0, 0, 0, 1 - math.max(BAND.behind, BAND.from - i) / 16)
  lg.rectangle("fill", 0, BAND.y, Two.W, h)
  lg.setBlendMode("add")
  Two.sprite(self.look.sprites.terriermon, 0, 0, MIDDLE, HALF, false, math.min(BAND.own, math.floor(i / 2)) / 16)
  lg.setBlendMode("alpha")
end

local SHOWN_AFTER = 4 -- steps until a picture of Lopmon comes
function S:drawUpper()
  local look = self.look
  local behind = self.working and look.sheets.ground or look.sheets.upper
  Two.sheet(behind)
  if self.working then
    local s = self.shown
    if s and s.t >= SHOWN_AFTER then
      local out = s.t - SHOWN_AFTER - COMING - s.stays
      local x = out > 0 and (look.moves.leaves[out] or -MIDDLE) or MIDDLE + coming(s.t - SHOWN_AFTER)
      Two.sprite(s.sprite, 0, 0, x, HALF)
    end
  else
    self:drawViruses()
    self:drawHeart()
    self:drawClock()
    for _, b in ipairs(self.blasts or {}) do
      if b.t < Two.length(look.sprites.explosion, b.at[3]) then
        Two.sprite(look.sprites.explosion, b.at[3], b.t, b.at[1], b.at[2])
      end
    end
  end
  local talk = self.talk
  if not talk then return end
  self:drawBand(behind)
  local who, pose = look.sprites.terriermon, look.poses[talk.i - SENTENCE]
  if talk.i >= 103 and talk.i <= 109 then who = look.sprites.lopmon end
  Two.sprite(who, pose, 0, 0, 120)
  -- the original's words run out of the screen where they are too long; other languages have longer ones
  COMMENT.w = Lang.code ~= "en" and COMMENT.across or nil
  COMMENT.x = 80 + (self.words or 0)
  Two.text(COMMENT.font, talk.text, COMMENT)
end

function S:draw()
  Skin.background(self.frame / 60)
  local upper, lower = Two.place()
  local b = self.blinks
  local dark = 0
  if b then dark = math.min(1, b.t / b.n, (2 * b.n + b.stays - b.t) / b.n) end
  Two.draw(upper, math.max(self.dark, dark), function() self:drawUpper() end)
  Two.draw(lower, self.dark, function() self:drawLower() end)
end

return S
