-- Repairing a Bug Plate by hand, as on the touch screen of Digimon Story: Lost Evolution. The rules are in
-- src/restore.lua, the picture of the plate in src/restorepicture.lua. A finger or the mouse holds the tool; with a
-- controller or keys a cross moves over the plate, and the button for "yes" presses.
local T = require("src.lang").text
local View = require("src.core.view")
local Input = require("src.core.input")
local Scenes = require("src.core.scenes")
local Sound = require("src.sound")
local G = require("src.gfx")
local App = require("src.app")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Items = require("src.items")
local Rules = require("src.restore")
local Picture = require("src.restorepicture")
local Fieldsprites = require("src.rom.fieldsprites")

local S = {}
S.__index = S
local BOX_W, BOX_H = 224, 176 -- the field and a rim, in px of the original; the field begins at 4, 8
local FIELD_X, FIELD_Y = 4, 8
local UPPER_W, UPPER_H = 256, 192 -- the upper screen of the original, shown beside the field
local OPENS = { 44, 16 } -- steps of the first movement of a virus: before one is seen, and until it is open
local HEART, TIME, CLOCK = { 72, 58 }, { 160, 1 }, { 228, 12, 24 } -- places there; the clock from its last digit on
local HEARTS = { { 0.6, 0 }, { 0.3, 1 }, { 0, 3 } } -- above this share of its strength the heart has this movement
local GONE = 5 -- the one of a broken plate
local TOOL_H = 38 -- a button of a tool and the gap below it
local PANEL = 172 -- px of the view beside it, at least
local MOST = 6 -- steps in one picture: a slow device gets more time instead of jumps
local SLOW, QUICK, SPEEDUP = 42, 150, 0.45 -- px a second of the cross, at first and after so many seconds
local HURRY = 10 -- seconds: from there on each one is heard
local STEPS = { 2 / 3, 1 / 3 } -- shares of the time: above them clock and viruses are blue, then yellow, then red
local MISSED = {
  { "crystals", "restore.missed.crystals" },
  { "holes", "restore.missed.holes" },
  { "putty", "restore.missed.putty" },
  { "dust", "restore.missed.dust" },
}
local LEFT_WORDS = { "restore.crystals", "restore.holes", "restore.dust" }

local function shuffled(n)
  local list = {}
  for i = 1, n do
    local k = love.math.random(i)
    list[i] = list[k]
    list[k] = i
  end
  return list
end

-- id: the Bug Plate; done(percent, points): it is over; percent 0: the plate broke
function S.new(id, done)
  local content = App.content
  local data = content.restoration
  local tools, from = Rules.best(data.tools, function(k) return Items.count(App.state, k) > 0 end)
  local self = setmetatable({ id = id, done = done, data = data, from = from, state = "ready", t = 0 }, S)
  self.game = Rules.new(data.plates[id], data, tools, { times = data.times, random = love.math.random })
  self.order = shuffled(#data.look.virus / 2)
  self.x, self.y = Picture.W / 2, Picture.H / 2
  self.bits, self.loops, self.shake, self.over = {}, {}, 0, 0
  self.painted = Picture.new(self.game, data)
  self.pixels = love.image.newImageData(Picture.W, Picture.H)
  self:paint()
  return self
end

function S:enter() Input.padVisible = false end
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

-- What is heard -------------------------------------------------------------------------------------------------------

function S:silence(heard)
  for n, name in pairs(self.loops) do
    if not heard or not heard[name] then
      Sound.stop(n)
      self.loops[n] = nil
    end
  end
end

-- all: what was heard in the steps of this picture
function S:sound(all)
  local effects = self.data.look.effects
  for name in pairs(all) do
    local e = effects[name]
    -- a blow that meets something does not sound like one into the air
    local plain = e and (all[name .. ".crystals"] or all[name .. ".plate"])
    if e and not plain then
      if not e.held then
        Sound.effect(e[1])
      elseif Sound.left(e[1]) <= 0 then
        self.loops[e[1]] = name
        Sound.effect(e[1])
      end
    end
  end
end

-- Playing -------------------------------------------------------------------------------------------------------------

-- Where the field is in the view: x, y and the size of its px
function S:place()
  local W, H = View.w, View.h
  local d = View.density()
  local k = math.min((W - PANEL) / BOX_W, H / BOX_H)
  if k * d >= 2 and math.floor(k * d) > 0.8 * k * d then k = math.floor(k * d) / d end
  local x = math.max(0, math.floor((W - PANEL - BOX_W * k) / 2))
  return x, math.max(0, math.floor((H - BOX_H * k) / 2)), k
end

function S:toField(x, y)
  local ox, oy, k = self:place()
  return (x - ox) / k - FIELD_X, (y - oy) / k - FIELD_Y
end
local function onField(x, y) return x >= 0 and y >= 0 and x < Picture.W and y < Picture.H end

-- The place of the tool in px of the field and whether it presses
function S:stylus(dt)
  local mx, my = Input.move()
  local px, py, held, fromX, fromY = Input.stylus()
  if px then
    local x, y = self:toField(px, py)
    -- the mouse counts when it moves or presses, so that it does not hold the cross of the keys
    if held or px ~= self.mouseX or py ~= self.mouseY then self.pointing = true end
    self.mouseX, self.mouseY = px, py
    if self.pointing then
      if fromX then -- a finger that came down on a button does not work on the plate
        held = held and onField(self:toField(fromX, fromY))
      end
      if mx == 0 and my == 0 and not Input.isDown("primary") then
        if not onField(x, y) then return nil, nil, false end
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

function S:splinters(cells)
  for _, i in ipairs(cells) do
    local x, y = Rules.place(i % Rules.W, math.floor(i / Rules.W))
    for _ = 1, 2 do
      self.bits[#self.bits + 1] = {
        x = x + 5,
        y = y + 4,
        vx = love.math.random() * 2 - 1,
        vy = -1 - love.math.random(),
        anim = love.math.random(0, 3),
        t = 0,
      }
    end
  end
end

function S:finish()
  local g = self.game
  self:silence()
  self.state, self.over = "end", 0
  self.percent = g.result == "broken" and 0 or g:percent()
  self.points = self.percent > 0 and g:points(self.data.times) or 0
  Sound.answer(self.percent > 0 and "ok" or "no")
end

function S:update(dt)
  self.t = self.t + dt
  local ticks = dt * 60
  for k = #self.bits, 1, -1 do
    local b = self.bits[k]
    b.t, b.x, b.y, b.vy = b.t + ticks, b.x + b.vx * ticks, b.y + b.vy * ticks, b.vy + 0.12 * ticks
    if b.t > 40 then table.remove(self.bits, k) end
  end
  self.shake = math.max(0, self.shake - ticks)
  self.over = self.over + dt
  if self.state ~= "play" then return end

  local g = self.game
  local x, y, held = self:stylus(dt)
  -- the press that began the game or closed a question does not strike
  if self.wait then
    self.wait = held
    held = false
  end
  if self.tap and x then held = true end -- a click shorter than a picture
  self.tap = nil
  self.worked = held
  self.rest = math.min(MOST, (self.rest or 0) + ticks)
  local n = math.floor(self.rest)
  self.rest = self.rest - n
  if n < 1 then
    self.tap = held or nil
    return
  end
  local all, second = {}, g:seconds()
  local fromX, fromY = self.lastX or x, self.lastY or y
  for i = 1, n do
    local sx, sy = x, y
    if x and held and self.pointing then -- drawn from where it was, however few pictures there are
      sx, sy = fromX + (x - fromX) * i / n, fromY + (y - fromY) * i / n
    elseif x and held and (g.kind == 4 or g.kind == 5) then -- buttons cannot rub: the tool trembles in the hand
      self.odd = not self.odd
      sx = sx + (self.odd and 1.5 or -1.5)
    end
    g:step(sx, sy, held)
    for name in pairs(g.heard) do
      all[name] = true
    end
    if g.bits then
      self:splinters(g.bits)
      g.bits = nil
    end
    if g.result then break end
  end
  self.lastX, self.lastY = held and x or nil, held and y or nil
  if all.hurt then self.shake = 14 end
  if self:covered() ~= self.seen then
    if self.seen then all.virus = true end
    self.seen = self:covered()
  end
  if g:seconds() < second and g:seconds() <= HURRY then all.hurry = true end
  if not held then self:silence() end
  self:sound(all)
  self:paint()
  if g.result == "phase" then
    self:silence()
    g:clean()
    self.state, self.over = "between", 0 -- the clock stands still until the player goes on
    Sound.answer("ok")
  elseif g.result then
    self:finish()
  end
end

function S:note(text)
  self.said, self.saidAt = text, self.t
end

-- How many viruses there are by now
function S:covered() return math.floor(#self.order * (1 - self.game.ticks / self.game.all)) end

function S:start()
  self.state, self.wait = "play", true
  Sound.answer("ok")
end

function S:pause()
  self.game:lift()
  self:silence()
  self.state, self.sel = "pause", 1
  Sound.answer("back")
end

function S:goOn()
  self.state, self.wait = "play", true
  Sound.answer("ok")
end

function S:leave(percent)
  self:silence()
  Scenes.pop()
  self.done(percent, percent > 0 and self.points or 0)
end

function S:choose(kind)
  if kind == self.game.kind then return end
  if self.game:choose(kind) then
    self:silence()
    Sound.answer("turn")
  else
    self:note(T("restore.missing"))
    Sound.answer("no")
  end
end

function S:turn(by)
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
  if self.state == "between" then
    if self.over > 0.4 and (a == "primary" or a == "secondary") then self:start() end
  elseif self.state == "ready" then
    if a == "primary" then
      self:start()
    elseif a == "secondary" or a == "menu" then -- nothing has happened yet
      Scenes.pop()
    end
  elseif self.state == "pause" then
    if a == "up" or a == "down" or a == "left" or a == "right" then
      self.sel = 3 - self.sel
    elseif a == "secondary" or a == "menu" or a == "primary" and self.sel == 1 then
      self:goOn()
    elseif a == "primary" then
      self:leave(0)
    end
  elseif self.state == "end" then
    if self.over > 0.6 and (a == "primary" or a == "secondary") then self:leave(self.percent) end
  elseif a == "secondary" or a == "menu" then
    self:pause()
  elseif a == "tab_prev" or a == "tab_next" then
    self:turn(a == "tab_next" and 1 or -1)
  elseif a == "primary" then
    self.tap = true
    Sound.press(nil)
  end
end

function S:pointer(x, y)
  for _, r in ipairs(self.rects or {}) do
    if Layout.holds(r, x, y) then return r.act() end
  end
  if self.state ~= "play" and self.state ~= "pause" then return self:pressed("primary") end
  -- a mouse is reported as it goes down, a finger as it goes up, when it has struck already
  if self.state == "play" and not self.worked and onField(self:toField(x, y)) then
    self.x, self.y = self:toField(x, y)
    self.tap = true
  end
end
function S:dragged() end

-- The screen ----------------------------------------------------------------------------------------------------------

function S:drawField()
  local lg, look, g = love.graphics, self.data.look, self.game
  local ox, oy, k = self:place()
  if self.shake > 0 then ox = ox + (math.floor(self.shake) % 4 < 2 and k or -k) end
  lg.push()
  lg.translate(ox, oy)
  lg.scale(k)
  lg.setColor(0.03, 0.04, 0.1, 0.72)
  lg.rectangle("fill", 0, 0, BOX_W, BOX_H, 4, 4)
  lg.setColor(1, 1, 1)
  lg.draw(self.image, FIELD_X, FIELD_Y)
  local splinter = App.content.menuSprite(look.bits[g.plate.class] or look.bits[0])
  for _, b in ipairs(self.bits) do
    if splinter then G.fieldSprite(splinter, b.anim, b.t, FIELD_X + b.x, FIELD_Y + b.y) end
  end
  if self.state == "play" and Input.device ~= "touch" then
    local x, y = FIELD_X + self.x, FIELD_Y + self.y
    for i, c in ipairs({ { 0, 0, 0 }, { 1, 1, 1 } }) do
      lg.setColor(c)
      lg.setLineWidth(i == 1 and 2 or 1)
      lg.circle("line", x, y, 4)
      lg.line(x - 8, y, x - 3, y)
      lg.line(x + 3, y, x + 8, y)
      lg.line(x, y - 8, x, y - 3)
      lg.line(x, y + 3, x, y + 8)
    end
    lg.setLineWidth(1)
  end
  lg.pop()
  return ox + BOX_W * k, oy, k
end

-- The colour of clock and viruses: 0 blue, 1 yellow, 2 red
function S:hue()
  local share = self.game.ticks / self.game.all
  return share > STEPS[1] and 0 or share > STEPS[2] and 1 or 2
end

function S:button(x, y, w, h, act) self.rects[#self.rects + 1] = { x, y, w, h, act = act } end

function S:drawTools(x, y, w)
  local lg, look, g = love.graphics, self.data.look, self.game
  local panel = App.content.menuSprite(look.sprites.panel)
  local kinds = g:kinds()
  local step = TOOL_H
  for i, kind in ipairs(kinds) do
    local id, by = self.from[kind], y + (i - 1) * step
    local on = kind == g.kind
    lg.setColor(on and { 0.1, 0.5, 0.35, 0.95 } or { 0.03, 0.14, 0.24, 0.85 })
    lg.rectangle("fill", x, by, w, step - 4, 5, 5)
    lg.setColor(on and { 0.5, 1, 0.7 } or { 0.3, 0.5, 0.6 })
    lg.setLineWidth(on and 2 or 1)
    lg.rectangle("line", x, by, w, step - 4, 5, 5)
    lg.setLineWidth(1)
    local shown = id
    for k, t in pairs(self.data.tools) do -- one that is missing: the first of its kind
      if not id and t.kind == kind and (not shown or k < shown) then shown = k end
    end
    local at = look.buttons[shown]
    if panel and at then G.fieldSprite(panel, at[id and 1 or 2], 0, x + 9, by + (step - 4) / 2 - 10) end
    local name = App.content.items[shown].name
    local text, font = Layout.fit(name, w - 44, App.fonts.normal, App.fonts.small, App.fonts.tiny)
    G.text(text, x + 38, Layout.middle(by, step - 4, font), id and { 1, 1, 1 } or { 0.55, 0.6, 0.65 }, font)
    self:button(x, by, w, step - 4, function()
      if self.state == "play" then self:choose(kind) end
    end)
  end
  return y + #kinds * step
end

-- What the upper screen of the original shows: the heart of the plate, the clock, and the viruses that come around them
-- while time passes. Its circuit board is only hinted at.
function S:drawUpper(x, y, k)
  local lg, look, g, content = love.graphics, self.data.look, self.game, App.content
  local sprites, hue = look.sprites, self:hue()
  local heart, frame = content.menuSprite(sprites.hearts), content.menuSprite(sprites.heart)
  local digits, virus = content.menuSprite(sprites.seconds), content.menuSprite(sprites.virus)
  lg.push()
  lg.translate(x, y)
  lg.scale(k)
  lg.setColor(0.05, 0.08, 0.06)
  lg.rectangle("fill", 0, 0, UPPER_W, UPPER_H)
  lg.setColor(0.03, 0.36, 0.05)
  for i = 0, 5 do
    local d = 14 * i
    lg.line(0, 30 + d, 24, 30 + d, 44, 50 + d / 2, 128, 50 + d / 2)
    lg.line(UPPER_W, 162 - d, 232, 162 - d, 212, 142 - d / 2, 128, 142 - d / 2)
  end
  lg.setColor(0.35, 0.7, 0.83)
  lg.rectangle("line", 0.5, 0.5, UPPER_W - 1, UPPER_H - 1)
  if frame and heart then
    G.frame(frame, 0, HEART[1], HEART[2])
    local share, anim = g.hp / g.most, GONE
    for i = #HEARTS, 1, -1 do
      if share > HEARTS[i][1] then anim = HEARTS[i][2] end
    end
    local shown = Fieldsprites.at(heart, anim, self.t * 60)
    local dx, dy = (frame.w - heart.w) / 2, (frame.h - heart.h) / 2 - 2
    if shown then G.frame(heart, shown.frame, HEART[1] + math.floor(dx), HEART[2] + math.floor(dy)) end
  end
  if virus and self.state ~= "ready" and self.state ~= "end" then
    self.viruses = self.viruses or {}
    self.viruses[hue] = self.viruses[hue] or self.data.coloured(virus, sprites.virus, hue)
    for i = 1, self:covered() do
      local n = self.order[i]
      local since = g.all - g.ticks - g.all * i / #self.order
      local opens = since < OPENS[2] -- once; then the eye stays
      G.fieldSprite(
        self.viruses[hue],
        opens and 0 or 1,
        opens and OPENS[1] + since or 0,
        8 * look.virus[2 * n - 1],
        8 * look.virus[2 * n]
      )
    end
  end
  local word = content.menuSprite(sprites.time)
  if word then G.frame(word, 0, TIME[1], TIME[2]) end
  local seconds, at = math.max(0, g:seconds()), CLOCK[1]
  repeat
    if digits then G.frame(digits, seconds % 10 + 10 * hue, at, CLOCK[2]) end
    seconds, at = math.floor(seconds / 10), at - CLOCK[3]
  until seconds == 0
  lg.pop()
end

function S:drawPanel(right)
  local g, W, H = self.game, View.w, View.h
  local x = math.max(right + 8, W - PANEL)
  local w, y = W - x - 8, 8
  local touch = Input.touchMode
  local name = App.content.items[self.id].name
  local text, font = Layout.fit(name, w - (touch and 46 or 0), App.fonts.normal, App.fonts.small, App.fonts.tiny)
  Skin.fancy(text, x, y + 2, Skin.colours.gold, font)
  y = y + (touch and 38 or 22)
  local below = 3 * TOOL_H + (touch and 20 or 46) -- the tools, what is left, and the buttons
  local k = math.min(w / UPPER_W, (H - y - below - 8) / UPPER_H)
  self:drawUpper(x + math.floor((w - UPPER_W * k) / 2), y, k)
  y = self:drawTools(x, y + math.ceil(UPPER_H * k) + 8, w) + 1
  local last, line = g.crystals[#g.crystals], {}
  local counts = { g.phase ~= 2 and last and last.left or 0, g.holes.left + g.wet - self:both(), g.dust.left }
  for i, n in ipairs(counts) do
    if i > 1 or last and g.phase ~= 2 then line[#line + 1] = T(LEFT_WORDS[i], n) end
  end
  text, font = Layout.fit(table.concat(line, "   "), w, App.fonts.small, App.fonts.tiny)
  if self.said and self.t - self.saidAt < 3 then
    G.text(self.said, x, y, { 1, 0.9, 0.4 }, App.fonts.small)
  else
    G.text(text, x, y, nil, font)
  end
  if touch then
    Skin.cross()
  elseif self.state == "play" then
    local keys = Input.device == "pad" and Skin.keys("primary", "work", "tab_next", "tool", "secondary", "pause")
      or Skin.keys("tab_next", "tool", "secondary", "pause")
    G.text(keys, x, H - 18, { 0.7, 0.8, 0.9 }, App.fonts.small)
  end
end

-- Cells with putty that are holes as well: they count once
function S:both()
  local g, n = self.game, 0
  for i in pairs(g.holes.clear) do
    if g.putty and not g.putty.clear[i] and g.putty.there[i] then n = n + 1 end
  end
  return n
end

-- lines of text and buttons { word, act } above everything
function S:drawBox(title, lines, buttons)
  local lg, W, H = love.graphics, View.w, View.h
  local w = math.min(380, W - 40)
  local font = App.fonts.normal
  local _, wrapped = font:getWrap(lines, w - 32)
  local rowed = Input.touchMode and 34 or 28
  local h = 44 + #wrapped * font:getHeight() + 14 + rowed
  local x, y = math.floor((W - w) / 2), math.floor((H - h) / 2)
  lg.setColor(0, 0, 0, 0.5)
  lg.rectangle("fill", 0, 0, W, H)
  Skin.popup(x, y, w, h)
  Skin.fancy(title, x, y + 12, Skin.colours.gold, App.fonts.big, "center", w)
  lg.setFont(font)
  lg.setColor(1, 1, 1)
  lg.printf(lines, x + 16, y + 40, w - 32, "center")
  self.rects = {}
  local each = math.min(150, (w - 32 - 10 * (#buttons - 1)) / #buttons)
  local bx = x + (w - each * #buttons - 10 * (#buttons - 1)) / 2
  for i, b in ipairs(buttons) do
    local by = y + h - rowed - 4
    Skin.button(b[1], bx, by, each, #buttons == 1 or i == self.sel)
    local r = Skin.reach(bx, by, each, 22)
    self:button(r[1], r[2], r[3], r[4], b[2])
    bx = bx + each + 10
  end
end

function S:draw()
  Skin.background(self.t)
  self.rects = {}
  local right = self:drawField()
  self:drawPanel(right)
  local g = self.game
  if self.state == "ready" then
    local how = #g.crystals > 0 and T("restore.how.crystals") or T("restore.how.clean")
    self:drawBox(T("restore.title"), how .. "\n" .. T("restore.how.time", math.ceil(g.all / 60)), {
      { T("restore.start"), function() self:start() end },
    })
  elseif self.state == "between" then
    self:drawBox(T("restore.phase"), T("restore.how.clean"), {
      { T("restore.goon"), function() self:pressed("primary") end },
    })
  elseif self.state == "pause" then
    self:drawBox(T("restore.paused"), T("restore.giveup.text"), {
      { T("restore.goon"), function() self:goOn() end },
      { T("restore.giveup"), function() self:leave(0) end },
    })
  elseif self.state == "end" and self.over > 0.6 then
    local broken = self.percent < 1
    local text = broken and T(g.result == "late" and "restore.nothing" or "restore.broken")
      or T(g.result == "done" and "restore.done" or "restore.late", self.percent)
    if not broken then
      local m, missed = g:missed(), {}
      for _, it in ipairs(MISSED) do
        if m[it[1]] > 0 then missed[#missed + 1] = T(it[2], m[it[1]]) end
      end
      if #missed > 0 then text = text .. "\n" .. table.concat(missed, ", "):gsub("^%l", string.upper) end
      text = text .. "\n" .. T("restore.points", self.points)
    end
    self:drawBox(T(broken and "restore.lost" or "restore.finished"), text, {
      { T("restore.ok"), function() self:leave(self.percent) end },
    })
  end
end

return S
