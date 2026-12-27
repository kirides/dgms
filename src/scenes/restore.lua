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
local Picture = require("src.restorepicture")
local Two = require("src.ui.twoscreens")
local G = require("src.gfx")

local S = {}
S.__index = S
local MIDDLE, HALF = 128, 96 -- of a screen
local FIELD_Y, ASIDE = 16, 32 -- where the field begins; further to the right while the tools are on the left
local MOST = 6 -- steps in one picture: a slow device gets more time instead of jumps
local SLOW, QUICK, SPEEDUP = 42, 150, 0.45 -- px a second of the cross, at first and after so many seconds
local HURRY = 10 -- seconds: from there on each one is heard
local STEPS = { 2 / 3, 1 / 3 } -- shares of the time: above them clock and viruses are blue, then yellow, then red
local OPENS = 60 -- steps until the eye of a virus is open
local HEARTS = { { 0.6, 0 }, { 0.3, 1 }, { 0, 3 } } -- above this share of its strength the heart has this movement
local BROKEN, WHITE = 5, 6
local TALK = 120 -- steps that a sentence stays while one plays
local SENTENCE = 53 -- the first one of the list of looks has the next number
-- The panel with the tools: where it stands, its arrow, the buttons (24 x 28 px) and the way it comes in from
local PANELS = {
  right = { anim = 0, x = 216, arrow = { 15, 223, 151 }, tools = 223, from = 30 },
  left = { anim = 1, x = 8, arrow = { 17, 18, 151 }, tools = 14, from = -30 },
}
local ROWS, BUTTON_W, BUTTON_H, TURNS = { 35, 75, 115 }, 24, 28, 16
local SHUT, OPEN, ACROSS = 129, -7, 255 -- the left edge of the doors; the right one is at ACROSS - x
local EXPLOSIONS = -- x, y, movement; one every 11 steps
  { { 128, 96, 0 }, { 108, 110, 1 }, { 151, 126, 1 }, { 128, 118, 0 }, { 118, 66, 1 }, { 151, 126, 1 }, { 128, 118, 0 } }
local VERDICTS = { { 100, 82 }, { 90, 83 }, { 80, 84 }, { 70, 85 }, { 50, 86 }, { 0, 87 } }
local MISSED = { "crystals", "holes", "putty", "dust" }
local COMMENT = { font = 4, x = 80, y = 144, w = 176, ink = { { 1, 1, 1 } } }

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
    rest = 0,
    door = SHUT,
    dark = 1,
    side = "right",
    x = Picture.W / 2,
    y = Picture.H / 2,
    beats = {},
  }, S)
  self.law = require(content.game.special)
  self.game = Rules.new(data.plates[id], data, tools, { times = data.times, random = love.math.random })
  self.order = shuffled(#self.look.virus / 2)
  self.painted = Picture.new(self.game, data)
  self.pixels = love.image.newImageData(Picture.W, Picture.H)
  self:paint()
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

function S:paint()
  local pixels = self.pixels
  local changed = self.painted:update(function(x, y, r, g, b, a) pixels:setPixel(x, y, r, g, b, a) end)
  if not changed then return end
  if self.image then
    self.image:replacePixels(pixels)
  else
    self.image = love.graphics.newImage(pixels)
    self.image:setFilter("nearest", "nearest")
  end
end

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
  self:sound("says")
end
function S:hush() self.talk = nil end
-- The same while one plays: what matters less does not interrupt
function S:remark(i)
  local function rank(n)
    for k, v in ipairs(self.look.order) do
      if v == n then return k end
    end
    return 0
  end
  if self.talk and rank(self.talk.i) < rank(i) then return end
  if self.talk and self.talk.i == i then
    self.talk.left = TALK
    return
  end
  self:say(i, TALK)
end

function S:owner()
  local plate = App.content.items[self.id].plate
  local species = self.law.owner(App.content, plate)
  return species and App.content.species[species].name or App.content.items[self.id].name
end

-- A sign in the middle of the lower screen: its movement begins; comes: from the right
function S:sign(name, comes)
  self.signs[name] = { sprite = self.look.sprites[name], anim = 0, t = 0, comes = comes }
end
function S:turn(name, anim, leaves)
  local s = self.signs[name]
  if s then
    s.anim, s.t, s.leaves = anim, 0, leaves
  end
end
function S:unsign(name) self.signs[name] = nil end

function S:fade(to, steps) self.fading = { from = self.dark, to = to, t = 0, n = steps } end

function S:open()
  self:sound("doors")
  self.moving = { t = 0, list = self.look.moves.opening, last = "open" }
end
function S:close()
  self:sound("doors")
  self.moving = { t = 0, list = self.look.moves.closing, last = "closed" }
end
function S:moveDoors()
  local d = self.moving
  if not d then return end
  d.t = d.t + 1
  self.door = d.list[d.t]
  if d.t == #d.list then
    self:sound(d.last)
    self.moving = nil
  end
end

-- The panel with the tools goes out and comes in again on the other side; `side` alone: it comes in
function S:swap()
  if self.panel ~= "in" then return end
  self:sound("out")
  self.panel, self.panelT = "out", 0
end
function S:showPanel() self.panel, self.panelT = "into", 0 end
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
  self:plan({
    { 0, "say", 68 },
    { LIGHTS_ON, "invite" },
  })
end

function S:touched()
  self.waits = false
  self:sound("ok")
  self:hush()
  self:turn("touch", 1, true)
  local list, crystals = {
    { 1, "sound", "sign" },
    { 36, "unsign", "touch" },
  }, #self.game.crystals > 0
  if self.game.phase == 2 and crystals then -- the second time
    self:plan({
      list[1],
      { 36, "unsign", "touch" },
      { 37, "open" },
      { 72, "sound", "sign" },
      { 72, "sign", "start" },
      { 112, "sound", "gone" },
      { 112, "turn", "start", 2 },
      { 152, "unsign", "start" },
      { 152, "set", "runs", true },
      { 159, "sound", "tool" },
      { 159, "set", "works", true },
    })
    return
  end
  local d = crystals and 64 or 0 -- with crystals there is more to say
  if crystals then
    list[#list + 1] = { 40, "say", 54 }
  end
  for _, e in ipairs({
    { 38 + (crystals and 63 or 0), "open" },
    { 73 + d, "music", "play" },
    { 74 + d, "sound", "sign" },
    { 74 + d, "sign", "start" },
    { 114 + d, "sound", "gone" },
    { 114 + d, "turn", "start", 2 },
    { 154 + d, "unsign", "start" },
    { 154 + d, "hush" },
    { 156 + d, "showPanel" },
    { 183 + d, "set", "runs", true },
    { 185 + d, "sound", "tool" },
    { 185 + d, "set", "works", true },
  }) do
    if crystals and e[1] == 73 + d then list[#list + 1] = { 136, "say", 55 } end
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

-- Small pieces that fly off: sprite, how many movements it has
function S:splinters(sprite, x, y, n)
  for _ = 1, n do
    self.bits[#self.bits + 1] = {
      sprite = sprite,
      x = x,
      y = y,
      vx = love.math.random() * 2 - 1,
      vy = -1 - love.math.random(),
      anim = love.math.random(0, 3),
      t = 0,
      left = love.math.random(15, 30),
    }
  end
end

-- What was heard in one step of the rules: effects, pictures of the blows, and what Terriermon has to say
function S:react(x, y)
  local g, heard, look = self.game, self.game.heard, self.look
  for name in pairs(heard) do
    local e = look.effects[name]
    -- a blow that meets something does not sound like one into the air
    local plain = e and (heard[name .. ".crystals"] or heard[name .. ".plate"] or heard[name .. ".hurt"])
    if e and not plain then
      local beat = self.beats[e] or { at = -1000, n = 0 }
      self.beats[e] = beat
      if not e.every or self.frame - beat.at >= e.every then
        Sound.effect(e[beat.n % (e[2] and 2 or 1) + 1])
        beat.at, beat.n = self.frame, beat.n + 1
        if name == "file" then self.filed = beat.n % 2 end
      end
    end
  end
  if g.bits then
    for _, i in ipairs(g.bits) do
      local cx, cy = Rules.place(i % Rules.W, math.floor(i / Rules.W))
      self:splinters(look.sprites.chips, cx + 5, cy + 4, 2)
    end
    g.bits = nil
  end
  if not x then return end
  if heard.hammer or heard.pick then
    self.strokes[#self.strokes + 1] = { kind = g.kind, x = x, y = y, t = 0 }
  elseif heard.putty then
    self.strokes[#self.strokes + 1] = { kind = 3, x = x, y = y, t = 0 }
  end
  local kind = heard.hammer and "hammer" or heard.pick and "pick" or "laser"
  if heard[kind .. ".plate"] or heard.hurt then
    self:splinters(look.bits[g.plate.class] or look.bits[0], x, y, 3)
  elseif heard.file and self.frame % 6 == 0 then
    self:splinters(look.bits[g.plate.class] or look.bits[0], x, y, 1)
  elseif g.kind == 5 and g.held and self.frame % 8 == 0 then
    self:splinters(look.sprites.foam, x, y, 1)
  end
  if heard.hole then
    self:remark(72)
  elseif heard.hurt or heard[kind .. ".plate"] then
    self:remark(love.math.random(70, 71))
  elseif heard["laser.nothing"] then
    self:remark(69)
  elseif (heard.hammer or heard.pick) and not heard[kind .. ".crystals"] then
    self:remark(57)
  elseif heard.beside then
    self:remark(g.kind == 3 and 61 or 62)
  elseif heard["wipe.nothing"] or heard["wipe.deep.nothing"] then
    self:remark(63)
  end
end

function S:play(x, y, held)
  local g = self.game
  local second = g:seconds()
  if x and held and not self.pointing and (g.kind == 4 or g.kind == 5) then
    self.odd = not self.odd -- buttons cannot rub: the tool trembles in the hand
    x = x + (self.odd and 1.5 or -1.5)
  end
  g:step(x, y, held)
  self:react(x, y)
  if g.heard.hurt then self:sound("heart") end
  local covered = self:covered()
  if covered ~= (self.seen or 0) then Sound.effect(self.look.effects.virus[1]) end
  self.seen = covered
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

-- How many viruses there are by now
function S:covered()
  local g = self.game
  if self.vanished or not self.started then return 0 end
  return math.min(#self.order, math.floor(#self.order * (1 - g.ticks / g.all)) + 1)
end

-- After it ------------------------------------------------------------------------------------------------------------

-- The crystals are gone: other tools, and the doors open once more
function S:cleared()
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
  local g = self.game
  self.percent = how == "broken" and 0 or g:percent()
  self.time = how == "broken" and 0 or g:rest(self.data.times)
  self.missed = g:missed()
  if how == "broken" then return self:lost(5) end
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
      { 243, "say", 100 },
      { 277, "success", 646 },
    })
    return
  end
  self:plan({
    { 0, "sound", "done" },
    { 0, "say", 64 },
    { 0, "sign", "whole" },
    { 62, "unsign", "whole" },
    { 120, "close" },
    { 173, "success", 604 },
  })
end

-- Nothing is left of it. at: when the doors close
function S:lost(at)
  local list = { { at, "close" } }
  local first = at + #self.look.moves.closing + 9
  for i = 1, #EXPLOSIONS do
    list[#list + 1] = { first + 11 * (i - 1), "explode", i }
  end
  list[#list + 1] = { first + 128, "say", 66 }
  list[#list + 1] = { first + 199, "sound", "failed" }
  list[#list + 1] = { first + 199, "sign", "failed" }
  local over = first + 199 + Two.length(self.look.sprites.failed, 0)
  list[#list + 1] = { over, "fade", 1, 60 }
  list[#list + 1] = { over + 60, "leave", "broken" }
  self:plan(list)
end
function S:explode(i)
  self.exploded = true
  self:sound("explosion")
  self.blasts = self.blasts or {}
  self.blasts[#self.blasts + 1] = { at = EXPLOSIONS[i], t = 0 }
end

-- "Repairing Success!"; at: when the results begin
function S:success(at)
  self:plan({
    { 0, "sound", "success" },
    { 36, "sign", "success" },
    { 205, "turn", "success", 1 },
    { 268, "unsign", "success" },
    { 270, "say", 102 },
    { 271, "shine" },
    { 424, "shine" },
    { 520, "hush" },
    { 552, "sound", "vanish" },
    { 552, "set", "vanished", true },
    { 556, "sound", "vanish" },
    { at, "report" },
  })
end
function S:shine()
  self:sound("shines")
  self.shining = 0
end

-- What was missed, the stamp with the percentage, and what becomes of the plate
function S:report()
  local before = self.law.quality(App.state, App.content, App.content.items[self.id].plate)
  local outcome, more = self.law.repaired(App.state, App.content, self.id, self.percent)
  self.outcome = outcome
  local verdict
  for _, v in ipairs(VERDICTS) do
    if not verdict and self.percent >= v[1] then verdict = v[2] end
  end
  -- one that is owned counts as set into its tree
  local about = before == 0 and { 93, 94 } or outcome == "better" and { 96, 97 } or { 95, 90 }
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
  list[#list + 1] = { 984 + d + 203, "rate" }
  self:plan(list)
end

-- "Tamer Rating": the points go up by four every third step
function S:rate()
  self.rows = nil
  local total = App.state.points or 0
  local gain = self.percent + self.time
  self.rating = { t = 0, points = total }
  self:hush()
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
  while sum < gain do
    sum = math.min(gain, sum + 4)
    list[#list + 1] = { at, "sound", "count" }
    list[#list + 1] = { at, "rated", "points", math.min(App.state.points, total + sum) }
    at = at + 3
  end
  list[#list + 1] = { at, "sound", "counted" }
  list[#list + 1] = { at, "rated", "over", at }
  list[#list + 1] = { at + 78, "fade", 1, 60 }
  list[#list + 1] = { at + 138, "leave", self.outcome }
  self:plan(list)
end
function S:rated(key, value) self.rating[key] = value end

function S:leave(outcome)
  Scenes.pop()
  if Sound.playing() ~= self.before then Sound.music(self.before) end
  self.done(outcome, self.percent)
end

-- Lopmon does it ------------------------------------------------------------------------------------------------------

local WORK = -- each of his pictures: what he says (100 and more), effects, how long it stays
  {
    { 4, "laser", stays = 124 },
    { 5, "hammer", stays = 124 },
    { 6, "putty", "file", "filed", stays = 242 },
    { 7, "wipe", stays = 124 },
  }

function S:lopmon()
  local old = self.law.quality(App.state, App.content, App.content.items[self.id].plate)
  self.percent = self.law.lopmon(App.state, App.content, old, love.math.random)
  local seconds = self.game.plate.seconds
  self.time = self.percent == 100 and math.max(0, math.floor(seconds / 5) + love.math.random(-5, 5)) or 0
  self.missed = { crystals = 0, holes = 0, putty = 0, dust = 0 }
  local crystals = #self.game.crystals > 0
  local at = crystals and { 152, 342, 533, 841, 1032, 1091, 1187, 1494, 1741 }
    or { false, false, 152, 460, 651, 710, 806, 1113, 1344 }
  local list = {
    { 0, "music", "play" },
    { 0, "say", 103 },
    { 54, "blink", 8 },
    { 62, "set", "working", 0 },
    { 81, "sound", "sign" },
    { 81, "sign", "working" },
    { 121, "turn", "working", 1 },
  }
  for i, w in ipairs(WORK) do
    if at[i] then
      list[#list + 1] = { at[i], "show", i }
      list[#list + 1] = { at[i] + 2, "say", 100 + w[1] }
      for k = 2, #w do
        list[#list + 1] = { at[i] + 2, "sound", w[k] }
      end
    end
  end
  for _, e in ipairs({
    { at[5] - 8, "blink", 8 },
    { at[5], "set", "working", nil },
    { at[5], "set", "shown", nil },
    { at[5], "unsign", "working" },
    { at[6], "say", 108 },
    { at[7], "sound", "success" },
    { at[7], "sign", "complete" },
    { at[7] + 169, "turn", "complete", 1 },
    { at[7] + 232, "unsign", "complete" },
    { at[8], "say", 109 },
    { at[9], "report" },
  }) do
    list[#list + 1] = e
  end
  self:plan(list)
end
function S:show(i) self.shown = { sprite = self.look.sprites.pictures[i], t = 0, stays = WORK[i].stays } end
function S:blink(n) self.blinks = { t = 0, n = n } end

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
  elseif a == "tertiary" or a == "secondary" then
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
  for _, list in ipairs({ self.bits, self.strokes, self.blasts or {} }) do
    for k = #list, 1, -1 do
      local b = list[k]
      b.t = b.t + 1
      if b.vx then
        b.x, b.y, b.vy = b.x + b.vx, b.y + b.vy, b.vy + 0.12
      end
      if b.t > (b.left or 28) then table.remove(list, k) end
    end
  end
  for _, key in ipairs({ "rows", "away", "shining", "working" }) do
    if self[key] then self[key] = self[key] + 1 end
  end
  if self.rating then self.rating.t = self.rating.t + 1 end
  if self.shown then self.shown.t = self.shown.t + 1 end
  if self.blinks then
    self.blinks.t = self.blinks.t + 1
    if self.blinks.t > 2 * self.blinks.n then self.blinks = nil end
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
    if s.t < Two.length(held[s.kind], 0) then
      Two.sprite(held[s.kind], 0, s.t, s.x + shift, s.y + FIELD_Y, true)
    end
  end
  local at, kind = self.drawing, g.kind
  if at and at[1] and (kind == 0 or kind == 4 or kind == 5) then
    Two.sprite(held[kind], kind == 4 and self.filed or 0, self.frame, at[1] + shift, at[2] + FIELD_Y)
  end
  for _, b in ipairs(self.bits) do
    Two.sprite(b.sprite, b.sprite == look.sprites.foam and b.anim % 3 or b.anim, b.t, b.x + shift, b.y + FIELD_Y)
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
  local function half(i, from, to)
    if to <= from then return end
    quads[i] = quads[i] or lg.newQuad(0, 0, 1, 1, image:getDimensions())
    quads[i]:setViewport(from, 0, to - from, Two.H)
    lg.setColor(1, 1, 1)
    lg.draw(image, quads[i], from, 0)
  end
  half(1, 0, math.min(left, MIDDLE))
  half(2, math.max(right, MIDDLE), Two.W)
  if left == SHUT and not self.moving then return end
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
    if n >= 100 then Two.sprite(sprites.digits, 1, 0, 152, 44) end
    if n >= 10 then Two.sprite(sprites.digits, math.floor(n / 10) % 10, 0, 168, 44) end
    Two.sprite(sprites.digits, n % 10, 0, 186, 44)
    Two.sprite(sprites.digits, 10, 0, 152, 64)
  end
end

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
    if t < Two.length(sprites.stars, 8) then Two.sprite(sprites.stars, 8, t, 192, 160) end
    if t < 75 then Two.sprite(sprites.burst, 0, t, MIDDLE, 125) end
  end
end

function S:drawLower()
  local lg, sheets = love.graphics, self.look.sheets
  Two.sheet(sheets.ground)
  lg.setColor(1, 1, 1)
  lg.draw(self.image, self:shift(), FIELD_Y)
  self:drawTools()
  self:drawStroke()
  self:drawCross()
  self:drawDoors()
  Two.sheet(sheets.frame)
  self:drawReport()
  self:drawRating()
  for _, s in pairs(self.signs) do
    local x = MIDDLE
    if s.comes and not s.leaves then x = MIDDLE + coming(s.t) end
    if s.leaves then x = MIDDLE - math.floor(math.max(0, s.t - 2) ^ 2 / 2) end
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
  for i = 1, self:covered() do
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
  local shines = self.shining and self.shining < Two.length(sprites.hearts, WHITE)
  Two.sprite(sprites.heart, 0, 0, 72, 57)
  Two.sprite(sprites.hearts, shines and WHITE or anim, shines and self.shining or self.frame, 80, 64)
  if shines then Two.sprite(sprites.shine, 0, self.shining, 72, 57) end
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

local SHOWN_AFTER = 4 -- steps until a picture of Lopmon comes
function S:drawUpper()
  local look = self.look
  if self.working then
    Two.sheet(look.sheets.ground)
    local s = self.shown
    if s and s.t >= SHOWN_AFTER then
      local out = s.t - SHOWN_AFTER - COMING - s.stays
      local x = out > 0 and (look.moves.leaves[out] or -MIDDLE) or MIDDLE + coming(s.t - SHOWN_AFTER)
      Two.sprite(s.sprite, 0, 0, x, HALF)
    end
  else
    Two.sheet(look.sheets.upper)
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
  Two.sprite(look.sprites.terriermon, 0, 0, MIDDLE, HALF, false, 0.5)
  local who, pose = look.sprites.terriermon, look.poses[talk.i - SENTENCE]
  if talk.i >= 103 and talk.i <= 109 then who = look.sprites.lopmon end
  Two.sprite(who, pose, 0, 0, 120)
  Two.text(COMMENT.font, talk.text, COMMENT)
end

function S:draw()
  Skin.background(self.frame / 60)
  local upper, lower = Two.place()
  local b = self.blinks
  local dark = b and 1 - math.abs(b.t - b.n) / b.n or 0
  Two.draw(upper, math.max(self.dark, dark), function() self:drawUpper() end)
  Two.draw(lower, self.dark, function() self:drawLower() end)
end

return S
